mod config;
mod crypto;
mod media;
mod platform;
mod protocol;
mod session;
mod signaling;

use std::collections::HashMap;
use std::net::UdpSocket;
use std::sync::Arc;

use anyhow::Result;
use clap::{Parser, Subcommand};
use qrcode::render::unicode;
use qrcode::QrCode;
use tokio::sync::Mutex;
use tracing::{error, info, warn};

use crate::config::{now_unix_secs, HostState, TrustedDevice};
use crate::crypto::{constant_time_eq, random_token_b64, seal_envelope, verify_ed25519_b64, EncryptedEnvelope, HostIdentity};
use crate::media::VideoStreamConfig;
use crate::platform::create_platform_controller;
use crate::protocol::{IceServerDto, QrPairingPayload, SignalPayload, WireMessage};
use crate::session::{EmitSignalFn, PeerSession};
use crate::signaling::{spawn_multi_signaling, SignalingRouter};

#[derive(Parser)]
#[command(name = "untouchdesk-engine", about = "UntouchDesk host engine for Linux & Windows")]
struct Cli {
    /// Primary signaling WebSocket URL embedded in the QR code for the Android phone
    #[arg(long, default_value = "")]
    signaling: String,

    /// Additional signaling URL(s) advertised to the Android client inside QR `sig_urls`
    /// (e.g. LAN `ws://192.168.1.x:8787/ws` + internet `wss://...workers.dev/ws`)
    #[arg(long = "client-signaling")]
    client_signaling: Vec<String>,

    /// One or more signaling URLs the host connects to simultaneously
    /// (defaults to `--signaling` if omitted)
    #[arg(long = "host-signaling")]
    host_signaling: Vec<String>,

    /// Optional custom display name for this laptop
    #[arg(long)]
    name: Option<String>,

    /// Stream a GStreamer/FFmpeg test pattern instead of desktop capture
    #[arg(long)]
    test_pattern: bool,

    /// Target stream width
    #[arg(long, default_value_t = 1280)]
    width: u32,

    /// Target stream height
    #[arg(long, default_value_t = 720)]
    height: u32,

    /// Target stream FPS
    #[arg(long, default_value_t = 30)]
    fps: u32,

    /// Target video bitrate in kbps
    #[arg(long, default_value_t = 2500)]
    bitrate: u32,

    /// Optional TURN server URL (e.g. turn:turn.example.com:3478)
    #[arg(long)]
    turn_url: Option<String>,

    /// Optional TURN username
    #[arg(long)]
    turn_user: Option<String>,

    /// Optional TURN credential
    #[arg(long)]
    turn_pass: Option<String>,

    /// Emit machine-readable single-line JSON events on stdout (for desktop GUI)
    #[arg(long)]
    json_events: bool,

    #[command(subcommand)]
    cmd: Option<Commands>,
}

#[derive(Subcommand)]
enum Commands {
    /// List paired trusted Android devices
    Devices,
    /// Revoke a paired device by device_id
    Revoke { device_id: String },
}

#[tokio::main]
async fn main() -> Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("info")),
        )
        .init();

    let cli = Cli::parse();
    let (mut state, state_path) = HostState::load_or_create(cli.name.clone())?;

    if let Some(cmd) = cli.cmd {
        match cmd {
            Commands::Devices => {
                if state.trusted_devices.is_empty() {
                    println!("No trusted devices paired yet.");
                } else {
                    println!("Trusted devices ({}):", state.trusted_devices.len());
                    for dev in state.trusted_devices.values() {
                        println!("- {} ({}) paired_at={}", dev.device_name, dev.device_id, dev.paired_at);
                    }
                }
                return Ok(());
            }
            Commands::Revoke { device_id } => {
                if state.revoke_device(&device_id, &state_path)? {
                    println!("Revoked device: {device_id}");
                } else {
                    println!("Device not found: {device_id}");
                }
                return Ok(());
            }
        }
    }

    let signaling_url = if cli.signaling.is_empty() {
        let lan_ip = detect_lan_ip().unwrap_or_else(|| "127.0.0.1".to_string());
        format!("ws://{lan_ip}:8787/ws")
    } else {
        cli.signaling.clone()
    };

    let identity = Arc::new(HostIdentity::from_state(&state)?);
    let platform = Arc::new(create_platform_controller());

    // On Linux Wayland (when not running --test-pattern), open native GNOME
    // ScreenCast + RemoteDesktop portal for real screen capture & mouse/keyboard input.
    let mut pipewire_node_id: Option<u32> = None;
    #[cfg(target_os = "linux")]
    if !cli.test_pattern && std::env::var("XDG_SESSION_TYPE").unwrap_or_default() == "wayland" {
        match crate::platform::wayland_portal::start_wayland_portal(
            state.portal_restore_token.clone(),
        )
        .await
        {
            Ok(handle) => {
                pipewire_node_id = Some(handle.info.pipewire_node_id);
                if let Some(tok) = handle.info.restore_token.clone() {
                    state.portal_restore_token = Some(tok);
                    let _ = state.save(&state_path);
                }
                platform.attach_wayland_portal(handle);
            }
            Err(err) => {
                warn!(
                    "Wayland portal failed ({err:#}). Falling back to test pattern so connection still works."
                );
            }
        }
    }

    // One-time pairing token (expires in 180 seconds; consumed immediately on pairing)
    let mut active_pair_token = Some(random_token_b64(32));
    let pair_exp = now_unix_secs() + 180;

    // Deduplicated priority list: LAN first, then internet Worker
    let mut sig_urls: Vec<String> = Vec::new();
    for u in cli.client_signaling.iter().chain(std::iter::once(&signaling_url)) {
        if !u.is_empty() && !sig_urls.contains(u) {
            sig_urls.push(u.clone());
        }
    }

    let qr_payload = QrPairingPayload {
        v: 1,
        sig: signaling_url.clone(),
        sig_urls,
        host_id: state.host_id.clone(),
        host_name: state.host_name.clone(),
        host_x25519_pub: identity.x25519_pub_b64(),
        host_ed25519_pub: identity.ed25519_pub_b64(),
        pair_token: active_pair_token.clone().unwrap(),
        exp: pair_exp,
    };

    let qr_json = serde_json::to_vec(&qr_payload)?;
    let qr_code = crypto::seal_qr_payload(&qr_json)?;

    if cli.json_events {
        use std::io::Write;
        let json = serde_json::json!({
            "event": "qr",
            "qr_code": qr_code,
            "host_id": state.host_id,
            "host_name": state.host_name,
        });
        println!("{json}");
        let _ = std::io::stdout().flush();
    } else {
        print_pairing_qr(&qr_payload, &qr_code)?;
    }

    let session_type = std::env::var("XDG_SESSION_TYPE").unwrap_or_default();
    let has_x11_capture = cfg!(target_os = "linux")
        && session_type != "wayland"
        && (session_type == "x11"
            || std::env::var("DISPLAY").map(|d| !d.trim().is_empty()).unwrap_or(false))
        && pipewire_node_id.is_none()
        && crate::media::has_x11_capture();
    let use_native_resolution =
        !cli.test_pattern && (cfg!(target_os = "windows") || has_x11_capture);
    let (stream_w, stream_h) = if use_native_resolution {
        let m = platform.screen_metrics();
        // Keep exact native aspect ratio & full monitor pixels (rounded even for yuv420p)
        ((m.width & !1).max(2), (m.height & !1).max(2))
    } else {
        (cli.width, cli.height)
    };
    if use_native_resolution {
        info!("Using native PC display resolution for capture: {stream_w}x{stream_h}");
    }
    let ice_servers = build_ice_servers(&cli);
    let video_cfg = VideoStreamConfig {
        width: stream_w,
        height: stream_h,
        fps: cli.fps,
        bitrate_kbps: cli.bitrate,
        test_pattern: cli.test_pattern
            || (cfg!(target_os = "linux") && pipewire_node_id.is_none() && !has_x11_capture),
        pipewire_node_id,
    };

    let host_connect_urls: Vec<String> = if cli.host_signaling.is_empty() {
        vec![signaling_url.clone()]
    } else {
        let mut list = Vec::new();
        for u in &cli.host_signaling {
            if !u.is_empty() && !list.contains(u) {
                list.push(u.clone());
            }
        }
        list
    };
    let (sig_tx, mut sig_rx) = spawn_multi_signaling(host_connect_urls, state.host_id.clone());

    let sessions: Arc<Mutex<HashMap<String, Arc<PeerSession>>>> =
        Arc::new(Mutex::new(HashMap::new()));
    let state = Arc::new(Mutex::new(state));
    let state_path = Arc::new(state_path);

    info!("UntouchDesk host ready. Waiting for Android client via QR pairing or trusted reconnect...");

    while let Some((src_idx, wire)) = sig_rx.recv().await {
        sig_tx.note_incoming(src_idx, &wire);
        match wire {
            WireMessage::Joined { peers, .. } => {
                info!("Joined signaling room (other peers online: {})", peers.len());
            }
            WireMessage::PeerJoined { peer_id, .. } => {
                info!("Peer joined room: {peer_id}");
            }
            WireMessage::PeerLeft { peer_id, .. } => {
                info!("Peer left room (keeping WebRTC session alive for seamless roaming): {peer_id}");
            }
            WireMessage::Relay {
                host_id,
                from,
                eph_pub,
                nonce,
                ciphertext,
                ..
            } => {
                let env = EncryptedEnvelope {
                    eph_pub,
                    nonce,
                    ciphertext,
                };
                let plaintext = match identity.open_envelope(&env) {
                    Ok(pt) => pt,
                    Err(err) => {
                        warn!("Dropped invalid/tampered envelope from {from}: {err}");
                        continue;
                    }
                };
                let signal_msg = match serde_json::from_slice::<SignalPayload>(&plaintext) {
                    Ok(m) => m,
                    Err(err) => {
                        warn!("Invalid decrypted signal payload from {from}: {err}");
                        continue;
                    }
                };

                match signal_msg {
                    SignalPayload::PairRequest {
                        pair_token,
                        device_id,
                        device_name,
                        device_x25519_pub,
                        device_ed25519_pub,
                    } => {
                        let valid_token = active_pair_token
                            .as_deref()
                            .map(|tok| now_unix_secs() <= pair_exp && constant_time_eq(tok, &pair_token))
                            .unwrap_or(false);

                        if !valid_token {
                            warn!("Rejected pair_request from {device_id}: invalid/expired/used token");
                            let _ = send_encrypted(
                                &sig_tx,
                                &host_id,
                                &from,
                                &device_x25519_pub,
                                &SignalPayload::PairAck {
                                    ok: false,
                                    error: Some("QR token expired or already used".into()),
                                    host_id: host_id.clone(),
                                    host_name: String::new(),
                                    session_id: String::new(),
                                    ice_servers: vec![],
                                },
                            );
                            continue;
                        }

                        // Consume one-time token immediately
                        active_pair_token = None;

                        let session_id = random_token_b64(16);
                        let host_name = {
                            let mut st = state.lock().await;
                            let now = now_unix_secs();
                            st.trusted_devices.insert(
                                device_id.clone(),
                                TrustedDevice {
                                    device_id: device_id.clone(),
                                    device_name: device_name.clone(),
                                    x25519_pub: device_x25519_pub.clone(),
                                    ed25519_pub: device_ed25519_pub.clone(),
                                    paired_at: now,
                                    last_seen_at: now,
                                },
                            );
                            if let Err(err) = st.save(&state_path) {
                                error!("Failed persisting trusted device: {err}");
                            }
                            st.host_name.clone()
                        };

                        info!("Paired trusted device: {device_name} ({device_id})");
                        if cli.json_events {
                            use std::io::Write;
                            println!(
                                "{}",
                                serde_json::json!({
                                    "event": "paired",
                                    "device_id": device_id,
                                    "device_name": device_name,
                                })
                            );
                            let _ = std::io::stdout().flush();
                        }

                        let emit = make_emitter(
                            Arc::clone(&sig_tx),
                            host_id.clone(),
                            from.clone(),
                            device_x25519_pub.clone(),
                        );

                        if let Some(old) = sessions.lock().await.remove(&device_id) {
                            old.close().await;
                        }

                        match PeerSession::create(
                            device_id.clone(),
                            session_id.clone(),
                            ice_servers.clone(),
                            video_cfg,
                            Arc::clone(&platform),
                            emit,
                        )
                        .await
                        {
                            Ok(sess) => {
                                sessions.lock().await.insert(device_id, sess);
                                let _ = send_encrypted(
                                    &sig_tx,
                                    &host_id,
                                    &from,
                                    &device_x25519_pub,
                                    &SignalPayload::PairAck {
                                        ok: true,
                                        error: None,
                                        host_id: host_id.clone(),
                                        host_name,
                                        session_id,
                                        ice_servers: ice_servers.clone(),
                                    },
                                );
                            }
                            Err(err) => {
                                error!("Failed creating WebRTC session: {err}");
                            }
                        }
                    }

                    SignalPayload::AuthHello {
                        device_id,
                        ts,
                        client_nonce,
                        sig,
                        fresh,
                    } => {
                        let (trusted, host_name) = {
                            let mut st = state.lock().await;
                            let dev = st.trusted_devices.get_mut(&device_id).map(|d| {
                                d.last_seen_at = now_unix_secs();
                                d.clone()
                            });
                            if dev.is_some() {
                                let _ = st.save(&state_path);
                            }
                            (dev, st.host_name.clone())
                        };

                        let Some(dev) = trusted else {
                            warn!("Denied unknown device auth_hello: {device_id}");
                            continue;
                        };

                        // Replay window check (5 minutes)
                        let now = now_unix_secs();
                        if now.abs_diff(ts) > 300 {
                            warn!("Denied stale auth_hello from {device_id}");
                            continue;
                        }

                        let msg = format!("{host_id}|{device_id}|{ts}|{client_nonce}");
                        let sig_ok = verify_ed25519_b64(&dev.ed25519_pub, msg.as_bytes(), &sig)
                            .unwrap_or(false);
                        if !sig_ok {
                            warn!("Invalid Ed25519 signature from {device_id}");
                            let _ = send_encrypted(
                                &sig_tx,
                                &host_id,
                                &from,
                                &dev.x25519_pub,
                                &SignalPayload::AuthDenied {
                                    reason: "invalid_signature".into(),
                                },
                            );
                            continue;
                        }

                        // If the phone opened a fresh session (e.g. Back -> tap laptop again),
                        // cleanly close the stale PeerSession & encoder so the new PeerConnection works!
                        if fresh {
                            if let Some(old) = sessions.lock().await.remove(&device_id) {
                                info!("Closing previous session for fresh reconnect: {}", dev.device_name);
                                old.close().await;
                            }
                        }

                        // Reuse existing session only during seamless roaming (fresh == false)
                        let existing_sid = {
                            let guard = sessions.lock().await;
                            guard.get(&device_id).map(|s| s.session_id.clone())
                        };

                        let session_id = match existing_sid {
                            Some(sid) => {
                                info!("Trusted device re-authenticated for roaming: {}", dev.device_name);
                                sid
                            }
                            None => {
                                let sid = random_token_b64(16);
                                let emit = make_emitter(
                                    Arc::clone(&sig_tx),
                                    host_id.clone(),
                                    from.clone(),
                                    dev.x25519_pub.clone(),
                                );
                                match PeerSession::create(
                                    device_id.clone(),
                                    sid.clone(),
                                    ice_servers.clone(),
                                    video_cfg,
                                    Arc::clone(&platform),
                                    emit,
                                )
                                .await
                                {
                                    Ok(sess) => {
                                        sessions.lock().await.insert(device_id.clone(), sess);
                                        info!("Trusted device reconnected: {}", dev.device_name);
                                        sid
                                    }
                                    Err(err) => {
                                        error!("Failed recreating WebRTC session: {err}");
                                        continue;
                                    }
                                }
                            }
                        };

                        let _ = send_encrypted(
                            &sig_tx,
                            &host_id,
                            &from,
                            &dev.x25519_pub,
                            &SignalPayload::AuthOk {
                                session_id,
                                host_name,
                                ice_servers: ice_servers.clone(),
                            },
                        );
                    }

                    SignalPayload::RtcOffer {
                        session_id,
                        sdp,
                        ice_restart,
                    } => {
                        let dev_pub = {
                            let st = state.lock().await;
                            st.trusted_devices.get(&from).map(|d| d.x25519_pub.clone())
                        };
                        let sess = {
                            let guard = sessions.lock().await;
                            guard.get(&from).cloned()
                        };
                        if let (Some(sess), Some(pub_key)) = (sess, dev_pub) {
                            if sess.session_id != session_id {
                                warn!("Ignored offer for mismatched session_id from {from}");
                                continue;
                            }
                            match sess.handle_offer(sdp, ice_restart).await {
                                Ok(answer_sdp) => {
                                    let _ = send_encrypted(
                                        &sig_tx,
                                        &host_id,
                                        &from,
                                        &pub_key,
                                        &SignalPayload::RtcAnswer {
                                            session_id,
                                            sdp: answer_sdp,
                                        },
                                    );
                                }
                                Err(err) => error!("handle_offer failed: {err}"),
                            }
                        }
                    }

                    SignalPayload::IceCandidate {
                        session_id,
                        candidate,
                        sdp_mid,
                        sdp_mline_index,
                    } => {
                        let sess = {
                            let guard = sessions.lock().await;
                            guard.get(&from).cloned()
                        };
                        if let Some(sess) = sess {
                            if sess.session_id == session_id {
                                if let Err(err) = sess
                                    .add_ice_candidate(candidate, sdp_mid, sdp_mline_index)
                                    .await
                                {
                                    warn!("add_ice_candidate failed: {err}");
                                }
                            }
                        }
                    }

                    _ => {}
                }
            }
            WireMessage::Error { message } => warn!("Signaling error: {message}"),
            _ => {}
        }
    }

    Ok(())
}

fn make_emitter(
    sig_tx: Arc<SignalingRouter>,
    host_id: String,
    peer_id: String,
    peer_x25519_pub: String,
) -> EmitSignalFn {
    Arc::new(move |payload| {
        if let Err(err) = send_encrypted(&sig_tx, &host_id, &peer_id, &peer_x25519_pub, &payload) {
            warn!("failed sending encrypted signal to {peer_id}: {err}");
        }
    })
}

fn send_encrypted(
    sig_tx: &SignalingRouter,
    host_id: &str,
    to: &str,
    recipient_x25519_pub: &str,
    payload: &SignalPayload,
) -> Result<()> {
    let plaintext = serde_json::to_vec(payload)?;
    let env = seal_envelope(recipient_x25519_pub, &plaintext)?;
    sig_tx.send(WireMessage::Relay {
        v: 1,
        host_id: host_id.to_string(),
        from: "host".to_string(),
        to: to.to_string(),
        eph_pub: env.eph_pub,
        nonce: env.nonce,
        ciphertext: env.ciphertext,
        kind: None,
    })
}

fn build_ice_servers(cli: &Cli) -> Vec<IceServerDto> {
    let mut servers = vec![IceServerDto {
        urls: vec![
            "stun:stun.cloudflare.com:3478".into(),
            "stun:stun.l.google.com:19302".into(),
        ],
        username: None,
        credential: None,
    }];

    if let Some(url) = &cli.turn_url {
        servers.push(IceServerDto {
            urls: vec![url.clone()],
            username: cli.turn_user.clone(),
            credential: cli.turn_pass.clone(),
        });
    }
    servers
}

fn print_pairing_qr(payload: &QrPairingPayload, qr_code: &str) -> Result<()> {
    let code = QrCode::new(qr_code.as_bytes())?;
    let rendered = code
        .render::<unicode::Dense1x2>()
        .dark_color(unicode::Dense1x2::Light)
        .light_color(unicode::Dense1x2::Dark)
        .build();

    println!("\n======================================================");
    println!("  UNTOUCHDESK HOST — SCAN QR FROM ANDROID APP");
    println!("  Host     : {} ({})", payload.host_name, payload.host_id);
    println!("  Token    : one-time (expires in 180s)");
    println!("======================================================\n");
    println!("{rendered}\n");
    Ok(())
}

fn detect_lan_ip() -> Option<String> {
    let socket = UdpSocket::bind("0.0.0.0:0").ok()?;
    socket.connect("8.8.8.8:80").ok()?;
    Some(socket.local_addr().ok()?.ip().to_string())
}
