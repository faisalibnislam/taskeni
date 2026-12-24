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

Web content always loads live from the web app, so a web deploy updates every app at once. Only
the shells go through stores and updaters.

**The URL every shell loads is `https://app.taskeni.app`** (start at `/home`; any app path works,
the client reads the path itself). `https://taskeni.app` is the marketing site: never load it in a
shell. Links to `taskeni.app/signin` and `/signup` redirect to the app host. In development the app
runs on `http://localhost:<port>` and the site on `http://taskeni.localhost:<port>`.

**App links:** `/.well-known/apple-app-site-association` and `/.well-known/assetlinks.json` are
served on both hosts (`src/app/.well-known/*`, contents in `src/site/appLinks.ts`). On
app.taskeni.app every path opens in the iOS app (`7K32QQ2FX8.app.taskeni.ios`) except `/oauth/*`,
`/connect`, `/f/*`, `/s/*` and `/api/*`; taskeni.app only shares passwords (`webcredentials`), so
marketing pages keep opening in the browser. Android's statement (App Links and password sharing)
lists Play's app-signing key and the upload key (`ANDROID_CERT_SHA256`).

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
  A password change or reset, "Sign out everywhere" (the person's or an admin's) and Revoke in
  Settings › API & agents revoke these tokens, which also ends the app's session and its push
  registration. The page sends the shell's `deviceId` with a password change, so the device it was
  made on stays linked.

The web side lives in `src/shared/nativeShell.ts` (`nativeShell()`, `nativeTransport()`,
`postNative()`, `shellFeature()`, unit-tested in `nativeShell.test.ts`), used by
`src/app-view/features/NativeBridge.jsx`, `MacShell.jsx` and `src/auth-view/AuthScreen.tsx`.
Shipped 2026-11-24.

### The contract, exactly

**Injected before any page script (document start, main frame only):**

```js
window.TaskeniNative = {
  platform: 'macos' | 'ios' | 'android' | 'windows' | 'linux',   // required for Tauri shells
  version: '1.3.07',              // the shell's own MAJOR.UPDATE.PATCH (shown in Settings when it differs from the web's)
  deviceId: 'A1B2C3D4-…',         // stable per install, /^[A-Za-z0-9-]{8,80}$/
  deviceName: 'Pixel 9',          // shown in Settings → API tokens ("Pixel 9 · Android app")
  linkedWorkspaceId: 'ws_…' | null, // the workspace the device token points at, so the page doesn't link again
  features: ['oauth', …],         // optional, see below
}
```

`features`: `oauth` (the shell runs Google/Apple sign-in in the system browser and takes the
`taskeni://auth-callback?path=…&code=…` deep link back; without it the sign-in page hides those
buttons inside a shell), `oauthRedirect` (that browser closes itself on the redirect, as Android
Custom Tabs and the iOS sheet do, so `/oauth/done` redirects at once instead of showing a page),
`appleNative` (iOS: sign in with Apple through the native sheet, plus `authError` messages).

**Transport, page → shell** (chosen by `platform`; a shell without a platform is taken by the
transport it offers, webkit = `ios`):

| Shell | Call |
| --- | --- |
| macos, ios | `window.webkit.messageHandlers.taskeni.postMessage(msg)` (the object) |
| android | `window.taskeniAndroid.postMessage(JSON.stringify(msg))` (a string; `addWebMessageListener` with origin rule `https://taskeni.app`, `https://app.taskeni.app`) |
| windows, linux | `window.__TAURI_INTERNALS__.invoke('taskeni_message', { msg })` (Tauri command `taskeni_message(msg: serde_json::Value)`) |

**Messages, page → shell** (every shell unless noted; shells ignore types they don't know):

| type | Fields | When |
| --- | --- | --- |
| `link` | `token` (device API token), `apiBase` (Convex site URL for the REST API, `…/api/v1`), `workspaceId`, `workspaceName`, `userName` | someone is signed in and the open workspace isn't `linkedWorkspaceId`; again when the workspace changes or on `requestLink` |
| `unlinked` | — | sign-out: drop the token, widgets, push registration |
| `timer` | `state: 'started'`, `taskKey`, `taskTitle`, `boardName`, `startedAt` (ms) | my timer starts (Live Activity, menu/tray timer, ongoing notification) |
| `timer` | `state: 'stopped'`, `taskKey` | it stops |
| `badge` | `count` | unread Inbox count changes (app icon badge) |
| `boards` | `workspaceId`, `boards: [{ id, name, color: '#RRGGBB', section }]` | desktop shells (macos, windows, linux): the sidebar's boards in order, `section` = `Starred`, a category name or `Boards` |
| `shell` | `version: 1` | macos: the page handles the inset title bar (MacShell) |
| `windowDrag`, `titlebarDoubleClick` | — | macos: mousedown / double click on an empty top area |
| `appleSignIn` | `nonce` (SHA-256 hex of the page's nonce) | ios with `appleNative`: show Apple's sheet |
| `authError` | `message` | ios with `appleNative`: a sign-in error to show natively |

**Events, shell → page:** `window.dispatchEvent(new CustomEvent('taskeni-native', { detail }))`.
A listener that acts sets `detail.handled = true`, so the shell can fall back (e.g. load the URL).

| detail.type | Fields | Effect |
| --- | --- | --- |
| `requestLink` | — | send `link` again |
| `navigate` | `path` (starts with `/`, not `//`) | route in-app (menus, Dock, tray, notifications, deep links, shortcuts) |
| `newTask` | — | open quick add (on the open board if any) |
| `toggleSidebar` | — | collapse or expand the sidebar |
| `stopTimer` | `taskKey` (optional) | stop my running timer and log the time |
| `appleCredential` | `identityToken`, `name` | ios: the Apple sheet's result |
| `appleCancelled` | — | ios: the sheet was closed |
| `fold` | `segments: [{ x, y, width, height }, …]` or `null` | the window's display segments in CSS px, when the web view has no Viewport Segments API (iPhone Duo, Android `FoldingFeature`); two side by side put the app in the left one and tasks in the right; `null` when flat or closed |
| `fullscreen` | `on` | macos: window entered/left full screen |
| `titlebar` | `inset`, `buttonsRight` | macos: title bar mode and the window buttons' right edge |

**Device link and push (REST, with the device token as `Authorization: Bearer`):**

- `devices.link` (Convex mutation, called by the page): `platform` is any of the five values.
- `POST /api/v1/devices/push` `{ provider: 'apns' | 'fcm' (default 'apns'), token, platform,
  bundleId, environment: 'sandbox' | 'production' }`. APNs tokens are hex; FCM registration
  tokens are stored as given, with the package name as `bundleId`.
- **Sending to Android (FCM), keyless:** `convex/pushNode.ts` posts the notification to the web
  app's relay `POST https://app.taskeni.app/api/push/fcm` (`src/app/api/push/fcm/route.ts`,
  logic in `src/server/fcm.ts`) with the shared secret `FCM_RELAY_SECRET`. The relay exchanges the
  production deployment's Vercel OIDC token at Google STS (pool `vercel` in GCP project `taskeni`,
  325676890594; only `…:environment:production` is trusted), impersonates
  `fcm-sender@taskeni.iam.gserviceaccount.com` for an FCM token (cached until 5 minutes before it
  expires) and sends through FCM v1 (`projects/taskeni`). Tokens FCM reports as unregistered are
  dropped. Messages are data-only (the app draws the notification): `data.title`, `data.body`,
  `data.path` (the app path to open), `data.badge`, plus `data.tag` and `data.taskKey`. Firebase App ID `1:325676890594:android:4292b6c593dd989b7621bb`.
- `POST /api/v1/devices/push/remove` `{ token }`, `POST /api/v1/token/revoke` (unlink).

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

How it's built (shipped 2026-11-24):

- `src/shared/layout.ts` holds the numbers (`COMPACT_MAX` 600, `EXPANDED_MIN` 1024), `sizeClass()`
  and the fold detection. The controller (`measure()`) sets `state.w`, `<html data-size>` and, when
  folded, `<html data-fold="h">` plus `--tk-seg-l-w`, `--tk-seg-r-x`, `--tk-seg-r-w`.
- Phone rules live in `src/styles/responsive.css` twice: under `@media (max-width: 599px)` and under
  `:root[data-size="compact"]` (a folded device is compact per segment while the window is wide).
- Folded open side by side, the shell takes the left segment, tasks dock in the right one (an
  "Open a task" placeholder otherwise), and dialogs, the palette, Keni and the tab bar stay left.
  Segments come from the shell's `fold` event or `window.viewport.segments`.
- Touch (`pointer: coarse`): fields at 16 px and at least 44 px tall; buttons, tabs and switches get
  an invisible 44 × 44 hit area (`::after`); menu, list and sidebar rows grow to 44 px instead.
  `hover: none` shows the actions that otherwise appear on hover (`data-tk-reveal`).
- Safe areas: `viewport-fit=cover`; `.tk-shell` pads with the insets; the tab bar, sheets and the
  phone task view add the bottom inset.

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

How it's built (shipped 2026-11-24):

- `public/sw.js` (v2) keeps the last good app page, the route's RSC payloads (Next 16 loads the
  page content with segment prefetches right after the HTML, so those are cached by exact `?_rsc`
  URL, plus the last one per segment for app paths not visited yet), every content-hashed chunk,
  the logo files and the Geist font. `/demo` never stands in for the app.
- `src/app-view/offline.js`: one IndexedDB store (`taskeni-offline`). `snap:<user>:<ws>` is the
  live data of each workspace opened (AppRoot saves it 2 s after it settles), `last` says which to
  open, `out:<user>:<seq>` holds unsent edit batches in order.
- AppRoot opens the saved copy when the browser says offline or nothing connects within 2.5 s while
  the session is still unconfirmed (Convex Auth stays "loading" offline, so it never redirects to
  sign-in). Live data replaces it in place; the controller keeps running.
- The controller writes every batch to the outbox before sending it with a `batchId`; the server
  (`convex/sync.ts` `apply`, table `syncBatches`, pruned after 30 days) skips a batch it already
  applied, so a resend after a reload can't undo a later edit. Started from the saved copy, nothing
  is sent until live data (a confirmed session) arrives. Batches left by an earlier visit go first.
- A batch the server refuses is removed with an error toast; signing out with edits waiting asks
  first, then clears that person's copy and outbox.
- Verified 2026-11-24 in a production build with the web server and the Convex backend both
  stopped: the app opened from IndexedDB with the offline banner, an edit was queued ("1 change will
  sync"), survived an offline reload, and stayed queued when the server came back with a rejected
  session. Sending on reconnect, ordering and de-duplication are covered by vitest
  (`controller.test.jsx`, `offline.test.js`, `convex/sync.test.ts`); a signed-in round trip on a
  real deployment is still to do.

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
