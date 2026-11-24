//! Linux. Owned by the Linux packaging work (see docs/CROSS_PLATFORM.md): this first version is
//! only what the shared core needs to build and run there.

use tauri::{AppHandle, Runtime, WebviewWindow};

pub const NAME: &str = "linux";
pub const DEFAULT_SHORTCUT: &str = "Ctrl+Alt+Space";

pub fn device_name() -> String {
    std::fs::read_to_string("/etc/hostname")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .or_else(|| std::env::var("HOSTNAME").ok())
        .unwrap_or_else(|| "Linux".into())
}

/// The launcher badge where the desktop supports it (Unity launcher API: GNOME docks, KDE).
pub fn set_badge<R: Runtime>(window: &WebviewWindow<R>, count: i64) {
    let _ = window.set_badge_count((count > 0).then_some(count));
}

pub fn setup<R: Runtime>(app: &AppHandle<R>) {
    // AppImage and development builds aren't installed by a package that registers the
    // taskeni:// handler, so register it at launch.
    use tauri_plugin_deep_link::DeepLinkExt;
    let _ = app.deep_link().register_all();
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
