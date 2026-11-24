//! The web ↔ shell bridge, as docs/CROSS_PLATFORM.md › The bridge describes it:
//!
//! - on load, an initialization script defines `window.TaskeniNative` (app origin only);
//! - the page posts plain JSON messages with
//!   `window.__TAURI_INTERNALS__.invoke('taskeni_message', { msg })`;
//! - the shell answers with `taskeni-native` CustomEvents on `window`.
//!
//! The capability in capabilities/taskeni-web.json lets only the app's origins call
//! `taskeni_message`, and the command checks the origin again.

use crate::{config, platform, store::Link, tray, Shell};
use serde_json::{json, Value};
use std::sync::Mutex;
use std::time::Duration;
use tauri::{AppHandle, Manager, Runtime, Webview};

/// Where linkedWorkspaceId is remembered between page loads (the init script is fixed when the
/// window is made, so a link made later is read from here).
const LINKED_KEY: &str = "taskeni.native.linkedWorkspaceId";

/// Events waiting for the page to finish loading.
#[derive(Default)]
pub struct Outbox {
    ready: bool,
    pending: Vec<Value>,
}

/// The script that runs before any page script, in every page the window loads. It defines
/// `TaskeniNative` only on the app's own origin.
pub fn init_script(device_id: &str, linked_workspace_id: Option<&str>) -> String {
    let app = config::app_url();
    let native = json!({
        "platform": platform::NAME,
        // Google/Apple sign-in runs in the browser and returns through taskeni://auth-callback.
        "features": ["oauth"],
        "version": config::VERSION,
        "deviceId": device_id,
        "deviceName": platform::device_name(),
        "linkedWorkspaceId": linked_workspace_id,
    });
    format!(
        r#"(function () {{
  if (location.origin !== {origin}) return;
  var native = {native};
  try {{
    if (native.linkedWorkspaceId) {{
      var later = localStorage.getItem({key});
      if (later) native.linkedWorkspaceId = later;
    }} else {{
      localStorage.removeItem({key});
    }}
  }} catch (e) {{}}
  Object.defineProperty(window, 'TaskeniNative', {{ value: native, configurable: false, enumerable: false, writable: false }});
}})();"#,
        origin = json!(config::origin(&app)),
        native = native,
        key = json!(LINKED_KEY),
    )
}

/// Page → shell. Unknown types are ignored, so the page can add messages before the shells
/// learn them.
#[tauri::command]
pub fn taskeni_message<R: Runtime>(app: AppHandle<R>, webview: Webview<R>, msg: Value) -> Result<(), String> {
    match webview.url() {
        Ok(url) if config::is_app_origin(&url) => {}
        _ => return Err("not allowed".into()),
    }
    let kind = msg.get("type").and_then(Value::as_str).unwrap_or_default();
    let shell = app.state::<Shell>();
    match kind {
        "link" => {
            let s = |k: &str| msg.get(k).and_then(Value::as_str).unwrap_or_default().to_string();
            let link = Link {
                token: s("token"),
                api_base: s("apiBase").trim_end_matches('/').trim_end_matches("/api/v1").to_string(),
                workspace_id: s("workspaceId"),
                workspace_name: s("workspaceName"),
                user_name: s("userName"),
            };
            if link.token.is_empty() || !link.api_base.starts_with("https://") && !cfg!(debug_assertions) {
                return Err("bad link".into());
            }
            let ws = link.workspace_id.clone();
            log::info!("linked to workspace {ws}");
            shell.store.update(|st| st.link = Some(link));
            let _ = webview.eval(format!(
                "try{{localStorage.setItem({k},{v})}}catch(e){{}}",
                k = json!(LINKED_KEY),
                v = json!(ws)
            ));
            crate::inbox::restart(&app);
        }
        "unlinked" => {
            log::info!("unlinked");
            shell.store.update(|st| st.link = None);
            let _ = webview.eval(format!("try{{localStorage.removeItem({})}}catch(e){{}}", json!(LINKED_KEY)));
            crate::badge::set(&app, 0);
            crate::inbox::restart(&app);
        }
        "badge" => {
            let count = msg.get("count").and_then(Value::as_i64).unwrap_or(0).max(0);
            crate::badge::set(&app, count);
        }
        "timer" => {
            let running = msg.get("state").and_then(Value::as_str) == Some("started");
            let timer = running.then(|| tray::Timer {
                task_key: msg.get("taskKey").and_then(Value::as_str).unwrap_or_default().into(),
                task_title: msg.get("taskTitle").and_then(Value::as_str).unwrap_or_default().into(),
            });
            tray::update(&app, |t| t.timer = timer);
        }
        "boards" => {
            let boards = msg
                .get("boards")
                .and_then(Value::as_array)
                .map(|list| {
                    list.iter()
                        .filter_map(|b| {
                            Some(tray::Board {
                                id: b.get("id")?.as_str()?.to_string(),
                                name: b.get("name")?.as_str()?.to_string(),
                                section: b.get("section").and_then(Value::as_str).unwrap_or_default().to_string(),
                            })
                        })
                        .collect()
                })
                .unwrap_or_default();
            tray::update(&app, |t| t.boards = boards);
        }
        // Mac window chrome (shell, windowDrag, titlebarDoubleClick) and anything newer: the
        // platform may handle it, otherwise it's ignored (the contract says shells ignore types
        // they don't know).
        _ => {
            platform::on_message(&app, &msg);
        }
    }
    Ok(())
}

/// Shell → page: dispatches `taskeni-native` with `detail`. Waits for the page if it is still
/// loading. A `navigate` nobody handled loads the page instead.
pub fn emit<R: Runtime>(app: &AppHandle<R>, detail: Value) {
    let shell = app.state::<Shell>();
    {
        let mut out = shell.outbox.lock().unwrap();
        if !out.ready {
            out.pending.push(detail);
            return;
        }
    }
    dispatch(app, &detail);
}

fn dispatch<R: Runtime>(app: &AppHandle<R>, detail: &Value) {
    let Some(window) = app.get_webview_window(crate::MAIN) else { return };
    let on_app = window.url().map(|u| config::is_app_origin(&u)).unwrap_or(false);
    if !on_app {
        // Not on the app (an error page, the marketing site): a navigate still works.
        if let Some(url) = detail.get("path").and_then(Value::as_str).and_then(config::app_path_url) {
            let _ = window.navigate(url);
        }
        return;
    }
    let _ = window.eval(format!(
        "(function(d){{window.dispatchEvent(new CustomEvent('taskeni-native',{{detail:d}}));\
         if(!d.handled&&d.type==='navigate'&&typeof d.path==='string'){{location.assign(d.path)}}}})({detail})"
    ));
}

/// A page started loading: hold events until it has finished.
pub fn page_started<R: Runtime>(app: &AppHandle<R>) {
    app.state::<Shell>().outbox.lock().unwrap().ready = false;
}

/// A page finished loading: give the app a moment to start, then send what waited.
pub fn page_finished<R: Runtime>(app: &AppHandle<R>) {
    let app = app.clone();
    tauri::async_runtime::spawn(async move {
        tokio::time::sleep(Duration::from_millis(1200)).await;
        let pending = {
            let shell = app.state::<Shell>();
            let mut out = shell.outbox.lock().unwrap();
            out.ready = true;
            std::mem::take(&mut out.pending)
        };
        for detail in pending {
            dispatch(&app, &detail);
        }
    });
}

pub fn new_outbox() -> Mutex<Outbox> {
    Mutex::new(Outbox::default())
}

#[cfg(test)]
mod tests {
    #[test]
    fn init_script_is_origin_scoped() {
        let s = super::init_script("dev-1", None);
        assert!(s.contains(r#"location.origin !== "https://app.taskeni.app""#));
        assert!(s.contains(r#""deviceId":"dev-1""#));
        assert!(s.contains(r#""linkedWorkspaceId":null"#));
    }
}
