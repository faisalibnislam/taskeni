//! `taskeni://` links, the same set the Mac app understands (apple/TaskeniKit DeepLink):
//!
//! - `taskeni://open?path=/b/…`      open a page of the app
//! - `taskeni://task?key=TSK-42`     open a task by key or id (looked up with the device token)
//! - `taskeni://quick-add`, `taskeni://new-task`  the quick add dialog
//! - `taskeni://add?title=…&description=…`  the quick add dialog (the title is the page's job)
//! - `taskeni://auth-callback?…`     the end of an OAuth sign-in (see nav.rs)
//!
//! A second launch with a link (from the browser, a notification, the shell) reaches the
//! running app through the single-instance plugin, which hands it to the deep-link plugin.

use crate::{bridge, config, nav, Shell};
use serde_json::{json, Value};
use tauri::{AppHandle, Manager, Runtime};
use url::Url;

#[derive(Debug, PartialEq)]
pub enum DeepLink {
    Open(String),
    Task(String),
    QuickAdd,
    AuthCallback(Url),
}

pub fn parse(url: &Url) -> Option<DeepLink> {
    if !url.scheme().eq_ignore_ascii_case("taskeni") {
        return None;
    }
    let q = |k: &str| url.query_pairs().find(|(n, _)| n == k).map(|(_, v)| v.into_owned());
    match url.host_str().map(str::to_ascii_lowercase).as_deref() {
        Some("open") => q("path").filter(|p| config::app_path_url(p).is_some()).map(DeepLink::Open),
        Some("task") => q("key")
            .or_else(|| Some(url.path().trim_matches('/').to_string()))
            .filter(|k| !k.is_empty() && k.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_'))
            .map(DeepLink::Task),
        Some("quick-add") | Some("new-task") | Some("add") => Some(DeepLink::QuickAdd),
        Some("auth-callback") => Some(DeepLink::AuthCallback(url.clone())),
        _ => None,
    }
}

pub fn handle<R: Runtime>(app: &AppHandle<R>, url: &Url) {
    let parsed = parse(url);
    // The kind only: an auth callback carries a sign-in code.
    log::info!("deep link: {}", match &parsed {
        Some(DeepLink::Open(path)) => format!("open {path}"),
        Some(DeepLink::Task(key)) => format!("task {key}"),
        Some(DeepLink::QuickAdd) => "quick add".into(),
        Some(DeepLink::AuthCallback(_)) => "sign-in callback".into(),
        None => format!("unknown taskeni://{}", url.host_str().unwrap_or_default()),
    });
    let Some(link) = parsed else {
        crate::show_main(app);
        return;
    };
    match link {
        DeepLink::Open(path) => {
            crate::show_main(app);
            bridge::emit(app, json!({ "type": "navigate", "path": path }));
        }
        DeepLink::QuickAdd => crate::quick_add(app),
        DeepLink::AuthCallback(cb) => {
            crate::show_main(app);
            if let (Some(target), Some(w)) = (nav::oauth_return_url(&cb), app.get_webview_window(crate::MAIN)) {
                let _ = w.navigate(target);
            }
        }
        DeepLink::Task(key) => {
            crate::show_main(app);
            let app = app.clone();
            tauri::async_runtime::spawn(async move {
                let path = task_path(&app, &key).await.unwrap_or_else(|| "/inbox".into());
                bridge::emit(&app, json!({ "type": "navigate", "path": path }));
            });
        }
    }
}

/// `/b/<board>/t/<task>` for a task key, through the REST API (needs the device link).
async fn task_path<R: Runtime>(app: &AppHandle<R>, key: &str) -> Option<String> {
    let link = app.state::<Shell>().store.get().link?;
    let res = crate::http()
        .get(format!("{}/api/v1/tasks/{}", link.api_base, key))
        .bearer_auth(&link.token)
        .send()
        .await
        .ok()?;
    if !res.status().is_success() {
        return None;
    }
    let task: Value = res.json().await.ok()?;
    let task = task.get("task").unwrap_or(&task);
    let id = task.get("id")?.as_str()?;
    let board = task.get("board_id").and_then(Value::as_str).or_else(|| task.get("board")?.get("id")?.as_str())?;
    Some(format!("/b/{board}/t/{id}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses() {
        let p = |s: &str| parse(&Url::parse(s).unwrap());
        assert_eq!(p("taskeni://open?path=%2Fb%2F1"), Some(DeepLink::Open("/b/1".into())));
        assert_eq!(p("taskeni://open?path=%2F%2Fevil.example"), None);
        assert_eq!(p("taskeni://task?key=TSK-42"), Some(DeepLink::Task("TSK-42".into())));
        assert_eq!(p("taskeni://task/TSK-42"), Some(DeepLink::Task("TSK-42".into())));
        assert_eq!(p("taskeni://task?key=..%2F"), None);
        assert_eq!(p("taskeni://quick-add"), Some(DeepLink::QuickAdd));
        assert_eq!(p("taskeni://new-task"), Some(DeepLink::QuickAdd));
        assert_eq!(p("https://app.taskeni.app/open"), None);
    }
}
