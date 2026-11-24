//! Linux specifics of the Taskeni desktop shell (owned by the Linux session; see
//! desktop/packaging/linux/README.md).
//!
//! The items every platform file provides (platform/mod.rs): [`NAME`], [`DEFAULT_SHORTCUT`],
//! [`device_name`], [`set_badge`], [`setup`]. Linux adds hooks the shared core calls:
//! - [`before_build`] first thing in `run()`, before GTK starts (WebKitGTK workarounds);
//! - [`updater_allowed`], [`tray_icon_dir`], [`keep_running_on_close`], [`notify`],
//!   [`register_quick_add`] and [`on_message`] where it does those things for every platform.
//!
//! How Taskeni is installed changes what it may do: inside Flatpak and Snap the stores update the
//! app, the tray picture must be readable from outside the sandbox, and notifications and the
//! global shortcut go through XDG desktop portals.

use std::path::PathBuf;
use std::sync::OnceLock;
use std::time::Duration;

use tauri::{AppHandle, Manager, Runtime, WebviewWindow};

pub const NAME: &str = "linux";
pub const DEFAULT_SHORTCUT: &str = "Ctrl+Alt+Space";

pub fn device_name() -> String {
    std::fs::read_to_string("/etc/hostname")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .or_else(|| std::env::var("HOSTNAME").ok())
        .unwrap_or_else(|| "Linux".into())
}

/// The launcher badge where the desktop supports it (Unity launcher API: Ubuntu's dock, Dash to
/// Dock, KDE's task manager).
pub fn set_badge<R: Runtime>(window: &WebviewWindow<R>, count: i64) {
    let _ = window.set_badge_count((count > 0).then_some(count));
}

/// How this copy of Taskeni was installed.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Package {
    AppImage,
    Flatpak,
    Snap,
    /// A .deb or .rpm (or a development build).
    System,
}

pub fn package() -> Package {
    static PACKAGE: OnceLock<Package> = OnceLock::new();
    *PACKAGE.get_or_init(|| {
        if std::env::var_os("FLATPAK_ID").is_some() || std::path::Path::new("/.flatpak-info").exists() {
            Package::Flatpak
        } else if std::env::var_os("SNAP").is_some() {
            Package::Snap
        } else if std::env::var_os("APPIMAGE").is_some() {
            Package::AppImage
        } else {
            Package::System
        }
    })
}

fn sandboxed() -> bool {
    matches!(package(), Package::Flatpak | Package::Snap)
}

fn wayland() -> bool {
    std::env::var_os("WAYLAND_DISPLAY").is_some_and(|d| !d.is_empty())
        || std::env::var("XDG_SESSION_TYPE").map(|t| t == "wayland").unwrap_or(false)
}

fn set_default_env(key: &str, value: &str) {
    if std::env::var_os(key).is_none() {
        std::env::set_var(key, value);
    }
}

/// WebKitGTK workarounds, before GTK and WebKit start. Each only applies where it's needed, and a
/// variable the person set themselves always wins. `TASKENI_WEBKIT_DEFAULTS=0` turns them all off.
pub fn before_build() {
    if std::env::var("TASKENI_WEBKIT_DEFAULTS").map(|v| v == "0").unwrap_or(false) {
        return;
    }
    let nvidia = std::path::Path::new("/proc/driver/nvidia/version").exists()
        || std::path::Path::new("/sys/module/nvidia_drm").exists();
    // No render node: a VM, a remote desktop or a broken driver. WebKit's DMA-BUF renderer then
    // shows a blank window.
    let render_node = std::fs::read_dir("/dev/dri")
        .map(|d| d.flatten().any(|e| e.file_name().to_string_lossy().starts_with("renderD")))
        .unwrap_or(false);
    if nvidia || !render_node {
        // NVIDIA's proprietary driver (and no GPU at all) give a white or blank window and
        // "AcceleratedSurfaceDMABuf was unable to construct a complete framebuffer".
        set_default_env("WEBKIT_DISABLE_DMABUF_RENDERER", "1");
    }
    if nvidia && wayland() {
        // NVIDIA on Wayland: "Error 71 (Protocol error)" crashes, fixed without a speed cost.
        set_default_env("__NV_DISABLE_EXPLICIT_SYNC", "1");
    }
}

/// Called from `Builder::setup`.
pub fn setup<R: Runtime>(app: &AppHandle<R>) {
    // An AppImage (or a development build) isn't installed, so it registers taskeni:// itself
    // (a .desktop file in ~/.local/share/applications pointing at this file). The .deb, .rpm,
    // Flatpak and Snap declare it in their .desktop file instead.
    if package() == Package::AppImage || (package() == Package::System && cfg!(debug_assertions)) {
        use tauri_plugin_deep_link::DeepLinkExt;
        if let Err(e) = app.deep_link().register_all() {
            eprintln!("taskeni: couldn't register taskeni:// links: {e}");
        }
    }
    let handle = app.clone();
    tauri::async_runtime::spawn(async move { portal::start_notifications(handle).await });
    if std::env::var_os("TASKENI_SMOKE_TEST").is_some() {
        start_smoke_test(app.clone());
    }
}

/// Whether the Tauri updater may check for and install updates. Flathub and the Snap Store update
/// those installs; the AppImage, .deb and .rpm update themselves (the .deb and .rpm through pkexec).
pub fn updater_allowed() -> bool {
    !sandboxed()
}

/// Whether closing the window may keep Taskeni running in the tray. The tray needs a
/// StatusNotifierItem host: KDE, Cinnamon, XFCE, MATE, Budgie and Ubuntu's GNOME have one; plain
/// GNOME (Fedora, Debian) only with the AppIndicator extension. Without a host the icon can't be
/// shown, so closing the window quits instead of leaving an app nobody can reach or quit. Checked
/// at each close, since the host can start after Taskeni.
pub fn keep_running_on_close() -> bool {
    tray_host_running().unwrap_or(true)
}

fn tray_host_running() -> Option<bool> {
    let bus = zbus::blocking::Connection::session().ok()?;
    let reply = bus
        .call_method(
            Some("org.freedesktop.DBus"),
            "/org/freedesktop/DBus",
            Some("org.freedesktop.DBus"),
            "NameHasOwner",
            &("org.kde.StatusNotifierWatcher",),
        )
        .ok()?;
    reply.body().deserialize::<bool>().ok()
}

/// Where the tray picture goes so the desktop's tray (outside the sandbox) can read it:
/// `$XDG_RUNTIME_DIR/tray-icon` (shared by the Flatpak's `--filesystem=xdg-run/tray-icon:create`;
/// a snap's runtime folder is readable by the user's session). `None` outside a sandbox.
pub fn tray_icon_dir() -> Option<PathBuf> {
    if !sandboxed() {
        return None;
    }
    let dir = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR")?).join("tray-icon");
    std::fs::create_dir_all(&dir).ok()?;
    Some(dir)
}

/// Shows a notification through the XDG notification portal and returns true; a click comes
/// back through [`crate::notify::clicked`] (opens its page, or runs its action). Returns false when
/// the portal isn't there (checked at launch by [`setup`]), and the notification plugin
/// (org.freedesktop.Notifications, no click handling on Linux) shows it instead.
///
/// The portal needs no sandbox permission, and outside a sandbox Taskeni registers its app id
/// with it first (xdg-desktop-portal 1.19+), so the notification carries Taskeni's name and icon.
pub fn notify<R: Runtime>(app: &AppHandle<R>, notice: &crate::notify::Notice) -> bool {
    if !portal::notifications_ready() {
        return false;
    }
    let (app, notice) = (app.clone(), notice.clone());
    tauri::async_runtime::spawn(async move {
        if let Err(e) = portal::notify(&app, &notice).await {
            eprintln!("taskeni: notification portal failed: {e}");
        }
    });
    true
}

/// Registers the global quick-add shortcut on Wayland through the GlobalShortcuts portal (GNOME 48+,
/// KDE Plasma 6), where X11 key grabs don't reach other apps; it calls [`crate::quick_add`]. The
/// desktop asks the person to confirm the shortcut the first time. `keys` is the core's shortcut
/// ("Ctrl+Alt+Space"). Returns false on X11 or without the portal, and the core uses
/// tauri-plugin-global-shortcut instead.
pub fn register_quick_add<R: Runtime>(app: &AppHandle<R>, keys: &str) -> bool {
    if !wayland() {
        return false;
    }
    let trigger = portal_trigger(keys);
    let app = app.clone();
    let (tx, rx) = std::sync::mpsc::channel();
    tauri::async_runtime::spawn(async move {
        if let Err(e) = portal::global_shortcut(app, &trigger, tx.clone()).await {
            eprintln!("taskeni: global shortcuts portal unavailable: {e}");
            let _ = tx.send(false);
        }
    });
    // The portal answers quickly when it exists; don't hold start-up for long.
    rx.recv_timeout(Duration::from_secs(3)).unwrap_or(false)
}

/// "CommandOrControl+Shift+Space" → "CTRL+SHIFT+space" (the XDG shortcuts format).
pub fn portal_trigger(accelerator: &str) -> String {
    accelerator
        .split('+')
        .map(|part| match part.trim().to_ascii_lowercase().as_str() {
            "commandorcontrol" | "cmdorctrl" | "cmdorcontrol" | "commandorctrl" | "control" | "ctrl" => "CTRL".into(),
            "shift" => "SHIFT".into(),
            "alt" | "option" | "altgr" => "ALT".into(),
            "super" | "meta" | "cmd" | "command" | "logo" => "LOGO".into(),
            "space" => "space".into(),
            "enter" | "return" => "Return".into(),
            key if key.len() == 1 => key.into(),
            _ => part.trim().to_string(),
        })
        .collect::<Vec<_>>()
        .join("+")
}

/// Messages from the page the core doesn't know. Returns true when handled here.
pub fn on_message<R: Runtime>(_app: &AppHandle<R>, msg: &serde_json::Value) -> bool {
    if msg.get("type").and_then(|t| t.as_str()) == Some("smoke") {
        eprintln!("taskeni-smoke: {msg}");
        return true;
    }
    false
}

/// TASKENI_SMOKE_TEST=1 (desktop/scripts/smoke-linux.sh, CI): every 4 s for 40 s, post the page's
/// title, address and whether a password field is showing through the real bridge, which
/// [`on_message`] prints as "taskeni-smoke: {…}".
fn start_smoke_test<R: Runtime>(app: AppHandle<R>) {
    const JS: &str = r#"(function(){try{window.__TAURI_INTERNALS__.invoke('taskeni_message',{msg:{type:'smoke',title:document.title,url:location.href,signIn:!!document.querySelector('input[type=password]'),native:window.TaskeniNative||null,display:(navigator.userAgent.match(/\((X11|Wayland)[^)]*\)/)||[''])[0]}});}catch(e){document.title='smoke-error '+e;}})();"#;
    std::thread::spawn(move || {
        eprintln!(
            "taskeni-smoke-env: package={:?} wayland={} dmabuf_off={}",
            package(),
            wayland(),
            std::env::var_os("WEBKIT_DISABLE_DMABUF_RENDERER").is_some()
        );
        for _ in 0..10 {
            std::thread::sleep(Duration::from_secs(4));
            for (_, window) in app.webview_windows() {
                let _ = window.eval(JS);
            }
        }
    });
}

mod portal {
    use ashpd::desktop::global_shortcuts::{GlobalShortcuts, NewShortcut};
    use ashpd::desktop::notification::{Notification, NotificationProxy, Priority};
    use futures_util::StreamExt;
    use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
    use std::sync::Mutex;
    use tauri::{AppHandle, Runtime};
    use tokio::sync::OnceCell;

    static READY: AtomicBool = AtomicBool::new(false);
    static NEXT_ID: AtomicU64 = AtomicU64::new(1);
    static PROXY: OnceCell<NotificationProxy> = OnceCell::const_new();
    /// Portal notification id → the page it opens and the action it runs.
    static CLICKS: Mutex<Vec<(String, Option<String>, Option<String>)>> = Mutex::new(Vec::new());

    pub fn notifications_ready() -> bool {
        READY.load(Ordering::SeqCst)
    }

    /// At launch: registers with the portal outside a sandbox, then listens for clicks.
    pub async fn start_notifications<R: Runtime>(app: AppHandle<R>) {
        if !super::sandboxed() {
            // Unsandboxed apps tell the portal who they are; older portals don't have this.
            if let Ok(id) = app.config().identifier.parse::<ashpd::AppID>() {
                if let Err(e) = ashpd::register_host_app(id).await {
                    eprintln!("taskeni: portal host registration: {e}");
                }
            }
        }
        let proxy: &NotificationProxy = match PROXY.get_or_try_init(NotificationProxy::new).await {
            Ok(p) => p,
            Err(e) => {
                eprintln!("taskeni: no notification portal ({e}); using org.freedesktop.Notifications");
                return;
            }
        };
        let mut actions = match proxy.receive_action_invoked().await {
            Ok(a) => a,
            Err(e) => {
                eprintln!("taskeni: notification portal: {e}");
                return;
            }
        };
        READY.store(true, Ordering::SeqCst);
        while let Some(action) = actions.next().await {
            let click = {
                let clicks = CLICKS.lock().unwrap();
                clicks.iter().find(|(id, _, _)| id == action.id()).map(|(_, p, a)| (p.clone(), a.clone()))
            };
            let (path, act) = click.unwrap_or_default();
            crate::notify::clicked(&app, path.as_deref(), act.as_deref());
        }
    }

    pub async fn notify<R: Runtime>(_app: &AppHandle<R>, notice: &crate::notify::Notice) -> ashpd::Result<()> {
        let Some(proxy) = PROXY.get() else { return Ok(()) };
        // The core's stable id ("update", an Inbox item id) replaces an earlier one of the same id.
        let id = if notice.id.is_empty() { format!("taskeni-{}", NEXT_ID.fetch_add(1, Ordering::SeqCst)) } else { notice.id.clone() };
        {
            let mut clicks = CLICKS.lock().unwrap();
            clicks.retain(|(i, _, _)| i != &id);
            clicks.push((id.clone(), notice.path.clone(), notice.action.clone()));
            let excess = clicks.len().saturating_sub(100);
            clicks.drain(..excess);
        }
        let mut n = Notification::new(&notice.title).priority(Priority::Normal).default_action("open");
        if !notice.body.is_empty() {
            n = n.body(notice.body.as_str());
        }
        proxy.add_notification(&id, n).await
    }

    pub async fn global_shortcut<R: Runtime>(
        app: AppHandle<R>,
        trigger: &str,
        ready: std::sync::mpsc::Sender<bool>,
    ) -> ashpd::Result<()> {
        let portal = GlobalShortcuts::new().await?;
        let session = portal.create_session(Default::default()).await?;
        let shortcut = NewShortcut::new("quick-add", "Quick add a task to Taskeni").preferred_trigger(trigger);
        portal.bind_shortcuts(&session, &[shortcut], None, Default::default()).await?.response()?;
        let _ = ready.send(true);
        let mut activated = portal.receive_activated().await?;
        while let Some(event) = activated.next().await {
            if event.shortcut_id() == "quick-add" {
                crate::quick_add(&app);
            }
        }
        drop(session);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::portal_trigger;

    #[test]
    fn accelerators_become_portal_triggers() {
        assert_eq!(portal_trigger("CommandOrControl+Shift+Space"), "CTRL+SHIFT+space");
        assert_eq!(portal_trigger("Alt+Super+T"), "ALT+LOGO+t");
        assert_eq!(portal_trigger("Ctrl+F1"), "CTRL+F1");
    }
}
