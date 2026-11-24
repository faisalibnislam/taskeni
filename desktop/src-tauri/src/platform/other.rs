//! Development builds on a Mac only (the shipping Mac app is apple/macOS). Pretends to be the
//! Windows shell so the page takes the Tauri path.

use tauri::{AppHandle, Runtime, WebviewWindow};

pub const NAME: &str = "windows";
pub const DEFAULT_SHORTCUT: &str = "Ctrl+Alt+Space";

pub fn device_name() -> String {
    "Taskeni desktop (dev)".into()
}

pub fn set_badge<R: Runtime>(window: &WebviewWindow<R>, count: i64) {
    let _ = window.set_badge_count((count > 0).then_some(count));
}

pub fn setup<R: Runtime>(_app: &AppHandle<R>) {}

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
