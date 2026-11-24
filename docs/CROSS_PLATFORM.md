# One codebase, thin shells everywhere

Decided by the owner on 2026-11-24. This replaces the native rebuilds (docs/IOS_REBUILD.md,
docs/ANDROID_NATIVE.md, docs/MAC_NATIVE.md) as the plan for every platform.

## Why

The native iPhone/iPad, Mac and Android apps drifted apart from each other and from the web app.
The owner likes the web-view Mac app (small, smooth, low on memory), so every platform now gets
the same kind of app: **the Next.js web app (taskeni.app, Convex backend) is the only UI**, and
each platform wraps it in a thin native shell built on the system web view. A shell adds only
what a web page can't do on that platform: sign-in hand-off, push, widgets, share, shortcuts,
menus, updates.

## Platforms

| Platform | Shell | Web view | Distribution | Updates |
| --- | --- | --- | --- | --- |
| Web | none | browser | taskeni.app | live |
| Mac | Swift, `apple/macOS/Taskeni` (exists, keep) | WKWebView | notarized DMG + Sparkle; Mac App Store later | Sparkle |
| iPhone, iPad, iPhone Duo | Swift, sibling of the Mac shell in `apple/project.yml` | WKWebView | TestFlight, App Store (`app.taskeni.ios`) | App Store |
| Android phones, tablets, foldables | Kotlin, hand-built | Android System WebView | Play (`app.taskeni.android`) | Play |
| Windows | Tauri 2 | WebView2 | NSIS `.exe` and `.msi` (unsigned for now), winget manifest | Tauri updater |
| Linux | Tauri 2 | WebKitGTK | AppImage, `.deb`, `.rpm`, Flatpak (Flathub), Snap | Tauri updater (AppImage), the stores otherwise |

Web content always loads live from taskeni.app, so a web deploy updates every app at once. Only
the shells go through stores and updaters.

## The bridge (one contract for every shell)

Today's contract lives in `src/app-view/features/NativeBridge.jsx` (read its header comment) and
`src/app-view/features/MacShell.jsx`. Every shell implements the same contract:

- **Shell → page, on load:** inject `window.TaskeniNative = { platform, version, deviceId,
  deviceName, linkedWorkspaceId }` before any page script runs. `platform` is one of `macos`,
  `ios`, `android`, `windows`, `linux`.
- **Page → shell:** messages are plain JSON objects (`link`, `unlinked`, `timer`, `badge`,
  `boards`, `shell`, …). The page calls one function, `postNative(msg)`, which picks the
  transport:
  - Apple: `window.webkit.messageHandlers.taskeni.postMessage(msg)`
  - Android: a `WebViewCompat.addWebMessageListener` object named `taskeniAndroid`
    (`window.taskeniAndroid.postMessage(JSON.stringify(msg))`)
  - Tauri: `window.__TAURI_INTERNALS__.invoke('taskeni_message', { msg })`
- **Shell → page, later:** dispatch `new CustomEvent('taskeni-native', { detail })` on `window`
  (`requestLink`, `navigate`, `newTask`, `stopTimer`, `toggleSidebar`, …).
- **Device link:** `convex/devices.ts` `link` mints a per-device token so widgets, share
  extensions and shortcuts can call the REST API without the web view. Its `platform` accepts
  every value above.

The web session generalizes `nativeShell()` / `postNative()` and `devices.link` first, so the
shells can rely on it.

## Layout: one responsive web app

Breakpoints follow window width, never the device:

- **Compact, under 600 px:** phones, iPhone Duo closed or one screen, Android phones. Bottom tab
  bar, full-screen sheets, 44 pt touch targets.
- **Medium, 600 to 1023 px:** iPad portrait and split view, iPhone Duo open, foldables open,
  small desktop windows. Collapsible sidebar, two panes where it helps.
- **Expanded, 1024 px and up:** iPad landscape, desktops. Today's layout.

Rules: `viewport-fit=cover` with `env(safe-area-inset-*)`; no content under a hinge (the CSS
viewport segments API, `env(viewport-segment-*)`, puts the two panes on either side of the fold);
inputs at 16 px or larger so iOS doesn't zoom; hover-only affordances get a touch equivalent;
`prefers-reduced-motion`, `prefers-contrast` and dark mode respected. The type scale is
docs/TYPE_SCALE.md.

## Offline: read and edit

`public/sw.js`, `public/offline.html`, `src/app-view/saveQueue.js`, `src/app-view/sync.js` and
`ConnectionBanner.jsx` already exist. The target:

- The app shell and assets are cached by the service worker, so the app opens with no network.
- The last state of each workspace the person opened is kept in IndexedDB and shown at once.
- Edits made offline are queued (persisted, survive a reload) and replayed in order when the
  connection returns; the banner says how many are waiting.
- Conflicts: last write wins per field, as today; nothing queued is dropped silently.

WKWebView, Android WebView, WebView2 and WebKitGTK all support service workers for an https
origin; each shell must keep the site's storage persistent (no ephemeral data stores).

## What each shell adds

- **Mac (keep):** menu bar, Dock menu, quick-add hot key, notifications, Sparkle. No change
  beyond following the bridge.
- **iPhone, iPad, Duo:** widgets and the Live Activity (the timer), push (APNs, already sent by
  the server), the share extension, Shortcuts and Siri (App Intents), sign in with Apple and
  OAuth hand-off. An earlier iOS web-view shell is in git history
  (`git log -- apple/iOS/Taskeni/Web`, last present before 3fb0490): reuse what still fits.
- **Android:** push through FCM (needs a Firebase project, which the owner creates when asked,
  and a server change so Convex sends FCM as well as APNs), Glance home-screen widgets, a share
  target, app shortcuts, predictive back, edge to edge.
- **Windows and Linux:** tray icon with quick add, a global quick-add shortcut, native
  notifications while the app runs, deep links (`taskeni://`), single instance, the Tauri
  updater (its signing key is kept outside the repo; see HANDOFF).

## Replacing the native apps

Today's native iPhone/iPad app (`apple/iOSApp`, `apple/Common`) and native Android app
(`android/app`) keep shipping until the shell on that platform reaches parity: every screen
reachable, sign-in, offline, push, widgets, share, shortcuts. Then the shell ships under the
same IDs (`app.taskeni.ios`, `app.taskeni.android`) with a higher build number, and the native
code is removed from main (it stays in git history and on its branches).

## Releases and deploys

- **Web:** push to main when lint, typecheck, tests and the build pass. Pushing main deploys
  taskeni.app and the Convex backend.
- **Test channels, automatic:** when a shell passes its tests it goes to TestFlight, Play
  internal testing, or the taskeni.app/download page and updaters, without asking.
- **Waits for the owner:** App Store review submissions, Play production, Flathub, Snap Store
  and winget submissions (we prepare manifests and listings; the owner submits), the Firebase
  project.
- The version changes only through `node scripts/release.mjs`, and only when the owner asks.

## Working on it

- Code graph of main: `graphify query "<question>" --graph "<repo>/.claude/worktrees/graph-main/graphify-out/graph.json"`
  (refresh with `graphify update .` inside that worktree after `git checkout --detach origin/main`).
  Query it before reading files.
- Sessions own separate folders so they never edit the same files: web (`src/`, `convex/`,
  `public/`), iOS shell (`apple/`, except `apple/macOS`), Android shell (`android/`), desktop
  (`desktop/`, new). Download-page changes for new platforms go through the web session.
