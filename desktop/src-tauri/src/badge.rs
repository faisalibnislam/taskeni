//! The unread count (`badge` messages, and the Inbox poll while the window is closed):
//! the taskbar or launcher badge (platform code) and the tray tooltip.

use crate::{platform, tray, Shell};
use tauri::{AppHandle, Manager, Runtime};

pub fn set<R: Runtime>(app: &AppHandle<R>, count: i64) {
    let shell = app.state::<Shell>();
    {
        let mut last = shell.badge.lock().unwrap();
        if *last == count {
            return;
        }
        *last = count;
    }
    if let Some(window) = app.get_webview_window(crate::MAIN) {
        platform::set_badge(&window, count);
    }
    tray::update(app, |t| t.unread = count);
}
