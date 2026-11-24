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
