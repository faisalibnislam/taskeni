//! The tray icon: Open, Quick add, the open workspace's boards, the running timer, updates, Quit.
//! A click on the icon opens the window.

use crate::{bridge, Shell};
use serde_json::json;
use std::sync::Mutex;
use tauri::menu::{Menu, MenuBuilder, MenuItemBuilder, SubmenuBuilder};
use tauri::tray::{MouseButton, MouseButtonState, TrayIcon, TrayIconBuilder, TrayIconEvent};
use tauri::{AppHandle, Manager, Runtime};

pub const TRAY_ID: &str = "taskeni";

#[derive(Clone, Debug, Default)]
pub struct Board {
    pub id: String,
    pub name: String,
    pub section: String,
}

#[derive(Clone, Debug, Default)]
pub struct Timer {
    pub task_key: String,
    pub task_title: String,
}

#[derive(Clone, Debug, Default)]
pub struct TrayState {
    pub boards: Vec<Board>,
    pub timer: Option<Timer>,
    pub unread: i64,
    /// A downloaded update waiting to be installed (its version).
    pub update_ready: Option<String>,
    /// The quick-add shortcut as people read it ("Ctrl+Alt+Space"), when it registered.
    pub shortcut: Option<String>,
}

pub fn new_state() -> Mutex<TrayState> {
    Mutex::new(TrayState::default())
}

pub fn create<R: Runtime>(app: &AppHandle<R>) -> tauri::Result<TrayIcon<R>> {
    let state = app.state::<Shell>().tray.lock().unwrap().clone();
    let mut builder = TrayIconBuilder::with_id(TRAY_ID)
        .tooltip(tooltip(&state))
        .menu(&menu(app, &state)?)
        .show_menu_on_left_click(false)
        .on_menu_event(|app, event| on_menu(app, event.id().as_ref()))
        .on_tray_icon_event(|tray, event| {
            if let TrayIconEvent::Click { button: MouseButton::Left, button_state: MouseButtonState::Up, .. } = event {
                crate::show_main(tray.app_handle());
            }
        });
    if let Some(icon) = app.default_window_icon() {
        builder = builder.icon(icon.clone());
    }
    // Where the tray picture is written for the host to read (Flatpak/Snap on Linux).
    if let Some(dir) = crate::platform::tray_icon_dir() {
        builder = builder.temp_dir_path(dir);
    }
    builder.build(app)
}

/// Changes the tray state and redraws the menu and tooltip.
pub fn update<R: Runtime>(app: &AppHandle<R>, f: impl FnOnce(&mut TrayState)) {
    let state = {
        let shell = app.state::<Shell>();
        let mut t = shell.tray.lock().unwrap();
        f(&mut t);
        t.clone()
    };
    let app2 = app.clone();
    // Menus are made on the main thread.
    let _ = app.run_on_main_thread(move || {
        if let Some(tray) = app2.tray_by_id(TRAY_ID) {
            if let Ok(m) = menu(&app2, &state) {
                let _ = tray.set_menu(Some(m));
            }
            let _ = tray.set_tooltip(Some(tooltip(&state)));
        }
    });
}

fn tooltip(state: &TrayState) -> String {
    let mut s = String::from("Taskeni");
    if state.unread > 0 {
        s.push_str(&format!(" · {} unread", state.unread));
    }
    if let Some(t) = &state.timer {
        s.push_str(&format!(" · timer on {}", t.task_key));
    }
    s
}

fn menu<R: Runtime>(app: &AppHandle<R>, state: &TrayState) -> tauri::Result<Menu<R>> {
    let quick_add = match &state.shortcut {
        Some(keys) => format!("Quick Add Task\t{keys}"),
        None => "Quick Add Task".into(),
    };
    let mut m = MenuBuilder::new(app)
        .item(&MenuItemBuilder::with_id("open", "Open Taskeni").build(app)?)
        .item(&MenuItemBuilder::with_id("quick-add", quick_add).build(app)?);

    if let Some(t) = &state.timer {
        let title = if t.task_title.is_empty() { t.task_key.clone() } else { format!("{} {}", t.task_key, short(&t.task_title)) };
        m = m.separator().item(&MenuItemBuilder::with_id("stop-timer", format!("Stop Timer: {title}")).build(app)?);
    }

    if !state.boards.is_empty() {
        let mut sub = SubmenuBuilder::new(app, "Boards");
        let mut section = None::<&str>;
        for b in &state.boards {
            if section != Some(b.section.as_str()) {
                if section.is_some() {
                    sub = sub.separator();
                }
                if !b.section.is_empty() {
                    sub = sub.item(&MenuItemBuilder::new(b.section.clone()).enabled(false).build(app)?);
                }
                section = Some(b.section.as_str());
            }
            sub = sub.item(&MenuItemBuilder::with_id(format!("board:{}", b.id), short(&b.name)).build(app)?);
        }
        m = m.separator().item(&sub.build()?);
    }

    m = m.separator();
    if !crate::platform::updater_allowed() {
        return m.item(&MenuItemBuilder::with_id("quit", "Quit Taskeni").build(app)?).build();
    }
    m = match &state.update_ready {
        Some(v) => m.item(&MenuItemBuilder::with_id("install-update", format!("Restart to Update to {v}")).build(app)?),
        None => m.item(&MenuItemBuilder::with_id("check-update", "Check for Updates…").build(app)?),
    };
    m.item(&MenuItemBuilder::with_id("quit", "Quit Taskeni").build(app)?).build()
}

fn short(s: &str) -> String {
    let s = s.trim();
    if s.chars().count() > 48 {
        format!("{}…", s.chars().take(47).collect::<String>())
    } else {
        s.to_string()
    }
}

fn on_menu<R: Runtime>(app: &AppHandle<R>, id: &str) {
    match id {
        "open" => crate::show_main(app),
        "quick-add" => crate::quick_add(app),
        "stop-timer" => {
            let key = app.state::<Shell>().tray.lock().unwrap().timer.as_ref().map(|t| t.task_key.clone());
            if let Some(key) = key {
                bridge::emit(app, json!({ "type": "stopTimer", "taskKey": key }));
            }
        }
        "check-update" => crate::updates::check(app.clone(), true),
        "install-update" => crate::updates::install(app),
        "quit" => app.exit(0),
        other => {
            if let Some(board) = other.strip_prefix("board:") {
                crate::show_main(app);
                bridge::emit(app, json!({ "type": "navigate", "path": format!("/b/{board}") }));
            }
        }
    }
}
