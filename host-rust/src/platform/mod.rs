pub mod linux;
#[cfg(target_os = "linux")]
pub mod wayland_portal;
pub mod windows;

use crate::protocol::ControlMessage;

#[derive(Debug, Clone)]
pub struct ScreenMetrics {
    pub width: u32,
    pub height: u32,
}

/// OS-specific input, power, and clipboard adapter.
pub trait PlatformController: Send + Sync {
    fn os_name(&self) -> &'static str;
    fn screen_metrics(&self) -> ScreenMetrics;
    fn audio_state(&self) -> (Option<i32>, bool) {
        (None, false)
    }
    fn handle_control(&self, msg: &ControlMessage);
    #[cfg(target_os = "linux")]
    fn attach_wayland_portal(&self, _handle: wayland_portal::WaylandPortalHandle) {}
}

pub fn create_platform_controller() -> Box<dyn PlatformController> {
    #[cfg(target_os = "linux")]
    {
        Box::new(linux::LinuxController::new())
    }
    #[cfg(target_os = "windows")]
    {
        Box::new(windows::WindowsController::new())
    }
    #[cfg(not(any(target_os = "linux", target_os = "windows")))]
    {
        Box::new(linux::LinuxController::new())
    }
}
