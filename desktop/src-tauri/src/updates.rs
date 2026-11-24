//! Shell updates through the Tauri updater: a signed `latest.json` on Vercel Blob
//! (`<store>/windows/latest.json`, `<store>/linux/latest.json`; see tauri.conf.json and
//! desktop/scripts/release-windows.sh). The app checks a minute after launch and every six
//! hours, downloads a newer version in the background, then offers "Restart to Update" in the
//! tray and a notification. Nothing installs without that click.
//!
//! The web app itself never needs this: it loads live from app.taskeni.app.

use crate::{tray, Shell};
use std::sync::Mutex;
use std::time::Duration;
use tauri::{AppHandle, Manager, Runtime};
use tauri_plugin_updater::{Update, UpdaterExt};

#[derive(Default)]
pub struct Pending {
    ready: Option<(Update, Vec<u8>)>,
    busy: bool,
}

pub fn new_state() -> Mutex<Pending> {
    Mutex::new(Pending::default())
}

/// Background checks. Debug builds (version 0.0.0) never check.
pub fn schedule<R: Runtime>(app: &AppHandle<R>) {
    if cfg!(debug_assertions) || !crate::platform::updater_allowed() {
        return;
    }
    let app = app.clone();
    tauri::async_runtime::spawn(async move {
        tokio::time::sleep(Duration::from_secs(60)).await;
        loop {
            run(&app, false).await;
            tokio::time::sleep(Duration::from_secs(6 * 60 * 60)).await;
        }
    });
}

/// "Check for Updates…" from the tray (`manual` = say what happened, even "up to date").
pub fn check<R: Runtime>(app: AppHandle<R>, manual: bool) {
    if !crate::platform::updater_allowed() {
        return;
    }
    tauri::async_runtime::spawn(async move { run(&app, manual).await });
}

async fn run<R: Runtime>(app: &AppHandle<R>, manual: bool) {
    let shell = app.state::<Shell>();
    {
        let mut p = shell.updates.lock().unwrap();
        if p.busy || p.ready.is_some() {
            drop(p);
            if manual {
                if let Some(v) = shell.tray.lock().unwrap().update_ready.clone() {
                    notify(app, &format!("Taskeni {v} is ready"), "Click to restart and update.", true);
                }
            }
            return;
        }
        p.busy = true;
    }
    let result = async {
        let update = app.updater().map_err(|e| e.to_string())?.check().await.map_err(|e| e.to_string())?;
        let Some(update) = update else { return Ok(None) };
        let bytes = update.download(|_, _| {}, || {}).await.map_err(|e| e.to_string())?;
        Ok::<_, String>(Some((update, bytes)))
    }
    .await;
    let mut p = shell.updates.lock().unwrap();
    p.busy = false;
    match result {
        Ok(Some((update, bytes))) => {
            let version = update.version.clone();
            log::info!("update {version} downloaded and verified");
            p.ready = Some((update, bytes));
            drop(p);
            tray::update(app, |t| t.update_ready = Some(version.clone()));
            notify(app, &format!("Taskeni {version} is ready"), "Click to restart and update, or use the tray menu later.", true);
        }
        Ok(None) => {
            drop(p);
            log::info!("update check: up to date ({})", crate::config::VERSION);
            if manual {
                notify(app, "Taskeni is up to date", &format!("You have version {}.", crate::config::VERSION), false);
            }
        }
        Err(e) => {
            drop(p);
            log::warn!("update check failed: {e}");
            if manual {
                notify(app, "Couldn’t check for updates", "Check your connection and try again.", false);
            }
        }
    }
}

/// Installs the downloaded update and restarts. On Windows the installer closes the app
/// itself and opens the new version when it's done.
pub fn install<R: Runtime>(app: &AppHandle<R>) {
    let ready = app.state::<Shell>().updates.lock().unwrap().ready.take();
    let Some((update, bytes)) = ready else { return };
    match update.install(bytes) {
        Ok(()) => app.restart(),
        Err(e) => {
            log::warn!("update install failed: {e}");
            tray::update(app, |t| t.update_ready = None);
            notify(app, "Couldn’t install the update", "Download the latest version from taskeni.app/download.", false);
        }
    }
}

fn notify<R: Runtime>(app: &AppHandle<R>, title: &str, body: &str, install_on_click: bool) {
    crate::notify::show(app, crate::notify::Notice {
        id: "update".into(),
        title: title.into(),
        body: body.into(),
        path: None,
        action: install_on_click.then(|| "install-update".into()),
    });
}
