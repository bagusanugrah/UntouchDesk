#![cfg(target_os = "windows")]

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use anyhow::{Context, Result};
use dxgi_capture_rs::{CaptureError, DXGIManager};
use openh264::encoder::{
    BitRate, Complexity, Encoder, EncoderConfig, FrameRate, IntraFramePeriod, Profile,
    RateControlMode, UsageType, VuiConfig,
};
use openh264::formats::{BgraSliceU8, YUVBuffer};
use openh264::{OpenH264API, Timestamp};
use tracing::{debug, info, warn};
use webrtc::media::Sample;
use webrtc::track::track_local::track_local_static_sample::TrackLocalStaticSample;

use super::VideoStreamConfig;

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct POINT {
    x: i32,
    y: i32,
}

#[link(name = "user32")]
extern "system" {
    fn GetCursorPos(lp_point: *mut POINT) -> i32;
}

fn current_cursor_pos() -> Option<(i32, i32)> {
    let mut pt = POINT::default();
    let ok = unsafe { GetCursorPos(&mut pt) };
    if ok != 0 {
        Some((pt.x, pt.y))
    } else {
        None
    }
}

/// Pure in-process Windows desktop pipeline (RustDesk-style):
/// DXGI Desktop Duplication -> OpenH264 Constrained Baseline -> WebRTC Sample Track.
///
/// Zero `ffmpeg.exe`, zero UDP `127.0.0.1` hop, zero hardcoded resolution,
/// 100% immune to Windows DPI scaling, and instant IDR recovery on RTCP PLI.
pub struct WindowsDxgiPipeline {
    stop_flag: Arc<AtomicBool>,
    worker: Option<JoinHandle<()>>,
    pub codec_label: String,
}

impl WindowsDxgiPipeline {
    pub fn start(
        cfg: VideoStreamConfig,
        video_track: Arc<TrackLocalStaticSample>,
        pli_flag: Arc<AtomicBool>,
    ) -> Result<Self> {
        let rt_handle = tokio::runtime::Handle::current();
        let stop_flag = Arc::new(AtomicBool::new(false));
        let stop_worker = Arc::clone(&stop_flag);

        let cores = thread::available_parallelism()
            .map(|n| n.get())
            .unwrap_or(4);
        let enc_threads = cores.saturating_sub(2).clamp(2, 6) as u16;
        let codec_label = format!("h264 (dxgi+openh264 {enc_threads}t)");

        let worker = thread::Builder::new()
            .name("dxgi-openh264".into())
            .spawn(move || {
                if let Err(err) = run_capture_loop(
                    cfg,
                    enc_threads,
                    video_track,
                    rt_handle,
                    stop_worker,
                    pli_flag,
                ) {
                    warn!("Windows DXGI+OpenH264 loop exited with error: {err:#}");
                }
            })
            .context("failed spawning DXGI+OpenH264 capture thread")?;

        Ok(Self {
            stop_flag,
            worker: Some(worker),
            codec_label,
        })
    }

    pub fn stop(&mut self) {
        self.stop_flag.store(true, Ordering::Release);
        if let Some(handle) = self.worker.take() {
            let _ = handle.join();
        }
    }
}

impl Drop for WindowsDxgiPipeline {
    fn drop(&mut self) {
        self.stop();
    }
}

fn build_encoder(cfg: VideoStreamConfig, enc_threads: u16) -> Result<Encoder> {
    let fps = cfg.fps.clamp(10, 60);
    let config = EncoderConfig::new()
        .bitrate(BitRate::from_bps(cfg.bitrate_kbps.saturating_mul(1000)))
        .max_frame_rate(FrameRate::from_hz(fps as f32))
        .rate_control_mode(RateControlMode::Bitrate)
        .usage_type(UsageType::ScreenContentRealTime)
        .profile(Profile::Baseline)
        .complexity(Complexity::Low)
        .skip_frames(true)
        .scene_change_detect(false)
        .adaptive_quantization(false)
        .background_detection(false)
        .intra_frame_period(IntraFramePeriod::from_num_frames(fps))
        .num_threads(enc_threads)
        .vui(VuiConfig::bt709());

    Encoder::with_api_config(OpenH264API::from_source(), config)
        .context("failed initializing in-process OpenH264 encoder")
}

fn run_capture_loop(
    cfg: VideoStreamConfig,
    enc_threads: u16,
    video_track: Arc<TrackLocalStaticSample>,
    rt_handle: tokio::runtime::Handle,
    stop_flag: Arc<AtomicBool>,
    pli_flag: Arc<AtomicBool>,
) -> Result<()> {
    let fps = cfg.fps.clamp(10, 60);
    let frame_interval = Duration::from_micros(1_000_000 / u64::from(fps));
    let timeout_ms = (1000 / fps).clamp(16, 50);

    let mut encoder = build_encoder(cfg, enc_threads)?;
    let mut yuv: Option<YUVBuffer> = None;
    let mut last_dims: (usize, usize) = (0, 0);
    let mut last_clean_bgra: Vec<u8> = Vec::new();
    let mut work_bgra: Vec<u8> = Vec::new();
    let mut last_cursor: Option<(i32, i32)> = None;
    let mut last_send = Instant::now() - frame_interval;
    let start_time = Instant::now();

    if cfg.test_pattern {
        let w = (cfg.width as usize & !1).max(2);
        let h = (cfg.height as usize & !1).max(2);
        let mut frame = vec![0u8; w * h * 4];
        let mut buf = YUVBuffer::new(w, h);
        let mut tick: u32 = 0;
        info!("Starting Windows in-process test pattern ({w}x{h} @ {fps}fps)");
        while !stop_flag.load(Ordering::Acquire) {
            fill_test_pattern(&mut frame, w, h, tick);
            tick = tick.wrapping_add(1);
            if pli_flag.swap(false, Ordering::AcqRel) {
                encoder.force_intra_frame();
            }
            buf.read_bgra8(BgraSliceU8::new(&frame, (w, h)));
            let ts = Timestamp::from_millis(start_time.elapsed().as_millis() as u64);
            let bs = encoder.encode_at(&buf, ts)?;
            let data = bs.to_vec();
            if !data.is_empty() {
                let sample = Sample {
                    data: data.into(),
                    duration: frame_interval,
                    ..Default::default()
                };
                let _ = rt_handle.block_on(video_track.write_sample(&sample));
            }
            thread::sleep(frame_interval);
        }
        return Ok(());
    }

    let mut manager = loop {
        if stop_flag.load(Ordering::Acquire) {
            return Ok(());
        }
        match DXGIManager::new(timeout_ms) {
            Ok(mut m) => {
                m.set_capture_source_index(0);
                break m;
            }
            Err(err) => {
                warn!("DXGIManager init failed ({err:?}); retrying in 250ms...");
                thread::sleep(Duration::from_millis(250));
            }
        }
    };

    info!(
        "Windows DXGI+OpenH264 capture active (in-process, auto native resolution, {fps}fps, {}kbps, {enc_threads}t)",
        cfg.bitrate_kbps
    );

    // Emit an initial keyframe as soon as the first frame arrives.
    pli_flag.store(true, Ordering::Release);

    while !stop_flag.load(Ordering::Acquire) {
        let now = Instant::now();
        let need_encode;

        match manager.capture_frame_components() {
            Ok((raw_bgra, (raw_w, raw_h))) => {
                let even_w = (raw_w & !1).max(2);
                let even_h = (raw_h & !1).max(2);

                if (even_w, even_h) != last_dims {
                    info!("DXGI native capture resolution detected: {raw_w}x{raw_h} (encoding {even_w}x{even_h})");
                    last_dims = (even_w, even_h);
                    yuv = Some(YUVBuffer::new(even_w, even_h));
                    last_clean_bgra.resize(even_w * even_h * 4, 0);
                    work_bgra.resize(even_w * even_h * 4, 0);
                    pli_flag.store(true, Ordering::Release);
                }

                // Only trim rows if the monitor has an odd dimension (rare).
                if raw_w == even_w && raw_h == even_h {
                    last_clean_bgra.copy_from_slice(&raw_bgra);
                } else {
                    let src_stride = raw_w * 4;
                    let dst_stride = even_w * 4;
                    for y in 0..even_h {
                        let s0 = y * src_stride;
                        let d0 = y * dst_stride;
                        last_clean_bgra[d0..d0 + dst_stride]
                            .copy_from_slice(&raw_bgra[s0..s0 + dst_stride]);
                    }
                }
                need_encode = true;
            }
            Err(CaptureError::Timeout) => {
                let cur = current_cursor_pos();
                let cursor_moved = cur != last_cursor;
                need_encode = !last_clean_bgra.is_empty()
                    && (pli_flag.load(Ordering::Acquire) || cursor_moved);
                if !need_encode {
                    // Screen completely idle: yield CPU cleanly.
                    thread::sleep(Duration::from_millis(8));
                    continue;
                }
            }
            Err(CaptureError::AccessLost) | Err(CaptureError::AccessDenied) => {
                debug!("DXGI access lost/denied (display change, lock, or UAC); re-acquiring...");
                thread::sleep(Duration::from_millis(120));
                continue;
            }
            Err(err) => {
                debug!("DXGI capture error: {err:?}; retrying...");
                thread::sleep(Duration::from_millis(120));
                continue;
            }
        }

        if !need_encode || last_clean_bgra.is_empty() {
            continue;
        }

        // Frame pacing (always bypass pacing when answering an urgent PLI request).
        let force_idr = pli_flag.swap(false, Ordering::AcqRel);
        if !force_idr {
            let elapsed = now.saturating_duration_since(last_send);
            if elapsed < frame_interval {
                thread::sleep(frame_interval - elapsed);
            }
        }

        let (w, h) = last_dims;
        work_bgra.copy_from_slice(&last_clean_bgra);
        let cur = current_cursor_pos();
        last_cursor = cur;
        if let Some((cx, cy)) = cur {
            draw_arrow_cursor(&mut work_bgra, w, h, cx, cy);
        }

        let Some(ref mut yuv_buf) = yuv else {
            continue;
        };
        yuv_buf.read_bgra8(BgraSliceU8::new(&work_bgra, (w, h)));

        if force_idr {
            encoder.force_intra_frame();
        }

        let ts = Timestamp::from_millis(start_time.elapsed().as_millis() as u64);
        match encoder.encode_at(yuv_buf, ts) {
            Ok(bs) => {
                let data = bs.to_vec();
                if !data.is_empty() {
                    let sample = Sample {
                        data: data.into(),
                        duration: frame_interval,
                        ..Default::default()
                    };
                    if let Err(err) = rt_handle.block_on(video_track.write_sample(&sample)) {
                        debug!("WebRTC write_sample error: {err}");
                    }
                    last_send = Instant::now();
                }
            }
            Err(err) => {
                warn!("OpenH264 encode error: {err}");
            }
        }
    }

    info!("Windows DXGI+OpenH264 capture stopped cleanly.");
    Ok(())
}

/// Crisp monochrome arrow cursor overlay (white fill + dark outline) drawn
/// directly onto the BGRA frame so the pointer always tracks 1:1 with touch.
fn draw_arrow_cursor(bgra: &mut [u8], w: usize, h: usize, cx: i32, cy: i32) {
    // 1 = black outline, 2 = white fill
    const ROWS: [&[u8]; 16] = [
        b"1               ",
        b"11              ",
        b"121             ",
        b"1221            ",
        b"12221           ",
        b"122221          ",
        b"1222221         ",
        b"12222221        ",
        b"122222221       ",
        b"1222222221      ",
        b"12222111111     ",
        b"122121          ",
        b"121 121         ",
        b"11  121         ",
        b"1    121        ",
        b"     11         ",
    ];
    for (ry, row) in ROWS.iter().enumerate() {
        let py = cy + ry as i32;
        if py < 0 || py >= h as i32 {
            continue;
        }
        let row_off = py as usize * w * 4;
        for (rx, &cell) in row.iter().enumerate() {
            if cell == b' ' {
                continue;
            }
            let px = cx + rx as i32;
            if px < 0 || px >= w as i32 {
                continue;
            }
            let off = row_off + px as usize * 4;
            let (b, g, r) = if cell == b'1' {
                (0u8, 0u8, 0u8)
            } else {
                (255u8, 255u8, 255u8)
            };
            bgra[off] = b;
            bgra[off + 1] = g;
            bgra[off + 2] = r;
            bgra[off + 3] = 255;
        }
    }
}

fn fill_test_pattern(bgra: &mut [u8], w: usize, h: usize, tick: u32) {
    let shift = (tick as usize * 4) % w.max(1);
    for y in 0..h {
        let row_off = y * w * 4;
        for x in 0..w {
            let sx = (x + shift) % w;
            let bar = (sx * 6) / w;
            let (r, g, b) = match bar {
                0 => (235, 235, 235),
                1 => (235, 235, 16),
                2 => (16, 235, 235),
                3 => (16, 235, 16),
                4 => (235, 16, 235),
                _ => (16, 16, 235),
            };
            let off = row_off + x * 4;
            bgra[off] = b;
            bgra[off + 1] = g;
            bgra[off + 2] = r;
            bgra[off + 3] = 255;
        }
    }
}
