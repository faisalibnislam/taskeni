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

/// Runs first in `run()`, before the windowing toolkit starts.
pub fn before_build() {}

/// The shell checks for and installs its own updates (false where a store updates the app).
pub fn updater_allowed() -> bool {
    true
}

/// Where the tray picture is written for the host to read; None = the default temp folder.
pub fn tray_icon_dir() -> Option<std::path::PathBuf> {
    None
}

/// Shows a notification the platform's own way; false = let the notification plugin show it.
/// A click must end in `crate::notify::clicked(app, notice.path, notice.action)`.
pub fn notify<R: Runtime>(_app: &AppHandle<R>, _notice: &crate::notify::Notice) -> bool {
    false
}

/// Registers the quick-add shortcut the platform's own way (it calls `crate::quick_add(app)`);
/// false = use the global-shortcut plugin.
pub fn register_quick_add<R: Runtime>(_app: &AppHandle<R>, _keys: &str) -> bool {
    false
}

/// A page message the core doesn't know; true = handled. Unhandled ones are ignored.
pub fn on_message<R: Runtime>(_app: &AppHandle<R>, _msg: &serde_json::Value) -> bool {
    false
}

/// Closing the window keeps the app running in the tray (the Windows tray is always there).
pub fn keep_running_on_close() -> bool {
    true
}

/// WebView2 normally reads extra browser arguments from WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS
/// (Microsoft's documented switch, used for diagnostics such as --remote-debugging-port), but wry
/// passes its own arguments, which replace it. Keep wry's defaults and add the variable's.
pub fn browser_args() -> Option<String> {
    let extra = std::env::var("WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS").ok().filter(|s| !s.trim().is_empty())?;
    Some(format!("--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection {}", extra.trim()))
}
