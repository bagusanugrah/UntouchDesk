#![cfg(target_os = "linux")]

use std::sync::Arc;

use anyhow::{anyhow, Context, Result};
use ashpd::desktop::remote_desktop::{Axis, DeviceType, KeyState, RemoteDesktop};
use ashpd::desktop::screencast::{CursorMode, Screencast, SourceType};
use ashpd::desktop::PersistMode;
use ashpd::enumflags2::BitFlags;
use tokio::sync::mpsc;
use tracing::{debug, info, warn};

use crate::protocol::ControlMessage;

#[derive(Debug, Clone)]
pub struct WaylandPortalInfo {
    pub pipewire_node_id: u32,
    pub width: u32,
    pub height: u32,
    pub restore_token: Option<String>,
}

/// Active native GNOME Wayland input bridge using `xdg-desktop-portal`
/// `RemoteDesktop` + `ScreenCast` (zero `sudo`, zero `ydotool` required!).
#[derive(Clone)]
pub struct WaylandPortalHandle {
    pub info: WaylandPortalInfo,
    tx: mpsc::UnboundedSender<ControlMessage>,
}

impl WaylandPortalHandle {
    pub fn send_control(&self, msg: ControlMessage) {
        let _ = self.tx.send(msg);
    }
}

/// Opens a combined RemoteDesktop + ScreenCast portal session so GNOME asks
/// permission once (remembered via `restore_token`) and gives us both:
/// - PipeWire `node_id` for real desktop capture
/// - Native pointer & keyboard injection over D-Bus
pub async fn start_wayland_portal(restore_token: Option<String>) -> Result<WaylandPortalHandle> {
    let remote = RemoteDesktop::new()
        .await
        .context("failed connecting to org.freedesktop.portal.RemoteDesktop")?;
    let screencast = Screencast::new()
        .await
        .context("failed connecting to org.freedesktop.portal.ScreenCast")?;

    let session = remote
        .create_session()
        .await
        .context("failed creating RemoteDesktop portal session")?;

    remote
        .select_devices(
            &session,
            BitFlags::from(DeviceType::Keyboard) | BitFlags::from(DeviceType::Pointer),
            restore_token.as_deref(),
            PersistMode::ExplicitlyRevoked,
        )
        .await
        .context("failed selecting RemoteDesktop devices")?;

    // On a combined RemoteDesktop + ScreenCast session, XDG portal spec requires
    // restore_token & persist_mode to be set ONLY in `select_devices`; passing them
    // to `select_sources` causes xdg-desktop-portal-gnome to reject the call!
    screencast
        .select_sources(
            &session,
            CursorMode::Embedded,
            SourceType::Monitor.into(),
            false,
            None,
            PersistMode::DoNot,
        )
        .await
        .context("failed selecting ScreenCast monitor source")?;

    info!("Waiting for GNOME Wayland screen-share & remote-control permission...");
    let response = remote
        .start(&session, None)
        .await
        .context("failed starting RemoteDesktop/ScreenCast session")?
        .response()
        .context("user cancelled or denied Wayland portal permission")?;

    let new_token = response.restore_token().map(|s| s.to_string());
    let streams = response
        .streams()
        .ok_or_else(|| anyhow!("portal returned no video streams"))?;
    let stream = streams
        .first()
        .ok_or_else(|| anyhow!("portal returned empty stream list"))?;

    let pipewire_node_id = stream.pipe_wire_node_id();
    let (logical_w, logical_h) = stream.size().unwrap_or((1920, 1080));
    let logical_w = logical_w.max(1) as u32;
    let logical_h = logical_h.max(1) as u32;
    let stream_pos = stream.position();

    // GNOME Mutter with fractional scaling (e.g. 1.25x on 1920x1080) has a
    // mismatched coordinate bug:
    //  - NotifyPointerMotionAbsolute range-checks against logical_size (1536x864)
    //  - Its coordinate mapping operates in physical pixels (1920x1080)
    // We detect the real monitor scale dynamically from Mutter DisplayConfig,
    // clamp the absolute anchor inside [0, logical - 0.5], and apply any
    // remaining edge offset via relative NotifyPointerMotion so 100% of the
    // screen is both pixel-accurate AND reachable!
    let scale = detect_mutter_monitor_scale(stream_pos)
        .filter(|s| *s > 0.5 && *s < 4.0)
        .unwrap_or(1.0);
    let phys_w = ((logical_w as f64) * scale).round().max(1.0) as u32;
    let phys_h = ((logical_h as f64) * scale).round().max(1.0) as u32;

    info!(
        "GNOME Wayland portal active! pipewire_node_id={pipewire_node_id} logical={logical_w}x{logical_h} physical={phys_w}x{phys_h} scale={scale:.2} stream_id={}",
        stream.pipe_wire_node_id()
    );

    let (tx, mut rx) = mpsc::unbounded_channel::<ControlMessage>();
    let remote = Arc::new(remote);
    let info = WaylandPortalInfo {
        pipewire_node_id,
        width: phys_w,
        height: phys_h,
        restore_token: new_token,
    };

    // Dedicated async worker keeps portal calls strictly ordered and coalesces
    // queued mouse moves so the cursor tracks the finger with zero backlog.
    tokio::spawn(async move {
        let _keep_session_alive = session;
        while let Some(first_msg) = rx.recv().await {
            let mut msg = first_msg;
            // Coalesce burst pointer moves: keep only the newest absolute position
            // or accumulate relative deltas without starving buttons/keys.
            let mut pending_next: Option<ControlMessage> = None;
            loop {
                match msg {
                    ControlMessage::MmAbs { .. } => {
                        match rx.try_recv() {
                            Ok(next @ ControlMessage::MmAbs { .. }) => {
                                msg = next;
                                continue;
                            }
                            Ok(other) => {
                                pending_next = Some(other);
                                break;
                            }
                            Err(_) => break,
                        }
                    }
                    ControlMessage::MmRel { dx, dy } => {
                        match rx.try_recv() {
                            Ok(ControlMessage::MmRel { dx: ndx, dy: ndy }) => {
                                msg = ControlMessage::MmRel {
                                    dx: dx + ndx,
                                    dy: dy + ndy,
                                };
                                continue;
                            }
                            Ok(other) => {
                                pending_next = Some(other);
                                break;
                            }
                            Err(_) => break,
                        }
                    }
                    _ => break,
                }
            }

            dispatch_portal_msg(
                &remote,
                &_keep_session_alive,
                pipewire_node_id,
                logical_w,
                logical_h,
                phys_w,
                phys_h,
                scale,
                msg,
            )
            .await;
            if let Some(next) = pending_next {
                dispatch_portal_msg(
                    &remote,
                    &_keep_session_alive,
                    pipewire_node_id,
                    logical_w,
                    logical_h,
                    phys_w,
                    phys_h,
                    scale,
                    next,
                )
                .await;
            }
        }
        warn!("Wayland portal input worker exited");
    });

    Ok(WaylandPortalHandle { info, tx })
}

#[allow(clippy::too_many_arguments)]
async fn dispatch_portal_msg(
    remote: &RemoteDesktop<'_>,
    session: &ashpd::desktop::Session<'_, RemoteDesktop<'_>>,
    pipewire_node_id: u32,
    logical_w: u32,
    logical_h: u32,
    phys_w: u32,
    phys_h: u32,
    scale: f64,
    msg: ControlMessage,
) {
    match msg {
        ControlMessage::MmRel { dx, dy } => {
            if let Err(err) = remote.notify_pointer_motion(session, dx, dy).await {
                debug!("portal pointer_motion err: {err}");
            }
        }
        ControlMessage::MmAbs { x, y } => {
            let target_x = x.clamp(0.0, 1.0) * phys_w as f64;
            let target_y = y.clamp(0.0, 1.0) * phys_h as f64;

            // Clamp anchor inside Mutter's strict logical range [0, logical - 0.5]
            let max_anchor_x = (logical_w as f64 - 0.5).max(0.0);
            let max_anchor_y = (logical_h as f64 - 0.5).max(0.0);
            let anchor_x = target_x.clamp(0.0, max_anchor_x);
            let anchor_y = target_y.clamp(0.0, max_anchor_y);

            if let Err(err) = remote
                .notify_pointer_motion_absolute(session, pipewire_node_id, anchor_x, anchor_y)
                .await
            {
                warn!("portal pointer_motion_abs err ({anchor_x:.1},{anchor_y:.1} in {logical_w}x{logical_h}): {err}");
            }

            // Cover the remaining right/bottom region beyond logical bounds via relative warp
            let rem_x = target_x - anchor_x;
            let rem_y = target_y - anchor_y;
            if rem_x.abs() > 0.5 || rem_y.abs() > 0.5 {
                let rel_dx = rem_x / scale;
                let rel_dy = rem_y / scale;
                if let Err(err) = remote
                    .notify_pointer_motion(session, rel_dx, rel_dy)
                    .await
                {
                    warn!("portal edge warp err ({rel_dx:.1},{rel_dy:.1}): {err}");
                }
            }
        }
        ControlMessage::Mb { btn, down } => {
            // Linux evdev button codes: BTN_LEFT=272, BTN_RIGHT=273, BTN_MIDDLE=274
            let code = match btn.as_str() {
                "right" => 273,
                "middle" => 274,
                _ => 272,
            };
            let state = if down {
                KeyState::Pressed
            } else {
                KeyState::Released
            };
            if let Err(err) = remote.notify_pointer_button(session, code, state).await {
                debug!("portal pointer_button err: {err}");
            }
        }
        ControlMessage::Scr { dx, dy } => {
            // Discrete wheel notches work reliably across browsers, editors, terminals,
            // and file managers without double-scrolling; fall back to smooth axis only
            // for tiny sub-step deltas.
            let mut sent_discrete = false;
            if dy.abs() >= 0.35 {
                let steps = if dy.abs() < 1.0 {
                    if dy > 0.0 { 1 } else { -1 }
                } else {
                    dy.round().clamp(-8.0, 8.0) as i32
                };
                if let Err(err) = remote
                    .notify_pointer_axis_discrete(session, Axis::Vertical, -steps)
                    .await
                {
                    warn!("portal pointer_axis_discrete V err ({steps}): {err}");
                }
                sent_discrete = true;
            }
            if dx.abs() >= 0.35 {
                let steps = if dx.abs() < 1.0 {
                    if dx > 0.0 { 1 } else { -1 }
                } else {
                    dx.round().clamp(-8.0, 8.0) as i32
                };
                if let Err(err) = remote
                    .notify_pointer_axis_discrete(session, Axis::Horizontal, -steps)
                    .await
                {
                    warn!("portal pointer_axis_discrete H err ({steps}): {err}");
                }
                sent_discrete = true;
            }
            if !sent_discrete && (dx.abs() > 0.05 || dy.abs() > 0.05) {
                if let Err(err) = remote
                    .notify_pointer_axis(session, -dx * 15.0, -dy * 15.0, true)
                    .await
                {
                    warn!("portal pointer_axis err ({dx:.2},{dy:.2}): {err}");
                }
            }
        }
        ControlMessage::Key { code, down, mods } => {
            let state = if down {
                KeyState::Pressed
            } else {
                KeyState::Released
            };
            if down {
                for m in &mods {
                    if let Some(msym) = mod_to_keysym(m) {
                        let _ = remote
                            .notify_keyboard_keysym(session, msym, KeyState::Pressed)
                            .await;
                    }
                }
            }
            if let Some(sym) = code_to_keysym(&code) {
                if let Err(err) = remote.notify_keyboard_keysym(session, sym, state).await {
                    debug!("portal keysym err: {err}");
                }
            }
            if down {
                for m in mods.iter().rev() {
                    if let Some(msym) = mod_to_keysym(m) {
                        let _ = remote
                            .notify_keyboard_keysym(session, msym, KeyState::Released)
                            .await;
                    }
                }
            }
        }
        ControlMessage::Text { s } => {
            for ch in s.chars() {
                if let Some(sym) = char_to_keysym(ch) {
                    let _ = remote
                        .notify_keyboard_keysym(session, sym, KeyState::Pressed)
                        .await;
                    let _ = remote
                        .notify_keyboard_keysym(session, sym, KeyState::Released)
                        .await;
                }
            }
        }
        _ => {}
    }
}

fn mod_to_keysym(m: &str) -> Option<i32> {
    match m {
        "ctrl" => Some(0xffe3),          // Control_L
        "shift" => Some(0xffe1),         // Shift_L
        "alt" => Some(0xffe9),           // Alt_L
        "super" | "win" => Some(0xffeb), // Super_L
        _ => None,
    }
}

fn code_to_keysym(code: &str) -> Option<i32> {
    match code {
        "Escape" => Some(0xff1b),
        "Tab" => Some(0xff09),
        "Enter" => Some(0xff0d),
        "Backspace" => Some(0xff08),
        "Delete" => Some(0xffff),
        "Space" => Some(0x0020),
        "ArrowUp" => Some(0xff52),
        "ArrowDown" => Some(0xff54),
        "ArrowLeft" => Some(0xff51),
        "ArrowRight" => Some(0xff53),
        "ControlLeft" => Some(0xffe3),
        "ControlRight" => Some(0xffe4),
        "AltLeft" => Some(0xffe9),
        "AltRight" => Some(0xffea),
        "ShiftLeft" => Some(0xffe1),
        "ShiftRight" => Some(0xffe2),
        "MetaLeft" => Some(0xffeb),
        "MetaRight" => Some(0xffec),
        "PrintScreen" | "Print" => Some(0xff61),
        other if other.starts_with("Key") && other.len() == 4 => {
            char_to_keysym(other.chars().nth(3)?.to_ascii_lowercase())
        }
        other if other.starts_with("Digit") && other.len() == 6 => {
            char_to_keysym(other.chars().nth(5)?)
        }
        other if other.len() == 1 => char_to_keysym(other.chars().next()?),
        _ => None,
    }
}

fn char_to_keysym(ch: char) -> Option<i32> {
    match ch {
        '\n' | '\r' => Some(0xff0d),
        '\t' => Some(0xff09),
        c if (0x20..=0x7e).contains(&(c as u32)) => Some(c as i32),
        // Unicode X11 keysym mapping (0x01000000 + code point)
        c => Some(0x0100_0000 | (c as i32)),
    }
}

/// Reads the GNOME Mutter logical monitor scale factor (e.g. 1.25 for 125%)
/// from `org.gnome.Mutter.DisplayConfig.GetCurrentState` via `gdbus`.
fn detect_mutter_monitor_scale(stream_pos: Option<(i32, i32)>) -> Option<f64> {
    let out = std::process::Command::new("gdbus")
        .args([
            "call",
            "--session",
            "--dest",
            "org.gnome.Mutter.DisplayConfig",
            "--object-path",
            "/org/gnome/Mutter/DisplayConfig",
            "--method",
            "org.gnome.Mutter.DisplayConfig.GetCurrentState",
        ])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&out.stdout);
    parse_mutter_scale(&text, stream_pos)
}

/// Parses logical monitor tuples `[(x, y, scale, transform, primary, ...), ...]`
/// out of Mutter's `GetCurrentState` GVariant output.
fn parse_mutter_scale(text: &str, stream_pos: Option<(i32, i32)>) -> Option<f64> {
    let marker = ")], [";
    let start = text.find(marker)? + marker.len();
    let rest = &text[start..];

    let mut fallback: Option<f64> = None;
    let mut primary_scale: Option<f64> = None;
    let mut i = 0usize;
    let bytes = rest.as_bytes();

    while i < bytes.len() {
        if bytes[i] == b']' {
            break;
        }
        if bytes[i] == b'(' {
            let tuple_start = i + 1;
            let mut depth = 1usize;
            let mut j = tuple_start;
            while j < bytes.len() && depth > 0 {
                match bytes[j] {
                    b'(' => depth += 1,
                    b')' => depth -= 1,
                    _ => {}
                }
                j += 1;
            }
            if depth == 0 {
                let inner = &rest[tuple_start..j - 1];
                let parts: Vec<&str> = inner.splitn(6, ',').map(|s| s.trim()).collect();
                if parts.len() >= 5 {
                    if let (Ok(mx), Ok(my), Ok(scale)) = (
                        parts[0].parse::<i32>(),
                        parts[1].parse::<i32>(),
                        parts[2].parse::<f64>(),
                    ) {
                        if stream_pos == Some((mx, my)) {
                            return Some(scale);
                        }
                        if parts[4] == "true" {
                            primary_scale = Some(scale);
                        }
                        if fallback.is_none() {
                            fallback = Some(scale);
                        }
                    }
                }
                i = j;
                continue;
            }
        }
        i += 1;
    }

    primary_scale.or(fallback)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_mutter_fractional_scale_125() {
        let sample = "(uint32 1, [(('eDP-1', 'BOE', '0x081d', '0x00000000'), [('1920x1080@59.999', 1920, 1080, 59.999, 1.25, [1.0, 1.25], {'is-current': <true>})], {'is-builtin': <true>})], [(0, 0, 1.25, uint32 0, true, [('eDP-1', 'BOE', '0x081d', '0x00000000')], @a{sv} {})], {'layout-mode': <uint32 1>})";
        assert_eq!(parse_mutter_scale(sample, Some((0, 0))), Some(1.25));
        assert_eq!(parse_mutter_scale(sample, None), Some(1.25));
    }

    #[test]
    fn hybrid_anchor_and_edge_warp_math() {
        let logical_w: f64 = 1536.0;
        let phys_w: f64 = 1920.0;
        let scale: f64 = 1.25;
        // Mid-screen tap: single exact absolute call, zero residual
        let tx_mid = 0.50 * phys_w;
        let ax_mid = tx_mid.clamp(0.0, logical_w - 0.5);
        assert_eq!(ax_mid, 960.0);
        assert_eq!(tx_mid - ax_mid, 0.0);
        // Far-right edge tap: anchor clamped at 1535.5, warp finishes the rest
        let tx_edge = 0.95 * phys_w;
        let ax_edge = tx_edge.clamp(0.0, logical_w - 0.5);
        let rem_dx = (tx_edge - ax_edge) / scale;
        assert_eq!(ax_edge, 1535.5);
        assert!((ax_edge + rem_dx * scale - tx_edge).abs() < 0.001);
    }
}
