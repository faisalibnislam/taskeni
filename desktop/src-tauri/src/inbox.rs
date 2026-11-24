//! Native notifications while the app runs. Web Push needs a service worker push service the
//! shells don't get, so the app asks the REST API for the Inbox once a minute with the device
//! token (`GET /api/v1/notifications`) and shows a notification for each new unread item.
//! A click opens the task (or the board, or the Inbox). Nothing is shown for what was already
//! there when the app started or linked, or while the window is in front.

use crate::{badge, bridge, Shell};
use serde_json::{json, Value};
use std::collections::HashSet;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;
use tauri::{AppHandle, Manager, Runtime};
use tauri_plugin_notification::NotificationExt;

const EVERY: Duration = Duration::from_secs(60);

static GENERATION: AtomicU64 = AtomicU64::new(0);

/// Starts polling (or restarts it after a link or unlink).
pub fn restart<R: Runtime>(app: &AppHandle<R>) {
    let generation = GENERATION.fetch_add(1, Ordering::SeqCst) + 1;
    let app = app.clone();
    tauri::async_runtime::spawn(async move {
        let mut seen: Option<HashSet<String>> = None;
        loop {
            if GENERATION.load(Ordering::SeqCst) != generation {
                return;
            }
            poll(&app, &mut seen).await;
            tokio::time::sleep(EVERY).await;
        }
    });
}

async fn poll<R: Runtime>(app: &AppHandle<R>, seen: &mut Option<HashSet<String>>) {
    let settings = app.state::<Shell>().store.get();
    let Some(link) = settings.link else { return };
    let res = match crate::http()
        .get(format!("{}/api/v1/notifications?page_size=25", link.api_base))
        .bearer_auth(&link.token)
        .send()
        .await
    {
        Ok(r) => r,
        Err(_) => return, // offline: try again next time
    };
    if res.status() == reqwest::StatusCode::UNAUTHORIZED {
        // The device was disconnected (Settings → API & agents) or the token revoked. The page
        // links again the next time it is opened signed in.
        app.state::<Shell>().store.update(|s| {
            if s.link.as_ref().map(|l| &l.token) == Some(&link.token) {
                s.link = None;
            }
        });
        return;
    }
    let Ok(body) = res.json::<Value>().await else { return };
    if let Some(unread) = body.get("unread").and_then(Value::as_i64) {
        badge::set(app, unread);
    }
    let items = body.get("items").and_then(Value::as_array).cloned().unwrap_or_default();
    let ids: HashSet<String> = items.iter().filter_map(|i| i.get("id")?.as_str().map(String::from)).collect();
    let Some(known) = seen.as_mut() else {
        *seen = Some(ids);
        return;
    };
    let in_front = app
        .get_webview_window(crate::MAIN)
        .map(|w| w.is_visible().unwrap_or(false) && w.is_focused().unwrap_or(false))
        .unwrap_or(false);
    // Oldest first, at most three at once.
    let mut fresh: Vec<&Value> = items
        .iter()
        .filter(|i| {
            let id = i.get("id").and_then(Value::as_str).unwrap_or_default();
            !known.contains(id) && !flag(i, "read") && !flag(i, "archived")
        })
        .collect();
    fresh.reverse();
    if settings.notifications && !in_front {
        for item in fresh.iter().take(3) {
            show(app, item);
        }
    }
    known.extend(ids);
}

fn flag(item: &Value, key: &str) -> bool {
    item.get(key).and_then(Value::as_bool).unwrap_or(false)
}

fn show<R: Runtime>(app: &AppHandle<R>, item: &Value) {
    let s = |v: Option<&Value>| v.and_then(Value::as_str).unwrap_or_default().to_string();
    let task = item.get("task");
    let actor = s(item.get("actor").and_then(|a| a.get("name")));
    let text = s(item.get("text"));
    let task_title = s(task.and_then(|t| t.get("title")));
    let title = if !task_title.is_empty() { task_title } else if !actor.is_empty() { actor.clone() } else { "Taskeni".into() };
    let body = if !actor.is_empty() && !text.starts_with(&actor) && title != actor { format!("{actor}: {text}") } else { text };
    let path = match (task, item.get("board_id").and_then(Value::as_str)) {
        (Some(t), _) if t.get("id").is_some() => {
            format!("/b/{}/t/{}", s(t.get("board_id")), s(t.get("id")))
        }
        (_, Some(board)) => format!("/b/{board}"),
        _ => "/inbox".into(),
    };
    if crate::platform::notify(app, &title, &body, Some(&path)) {
        return;
    }
    let _ = app.notification().builder().title(title).body(body).extra("path", path).show();
}

/// Registers the click handler once at start: a notification's `path` opens that page, its
/// `action` runs (only `install-update` for now), anything else just opens the window.
pub fn setup<R: Runtime>(app: &AppHandle<R>) {
    let handle = app.clone();
    let _ = app.notification().on_action(move |event| {
        if event.action_id() != "tap" {
            return;
        }
        let extra = |k: &str| event.notification().and_then(|n| n.extra().get(k)).and_then(Value::as_str).map(String::from);
        if extra("action").as_deref() == Some("install-update") {
            crate::updates::install(&handle);
            return;
        }
        crate::show_main(&handle);
        if let Some(path) = extra("path") {
            bridge::emit(&handle, json!({ "type": "navigate", "path": path }));
        }
    });
}
