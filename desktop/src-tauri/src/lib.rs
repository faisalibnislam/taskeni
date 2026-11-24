//! Taskeni for Windows and Linux: one window on app.taskeni.app (the whole UI is the web app)
//! plus what a web page can't do: tray, global quick add, notifications, taskbar badge,
//! `taskeni://` links, one instance, remembered window size, sign-in in the browser, updates.
//! Plan and bridge contract: docs/CROSS_PLATFORM.md.

mod badge;
mod bridge;
mod config;
mod deeplink;
mod inbox;
mod nav;
mod notify;
mod platform;
mod store;
mod tray;
mod updates;

use serde_json::json;
use std::sync::Mutex;
use tauri::webview::{NewWindowResponse, PageLoadEvent};
use tauri::{AppHandle, Manager, Runtime, WebviewUrl, WebviewWindowBuilder, WindowEvent};
use tauri_plugin_deep_link::DeepLinkExt;
use tauri_plugin_global_shortcut::{GlobalShortcutExt, ShortcutState};

/// The one window.
pub const MAIN: &str = "main";

/// App-wide state.
pub struct Shell {
    pub store: store::Store,
    pub outbox: Mutex<bridge::Outbox>,
    pub tray: Mutex<tray::TrayState>,
    pub badge: Mutex<i64>,
    pub updates: Mutex<updates::Pending>,
}

/// One HTTP client for the REST API.
pub fn http() -> &'static reqwest::Client {
    static CLIENT: std::sync::OnceLock<reqwest::Client> = std::sync::OnceLock::new();
    CLIENT.get_or_init(|| {
        reqwest::Client::builder()
            .user_agent(format!("Taskeni/{} ({})", config::VERSION, platform::NAME))
            .timeout(std::time::Duration::from_secs(20))
            .build()
            .expect("HTTP client")
    })
}

pub fn run() {
    // Before the windowing toolkit starts (Linux: WebKitGTK environment workarounds).
    platform::before_build();
    let _ = rustls::crypto::ring::default_provider().install_default();

    tauri::Builder::default()
        // First, so a second launch hands over its arguments (and deep link) and exits.
        .plugin(tauri_plugin_single_instance::init(|app, _argv, _cwd| show_main(app)))
        .plugin(tauri_plugin_deep_link::init())
        .plugin(
            tauri_plugin_window_state::Builder::default()
                // Visibility is the app's business (it starts hidden in the tray when asked).
                .with_state_flags(tauri_plugin_window_state::StateFlags::all() - tauri_plugin_window_state::StateFlags::VISIBLE)
                .build(),
        )
        .plugin(tauri_plugin_global_shortcut::Builder::new().build())
        .plugin(tauri_plugin_notification::init())
        .plugin(tauri_plugin_updater::Builder::new().build())
        .plugin(tauri_plugin_opener::init())
        .invoke_handler(tauri::generate_handler![bridge::taskeni_message])
        .setup(|app| {
            let handle = app.handle().clone();
            app.manage(Shell {
                store: store::Store::load(&handle),
                outbox: bridge::new_outbox(),
                tray: tray::new_state(),
                badge: Mutex::new(0),
                updates: updates::new_state(),
            });
            platform::setup(&handle);

            // A link that started the app goes to its first page.
            let start_links = handle.deep_link().get_current().ok().flatten().unwrap_or_default();
            create_main_window(&handle, false)?;
            for url in start_links {
                deeplink::handle(&handle, &url);
            }
            let deep = handle.clone();
            handle.deep_link().on_open_url(move |event| {
                for url in event.urls() {
                    deeplink::handle(&deep, &url);
                }
            });

            register_shortcut(&handle);
            tray::create(&handle)?;
            notify::setup(&handle);
            inbox::restart(&handle);
            updates::schedule(&handle);
            Ok(())
        })
        .on_window_event(|window, event| {
            // Closing the window keeps Taskeni in the tray (notifications, quick add); Quit is in
            // the tray menu.
            if let WindowEvent::CloseRequested { api, .. } = event {
                // No tray to come back from (plain GNOME without the AppIndicator extension):
                // closing quits instead of leaving an app nobody can reach.
                if window.label() == MAIN && !platform::keep_running_on_close() {
                    window.app_handle().exit(0);
                    return;
                }
                if window.label() == MAIN {
                    api.prevent_close();
                    let _ = window.hide();
                    close_hint(window.app_handle());
                }
            }
        })
        .build(tauri::generate_context!())
        .expect("error while building Taskeni")
        .run(|_app, _event| {});
}

fn create_main_window<R: Runtime>(app: &AppHandle<R>, hidden: bool) -> tauri::Result<()> {
    let settings = app.state::<Shell>().store.get();
    let linked = settings.link.as_ref().map(|l| l.workspace_id.clone());
    let nav_app = app.clone();
    let new_window_app = app.clone();
    let load_app = app.clone();
    let window = WebviewWindowBuilder::new(app, MAIN, WebviewUrl::External(config::app_url()))
        .title("Taskeni")
        .inner_size(1280.0, 820.0)
        .min_inner_size(420.0, 560.0)
        .center()
        .visible(false)
        .initialization_script(bridge::init_script(&settings.device_id, linked.as_deref()))
        .on_navigation(move |url| nav::allow(&nav_app, url))
        .on_new_window(move |url, _features| {
            nav::new_window(&new_window_app, &url);
            NewWindowResponse::Deny
        })
        .on_page_load(move |_window, payload| match payload.event() {
            PageLoadEvent::Started => bridge::page_started(&load_app),
            PageLoadEvent::Finished => bridge::page_finished(&load_app),
        })
        .build()?;
    if !hidden {
        window.show()?;
        window.set_focus()?;
    }
    Ok(())
}

/// Shows, restores and focuses the window.
pub fn show_main<R: Runtime>(app: &AppHandle<R>) {
    if let Some(w) = app.get_webview_window(MAIN) {
        let _ = w.unminimize();
        let _ = w.show();
        let _ = w.set_focus();
    }
}

/// The quick add dialog (tray, global shortcut, `taskeni://quick-add`).
pub fn quick_add<R: Runtime>(app: &AppHandle<R>) {
    show_main(app);
    bridge::emit(app, json!({ "type": "newTask" }));
}

fn register_shortcut<R: Runtime>(app: &AppHandle<R>) {
    let keys = app.state::<Shell>().store.get().shortcut;
    // The platform's own way first (Linux on Wayland: the GlobalShortcuts portal).
    if platform::register_quick_add(app, &keys) {
        let label = keys.clone();
        tray::update(app, |t| t.shortcut = Some(label));
        return;
    }
    let result = app.global_shortcut().on_shortcut(keys.as_str(), |app, _shortcut, event| {
        if event.state() == ShortcutState::Pressed {
            quick_add(app);
        }
    });
    match result {
        Ok(()) => {
            let label = keys.clone();
            tray::update(app, |t| t.shortcut = Some(label));
        }
        // Another app holds it: quick add stays in the tray menu.
        Err(e) => log::warn!("couldn't register the quick-add shortcut {keys}: {e}"),
    }
}

fn close_hint<R: Runtime>(app: &AppHandle<R>) {
    let shell = app.state::<Shell>();
    if shell.store.get().close_hint_shown {
        return;
    }
    shell.store.update(|s| s.close_hint_shown = true);
    notify::show(
        app,
        notify::Notice {
            id: "close-hint".into(),
            title: "Taskeni is still running".into(),
            body: "It stays in the tray for quick add and notifications. Quit from the tray icon’s menu.".into(),
            path: None,
            action: None,
        },
    );
}
