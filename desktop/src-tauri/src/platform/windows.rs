//! Windows: WebView2, an overlay badge on the taskbar button, `COMPUTERNAME` as the device name.

use tauri::image::Image;
use tauri::{AppHandle, Runtime, WebviewWindow};

pub const NAME: &str = "windows";
/// Ctrl+Alt+Space: free in Windows and the common apps, and not a character key with AltGr.
pub const DEFAULT_SHORTCUT: &str = "Ctrl+Alt+Space";

pub fn device_name() -> String {
    std::env::var("COMPUTERNAME").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| "Windows PC".into())
}

/// Windows has no numeric badge for desktop apps, so the count is drawn into the taskbar
/// button's overlay icon (a red disc, "9+" above nine).
pub fn set_badge<R: Runtime>(window: &WebviewWindow<R>, count: i64) {
    if count <= 0 {
        let _ = window.set_overlay_icon(None);
        return;
    }
    let rgba = super::badge_image(count);
    let _ = window.set_overlay_icon(Some(Image::new_owned(rgba, super::BADGE_SIZE, super::BADGE_SIZE)));
}

pub fn setup<R: Runtime>(app: &AppHandle<R>) {
    // The installers register taskeni:// for the installed app; a development build registers
    // itself for the current user.
    if cfg!(debug_assertions) {
        use tauri_plugin_deep_link::DeepLinkExt;
        let _ = app.deep_link().register_all();
    }
}
