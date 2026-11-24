//! Every notification the shell shows goes through here: the platform may show it its own way
//! (`platform::notify`, e.g. the XDG portal inside Flatpak or Snap), otherwise the notification
//! plugin does. A click comes back to `clicked`, whichever way it was shown.

use crate::bridge;
use serde_json::{json, Value};
use tauri::{AppHandle, Runtime};
use tauri_plugin_notification::NotificationExt;

#[derive(Clone, Debug, Default)]
pub struct Notice {
    /// Stable id (an Inbox item id, "update", "close-hint"), so a platform can replace or withdraw it.
    #[allow(dead_code)] // read by platform code (Linux portal notifications)
    pub id: String,
    pub title: String,
    pub body: String,
    /// The app page to open on a click.
    pub path: Option<String>,
    /// Something to run on a click instead (only "install-update" today).
    pub action: Option<String>,
}

pub fn show<R: Runtime>(app: &AppHandle<R>, notice: Notice) {
    log::info!("notification {}", notice.id);
    if crate::platform::notify(app, &notice) {
        return;
    }
    let mut n = app.notification().builder().title(&notice.title).body(&notice.body);
    if let Some(path) = &notice.path {
        n = n.extra("path", path);
    }
    if let Some(action) = &notice.action {
        n = n.extra("action", action);
    }
    if let Err(e) = n.show() {
        log::warn!("notification {} failed: {e}", notice.id);
    }
}

/// A click on a notification: run its action, or open the window (at its page).
pub fn clicked<R: Runtime>(app: &AppHandle<R>, path: Option<&str>, action: Option<&str>) {
    if action == Some("install-update") {
        crate::updates::install(app);
        return;
    }
    crate::show_main(app);
    if let Some(path) = path {
        bridge::emit(app, json!({ "type": "navigate", "path": path }));
    }
}

/// Clicks on the plugin's notifications.
pub fn setup<R: Runtime>(app: &AppHandle<R>) {
    let handle = app.clone();
    let _ = app.notification().on_action(move |event| {
        if event.action_id() != "tap" {
            return;
        }
        let extra = |k: &str| event.notification().and_then(|n| n.extra().get(k)).and_then(Value::as_str).map(String::from);
        clicked(&handle, extra("path").as_deref(), extra("action").as_deref());
    });
}
