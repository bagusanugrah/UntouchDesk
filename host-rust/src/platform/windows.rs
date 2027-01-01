use tracing::debug;
#[cfg(target_os = "windows")]
use tracing::info;

use super::{PlatformController, ScreenMetrics};
use crate::protocol::ControlMessage;

/// Windows input, clipboard, and power controller using native Win32 APIs
/// (`user32.dll` `SendInput`, `SetClipboardData`, `LockWorkStation`).
#[cfg_attr(not(target_os = "windows"), allow(dead_code))]
pub struct WindowsController {
    screen: ScreenMetrics,
}

impl WindowsController {
    #[cfg_attr(not(target_os = "windows"), allow(dead_code))]
    pub fn new() -> Self {
        #[cfg(target_os = "windows")]
        let screen = unsafe {
            win32::enable_per_monitor_dpi_awareness();
            let (w, h) = win32::physical_screen_size();
            info!("Windows Win32 SendInput backend initialized (physical {w}x{h})");
            ScreenMetrics {
                width: w,
                height: h,
            }
        };

        #[cfg(not(target_os = "windows"))]
        let screen = ScreenMetrics {
            width: 1920,
            height: 1080,
        };

        Self { screen }
    }
}

impl PlatformController for WindowsController {
    fn os_name(&self) -> &'static str {
        "windows"
    }

    fn screen_metrics(&self) -> ScreenMetrics {
        #[cfg(target_os = "windows")]
        unsafe {
            let (w, h) = win32::physical_screen_size();
            return ScreenMetrics {
                width: w,
                height: h,
            };
        }
        #[cfg(not(target_os = "windows"))]
        self.screen.clone()
    }

    fn handle_control(&self, msg: &ControlMessage) {
        #[cfg(target_os = "windows")]
        {
            match msg {
                ControlMessage::MmRel { dx, dy } => {
                    let ix = dx.round() as i32;
                    let iy = dy.round() as i32;
                    if ix != 0 || iy != 0 {
                        win32::send_mouse(ix, iy, 0, win32::MOUSEEVENTF_MOVE);
                    }
                }
                ControlMessage::MmAbs { x, y } => {
                    let ax = (x.clamp(0.0, 1.0) * 65535.0).round() as i32;
                    let ay = (y.clamp(0.0, 1.0) * 65535.0).round() as i32;
                    win32::send_mouse(
                        ax,
                        ay,
                        0,
                        win32::MOUSEEVENTF_MOVE | win32::MOUSEEVENTF_ABSOLUTE,
                    );
                }
                ControlMessage::Scr { dx, dy } => {
                    let v = (-dy * win32::WHEEL_DELTA as f64).round() as i32;
                    if v != 0 {
                        win32::send_mouse(0, 0, v as u32, win32::MOUSEEVENTF_WHEEL);
                    }
                    let h = (dx * win32::WHEEL_DELTA as f64).round() as i32;
                    if h != 0 {
                        win32::send_mouse(0, 0, h as u32, win32::MOUSEEVENTF_HWHEEL);
                    }
                }
                ControlMessage::Mb { btn, down } => {
                    let flag = match (btn.as_str(), *down) {
                        ("right", true) => win32::MOUSEEVENTF_RIGHTDOWN,
                        ("right", false) => win32::MOUSEEVENTF_RIGHTUP,
                        ("middle", true) => win32::MOUSEEVENTF_MIDDLEDOWN,
                        ("middle", false) => win32::MOUSEEVENTF_MIDDLEUP,
                        (_, true) => win32::MOUSEEVENTF_LEFTDOWN,
                        (_, false) => win32::MOUSEEVENTF_LEFTUP,
                    };
                    win32::send_mouse(0, 0, 0, flag);
                }
                ControlMessage::Key { code, down, mods } => {
                    if let Some((vk, extended)) = win32::map_vk(code) {
                        if !mods.is_empty() && *down {
                            let mod_vks: Vec<(u16, bool)> = mods
                                .iter()
                                .filter_map(|m| win32::map_mod_vk(m))
                                .collect();
                            for (mvk, ext) in &mod_vks {
                                win32::send_vk(*mvk, true, *ext);
                            }
                            win32::send_vk(vk, true, extended);
                            win32::send_vk(vk, false, extended);
                            for (mvk, ext) in mod_vks.iter().rev() {
                                win32::send_vk(*mvk, false, *ext);
                            }
                        } else {
                            win32::send_vk(vk, *down, extended);
                        }
                    } else {
                        debug!("windows unmapped key code={code}");
                    }
                }
                ControlMessage::Text { s } => {
                    win32::send_unicode_text(s);
                }
                ControlMessage::Clip { text } => {
                    win32::set_clipboard_text(text);
                }
                ControlMessage::Pwr { act, val } => {
                    info!("windows power action requested: act={act} val={val:?}");
                    win32::run_power_action(act, *val);
                }
                ControlMessage::View { .. }
                | ControlMessage::Ping { .. }
                | ControlMessage::Pong { .. }
                | ControlMessage::HostInfo { .. } => {}
            }
        }

        #[cfg(not(target_os = "windows"))]
        {
            debug!("windows control event (non-windows build): {:?}", msg);
        }
    }
}

#[cfg(target_os = "windows")]
mod win32 {
    use std::ffi::c_void;
    use std::mem::size_of;
    use std::process::Command;
    use std::ptr::{copy_nonoverlapping, null_mut};

    pub const SM_CXSCREEN: i32 = 0;
    pub const SM_CYSCREEN: i32 = 1;
    const ENUM_CURRENT_SETTINGS: u32 = u32::MAX; // -1i32 as u32
    const DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2: isize = -4;

    #[repr(C)]
    #[derive(Clone, Copy)]
    struct DEVMODEW {
        dm_device_name: [u16; 32],
        dm_spec_version: u16,
        dm_driver_version: u16,
        dm_size: u16,
        dm_driver_extra: u16,
        dm_fields: u32,
        dm_position_x: i32,
        dm_position_y: i32,
        dm_display_orientation: u32,
        dm_display_fixed_output: u32,
        dm_color: i16,
        dm_duplex: i16,
        dm_y_resolution: i16,
        dm_tt_option: i16,
        dm_collate: i16,
        dm_form_name: [u16; 32],
        dm_log_pixels: u16,
        dm_bits_per_pel: u32,
        dm_pels_width: u32,
        dm_pels_height: u32,
        dm_display_flags: u32,
        dm_display_frequency: u32,
        dm_icm_method: u32,
        dm_icm_intent: u32,
        dm_media_type: u32,
        dm_dither_type: u32,
        dm_reserved1: u32,
        dm_reserved2: u32,
        dm_panning_width: u32,
        dm_panning_height: u32,
    }

    #[cfg(target_arch = "x86_64")]
    const _: () = {
        assert!(size_of::<DEVMODEW>() == 220);
    };

    const INPUT_MOUSE: u32 = 0;
    const INPUT_KEYBOARD: u32 = 1;

    pub const MOUSEEVENTF_MOVE: u32 = 0x0001;
    pub const MOUSEEVENTF_LEFTDOWN: u32 = 0x0002;
    pub const MOUSEEVENTF_LEFTUP: u32 = 0x0004;
    pub const MOUSEEVENTF_RIGHTDOWN: u32 = 0x0008;
    pub const MOUSEEVENTF_RIGHTUP: u32 = 0x0010;
    pub const MOUSEEVENTF_MIDDLEDOWN: u32 = 0x0020;
    pub const MOUSEEVENTF_MIDDLEUP: u32 = 0x0040;
    pub const MOUSEEVENTF_WHEEL: u32 = 0x0800;
    pub const MOUSEEVENTF_HWHEEL: u32 = 0x1000;
    pub const MOUSEEVENTF_ABSOLUTE: u32 = 0x8000;
    pub const WHEEL_DELTA: i32 = 120;

    const KEYEVENTF_EXTENDEDKEY: u32 = 0x0001;
    const KEYEVENTF_KEYUP: u32 = 0x0002;
    const KEYEVENTF_UNICODE: u32 = 0x0004;

    const CF_UNICODETEXT: u32 = 13;
    const GMEM_MOVEABLE: u32 = 0x0002;

    #[repr(C)]
    #[derive(Clone, Copy)]
    struct MOUSEINPUT {
        dx: i32,
        dy: i32,
        mouse_data: u32,
        dw_flags: u32,
        time: u32,
        dw_extra_info: usize,
    }

    #[repr(C)]
    #[derive(Clone, Copy)]
    struct KEYBDINPUT {
        w_vk: u16,
        w_scan: u16,
        dw_flags: u32,
        time: u32,
        dw_extra_info: usize,
    }

    #[repr(C)]
    #[derive(Clone, Copy)]
    struct HARDWAREINPUT {
        u_msg: u32,
        w_param_l: u16,
        w_param_h: u16,
    }

    #[repr(C)]
    union INPUT_UNION {
        mi: MOUSEINPUT,
        ki: KEYBDINPUT,
        hi: HARDWAREINPUT,
    }

    #[repr(C)]
    struct INPUT {
        r#type: u32,
        u: INPUT_UNION,
    }

    #[cfg(target_arch = "x86_64")]
    const _: () = {
        assert!(size_of::<MOUSEINPUT>() == 32);
        assert!(size_of::<KEYBDINPUT>() == 24);
        assert!(size_of::<INPUT>() == 40);
    };

    #[link(name = "user32")]
    extern "system" {
        pub fn SetProcessDPIAware() -> i32;
        pub fn GetSystemMetrics(n_index: i32) -> i32;
        fn EnumDisplaySettingsW(
            lpsz_device_name: *const u16,
            i_mode_num: u32,
            lp_dev_mode: *mut DEVMODEW,
        ) -> i32;
        fn SendInput(c_inputs: u32, p_inputs: *const INPUT, cb_size: i32) -> u32;
        fn OpenClipboard(h_wnd_new_owner: *mut c_void) -> i32;
        fn EmptyClipboard() -> i32;
        fn SetClipboardData(u_format: u32, h_mem: *mut c_void) -> *mut c_void;
        fn CloseClipboard() -> i32;
        fn LockWorkStation() -> i32;
    }

    #[link(name = "kernel32")]
    extern "system" {
        fn GetModuleHandleA(lp_module_name: *const u8) -> *mut c_void;
        fn GetProcAddress(h_module: *mut c_void, lp_proc_name: *const u8) -> *mut c_void;
        fn GlobalAlloc(u_flags: u32, dw_bytes: usize) -> *mut c_void;
        fn GlobalLock(h_mem: *mut c_void) -> *mut c_void;
        fn GlobalUnlock(h_mem: *mut c_void) -> i32;
        fn GlobalFree(h_mem: *mut c_void) -> *mut c_void;
    }

    /// Upgrade to Per-Monitor DPI Aware v2 when available (Windows 10 1703+),
    /// falling back to `SetProcessDPIAware()` on older Windows builds.
    pub unsafe fn enable_per_monitor_dpi_awareness() {
        let user32 = GetModuleHandleA(b"user32.dll\0".as_ptr());
        if !user32.is_null() {
            let proc_ptr = GetProcAddress(user32, b"SetProcessDpiAwarenessContext\0".as_ptr());
            if !proc_ptr.is_null() {
                let func: extern "system" fn(isize) -> i32 = std::mem::transmute(proc_ptr);
                if func(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) != 0 {
                    return;
                }
            }
        }
        let _ = SetProcessDPIAware();
    }

    /// Query the primary monitor's true physical pixel resolution via
    /// `EnumDisplaySettingsW(NULL, ENUM_CURRENT_SETTINGS, ...)`, which ignores
    /// Windows DPI scaling (125% / 150% / 200%).
    pub unsafe fn physical_screen_size() -> (u32, u32) {
        let mut dm: DEVMODEW = std::mem::zeroed();
        dm.dm_size = size_of::<DEVMODEW>() as u16;
        if EnumDisplaySettingsW(std::ptr::null(), ENUM_CURRENT_SETTINGS, &mut dm) != 0
            && dm.dm_pels_width > 0
            && dm.dm_pels_height > 0
        {
            return (dm.dm_pels_width, dm.dm_pels_height);
        }
        let w = GetSystemMetrics(SM_CXSCREEN).max(1) as u32;
        let h = GetSystemMetrics(SM_CYSCREEN).max(1) as u32;
        (w, h)
    }

    pub fn send_mouse(dx: i32, dy: i32, mouse_data: u32, dw_flags: u32) {
        let input = INPUT {
            r#type: INPUT_MOUSE,
            u: INPUT_UNION {
                mi: MOUSEINPUT {
                    dx,
                    dy,
                    mouse_data,
                    dw_flags,
                    time: 0,
                    dw_extra_info: 0,
                },
            },
        };
        unsafe {
            SendInput(1, &input, size_of::<INPUT>() as i32);
        }
    }

    pub fn send_vk(vk: u16, down: bool, extended: bool) {
        let mut flags = 0u32;
        if extended {
            flags |= KEYEVENTF_EXTENDEDKEY;
        }
        if !down {
            flags |= KEYEVENTF_KEYUP;
        }
        let input = INPUT {
            r#type: INPUT_KEYBOARD,
            u: INPUT_UNION {
                ki: KEYBDINPUT {
                    w_vk: vk,
                    w_scan: 0,
                    dw_flags: flags,
                    time: 0,
                    dw_extra_info: 0,
                },
            },
        };
        unsafe {
            SendInput(1, &input, size_of::<INPUT>() as i32);
        }
    }

    pub fn send_unicode_text(s: &str) {
        let mut inputs = Vec::with_capacity(s.len() * 2);
        for unit in s.encode_utf16() {
            inputs.push(INPUT {
                r#type: INPUT_KEYBOARD,
                u: INPUT_UNION {
                    ki: KEYBDINPUT {
                        w_vk: 0,
                        w_scan: unit,
                        dw_flags: KEYEVENTF_UNICODE,
                        time: 0,
                        dw_extra_info: 0,
                    },
                },
            });
            inputs.push(INPUT {
                r#type: INPUT_KEYBOARD,
                u: INPUT_UNION {
                    ki: KEYBDINPUT {
                        w_vk: 0,
                        w_scan: unit,
                        dw_flags: KEYEVENTF_UNICODE | KEYEVENTF_KEYUP,
                        time: 0,
                        dw_extra_info: 0,
                    },
                },
            });
        }
        if !inputs.is_empty() {
            unsafe {
                SendInput(
                    inputs.len() as u32,
                    inputs.as_ptr(),
                    size_of::<INPUT>() as i32,
                );
            }
        }
    }

    pub fn set_clipboard_text(text: &str) {
        let mut wide: Vec<u16> = text.encode_utf16().collect();
        wide.push(0);
        let bytes = wide.len() * size_of::<u16>();

        unsafe {
            if OpenClipboard(null_mut()) == 0 {
                return;
            }
            EmptyClipboard();
            let hmem = GlobalAlloc(GMEM_MOVEABLE, bytes);
            if !hmem.is_null() {
                let ptr = GlobalLock(hmem) as *mut u16;
                if !ptr.is_null() {
                    copy_nonoverlapping(wide.as_ptr(), ptr, wide.len());
                    GlobalUnlock(hmem);
                    if SetClipboardData(CF_UNICODETEXT, hmem).is_null() {
                        GlobalFree(hmem);
                    }
                } else {
                    GlobalFree(hmem);
                }
            }
            CloseClipboard();
        }
    }

    pub fn run_power_action(act: &str, val: Option<i32>) {
        match act {
            "lock" => unsafe {
                LockWorkStation();
            },
            "sleep" => {
                let _ = Command::new("rundll32.exe")
                    .args(["powrprof.dll,SetSuspendState", "0,1,0"])
                    .spawn();
            }
            "restart" => {
                let _ = Command::new("shutdown").args(["/r", "/t", "0"]).spawn();
            }
            "shutdown" => {
                let _ = Command::new("shutdown").args(["/s", "/t", "0"]).spawn();
            }
            "brightness" => {
                let pct = val.unwrap_or(0).clamp(0, 100);
                let ps = format!(
                    "(Get-WmiObject -Namespace root/WMI -Class WmiMonitorBrightnessMethods).WmiSetBrightness(1, {pct})"
                );
                let _ = Command::new("powershell")
                    .args(["-NoProfile", "-WindowStyle", "Hidden", "-Command", &ps])
                    .spawn();
            }
            "volume" => {
                let pct = val.unwrap_or(50).clamp(0, 100);
                let scalar = format!("{:.2}", pct as f32 / 100.0);
                let unmute = if pct > 0 {
                    "$ev.SetMute($false, [ref]$g) | Out-Null;"
                } else {
                    ""
                };
                let ps = format!(
                    "{WINDOWS_COREAUDIO_CS}\n$ev = [UDAudio]::GetEpv(); $g = [Guid]::Empty; $ev.SetMasterVolumeLevelScalar([float]{scalar}, [ref]$g) | Out-Null; {unmute}"
                );
                let _ = Command::new("powershell")
                    .args(["-NoProfile", "-WindowStyle", "Hidden", "-Command", &ps])
                    .spawn();
            }
            "mute" => {
                let stmt = match val {
                    Some(1) => "$ev.SetMute($true, [ref]$g) | Out-Null;",
                    Some(0) => "$ev.SetMute($false, [ref]$g) | Out-Null;",
                    _ => "$m = $false; $ev.GetMute([ref]$m) | Out-Null; $ev.SetMute((-not $m), [ref]$g) | Out-Null;",
                };
                let ps = format!(
                    "{WINDOWS_COREAUDIO_CS}\n$ev = [UDAudio]::GetEpv(); $g = [Guid]::Empty; {stmt}"
                );
                let _ = Command::new("powershell")
                    .args(["-NoProfile", "-WindowStyle", "Hidden", "-Command", &ps])
                    .spawn();
            }
            _ => {}
        }
    }

    const WINDOWS_COREAUDIO_CS: &str = r#"Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IAudioEndpointVolume {
    int _0(); int _1(); int _2(); int _3();
    int SetMasterVolumeLevelScalar(float fLevel, ref Guid pguidEventContext);
    int _5(); int _6(); int _7(); int _8(); int _9(); int _10();
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool bMute, ref Guid pguidEventContext);
    int GetMute([MarshalAs(UnmanagedType.Bool)] out bool pbMute);
}
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMMDevice {
    int Activate(ref Guid iid, int dwClsCtx, int pActivationParams, out IAudioEndpointVolume ppInterface);
}
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMMDeviceEnumerator {
    int _0();
    int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
public class MMDeviceEnumerator {}
public class UDAudio {
    public static IAudioEndpointVolume GetEpv() {
        var en = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
        IMMDevice dev; en.GetDefaultAudioEndpoint(0, 1, out dev);
        var iid = typeof(IAudioEndpointVolume).GUID;
        IAudioEndpointVolume epv; dev.Activate(ref iid, 23, 0, out epv);
        return epv;
    }
}
'@ -ErrorAction SilentlyContinue"#;

    pub fn map_mod_vk(m: &str) -> Option<(u16, bool)> {
        match m {
            "ctrl" => Some((0xA2, false)),       // VK_LCONTROL
            "alt" => Some((0xA4, false)),        // VK_LMENU
            "shift" => Some((0xA0, false)),      // VK_LSHIFT
            "super" | "win" => Some((0x5B, true)), // VK_LWIN
            _ => None,
        }
    }

    pub fn map_vk(code: &str) -> Option<(u16, bool)> {
        match code {
            "Backspace" => Some((0x08, false)),
            "Tab" => Some((0x09, false)),
            "Enter" | "NumpadEnter" => Some((0x0D, code == "NumpadEnter")),
            "ShiftLeft" => Some((0xA0, false)),
            "ShiftRight" => Some((0xA1, true)),
            "ControlLeft" => Some((0xA2, false)),
            "ControlRight" => Some((0xA3, true)),
            "AltLeft" => Some((0xA4, false)),
            "AltRight" => Some((0xA5, true)),
            "Escape" => Some((0x1B, false)),
            "Space" => Some((0x20, false)),
            "PageUp" => Some((0x21, true)),
            "PageDown" => Some((0x22, true)),
            "End" => Some((0x23, true)),
            "Home" => Some((0x24, true)),
            "ArrowLeft" => Some((0x25, true)),
            "ArrowUp" => Some((0x26, true)),
            "ArrowRight" => Some((0x27, true)),
            "ArrowDown" => Some((0x28, true)),
            "Insert" => Some((0x2D, true)),
            "Delete" => Some((0x2E, true)),
            "MetaLeft" => Some((0x5B, true)),
            "MetaRight" => Some((0x5C, true)),
            "PrintScreen" | "Print" => Some((0x2C, false)),
            "CapsLock" => Some((0x14, false)),
            "Minus" => Some((0xBD, false)),
            "Equal" => Some((0xBB, false)),
            "BracketLeft" => Some((0xDB, false)),
            "BracketRight" => Some((0xDD, false)),
            "Backslash" => Some((0xDC, false)),
            "Semicolon" => Some((0xBA, false)),
            "Quote" => Some((0xDE, false)),
            "Backquote" => Some((0xC0, false)),
            "Comma" => Some((0xBC, false)),
            "Period" => Some((0xBE, false)),
            "Slash" => Some((0xBF, false)),
            "F1" => Some((0x70, false)),
            "F2" => Some((0x71, false)),
            "F3" => Some((0x72, false)),
            "F4" => Some((0x73, false)),
            "F5" => Some((0x74, false)),
            "F6" => Some((0x75, false)),
            "F7" => Some((0x76, false)),
            "F8" => Some((0x77, false)),
            "F9" => Some((0x78, false)),
            "F10" => Some((0x79, false)),
            "F11" => Some((0x7A, false)),
            "F12" => Some((0x7B, false)),
            other if other.starts_with("Key") && other.len() == 4 => {
                let c = other.as_bytes()[3].to_ascii_uppercase();
                if c.is_ascii_uppercase() {
                    Some((c as u16, false))
                } else {
                    None
                }
            }
            other if other.starts_with("Digit") && other.len() == 6 => {
                let c = other.as_bytes()[5];
                if c.is_ascii_digit() {
                    Some((c as u16, false))
                } else {
                    None
                }
            }
            other if other.len() == 1 => {
                let c = other.as_bytes()[0].to_ascii_uppercase();
                if c.is_ascii_alphanumeric() {
                    Some((c as u16, false))
                } else {
                    None
                }
            }
            _ => None,
        }
    }
}
