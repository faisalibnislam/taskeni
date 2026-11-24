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
