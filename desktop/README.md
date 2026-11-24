# Taskeni for Windows and Linux

A Tauri 2 shell around the web app (https://app.taskeni.app), shared by Windows (WebView2) and Linux
(WebKitGTK). The whole UI is the web app; the shell adds what a page can't do. Plan and bridge
contract: [docs/CROSS_PLATFORM.md](../docs/CROSS_PLATFORM.md).

| | |
| --- | --- |
| Product / identifier | Taskeni, `app.taskeni.Taskeni` (also the Flatpak id, Wayland app_id and .desktop name); binary `taskeni` (`Taskeni.exe` on Windows) |
| Version | the repository's `VERSION`, passed in at build time (`scripts/version.mjs`; `1.3.07` becomes SemVer `1.3.7`) |
| Bridge | `window.TaskeniNative` with `features: ['oauth']` (init script, app origin only), `__TAURI_INTERNALS__.invoke('taskeni_message', { msg })`, `taskeni-native` CustomEvents |
| Allowed to call the shell | `https://app.taskeni.app/*` (and `http://localhost:3100/*` for local work), the one command `taskeni_message` (`src-tauri/capabilities/taskeni-web.json`) |

## What the shell does

- **Window:** one window on the app; size and position remembered; closing it keeps the app in the tray.
- **Links:** app hosts stay in the window, everything else opens in the default browser.
- **Sign-in with Google/Apple:** opens in the browser (`/oauth/start`) and comes back through `taskeni://auth-callback`, then the window finishes the sign-in (as the Mac app does).
- **Tray:** Open, Quick Add Task, Stop Timer (while one runs), Boards, Check for Updates / Restart to Update, Quit.
- **Quick add:** global shortcut `Ctrl+Alt+Space` (`shortcut` in settings.json changes it), sends `newTask`.
- **Notifications:** while the app runs it polls the Inbox (`GET /api/v1/notifications`, device token from the page's `link` message) once a minute and shows new unread items; a click opens the task.
- **Badge:** the `badge` count as a taskbar overlay (Windows) or launcher count (Linux).
- **Deep links:** `taskeni://open?path=…`, `taskeni://task?key=TSK-42`, `taskeni://quick-add` (or `new-task`), `taskeni://auth-callback?…`, also as a command-line argument (`taskeni taskeni://new-task`); one instance only (a second launch hands its link over).
- **Updates:** Tauri updater, `<blob store>/{windows,linux}/latest.json`, signed with the key in `~/.tauri` (see HANDOFF §7). Checks a minute after launch and every 6 hours; installs only when the person clicks.

## Layout

```
src-tauri/src/lib.rs        app setup, window, shortcut, close-to-tray
src-tauri/src/bridge.rs     TaskeniNative, taskeni_message, events to the page
src-tauri/src/nav.rs        what loads in the window, OAuth hand-off
src-tauri/src/deeplink.rs   taskeni:// links
src-tauri/src/inbox.rs      notifications
src-tauri/src/tray.rs       tray icon and menu
src-tauri/src/updates.rs    updater
src-tauri/src/notify.rs     every notification (platform first, then the plugin) and clicks
src-tauri/src/platform/     windows.rs (Windows work), linux.rs (Linux work), other.rs (dev on a Mac);
                            the hooks each must provide are listed in platform/mod.rs
src-tauri/tauri.windows.conf.json, tauri.linux.conf.json   per-platform bundle settings (Windows / Linux work)
packaging/windows/          winget manifests
packaging/linux/            Linux packaging (Linux work)
scripts/release-windows.sh  publish a Windows build
```

## Work on it

```bash
cd desktop && npm ci
cd src-tauri && cargo test          # unit tests (any OS)
cd .. && npx tauri dev              # runs the shell against app.taskeni.app
TASKENI_APP_URL=http://localhost:3100 npx tauri dev   # against a local web app
```

Windows installers are built by `.github/workflows/desktop-windows.yml` on `windows-latest` (with a
smoke test); `scripts/release-windows.sh` publishes them.
