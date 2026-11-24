//! What the app keeps between launches, in `settings.json` in the per-user config folder
//! (Windows: %APPDATA%\app.taskeni.desktop, Linux: ~/.config/app.taskeni.desktop).
//!
//! The device token (from the page's `link` message) is kept here so the app can show
//! notifications and open `taskeni://task` links while the window is closed. It is a
//! per-device token the person can disconnect in Settings → API & agents; the folder is the
//! person's own profile.

use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use std::sync::Mutex;
use tauri::{AppHandle, Manager, Runtime};

#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq)]
pub struct Link {
    pub token: String,
    pub api_base: String,
    pub workspace_id: String,
    #[serde(default)]
    pub workspace_name: String,
    #[serde(default)]
    pub user_name: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    /// Names this install in `devices.link`; made once.
    pub device_id: String,
    pub link: Option<Link>,
    /// The quick-add shortcut, in the global-shortcut plugin's syntax.
    pub shortcut: String,
    /// The "still running in the tray" hint was shown once.
    pub close_hint_shown: bool,
    /// Show notifications for new Inbox items while the app runs.
    pub notifications: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            device_id: uuid::Uuid::new_v4().to_string(),
            link: None,
            shortcut: crate::platform::DEFAULT_SHORTCUT.into(),
            close_hint_shown: false,
            notifications: true,
        }
    }
}

pub struct Store {
    path: Option<PathBuf>,
    settings: Mutex<Settings>,
}

impl Store {
    pub fn load<R: Runtime>(app: &AppHandle<R>) -> Self {
        let path = app.path().app_config_dir().ok().map(|d| d.join("settings.json"));
        let mut fresh = false;
        let settings = path
            .as_ref()
            .and_then(|p| std::fs::read(p).ok())
            .and_then(|b| serde_json::from_slice::<Settings>(&b).ok())
            .unwrap_or_else(|| {
                fresh = true;
                Settings::default()
            });
        let store = Self { path, settings: Mutex::new(settings) };
        if fresh {
            store.save();
        }
        store
    }

    pub fn get(&self) -> Settings {
        self.settings.lock().unwrap().clone()
    }

    pub fn update(&self, f: impl FnOnce(&mut Settings)) {
        f(&mut self.settings.lock().unwrap());
        self.save();
    }

    fn save(&self) {
        let Some(path) = &self.path else { return };
        if let Some(dir) = path.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let json = serde_json::to_vec_pretty(&*self.settings.lock().unwrap()).unwrap_or_default();
        // Write then rename, so a crash never leaves half a file.
        let tmp = path.with_extension("json.tmp");
        if std::fs::write(&tmp, json).is_ok() {
            let _ = std::fs::rename(&tmp, path);
        }
    }
}
