use std::process::Command;
use std::sync::Mutex;

use tracing::{debug, info, warn};

#[cfg(target_os = "linux")]
use super::wayland_portal::WaylandPortalHandle;
use super::{PlatformController, ScreenMetrics};
use crate::protocol::ControlMessage;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum LinuxBackend {
    WaylandPortal,
    Xdotool,
    Ydotool,
    LogOnly,
}

/// Linux input/power controller supporting native GNOME Wayland
/// (`xdg-desktop-portal` RemoteDesktop), X11/XWayland (`xdotool`), and `ydotool`.
pub struct LinuxController {
    backend: Mutex<LinuxBackend>,
    screen: Mutex<ScreenMetrics>,
    cursor_pos: Mutex<(f64, f64)>,
    #[cfg(target_os = "linux")]
    portal: Mutex<Option<WaylandPortalHandle>>,
}

impl LinuxController {
    pub fn new() -> Self {
        let session = std::env::var("XDG_SESSION_TYPE").unwrap_or_default();
        let has_ydotool = command_exists("ydotool");
        let has_xdotool = command_exists("xdotool");

        let backend = if session == "wayland" && has_ydotool {
            LinuxBackend::Ydotool
        } else if has_xdotool {
            LinuxBackend::Xdotool
        } else if has_ydotool {
            LinuxBackend::Ydotool
        } else {
            LinuxBackend::LogOnly
        };

        let screen = detect_linux_resolution().unwrap_or(ScreenMetrics {
            width: 1920,
            height: 1080,
        });

        info!(
            "Linux input backend: {:?} (session={}, screen={}x{})",
            backend,
            if session.is_empty() { "unknown" } else { &session },
            screen.width,
            screen.height
        );

        if backend == LinuxBackend::LogOnly {
            warn!(
                "No input injector found (ydotool/xdotool). Control events will be logged only until installed or portal backend is enabled."
            );
        }

        let init_pos = (screen.width as f64 / 2.0, screen.height as f64 / 2.0);
        Self {
            backend: Mutex::new(backend),
            screen: Mutex::new(screen),
            cursor_pos: Mutex::new(init_pos),
            #[cfg(target_os = "linux")]
            portal: Mutex::new(None),
        }
    }

    #[cfg(target_os = "linux")]
    pub fn attach_wayland_portal(&self, handle: WaylandPortalHandle) {
        let w = handle.info.width;
        let h = handle.info.height;
        *self.screen.lock().unwrap() = ScreenMetrics {
            width: w,
            height: h,
        };
        *self.portal.lock().unwrap() = Some(handle);
        *self.backend.lock().unwrap() = LinuxBackend::WaylandPortal;
        info!("Attached native GNOME Wayland RemoteDesktop portal ({w}x{h})");
    }

    fn current_backend(&self) -> LinuxBackend {
        *self.backend.lock().unwrap()
    }

    fn run_tool(&self, program: &str, args: &[&str]) {
        if let Err(err) = Command::new(program).args(args).status() {
            debug!("failed executing {program} {:?}: {err}", args);
        }
    }

    fn move_rel(&self, dx: f64, dy: f64) {
        let screen = self.screen.lock().unwrap().clone();
        {
            let mut pos = self.cursor_pos.lock().unwrap();
            pos.0 = (pos.0 + dx).clamp(0.0, screen.width as f64);
            pos.1 = (pos.1 + dy).clamp(0.0, screen.height as f64);
        }

        #[cfg(target_os = "linux")]
        if let Some(p) = self.portal.lock().unwrap().as_ref() {
            p.send_control(ControlMessage::MmRel { dx, dy });
            return;
        }

        let ix = dx.round() as i32;
        let iy = dy.round() as i32;
        if ix == 0 && iy == 0 {
            return;
        }

        match self.current_backend() {
            LinuxBackend::Xdotool => {
                self.run_tool("xdotool", &["mousemove_relative", "--", &ix.to_string(), &iy.to_string()]);
            }
            LinuxBackend::Ydotool => {
                self.run_tool("ydotool", &["mousemove", "--", &ix.to_string(), &iy.to_string()]);
            }
            LinuxBackend::WaylandPortal | LinuxBackend::LogOnly => debug!("mm_rel dx={ix} dy={iy}"),
        }
    }

    fn move_abs(&self, nx: f64, ny: f64) {
        let screen = self.screen.lock().unwrap().clone();
        let tx = (nx.clamp(0.0, 1.0) * screen.width as f64).round() as i32;
        let ty = (ny.clamp(0.0, 1.0) * screen.height as f64).round() as i32;

        {
            let mut pos = self.cursor_pos.lock().unwrap();
            pos.0 = tx as f64;
            pos.1 = ty as f64;
        }

        #[cfg(target_os = "linux")]
        if let Some(p) = self.portal.lock().unwrap().as_ref() {
            p.send_control(ControlMessage::MmAbs { x: nx, y: ny });
            return;
        }

        match self.current_backend() {
            LinuxBackend::Xdotool => {
                self.run_tool("xdotool", &["mousemove", &tx.to_string(), &ty.to_string()]);
            }
            LinuxBackend::Ydotool => {
                self.run_tool("ydotool", &["mousemove", "-a", "-x", &tx.to_string(), "-y", &ty.to_string()]);
            }
            LinuxBackend::WaylandPortal | LinuxBackend::LogOnly => {
                debug!("mm_abs x={tx} y={ty} ({nx:.3}, {ny:.3})")
            }
        }
    }

    fn mouse_button(&self, btn: &str, down: bool) {
        #[cfg(target_os = "linux")]
        if let Some(p) = self.portal.lock().unwrap().as_ref() {
            p.send_control(ControlMessage::Mb {
                btn: btn.to_string(),
                down,
            });
            return;
        }

        let xbtn = match btn {
            "right" => "3",
            "middle" => "2",
            _ => "1",
        };
        let ycode = match (btn, down) {
            ("right", true) => "0x41",
            ("right", false) => "0x81",
            ("middle", true) => "0x42",
            ("middle", false) => "0x82",
            (_, true) => "0x40",
            (_, false) => "0x80",
        };

        match self.current_backend() {
            LinuxBackend::Xdotool => {
                let op = if down { "mousedown" } else { "mouseup" };
                self.run_tool("xdotool", &[op, xbtn]);
            }
            LinuxBackend::Ydotool => {
                self.run_tool("ydotool", &["click", ycode]);
            }
            LinuxBackend::WaylandPortal | LinuxBackend::LogOnly => {
                debug!("mb btn={btn} down={down}")
            }
        }
    }

    fn scroll(&self, dx: f64, dy: f64) {
        #[cfg(target_os = "linux")]
        if let Some(p) = self.portal.lock().unwrap().as_ref() {
            p.send_control(ControlMessage::Scr { dx, dy });
            return;
        }

        let steps = dy.round() as i32;
        if steps == 0 {
            return;
        }
        match self.current_backend() {
            LinuxBackend::Xdotool => {
                let btn = if steps > 0 { "5" } else { "4" };
                let count = steps.unsigned_abs().min(10).to_string();
                self.run_tool("xdotool", &["click", "--repeat", &count, btn]);
            }
            LinuxBackend::Ydotool => {
                self.run_tool("ydotool", &["mousemove", "--wheel", "-y", &(-steps).to_string()]);
            }
            LinuxBackend::WaylandPortal | LinuxBackend::LogOnly => debug!("scroll dy={steps}"),
        }
    }

    fn key_event(&self, code: &str, down: bool, mods: &[String]) {
        #[cfg(target_os = "linux")]
        if let Some(p) = self.portal.lock().unwrap().as_ref() {
            p.send_control(ControlMessage::Key {
                code: code.to_string(),
                down,
                mods: mods.to_vec(),
            });
            return;
        }

        let mut chord = Vec::new();
        for m in mods {
            match m.as_str() {
                "ctrl" => chord.push("ctrl"),
                "alt" => chord.push("alt"),
                "shift" => chord.push("shift"),
                "super" | "win" => chord.push("super"),
                _ => {}
            }
        }
        let mapped = map_key_name(code);
        match self.current_backend() {
            LinuxBackend::Xdotool => {
                if !mods.is_empty() && down {
                    chord.push(&mapped);
                    let combo = chord.join("+");
                    self.run_tool("xdotool", &["key", &combo]);
                } else {
                    let op = if down { "keydown" } else { "keyup" };
                    self.run_tool("xdotool", &[op, &mapped]);
                }
            }
            LinuxBackend::Ydotool | LinuxBackend::WaylandPortal | LinuxBackend::LogOnly => {
                debug!("key code={code} mapped={mapped} down={down} mods={mods:?}");
            }
        }
    }

    fn type_text(&self, s: &str) {
        #[cfg(target_os = "linux")]
        if let Some(p) = self.portal.lock().unwrap().as_ref() {
            p.send_control(ControlMessage::Text { s: s.to_string() });
            return;
        }

        match self.current_backend() {
            LinuxBackend::Xdotool => {
                self.run_tool("xdotool", &["type", "--delay", "0", "--", s]);
            }
            LinuxBackend::Ydotool => {
                self.run_tool("ydotool", &["type", "--", s]);
            }
            LinuxBackend::WaylandPortal | LinuxBackend::LogOnly => {
                debug!("text len={}", s.len())
            }
        }
    }

    fn power_action(&self, act: &str, val: Option<i32>) {
        info!("power action requested: act={act} val={val:?}");
        match act {
            "lock" => self.run_tool("loginctl", &["lock-session"]),
            "sleep" => self.run_tool("systemctl", &["suspend"]),
            "restart" => self.run_tool("systemctl", &["reboot"]),
            "shutdown" => self.run_tool("systemctl", &["poweroff"]),
            "brightness" => {
                let pct = val.unwrap_or(0).clamp(0, 100);
                set_linux_brightness(pct);
            }
            "volume" => {
                let pct = val.unwrap_or(50).clamp(0, 100);
                set_linux_volume(pct);
            }
            "mute" => {
                set_linux_mute(val);
            }
            _ => debug!("unknown power action: {act}"),
        }
    }

    fn set_clipboard(&self, text: &str) {
        use std::io::Write;
        use std::process::Stdio;
        let cmd = if command_exists("wl-copy") {
            Some(("wl-copy", &[][..]))
        } else if command_exists("xclip") {
            Some(("xclip", &["-selection", "clipboard"][..]))
        } else {
            None
        };

        if let Some((prog, args)) = cmd {
            if let Ok(mut child) = Command::new(prog).args(args).stdin(Stdio::piped()).spawn() {
                if let Some(mut stdin) = child.stdin.take() {
                    let _ = stdin.write_all(text.as_bytes());
                }
                let _ = child.wait();
            }
        }
    }
}

impl PlatformController for LinuxController {
    fn os_name(&self) -> &'static str {
        "linux"
    }

    fn screen_metrics(&self) -> ScreenMetrics {
        self.screen.lock().unwrap().clone()
    }

    fn audio_state(&self) -> (Option<i32>, bool) {
        get_linux_volume()
    }

    fn handle_control(&self, msg: &ControlMessage) {
        match msg {
            ControlMessage::MmRel { dx, dy } => self.move_rel(*dx, *dy),
            ControlMessage::MmAbs { x, y } => self.move_abs(*x, *y),
            ControlMessage::Scr { dx, dy } => self.scroll(*dx, *dy),
            ControlMessage::Mb { btn, down } => self.mouse_button(btn, *down),
            ControlMessage::Key { code, down, mods } => self.key_event(code, *down, mods),
            ControlMessage::Text { s } => self.type_text(s),
            ControlMessage::Clip { text } => self.set_clipboard(text),
            ControlMessage::Pwr { act, val } => self.power_action(act, *val),
            ControlMessage::View { .. }
            | ControlMessage::Ping { .. }
            | ControlMessage::Pong { .. }
            | ControlMessage::HostInfo { .. } => {}
        }
    }

    #[cfg(target_os = "linux")]
    fn attach_wayland_portal(&self, handle: WaylandPortalHandle) {
        LinuxController::attach_wayland_portal(self, handle);
    }
}

fn command_exists(name: &str) -> bool {
    Command::new("which")
        .arg(name)
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false)
}

fn detect_linux_resolution() -> Option<ScreenMetrics> {
    if let Ok(output) = Command::new("xdpyinfo").output() {
        if output.status.success() {
            let text = String::from_utf8_lossy(&output.stdout);
            for line in text.lines() {
                let line = line.trim();
                if let Some(rest) = line.strip_prefix("dimensions:") {
                    if let Some(dim) = rest.split_whitespace().next() {
                        if let Some((w, h)) = dim.split_once('x') {
                            if let (Ok(width), Ok(height)) = (w.parse(), h.parse()) {
                                return Some(ScreenMetrics { width, height });
                            }
                        }
                    }
                }
            }
        }
    }

    // Fallback for X11 distros (Linux Mint, Ubuntu, Arch) when xdpyinfo isn't installed
    if let Ok(output) = Command::new("xrandr").arg("--current").output() {
        if output.status.success() {
            let text = String::from_utf8_lossy(&output.stdout);
            for line in text.lines() {
                if let Some(idx) = line.find("current ") {
                    let rest = &line[idx + "current ".len()..];
                    let parts: Vec<&str> = rest.split(',').next().unwrap_or("").split_whitespace().collect();
                    if parts.len() >= 3 && parts[1] == "x" {
                        if let (Ok(width), Ok(height)) = (parts[0].parse(), parts[2].parse()) {
                            return Some(ScreenMetrics { width, height });
                        }
                    }
                }
            }
        }
    }
    None
}

fn map_key_name(code: &str) -> String {
    match code {
        "Escape" => "Escape".into(),
        "Tab" => "Tab".into(),
        "Enter" => "Return".into(),
        "Backspace" => "BackSpace".into(),
        "Space" => "space".into(),
        "ArrowUp" => "Up".into(),
        "ArrowDown" => "Down".into(),
        "ArrowLeft" => "Left".into(),
        "ArrowRight" => "Right".into(),
        "ControlLeft" | "ControlRight" => "Control_L".into(),
        "AltLeft" | "AltRight" => "Alt_L".into(),
        "ShiftLeft" | "ShiftRight" => "Shift_L".into(),
        "MetaLeft" | "MetaRight" => "Super_L".into(),
        "PrintScreen" | "Print" => "Print".into(),
        other if other.starts_with("Key") && other.len() == 4 => {
            other[3..4].to_lowercase()
        }
        other if other.starts_with("Digit") && other.len() == 6 => other[5..6].to_string(),
        other => other.to_string(),
    }
}

fn set_linux_brightness(pct: i32) {
    // 1. brightnessctl if user has it installed
    if command_exists("brightnessctl") {
        if Command::new("brightnessctl")
            .args(["set", &format!("{pct}%")])
            .status()
            .map(|s| s.success())
            .unwrap_or(false)
        {
            info!("brightness set to {pct}% via brightnessctl");
            return;
        }
    }

    // 2. systemd-logind D-Bus SetBrightness (built-in, rootless, supports true 0% dark)
    if pct == 0 && try_logind_brightness(pct) {
        return;
    }

    // 3. GNOME 47+/51 Mutter DisplayConfig.SetBacklight (keeps GNOME slider in sync)
    if try_mutter_backlight(pct) {
        return;
    }

    // 4. Universal systemd-logind fallback for non-GNOME desktops (KDE/Sway/Hyprland/X11)
    if try_logind_brightness(pct) {
        return;
    }

    // 5. Older GNOME SettingsDaemon.Power.Screen.Brightness fallback
    if command_exists("gdbus") {
        let ok = Command::new("gdbus")
            .args([
                "call",
                "--session",
                "--dest",
                "org.gnome.SettingsDaemon.Power",
                "--object-path",
                "/org/gnome/SettingsDaemon/Power",
                "--method",
                "org.freedesktop.DBus.Properties.Set",
                "org.gnome.SettingsDaemon.Power.Screen",
                "Brightness",
                &format!("<int32 {pct}>"),
            ])
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        if ok {
            info!("brightness set to {pct}% via gsd-power");
            return;
        }
    }

    tracing::warn!("unable to adjust brightness to {pct}% (no supported backlight interface succeeded)");
}

fn try_logind_brightness(pct: i32) -> bool {
    if !command_exists("gdbus") {
        return false;
    }
    let Ok(entries) = std::fs::read_dir("/sys/class/backlight") else {
        return false;
    };
    let mut any_ok = false;
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().to_string();
        let max_path = entry.path().join("max_brightness");
        let Ok(max_str) = std::fs::read_to_string(&max_path) else {
            continue;
        };
        let Ok(max_val) = max_str.trim().parse::<u64>() else {
            continue;
        };
        if max_val == 0 {
            continue;
        }
        let target = ((max_val * (pct as u64)) / 100).min(max_val);
        let ok = Command::new("gdbus")
            .args([
                "call",
                "--system",
                "--dest",
                "org.freedesktop.login1",
                "--object-path",
                "/org/freedesktop/login1/session/auto",
                "--method",
                "org.freedesktop.login1.Session.SetBrightness",
                "backlight",
                &name,
                &target.to_string(),
            ])
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        if ok {
            info!("brightness set to {pct}% ({target}/{max_val}) on {name} via logind");
            any_ok = true;
        }
    }
    any_ok
}

fn try_mutter_backlight(pct: i32) -> bool {
    if !command_exists("gdbus") {
        return false;
    }
    let Ok(out) = Command::new("gdbus")
        .args([
            "call",
            "--session",
            "--dest",
            "org.gnome.Mutter.DisplayConfig",
            "--object-path",
            "/org/gnome/Mutter/DisplayConfig",
            "--method",
            "org.freedesktop.DBus.Properties.Get",
            "org.gnome.Mutter.DisplayConfig",
            "Backlight",
        ])
        .output()
    else {
        return false;
    };
    if !out.status.success() {
        return false;
    }
    let text = String::from_utf8_lossy(&out.stdout);
    let Some((serial, connector, min_v, max_v)) = parse_mutter_backlight(&text) else {
        return false;
    };
    let span = (max_v - min_v).max(0);
    let target = (min_v + (span * pct) / 100).clamp(min_v, max_v);
    let ok = Command::new("gdbus")
        .args([
            "call",
            "--session",
            "--dest",
            "org.gnome.Mutter.DisplayConfig",
            "--object-path",
            "/org/gnome/Mutter/DisplayConfig",
            "--method",
            "org.gnome.Mutter.DisplayConfig.SetBacklight",
            &serial.to_string(),
            &connector,
            &target.to_string(),
        ])
        .status()
        .map(|s| s.success())
        .unwrap_or(false);
    if ok {
        info!("brightness set to {pct}% ({target}/{max_v}) on {connector} via mutter");
    }
    ok
}

fn parse_mutter_backlight(raw: &str) -> Option<(u32, String, i32, i32)> {
    // Example: (<(uint32 2, [{'connector': <'eDP-1'>, 'active': <true>, 'min': <655>, 'max': <65535>, 'value': <39582>}])>,)
    let serial_pos = raw
        .find("uint32 ")
        .map(|i| i + 7)
        .or_else(|| raw.find('(').map(|i| i + 1))?;
    let serial_digits: String = raw[serial_pos..]
        .chars()
        .skip_while(|c| !c.is_ascii_digit())
        .take_while(|c| c.is_ascii_digit())
        .collect();
    let serial = serial_digits.parse::<u32>().ok()?;

    let conn_marker = raw.find("'connector': <'")?;
    let conn_rest = &raw[conn_marker + "'connector': <'".len()..];
    let conn_end = conn_rest.find('\'')?;
    let connector = conn_rest[..conn_end].to_string();

    let extract_i32 = |key: &str| -> Option<i32> {
        let pos = raw.find(key)?;
        let rest = &raw[pos + key.len()..];
        let digits: String = rest
            .chars()
            .skip_while(|c| !c.is_ascii_digit() && *c != '-')
            .take_while(|c| c.is_ascii_digit() || *c == '-')
            .collect();
        digits.parse::<i32>().ok()
    };
    let min_v = extract_i32("'min': <")?;
    let max_v = extract_i32("'max': <")?;
    if max_v <= 0 || connector.is_empty() {
        return None;
    }
    Some((serial, connector, min_v, max_v))
}

fn get_linux_volume() -> (Option<i32>, bool) {
    if command_exists("wpctl") {
        if let Ok(out) = Command::new("wpctl")
            .args(["get-volume", "@DEFAULT_AUDIO_SINK@"])
            .output()
        {
            if out.status.success() {
                let text = String::from_utf8_lossy(&out.stdout);
                if let Some(parsed) = parse_wpctl_volume(&text) {
                    return (Some(parsed.0), parsed.1);
                }
            }
        }
    }

    if command_exists("pactl") {
        let mut pct: Option<i32> = None;
        let mut muted = false;
        if let Ok(out) = Command::new("pactl")
            .args(["get-sink-volume", "@DEFAULT_SINK@"])
            .output()
        {
            if out.status.success() {
                pct = parse_pactl_volume(&String::from_utf8_lossy(&out.stdout));
            }
        }
        if let Ok(out) = Command::new("pactl")
            .args(["get-sink-mute", "@DEFAULT_SINK@"])
            .output()
        {
            if out.status.success() {
                muted = String::from_utf8_lossy(&out.stdout)
                    .to_ascii_lowercase()
                    .contains("yes");
            }
        }
        if pct.is_some() {
            return (pct, muted);
        }
    }

    (None, false)
}

fn set_linux_volume(pct: i32) {
    let pct = pct.clamp(0, 100);
    let pct_str = format!("{pct}%");

    if command_exists("wpctl") {
        let scalar = format!("{:.2}", pct as f32 / 100.0);
        let ok = Command::new("wpctl")
            .args(["set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", &scalar])
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        if ok {
            if pct > 0 {
                let _ = Command::new("wpctl")
                    .args(["set-mute", "@DEFAULT_AUDIO_SINK@", "0"])
                    .status();
            }
            info!("volume set to {pct}% via wpctl");
            return;
        }
    }

    if command_exists("pactl") {
        let ok = Command::new("pactl")
            .args(["set-sink-volume", "@DEFAULT_SINK@", &pct_str])
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        if ok {
            if pct > 0 {
                let _ = Command::new("pactl")
                    .args(["set-sink-mute", "@DEFAULT_SINK@", "0"])
                    .status();
            }
            info!("volume set to {pct}% via pactl");
            return;
        }
    }

    if command_exists("amixer") {
        let _ = Command::new("amixer")
            .args(["-D", "pulse", "sset", "Master", &pct_str])
            .status()
            .or_else(|_| Command::new("amixer").args(["sset", "Master", &pct_str]).status());
        info!("volume set to {pct}% via amixer");
    }
}

fn set_linux_mute(val: Option<i32>) {
    if command_exists("wpctl") {
        let arg = match val {
            Some(1) => "1",
            Some(0) => "0",
            _ => "toggle",
        };
        let ok = Command::new("wpctl")
            .args(["set-mute", "@DEFAULT_AUDIO_SINK@", arg])
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        if ok {
            info!("mute set to {arg} via wpctl");
            return;
        }
    }

    if command_exists("pactl") {
        let arg = match val {
            Some(1) => "1",
            Some(0) => "0",
            _ => "toggle",
        };
        let ok = Command::new("pactl")
            .args(["set-sink-mute", "@DEFAULT_SINK@", arg])
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        if ok {
            info!("mute set to {arg} via pactl");
            return;
        }
    }

    if command_exists("amixer") {
        let arg = match val {
            Some(1) => "mute",
            Some(0) => "unmute",
            _ => "toggle",
        };
        let _ = Command::new("amixer")
            .args(["-D", "pulse", "sset", "Master", arg])
            .status()
            .or_else(|_| Command::new("amixer").args(["sset", "Master", arg]).status());
        info!("mute set to {arg} via amixer");
    }
}

fn parse_wpctl_volume(raw: &str) -> Option<(i32, bool)> {
    // Example: "Volume: 0.58" or "Volume: 0.58 [MUTED]"
    let muted = raw.contains("[MUTED]");
    let val_str = raw.split_whitespace().find(|tok| {
        tok.chars().all(|c| c.is_ascii_digit() || c == '.') && tok.contains('.')
    })?;
    let scalar: f32 = val_str.parse().ok()?;
    let pct = (scalar * 100.0).round().clamp(0.0, 100.0) as i32;
    Some((pct, muted))
}

fn parse_pactl_volume(raw: &str) -> Option<i32> {
    // Example: "Volume: front-left: 38010 /  58% / -14.19 dB,   front-right: 38010 /  58% / -14.19 dB"
    let pct_idx = raw.find('%')?;
    let before = raw[..pct_idx].trim_end();
    let digits: String = before
        .chars()
        .rev()
        .take_while(|c| c.is_ascii_digit())
        .collect::<Vec<_>>()
        .into_iter()
        .rev()
        .collect();
    digits.parse::<i32>().ok().map(|v| v.clamp(0, 100))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_mutter_backlight_property() {
        let raw = "(<(uint32 2, [{'connector': <'eDP-1'>, 'active': <true>, 'min': <655>, 'max': <65535>, 'value': <39582>}])>,)";
        let parsed = parse_mutter_backlight(raw).unwrap();
        assert_eq!(parsed, (2, "eDP-1".to_string(), 655, 65535));
    }

    #[test]
    fn parses_wpctl_volume_output() {
        assert_eq!(parse_wpctl_volume("Volume: 0.58\n"), Some((58, false)));
        assert_eq!(parse_wpctl_volume("Volume: 0.00 [MUTED]\n"), Some((0, true)));
        assert_eq!(parse_wpctl_volume("Volume: 1.25\n"), Some((100, false)));
        assert_eq!(parse_wpctl_volume("invalid"), None);
    }

    #[test]
    fn parses_pactl_volume_output() {
        let raw = "Volume: front-left: 38010 /  58% / -14.19 dB,   front-right: 38010 /  58% / -14.19 dB";
        assert_eq!(parse_pactl_volume(raw), Some(58));
    }
}
