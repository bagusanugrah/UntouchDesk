#[cfg(target_os = "windows")]
mod windows_dxgi;

#[cfg(not(target_os = "windows"))]
use std::net::SocketAddr;
#[cfg(not(target_os = "windows"))]
use std::process::{Child, Command, Stdio};
use std::sync::atomic::AtomicBool;
use std::sync::Arc;

#[cfg(not(target_os = "windows"))]
use anyhow::Context;
use anyhow::Result;
#[cfg(not(target_os = "windows"))]
use tokio::net::UdpSocket;
#[cfg(not(target_os = "windows"))]
use tracing::{debug, info, warn};
#[cfg(not(target_os = "windows"))]
use webrtc::track::track_local::track_local_static_rtp::TrackLocalStaticRTP;
#[cfg(target_os = "windows")]
use webrtc::track::track_local::track_local_static_sample::TrackLocalStaticSample;
#[cfg(not(target_os = "windows"))]
use webrtc::track::track_local::TrackLocalWriter;

#[cfg(not(target_os = "windows"))]
pub type VideoTrackHandle = Arc<TrackLocalStaticRTP>;
#[cfg(target_os = "windows")]
pub type VideoTrackHandle = Arc<TrackLocalStaticSample>;

#[derive(Debug, Clone, Copy)]
pub struct VideoStreamConfig {
    pub width: u32,
    pub height: u32,
    pub fps: u32,
    pub bitrate_kbps: u32,
    pub test_pattern: bool,
    pub pipewire_node_id: Option<u32>,
}

impl Default for VideoStreamConfig {
    fn default() -> Self {
        Self {
            width: 1280,
            height: 720,
            fps: 30,
            bitrate_kbps: 2500,
            test_pattern: false,
            pipewire_node_id: None,
        }
    }
}

/// Active desktop video sender pipeline.
/// - Linux: GStreamer RTP H.264 -> local UDP -> WebRTC `TrackLocalStaticRTP`
/// - Windows: Pure in-process DXGI Desktop Duplication + OpenH264 -> WebRTC `TrackLocalStaticSample`
pub struct MediaPipeline {
    #[cfg(not(target_os = "windows"))]
    child: Option<Child>,
    #[cfg(target_os = "windows")]
    win_pipeline: Option<windows_dxgi::WindowsDxgiPipeline>,
    pub codec_label: String,
    #[cfg(not(target_os = "windows"))]
    #[allow(dead_code)]
    pub local_rtp_addr: SocketAddr,
}

impl MediaPipeline {
    pub async fn start_h264(
        cfg: VideoStreamConfig,
        video_track: VideoTrackHandle,
        pli_flag: Arc<AtomicBool>,
    ) -> Result<Self> {
        #[cfg(target_os = "windows")]
        {
            let _ = cfg.pipewire_node_id;
            let win_pipeline =
                windows_dxgi::WindowsDxgiPipeline::start(cfg, video_track, pli_flag)?;
            let codec_label = win_pipeline.codec_label.clone();
            return Ok(Self {
                win_pipeline: Some(win_pipeline),
                codec_label,
            });
        }

        #[cfg(not(target_os = "windows"))]
        {
            let _ = pli_flag;
            let udp = UdpSocket::bind("127.0.0.1:0")
                .await
                .context("failed binding local RTP UDP socket")?;
            let local_addr = udp.local_addr()?;

            // Spawn/probe encoder subprocess on a blocking pool thread so Tokio's
            // async event loop (ping/pong, mouse, scroll, keyboard DataChannels) is
            // never stalled during encoder startup.
            let (child, codec_label) =
                tokio::task::spawn_blocking(move || spawn_linux_gst(cfg, local_addr))
                    .await
                    .context("encoder spawn task panicked")??;

            // Relay incoming RTP packets from encoder subprocess to WebRTC track
            tokio::spawn(async move {
                let mut buf = vec![0u8; 2048];
                loop {
                    match udp.recv(&mut buf).await {
                        Ok(n) if n > 0 => {
                            if let Err(err) = video_track.write(&buf[..n]).await {
                                debug!("video track write error: {err}");
                            }
                        }
                        Ok(_) => continue,
                        Err(err) => {
                            warn!("local RTP recv error: {err}");
                            break;
                        }
                    }
                }
            });

            Ok(Self {
                child: Some(child),
                codec_label,
                local_rtp_addr: local_addr,
            })
        }
    }

    pub fn stop(&mut self) {
        #[cfg(target_os = "windows")]
        if let Some(mut wp) = self.win_pipeline.take() {
            wp.stop();
        }
        #[cfg(not(target_os = "windows"))]
        if let Some(mut child) = self.child.take() {
            let _ = child.kill();
            let _ = child.wait();
        }
    }
}

impl Drop for MediaPipeline {
    fn drop(&mut self) {
        self.stop();
    }
}

#[cfg(not(target_os = "windows"))]
pub fn has_x11_capture() -> bool {
    has_gst_element("ximagesrc")
}

#[cfg(target_os = "windows")]
#[allow(dead_code)]
pub fn has_x11_capture() -> bool {
    false
}

#[cfg(not(target_os = "windows"))]
struct SelectedGstEncoder {
    element: String,
    pixel_format: &'static str,
    label: String,
}

#[cfg(not(target_os = "windows"))]
fn select_linux_gst_encoder(cfg: VideoStreamConfig, gop_size: u32, enc_threads: usize) -> SelectedGstEncoder {
    let bitrate_bps = cfg.bitrate_kbps * 1000;
    let candidates: Vec<(&'static str, String, &'static str, String)> = vec![
        // 1. NVIDIA NVENC (discrete GPUs across Linux distros)
        (
            "nvh264enc",
            format!(
                "nvh264enc bitrate={} gop-size={} rc-mode=cbr zerolatency=true",
                cfg.bitrate_kbps, gop_size
            ),
            "NV12",
            "h264 (nvenc-hw)".to_string(),
        ),
        // 2. Modern VA-API (AMD Radeon & Intel iGPU/Arc on Fedora/Arch/Ubuntu/Mint)
        (
            "vah264enc",
            format!(
                "vah264enc bitrate={} key-int-max={} rate-control=cbr",
                cfg.bitrate_kbps, gop_size
            ),
            "NV12",
            "h264 (vaapi-hw)".to_string(),
        ),
        // 3. Legacy VA-API (older Ubuntu/Debian/Mint GStreamer stacks)
        (
            "vaapih264enc",
            format!(
                "vaapih264enc bitrate={} keyframe-period={} rate-control=cbr",
                cfg.bitrate_kbps, gop_size
            ),
            "NV12",
            "h264 (vaapi-hw)".to_string(),
        ),
        // 4. Intel Quick Sync Video
        (
            "qsvh264enc",
            format!(
                "qsvh264enc bitrate={} gop-size={} rate-control=cbr",
                cfg.bitrate_kbps, gop_size
            ),
            "NV12",
            "h264 (qsv-hw)".to_string(),
        ),
        // 5. V4L2 stateless/stateful hardware encoder (ARM/SBC devices)
        (
            "v4l2h264enc",
            "v4l2h264enc".to_string(),
            "NV12",
            "h264 (v4l2-hw)".to_string(),
        ),
        // 6. Fast software H.264 fallback (x264enc ultrafast zerolatency)
        (
            "x264enc",
            format!(
                "x264enc bitrate={} key-int-max={} tune=zerolatency speed-preset=ultrafast threads={enc_threads}",
                cfg.bitrate_kbps, gop_size
            ),
            "I420",
            format!("h264 (x264-sw {enc_threads}t)"),
        ),
    ];

    for (name, element, pixel_format, label) in candidates {
        if has_gst_element(name) && probe_gst_encoder(&element, pixel_format) {
            info!("Selected Linux H.264 encoder: {label}");
            return SelectedGstEncoder {
                element,
                pixel_format,
                label,
            };
        }
    }

    // 7. Guaranteed universal software fallback (OpenH264 multi-threaded, tuned from live 1080p BGRx benchmarks)
    let fallback = SelectedGstEncoder {
        element: format!(
            "openh264enc bitrate={bitrate_bps} complexity=low gop-size={gop_size} rate-control=bitrate multi-thread={enc_threads} slice-mode=auto deblocking=off adaptive-quantization=false background-detection=false scene-change-detection=false"
        ),
        pixel_format: "I420",
        label: format!("h264 (openh264-sw {enc_threads}t)"),
    };
    info!("Selected Linux H.264 encoder: {}", fallback.label);
    fallback
}

#[cfg(not(target_os = "windows"))]
fn probe_gst_encoder(encoder_spec: &str, pixel_format: &str) -> bool {
    let probe = format!(
        "videotestsrc num-buffers=1 ! video/x-raw,format={pixel_format},width=256,height=256,framerate=30/1 ! videoconvert ! {encoder_spec} ! fakesink"
    );
    Command::new("gst-launch-1.0")
        .arg("-q")
        .args(probe.split_whitespace())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

#[cfg(not(target_os = "windows"))]
fn spawn_linux_gst(cfg: VideoStreamConfig, rtp_addr: SocketAddr) -> Result<(Child, String)> {
    let port = rtp_addr.port().to_string();
    let cores = std::thread::available_parallelism()
        .map(|n| n.get())
        .unwrap_or(4);
    let convert_threads = (cores / 2).clamp(2, 4);
    let enc_threads = cores.saturating_sub(2).clamp(2, 6);
    let gop_size = cfg.fps.clamp(15, 60);

    let enc = select_linux_gst_encoder(cfg, gop_size, enc_threads);
    let codec_label = enc.label;

    let session_type = std::env::var("XDG_SESSION_TYPE").unwrap_or_default();
    let has_display = std::env::var("DISPLAY")
        .map(|d| !d.trim().is_empty())
        .unwrap_or(false);

    let source = if cfg.test_pattern {
        format!(
            "videotestsrc is-live=true pattern=smpte ! video/x-raw,width={},height={},framerate={}/1",
            cfg.width, cfg.height, cfg.fps
        )
    } else if let Some(node_id) = cfg.pipewire_node_id {
        // Security guard: verify `node_id` still exists and is NOT a camera/webcam
        // (after sleep or lock screen, PipeWire closes the screen-cast node and
        // `pipewiresrc` would otherwise fall back to the default V4L2 webcam!).
        verify_pipewire_screencast_node(node_id)?;
        format!(
            "pipewiresrc path={node_id} do-timestamp=true ! video/x-raw,max-framerate={}/1",
            cfg.fps
        )
    } else if session_type != "wayland"
        && (session_type == "x11" || has_display)
        && has_gst_element("ximagesrc")
    {
        // Universal Linux X11 desktop capture (Linux Mint Cinnamon, XFCE, MATE, Ubuntu/Arch X11)
        format!(
            "ximagesrc use-damage=0 show-pointer=true ! video/x-raw,framerate={}/1",
            cfg.fps
        )
    } else {
        anyhow::bail!(
            "Refusing to start bare pipewiresrc without a verified screen-cast node ID (prevents accidental webcam capture)"
        );
    };

    let pipeline = format!(
        "{source} ! videoconvert n-threads={convert_threads} ! videoscale n-threads={convert_threads} ! video/x-raw,format={},width={},height={} ! queue max-size-buffers=2 leaky=downstream ! {} ! h264parse config-interval=-1 ! rtph264pay pt=96 config-interval=1 mtu=1200 ! udpsink host=127.0.0.1 port={port} sync=false async=false",
        enc.pixel_format, cfg.width, cfg.height, enc.element
    );

    info!("Starting GStreamer video pipeline ({codec_label}) -> udp://127.0.0.1:{port}");
    debug!("GStreamer pipeline: {pipeline}");

    let child = Command::new("gst-launch-1.0")
        .arg("-q")
        .args(pipeline.split_whitespace())
        .stdout(Stdio::null())
        .stderr(Stdio::inherit())
        .spawn()
        .context("failed spawning gst-launch-1.0 (ensure gstreamer1 is installed)")?;

    Ok((child, codec_label))
}

#[cfg(not(target_os = "windows"))]
fn verify_pipewire_screencast_node(node_id: u32) -> Result<()> {
    let id_arg = node_id.to_string();
    let mut last_err = None;
    for attempt in 0..3 {
        let out = Command::new("pw-dump")
            .arg(&id_arg)
            .output()
            .context("pw-dump unavailable; refusing to attach pipewiresrc without camera guard")?;
        if !out.status.success() {
            anyhow::bail!("pw-dump failed; refusing to attach pipewiresrc without camera guard");
        }
        let json: serde_json::Value =
            serde_json::from_slice(&out.stdout).context("failed parsing pw-dump JSON")?;
        match check_pw_dump_node(&json, node_id) {
            Ok(summary) => {
                info!("Verified PipeWire screen-cast node {node_id}: {summary}");
                return Ok(());
            }
            Err(err) => {
                let msg = err.to_string();
                let should_retry = attempt < 2 && msg.contains("no longer exists");
                last_err = Some(err);
                if should_retry {
                    std::thread::sleep(std::time::Duration::from_millis(120));
                    continue;
                }
                break;
            }
        }
    }
    Err(last_err.unwrap_or_else(|| anyhow::anyhow!("PipeWire node verification failed")))
}

#[cfg(not(target_os = "windows"))]
fn check_pw_dump_node(pw_dump: &serde_json::Value, node_id: u32) -> Result<String> {
    let items = pw_dump
        .as_array()
        .context("unexpected pw-dump JSON structure")?;
    let target = items.iter().find(|obj| {
        obj.get("id").and_then(|v| v.as_u64()) == Some(node_id as u64)
            && obj
                .get("type")
                .and_then(|v| v.as_str())
                .map(|t| t == "PipeWire:Interface:Node")
                .unwrap_or(true)
    });
    let Some(node) = target else {
        anyhow::bail!(
            "PipeWire screen-cast node {node_id} no longer exists (likely closed by lock/sleep). Refusing to fall back to webcam."
        );
    };
    let props = node
        .get("info")
        .and_then(|i| i.get("props"))
        .and_then(|p| p.as_object());
    let Some(props) = props else {
        // Portal node exists without metadata yet; allow only after verifying it's a Node.
        return Ok("props=unavailable".to_string());
    };

    let media_class = props
        .get("media.class")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    let device_api = props
        .get("device.api")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    let node_name = props
        .get("node.name")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    let node_desc = props
        .get("node.description")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    let media_role = props
        .get("media.role")
        .and_then(|v| v.as_str())
        .unwrap_or("");

    if device_api == "v4l2"
        || device_api == "libcamera"
        || node_name.starts_with("v4l2_")
        || node_name.starts_with("libcamera_")
        || node_name.contains("camera")
        || node_name.contains("webcam")
        || node_desc.contains("camera")
        || node_desc.contains("webcam")
    {
        anyhow::bail!(
            "Refusing to capture PipeWire node {node_id} ({node_name} / api={device_api}) because it is a camera/webcam, not a screen-cast stream."
        );
    }

    let class_ok = media_class.is_empty()
        || media_class.starts_with("Video/Source")
        || media_class.starts_with("Stream/Output/Video");
    if !class_ok {
        anyhow::bail!(
            "Refusing to capture PipeWire node {node_id} with unexpected media.class='{media_class}' (name={node_name}, role={media_role})"
        );
    }
    Ok(format!(
        "name={node_name} class={media_class} role={media_role} api={device_api}"
    ))
}

#[cfg(not(target_os = "windows"))]
fn has_gst_element(name: &str) -> bool {
    Command::new("gst-inspect-1.0")
        .arg(name)
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

#[cfg(all(test, not(target_os = "windows")))]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn pw_dump_guard_blocks_webcam_and_stale_nodes_but_allows_screencast() {
        let sample = json!([
            {
                "id": 63,
                "info": {
                    "props": {
                        "media.class": "Video/Source",
                        "device.api": "v4l2",
                        "node.name": "v4l2_input.pci-0000_02_00.4-usb-0_2.1_1.0",
                        "node.description": "Hy-UXGA-Camera (V4L2)"
                    }
                }
            },
            {
                "id": 70,
                "info": {
                    "props": {
                        "media.class": "Video/Source",
                        "device.api": "libcamera",
                        "node.name": "libcamera_input.front",
                        "node.description": "Built-in Camera"
                    }
                }
            },
            {
                "id": 87,
                "type": "PipeWire:Interface:Node",
                "info": {
                    "props": {
                        "media.class": "Video/Source/Virtual",
                        "node.name": "gnome-shell-screencast"
                    }
                }
            },
            {
                "id": 88,
                "type": "PipeWire:Interface:Node",
                "info": {
                    "props": {
                        "media.class": "Stream/Output/Video",
                        "media.role": "Screen",
                        "node.name": "mutter-screen-cast-src"
                    }
                }
            },
            {
                "id": 89,
                "type": "PipeWire:Interface:Node",
                "info": {
                    "props": {
                        "node.name": "mutter-screen-cast-src"
                    }
                }
            },
            {
                "id": 90,
                "type": "PipeWire:Interface:Node",
                "info": {
                    "props": {
                        "media.class": "Audio/Source",
                        "node.name": "alsa_input.mic"
                    }
                }
            }
        ]);

        assert!(check_pw_dump_node(&sample, 63).is_err());
        assert!(check_pw_dump_node(&sample, 70).is_err());
        assert!(check_pw_dump_node(&sample, 90).is_err());
        assert!(check_pw_dump_node(&sample, 999).is_err());
        assert!(check_pw_dump_node(&sample, 87).is_ok());
        assert!(check_pw_dump_node(&sample, 88).is_ok());
        assert!(check_pw_dump_node(&sample, 89).is_ok());
    }
}
