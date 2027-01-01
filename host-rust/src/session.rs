use std::sync::atomic::AtomicBool;
#[cfg(target_os = "windows")]
use std::sync::atomic::Ordering;
use std::sync::Arc;

use anyhow::{Context, Result};
use tokio::sync::Mutex;
use tracing::{debug, info, warn};
use webrtc::api::interceptor_registry::register_default_interceptors;
use webrtc::api::media_engine::{MediaEngine, MIME_TYPE_H264};
use webrtc::api::APIBuilder;
use webrtc::data_channel::data_channel_message::DataChannelMessage;
use webrtc::data_channel::RTCDataChannel;
use webrtc::ice_transport::ice_candidate::{RTCIceCandidate, RTCIceCandidateInit};
use webrtc::ice_transport::ice_server::RTCIceServer;
use webrtc::interceptor::registry::Registry;
use webrtc::peer_connection::configuration::RTCConfiguration;
use webrtc::peer_connection::peer_connection_state::RTCPeerConnectionState;
use webrtc::peer_connection::sdp::session_description::RTCSessionDescription;
use webrtc::peer_connection::RTCPeerConnection;
use webrtc::rtp_transceiver::rtp_codec::RTCRtpCodecCapability;
#[cfg(not(target_os = "windows"))]
use webrtc::track::track_local::track_local_static_rtp::TrackLocalStaticRTP;
#[cfg(target_os = "windows")]
use webrtc::track::track_local::track_local_static_sample::TrackLocalStaticSample;
use webrtc::track::track_local::TrackLocal;

use crate::media::{MediaPipeline, VideoStreamConfig, VideoTrackHandle};
use crate::platform::PlatformController;
use crate::protocol::{ControlMessage, IceServerDto, SignalPayload};

pub type EmitSignalFn = Arc<dyn Fn(SignalPayload) + Send + Sync>;

pub struct PeerSession {
    pub device_id: String,
    pub session_id: String,
    pc: Arc<RTCPeerConnection>,
    video_track: VideoTrackHandle,
    pli_flag: Arc<AtomicBool>,
    media: Mutex<Option<MediaPipeline>>,
    platform: Arc<Box<dyn PlatformController>>,
    codec_label: Mutex<String>,
    zoom_boost: Mutex<bool>,
}

impl PeerSession {
    pub async fn create(
        device_id: String,
        session_id: String,
        ice_servers: Vec<IceServerDto>,
        video_cfg: VideoStreamConfig,
        platform: Arc<Box<dyn PlatformController>>,
        emit: EmitSignalFn,
    ) -> Result<Arc<Self>> {
        let mut media_engine = MediaEngine::default();
        media_engine.register_default_codecs()?;

        let mut registry = Registry::new();
        registry = register_default_interceptors(registry, &mut media_engine)?;

        let api = APIBuilder::new()
            .with_media_engine(media_engine)
            .with_interceptor_registry(registry)
            .build();

        let rtc_ice_servers = ice_servers
            .into_iter()
            .map(|s| RTCIceServer {
                urls: s.urls,
                username: s.username.unwrap_or_default(),
                credential: s.credential.unwrap_or_default(),
                ..Default::default()
            })
            .collect();

        let config = RTCConfiguration {
            ice_servers: rtc_ice_servers,
            ..Default::default()
        };

        let pc = Arc::new(api.new_peer_connection(config).await?);

        let codec_cap = RTCRtpCodecCapability {
            mime_type: MIME_TYPE_H264.to_owned(),
            clock_rate: 90000,
            sdp_fmtp_line:
                "level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f"
                    .to_owned(),
            ..Default::default()
        };
        #[cfg(not(target_os = "windows"))]
        let video_track: VideoTrackHandle = Arc::new(TrackLocalStaticRTP::new(
            codec_cap,
            "video".to_owned(),
            "remote-pc-screen".to_owned(),
        ));
        #[cfg(target_os = "windows")]
        let video_track: VideoTrackHandle = Arc::new(TrackLocalStaticSample::new(
            codec_cap,
            "video".to_owned(),
            "remote-pc-screen".to_owned(),
        ));

        let rtp_sender = pc
            .add_track(Arc::clone(&video_track) as Arc<dyn TrackLocal + Send + Sync>)
            .await?;

        let pli_flag = Arc::new(AtomicBool::new(false));
        let pli_rtcp = Arc::clone(&pli_flag);
        // Drain incoming RTCP packets so interceptors (NACK/PLI) work cleanly,
        // and on Windows immediately trigger an IDR keyframe on PLI/FIR feedback!
        tokio::spawn(async move {
            #[cfg(target_os = "windows")]
            {
                use webrtc::rtcp::payload_feedbacks::full_intra_request::FullIntraRequest;
                use webrtc::rtcp::payload_feedbacks::picture_loss_indication::PictureLossIndication;
                while let Ok((pkts, _)) = rtp_sender.read_rtcp().await {
                    for pkt in pkts {
                        let any = pkt.as_any();
                        if any.is::<PictureLossIndication>() || any.is::<FullIntraRequest>() {
                            pli_rtcp.store(true, Ordering::Release);
                        }
                    }
                }
            }
            #[cfg(not(target_os = "windows"))]
            {
                let _ = pli_rtcp;
                let mut buf = vec![0u8; 1500];
                while rtp_sender.read(&mut buf).await.is_ok() {}
            }
        });

        let session = Arc::new(Self {
            device_id,
            session_id: session_id.clone(),
            pc: Arc::clone(&pc),
            video_track: Arc::clone(&video_track),
            pli_flag,
            media: Mutex::new(None),
            platform,
            codec_label: Mutex::new("h264".to_string()),
            zoom_boost: Mutex::new(false),
        });

        // Emit local ICE candidates over E2E-encrypted signaling
        let emit_ice = Arc::clone(&emit);
        let sid_ice = session_id.clone();
        pc.on_ice_candidate(Box::new(move |candidate: Option<RTCIceCandidate>| {
            let emit_ice = Arc::clone(&emit_ice);
            let sid_ice = sid_ice.clone();
            Box::pin(async move {
                if let Some(c) = candidate {
                    if let Ok(json) = c.to_json() {
                        emit_ice(SignalPayload::IceCandidate {
                            session_id: sid_ice,
                            candidate: json.candidate,
                            sdp_mid: json.sdp_mid,
                            sdp_mline_index: json.sdp_mline_index,
                        });
                    }
                }
            })
        }));

        // Track connection state (seamless roaming keeps session alive during Disconnected,
        // while Closed/Failed stops the encoder subprocess so CPU isn't leaked).
        let weak_session = Arc::downgrade(&session);
        pc.on_peer_connection_state_change(Box::new(move |state: RTCPeerConnectionState| {
            let weak_session = weak_session.clone();
            Box::pin(async move {
                info!("WebRTC state -> {state:?}");
                if let Some(s) = weak_session.upgrade() {
                    match state {
                        RTCPeerConnectionState::Connected => {
                            let s_media = Arc::clone(&s);
                            tokio::spawn(async move {
                                s_media.ensure_media_started(video_cfg).await;
                            });
                        }
                        RTCPeerConnectionState::Closed | RTCPeerConnectionState::Failed => {
                            if let Some(mut media) = s.media.lock().await.take() {
                                info!("Stopping media pipeline after session {state:?}");
                                media.stop();
                            }
                        }
                        _ => {}
                    }
                }
            })
        }));

        // Handle DataChannels created by the client (`ctrl-fast` & `ctrl-reliable`)
        let weak_dc_session = Arc::downgrade(&session);
        let weak_msg_outer = Arc::downgrade(&session);
        pc.on_data_channel(Box::new(move |dc: Arc<RTCDataChannel>| {
            let label = dc.label().to_owned();
            info!("DataChannel opened by client: {label}");
            let weak_dc_session = weak_dc_session.clone();
            let dc_for_reply = Arc::clone(&dc);

            dc.on_open(Box::new(move || {
                let weak_dc_session = weak_dc_session.clone();
                let dc_for_reply = Arc::clone(&dc_for_reply);
                let label_open = label.clone();
                Box::pin(async move {
                    if label_open == "ctrl-reliable" {
                        if let Some(s) = weak_dc_session.upgrade() {
                            s.send_host_info(&dc_for_reply, "auto").await;
                        }
                    }
                })
            }));

            let dc_msg = Arc::clone(&dc);
            let weak_msg_session = weak_msg_outer.clone();
            dc.on_message(Box::new(move |msg: DataChannelMessage| {
                let dc_msg = Arc::clone(&dc_msg);
                let weak_msg_session = weak_msg_session.clone();
                Box::pin(async move {
                    if let Some(s) = weak_msg_session.upgrade() {
                        s.on_control_message(&dc_msg, &msg.data).await;
                    }
                })
            }));

            Box::pin(async {})
        }));

        Ok(session)
    }

    async fn ensure_media_started(&self, cfg: VideoStreamConfig) {
        let mut guard = self.media.lock().await;
        if guard.is_some() {
            return;
        }
        match MediaPipeline::start_h264(
            cfg,
            Arc::clone(&self.video_track),
            Arc::clone(&self.pli_flag),
        )
        .await {
            Ok(pipeline) => {
                *self.codec_label.lock().await = pipeline.codec_label.clone();
                *guard = Some(pipeline);
            }
            Err(err) => {
                warn!("Could not start media capture pipeline: {err}");
            }
        }
    }

    async fn send_host_info(&self, dc: &Arc<RTCDataChannel>, path: &str) {
        let metrics = self.platform.screen_metrics();
        let (volume, muted) = self.platform.audio_state();
        let codec = self.codec_label.lock().await.clone();
        let zoom_boost = *self.zoom_boost.lock().await;
        let info = ControlMessage::HostInfo {
            w: metrics.width,
            h: metrics.height,
            os: self.platform.os_name().to_string(),
            codec,
            path: path.to_string(),
            zoom_boost,
            volume,
            muted,
        };
        if let Ok(json) = serde_json::to_string(&info) {
            let _ = dc.send_text(json).await;
        }
    }

    async fn on_control_message(&self, dc: &Arc<RTCDataChannel>, data: &[u8]) {
        let Ok(text) = std::str::from_utf8(data) else {
            return;
        };
        let Ok(msg) = serde_json::from_str::<ControlMessage>(text) else {
            debug!("invalid control message: {text}");
            return;
        };

        match msg {
            ControlMessage::Ping { ts } => {
                if let Ok(json) = serde_json::to_string(&ControlMessage::Pong { ts }) {
                    let _ = dc.send_text(json).await;
                }
            }
            ControlMessage::View { zoom, .. } => {
                let want_boost = zoom > 1.5;
                let mut boost = self.zoom_boost.lock().await;
                if *boost != want_boost {
                    *boost = want_boost;
                    debug!("viewport zoom={zoom:.2}x -> boost={want_boost}");
                    drop(boost);
                    self.send_host_info(dc, "auto").await;
                }
            }
            ControlMessage::Pwr { ref act, .. } if act == "volume_get" => {
                self.send_host_info(dc, "auto").await;
            }
            other => {
                self.platform.handle_control(&other);
            }
        }
    }

    /// Processes an incoming SDP offer (initial OR seamless `ice_restart: true`)
    /// on the existing peer connection without tearing down the session.
    pub async fn handle_offer(&self, sdp: String, ice_restart: bool) -> Result<String> {
        info!(
            "Handling SDP offer for device={} (ice_restart={ice_restart})",
            self.device_id
        );
        let offer = RTCSessionDescription::offer(sdp).context("invalid SDP offer")?;
        self.pc.set_remote_description(offer).await?;

        let answer = self.pc.create_answer(None).await?;
        self.pc.set_local_description(answer).await?;

        let local = self
            .pc
            .local_description()
            .await
            .context("missing local SDP answer")?;
        Ok(local.sdp)
    }

    pub async fn add_ice_candidate(
        &self,
        candidate: String,
        sdp_mid: Option<String>,
        sdp_mline_index: Option<u16>,
    ) -> Result<()> {
        let init = RTCIceCandidateInit {
            candidate,
            sdp_mid,
            sdp_mline_index,
            username_fragment: None,
        };
        self.pc.add_ice_candidate(init).await?;
        Ok(())
    }

    pub async fn close(&self) {
        if let Some(mut media) = self.media.lock().await.take() {
            media.stop();
        }
        let _ = self.pc.close().await;
    }
}
