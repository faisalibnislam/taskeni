# Taskeni for Mac, iPhone and iPad

Native shells around the Taskeni web app (https://app.taskeni.app), plus native features: a Mac
menu bar extra, an iOS Today list, quick add with the same natural-language syntax as the web app,
widgets, a Live Activity, Shortcuts/Siri/Spotlight, share extensions and notifications.
Swift 6 with strict concurrency, SwiftUI with AppKit/UIKit where needed. Third-party packages:
Sparkle (Mac updates) and Sentry (crash reporting, off unless a DSN is set).

| Today | Quick add | Boards (web app) |
| --- | --- | --- |
| ![Today](docs/ios-today.png) | ![Quick add](docs/ios-quick-add.png) | ![Boards](docs/ios-boards.png) |

The Today and Quick add screenshots use the Debug-only `--demo-data` launch argument, which fills
the native screens with sample tasks without touching the network.

## Layout

```
apple/
  project.yml              XcodeGen spec → Taskeni.xcodeproj (schemes Taskeni-macOS, Taskeni-iOS)
  Config/Base.xcconfig     signing defaults that work without a paid account
  Config/Team.xcconfig.example
  TaskeniKit/              Swift package used by every target
    Sources/TaskeniKit/
      API/                 REST client + models (convex/rest.ts), friendly errors
      QuickAdd/            port of src/shared/quickAdd.ts, QuickAddService (create + retry)
      Config/              ServerConfig, Preferences (UserDefaults), TokenStore + DeviceIdentity (Keychain)
      Bridge/              web ↔ native contract (window.TaskeniNative, messages, events)
      Session/             TaskeniSession: server + token + linked account
      Queue/               OfflineQueue (pending quick-add tasks)
      Shared/              App Group storage, widget snapshot, push payload, Live Activity attributes
    Tests/TaskeniKitTests/ parser (every case from quickAdd.test.ts), API requests/errors, bridge, queue
  Shared/                  App Intents compiled into both apps (Add / Due today / Open / Complete task)
  macOSApp/                native Mac app (SwiftUI; docs/MAC_NATIVE.md): windows and tabs, sidebar, inspector,
                           menus, every screen, Settings, menu bar panel, quick-add bar, hotkey, notifications
  Common/                  engine and design system shared by the iPhone/iPad and Mac apps
  macOS/Taskeni/           Mac app's Info.plist, entitlements and resources
  macOS/TaskeniShare/      Mac share extension
  iOS/Taskeni/             iOS/iPadOS app: Home, task detail, Inbox, Search, Boards (web), Quick add, Settings
  iOS/TaskeniUITests/      end-to-end UI tests against the local backend
  iOS/TaskeniShare/        iOS share extension
  iOS/TaskeniWidgets/      Due today (Home + Lock Screen), Quick add widget + Control, timer Live Activity
  iOS/Common/              Theme + intents shared by the app, widgets and share extension
  scripts/                 install-mac.sh, release-mac.sh, make-icons.sh, render-icon.swift
```

## Build and test

Requires Xcode 26+ (built with Xcode 27) and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`). The generated `Taskeni.xcodeproj` is checked in; regenerate it after
editing `project.yml`.

```sh
cd apple
xcodegen                                    # only after changing project.yml

# Mac app (ad-hoc signed, "Sign to Run Locally")
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -configuration Debug \
  -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Debug/Taskeni.app

# Install on this Mac: Release build signed with your team, copied to /Applications/Taskeni.app
# (quits the running copy, replaces it, reopens it). Run it again for every new build. With a paid
# team (automatic signing) it creates provisioning profiles and registers this Mac as a device.
scripts/install-mac.sh

# iPhone / iPad app (Simulator)
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-iOS -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData build
xcrun simctl install booted build/DerivedData/Build/Products/Debug-iphonesimulator/Taskeni.app
xcrun simctl launch booted app.taskeni.ios            # add --demo-data for sample data (see below)

# Tests (TaskeniKit) — either:
(cd TaskeniKit && swift test)
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -derivedDataPath build/DerivedData test
```

Icons come from the Taskeni mark (`public/icons/icon.svg` / `icon-512.png`):
`scripts/make-icons.sh` regenerates both asset catalogs (macOS on Apple's icon grid, iOS full-bleed
and opaque) and a reference `build/Taskeni.icns`.

## Signing in: linking a device

The primary path is **linking from the web app** — nobody has to copy a token.

1. Open the app and sign in to Taskeni in the web view as usual.
2. The web app sees the native shell (user agent ends in ` TaskeniApp/1.0 (iOS)` or
   ` TaskeniApp/1.0 (macOS)`, and `window.TaskeniNative` exists) and links this device right away
   (signing in inside the app is the consent; the device shows in Settings → API and agents, where
   it can be disconnected). It posts `{ type: "link", token, apiBase, workspaceId, workspaceName,
   userName }` to the `taskeni` message handler.
3. The app stores the token in the Keychain and refreshes its native screens and widgets.

"Link" buttons (Mac menu bar / Settings, iOS Boards banner / Settings) send the
`taskeni-native` event `{ type: "requestLink" }` to show the web app's prompt again.
**Unlink** in Settings calls `POST token/revoke` (and `devices/push/remove`), then forgets the token.
Signing out in the web app (`{ type: "unlinked" }`) does the same locally.

Fallback: Settings → *Advanced: paste a token* (Mac: disclosure in Account; iOS: tap the version
number five times) accepts a personal access token from Taskeni → Settings → API and agents.

### Continue with Google

Google refuses sign-in inside web views, so the apps run it in a browser (`TaskeniKit/Bridge/OAuthHandoff.swift`).
The bootstrap payload says `features: ["oauth"]`; the web app's Google button then asks the backend
to send the browser to `/oauth/done?path=<page>` afterwards. When the web view navigates to the
backend's `/api/auth/signin/<provider>`, the app cancels it and opens `/oauth/start?u=<that URL>`
(app origin, so the system prompt names app.taskeni.app) in:

- **Mac**: the system sign-in sheet over the key window (`macOSApp/Features/SignIn`); the native Mac app has
  no web view;
- **iPhone/iPad**: the system sign-in sheet, ASWebAuthenticationSession with Safari's cookies
  (`iOS/Taskeni/Web/OAuthSignIn.swift`). Closing the sheet reloads the page.

`/oauth/done` opens `taskeni://auth-callback?path=…&code=…`; the app loads that page (same origin
only) with `?code=` into the web view that started it, which finishes with the verifier it kept, and
the device then links by itself. The iOS welcome screen's **Continue with Google** opens
`/signin?start=google`, which starts Google straight away.

### Continue with Apple

- **Mac** (and the website): the same browser hand-off as Google, through the Services ID
  `app.taskeni.signin` (return URL `https://intent-heron-742.convex.site/api/auth/callback/apple`).
  The backend signs Apple's client secret for each token request (`convex/lib/apple.ts`).
- **iPhone/iPad** (`features` includes `appleNative`): the page makes a one-time nonce and posts
  `{ type: "appleSignIn", nonce: <SHA-256 hex> }`; the app shows Apple's sheet
  (`iOS/Taskeni/Web/AppleSignIn.swift`, entitlement `com.apple.developer.applesignin`) and answers
  with the event `{ type: "appleCredential", identityToken, name }` or `{ type: "appleCancelled" }`.
  The page signs in with `apple-native`, which checks the token against Apple's keys, the bundle id
  and the nonce. Both ways use the same account (provider `apple`, Apple's `sub`).
- Backend env: `AUTH_APPLE_ID`, `AUTH_APPLE_TEAM_ID`, `AUTH_APPLE_KEY_ID`, `AUTH_APPLE_PRIVATE_KEY`
  (key body without the BEGIN/END lines), `AUTH_APPLE_BUNDLE_ID`.

The token is never written to UserDefaults, files or logs; the API client redacts it from its
descriptions. Bridge messages are accepted only from the main frame on the configured web app origin.

### Bridge contract (implemented in `TaskeniKit/Bridge/NativeBridge.swift`)

| Direction | Message |
| --- | --- |
| native → web (document start) | `window.TaskeniNative = { platform, version, deviceId, deviceName, linkedWorkspaceId }` |
| native → web (document start, Mac) | `<html data-shell="mac">` |
| web → native | `link`, `unlinked`, `timer` (`started` with `taskKey, taskTitle, boardName, startedAt` ms / `stopped`), `badge` (`count`) |
| web → native (Mac) | `boards` (`workspaceId, boards: [{ id, name }]`, when the list changes), `shell` (`version`: the page lays itself out around the window buttons, once per load), `windowDrag` / `titlebarDoubleClick` (mousedown / double click on an empty top area; accepted from any main-frame page, they only move or zoom the sender's window) |
| native → web | `window.dispatchEvent(new CustomEvent("taskeni-native", { detail: { type: "requestLink" } }))`, `{ type: "stopTimer", taskKey }` |
| native → web (Mac) | `{ type: "navigate", path }` (route in-app with `go`), `{ type: "newTask" }`, `{ type: "toggleSidebar" }`, `{ type: "fullscreen", on }`, `{ type: "titlebar", inset, buttonsRight }`. A listener that acts on one sets `detail.handled = true`; unhandled `navigate` falls back to loading the page, `newTask` to the menu bar quick add |
| REST | `POST devices/push` `{ platform, token, environment, bundleId }`, `POST devices/push/remove` `{ token }`, `POST token/revoke` |

## Servers

Settings → Server: **Production** (`https://app.taskeni.app`, API `https://intent-heron-742.convex.site`),
**Local dev** (`http://localhost:3100`, API `http://127.0.0.1:3213`) or **Custom**. The `apiBase`
the web app sends when linking wins for that web origin. Hidden Mac debug override:

```sh
defaults write app.taskeni.mac TaskeniAppURL http://localhost:3100
defaults write app.taskeni.mac TaskeniAPIURL http://127.0.0.1:3213
```

Tokens are stored per API host, so Production and Local dev keep separate tokens.

## Mac app

- **Windows**: the web app fills the window (no title bar text, no toolbar); the red/yellow/green
  buttons sit in the top-left of Taskeni's own sidebar card, level with the top bar (with the
  sidebar collapsed, in the gutter beside the top bar). Drag the window from the sidebar header,
  the empty parts of the top bar or the page gutter; double-clicking there zooms, minimises or
  does nothing, as System Settings › Desktop & Dock says (`AppleActionOnDoubleClick`). In full
  screen, and while a window shows a tab bar, the page gets a normal layout (with a tab bar the
  buttons and tabs sit in a title bar above it). Follows the Mac's light/dark appearance (the web
  app's "System" theme); the window and under-page colours match the page (#EEF0EE / #121514).
  How it works: `MainWindow/WindowButtons.swift` moves the standard buttons (re-applied on resize,
  key changes, full screen and title bar relayouts); the web app (`src/app-view/features/MacShell.jsx`,
  `src/styles/mac-shell.css`) leaves room for them and posts `windowDrag` from its drag zones on
  mousedown, and `TaskeniWebView` starts `performDrag(with:)` from the remembered mouse-down. Until
  the server's web app has said it supports this (`shell`), windows use a plain title bar.
- **Multiple windows and tabs**: New Window ⇧⌘N, New Tab ⌘T (native window tabs), and the web
  app's "Open in new tab" (`target=_blank` / `window.open` on the app's own origin) opens a tab.
  All windows share one sign-in (persistent website data store) and one bridge; menu actions,
  links, notifications and deep links go to the key (or front-most) window. Windows, tabs, frames
  and pages are saved as they change and reopened after Quit, a restart, or login (`WindowManager`;
  first launch is centred). Closing the last window keeps it alive in the background (Dock badge,
  menu bar timer) and brings it back as it was.
- **Menus**: File (New Task ⌘N opens the web app's new-task dialog, New Window, New Tab, Quick
  Add…, Open in Browser, Copy Link ⇧⌘C, Close ⌘W), Edit (⌘F focuses the web search), View (Board
  ⌘1, List ⌘2, Table ⌘3, Calendar ⌘4, Timeline ⌘5 on a board; Toggle Sidebar ⌃⌘S; Reload ⌘R; zoom;
  full screen ⌃⌘F), Go (Back ⌘[ / Forward ⌘], also two-finger swipe; Home ⇧⌘H, My Tasks ⇧⌘M,
  Notifications ⇧⌘I, Boards ⇧⌘B, Search, then every board in the workspace, the first nine on
  ⌥⌘1–9). Menu navigation routes inside the loaded web app rather than reloading the page.
- **Dock menu**: New Task, New Window, Due Today (each opens its task), Boards.
- **Web view**: external links open in the default browser; downloads (CSV/JSON exports,
  attachments) go to ~/Downloads with a notification; file inputs use the open panel; a standard
  Edit menu (undo, copy, paste work in web fields).
- **Menu bar**: the Taskeni mark (template image). Click or press **⌃⌥Space** (configurable, Carbon
  hot key, no Accessibility permission) for quick add with live chips and a board picker; Enter
  creates the task and shows its key (e.g. TSK-42) with a link that opens `/b/<board>/t/<task>`.
  Below it, **Due today** with checkboxes (`PATCH done`). While the web app's timer runs, the menu
  bar shows `TSK-12 0:12` with Stop. Right-click for a menu.
- **Settings**: account link/unlink and test connection, default board, launch at login
  (SMAppService), hotkey recorder, morning summary ("3 tasks due today", local notification at a
  chosen time while the app runs), server.
- **Dock badge** from the web app's `badge` message.
- **Share extension**: share a page or text → title field → task on the default board. Without an
  App Group it hands the task to the app via `taskeni://add?…` (the app creates it and notifies);
  with one it posts directly.

## iPhone and iPad app

Native screens over the app API (`convex/mobile.ts`, `/api/v1/home`, `/boards/:id`, `/people`,
`/notifications`, `/tasks/:id/detail`), with the web app embedded for boards and settings. iPhone uses
a tab bar (Home · Boards · Inbox · Search) with a quick-add bar above it; iPad uses a sidebar with
every board listed, and supports multiple windows (open a task in its own window).

- **Home**: greeting, overdue / today / next 7 days counts (tap to jump), my tasks grouped by when
  they're due, a glance at each board, and an in-context ask for notifications (never at launch).
  Swipe right to complete, left to move to tomorrow or next week; long-press for reschedule,
  priority, open board, copy link, share. Every change is optimistic with an Undo toast.
- **Task detail**: title, status, due date and time, priority, assignees, labels, description
  (Markdown), checklists, subtasks, blockers, files, comments with a composer, and history. Edits go
  straight to the API; the tab bar hides so the composer has room.
- **Inbox**: mentions, assignments, comments and reminders grouped by day, unread filter, mark all
  read, tap to open the task.
- **Search**: across every board as you type.
- **Boards**: each board in the embedded web app (Board, List, Table, Calendar, Timeline), with
  in-app navigation; links to tasks open the native task screen.
- **Quick add**: the natural-language line with live chips (dates, times, priority, labels from the
  chosen board, people from the workspace), a board picker, "add another", and the **offline queue**
  (tasks typed offline are sent when the connection returns; refused ones stay with the error).
- **Settings**: profile and plan, web settings (account, members, workspace, notifications,
  integrations) opened inside the app, default board, push toggle, help, sign out. Tap the version
  five times for server and token options.
- **Share extension**: shared links and text become a task, with a due date and board picker.
- **Widgets**: Due today (small, medium, large) with tick-to-complete, Lock Screen counts, Quick add
  (Home Screen button and Control Center control).
- **Live Activity**: the running timer on the Lock Screen and in the Dynamic Island, with Stop.
- **Push**: APNs; taps open the task, and **Mark done** works from the notification.
- **Shortcuts / Siri / Spotlight**: Add Task, Show Tasks Due Today, Open Task, Complete Task.
- Keyboard shortcuts on iPad (⌘N new task, ⌘1–3 sections, ⌘F search, ⌘R refresh), drag and drop,
  Dynamic Type, dark mode, VoiceOver labels and actions throughout.

### Debug launch options (Debug builds only)

| Option | Effect |
| --- | --- |
| `--demo-data [--section home\|inbox\|search\|boards\|settings\|task\|quickadd]` | Sample workspace, no server; for screenshots |
| `--server local` | Local dev servers (`localhost:3100` web, `127.0.0.1:3213` API) |
| `--token tk_…` | Link with a device token (as minted by `devices:link`), skipping sign-in |
| `--open /b/<board>[/t/<task>]` | Route as if that link was tapped |

### UI tests

`Taskeni-iOSUITests` runs real flows against the local backend (`npx convex dev`): open a task and
come back, the due-date sheet, quick add, swipe to complete, search, Inbox and Settings. It needs a
device token for a local account and skips without one:

```sh
TEST_RUNNER_TASKENI_TOKEN=tk_… xcodebuild test -project Taskeni.xcodeproj -scheme Taskeni-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build/DerivedData
```

Tests create their own tasks and mark them done afterwards.

## What needs a paid Apple Developer account

Everything above builds and runs without one (Mac ad-hoc signed, iOS in the Simulator). These need
a team — copy `Config/Team.xcconfig.example` to `Config/Team.xcconfig` and set `TASKENI_TEAM`; it
switches on the `*-Team.entitlements` files and the `TaskeniAppGroup` / `TaskeniKeychainGroup`
Info.plist values:

| Feature | Why |
| --- | --- |
| Push notifications (iOS and Mac) | `aps-environment` entitlement + APNs key on the server |
| Widgets showing live data, iOS share extension | App Group `group.app.taskeni` + Keychain group `$(AppIdentifierPrefix)app.taskeni.shared` so extensions can read the token. Without them widgets show "Open Taskeni to link", and the iOS share extension explains that sharing needs the App Group (iOS doesn't let share extensions open their app). |
| Mac share extension posting directly | Same groups; without them it hands the task to the app via `taskeni://add` |
| Installing on a real iPhone/iPad, TestFlight, App Store | Provisioning profiles |
| Distributing the Mac app | Developer ID signing + notarization (`scripts/release-mac.sh`) |

### Releasing the Mac app (taskeni.app/download)

The Mac app is distributed directly, not through the Mac App Store: Developer ID, hardened runtime,
notarized and stapled, in a signed, notarized disk image, with **Sparkle** updates.

```sh
apple/scripts/release-mac.sh --skip-notarize      # dry run: build, sign, image, appcast in build/release
apple/scripts/release-mac.sh --notes notes.md     # + notarize and staple the app and the image
apple/scripts/release-mac.sh --notes notes.md --publish   # + upload: it's live
```

- **Version**: `../VERSION` (MAJOR.UPDATE.PATCH, e.g. `1.2.00` or `1.10.100`; or `--version 1.2.00`), moved
  only by `node scripts/release.mjs patch|update|major`, which also sets `MARKETING_VERSION` here.
  Apple reads it as three integers (`1.2.02` as 1.2.2), which orders the same way. The build
  number is the commit count, so release from a committed tree. Sparkle compares build numbers.
- **Disk image**: `scripts/dmg/make-dmg.sh <Taskeni.app> <out.dmg>` makes the designed installer window in
  the site's branding: the Taskeni logo, the app and Applications on a white card with a stepped hop between
  them (like the mark), "Drag Taskeni to Applications" in Geist with the name over the mark's yellow, the
  footer "© <year> Space Cherries LLC · taskeni.app", and the app icon as the volume icon. `render.swift` draws
  the art (fonts/Geist.woff2 is OFL), `settings.py` is the dmgbuild layout (window 640×520, icons at (180,180)
  and (460,180); keep both files in step). dmgbuild lives in a private venv in
  `~/Library/Caches/macloving-release/dmgbuild-venv` and needs no Finder scripting.
- **Notarization**: keychain profile `airly-notary` (override with `NOTARY_PROFILE`).
- **Sparkle**: the EdDSA private key is "taskeni" in the login Keychain (`generate_keys --account
  taskeni`; back it up with `-x <file>`, losing it means installed copies can't be updated); the
  public key is `SUPublicEDKey` in `project.yml`. Feed: `https://taskeni.app/mac/appcast.xml`.
- **Hosting**: Vercel Blob store `taskeni-downloads` (public): `mac/Taskeni-<version>-<build>.dmg`,
  `mac/appcast.xml`, `mac/latest.json`. The site serves `/download` (page), `/download/mac` (the
  newest image) and `/mac/appcast.xml` from them (`src/site/macRelease.ts`), so a release needs no
  deploy.
- **Push**: the exported app must carry `aps-environment = production` (the script checks); the app
  reads its own entitlement to register the right APNs environment.

## Crash reporting (Sentry)

The iPhone/iPad shell (`Taskeni-iOSShell`) and the Mac app (`Taskeni-macOS`) link
[sentry-cocoa](https://github.com/getsentry/sentry-cocoa) (`project.yml` → `packages`). The code is
`CrashReporting/CrashReporter.swift`; it starts first thing at launch (`macOS/Taskeni/main.swift`,
`TaskeniShellApp.init`). The extensions and the native `Taskeni-iOS` app don't use it.

**Setting the DSN.** The build setting `SENTRY_DSN` becomes the Info.plist key `SentryDSN`. It is
empty in `Config/Base.xcconfig`, and **empty means Sentry never starts and nothing is sent**. Set it
only in the git-ignored `Config/Team.xcconfig` (never in a committed file). xcconfig treats `//` as a
comment, so write the scheme as `https:/$()/`:

```
SENTRY_DSN = https:/$()/<public key>@o<org>.ingest.sentry.io/<project id>
```

Then rebuild (Release builds by `scripts/release-mac.sh` and `scripts/testflight-ios.sh` pick it up
from the same file). A malformed value is treated as empty.

**Readable crash reports (debug symbols).** Both release scripts run `scripts/sentry-dsyms.sh` right
after archiving, which uploads the archive's dSYMs to `taskeni-mac` or `taskeni-ios` with
`sentry-cli`. It needs a Sentry auth token on this Mac: run `sentry-cli login` once (it saves the
token in `~/.sentryclirc`), or export `SENTRY_AUTH_TOKEN`. Without a token the release still
succeeds with a warning, and that build's crashes show addresses instead of code. Set
`SENTRY_DSYMS_REQUIRED=1` to make a missing token or a failed upload stop the release.

**What is sent:** crashes (including uncaught NSExceptions on the Mac), app hangs (2 s on the main
thread), and SDK breadcrumbs (app lifecycle, system events, taps and screen names, network calls
without query strings or fragments). Each event carries `environment` (`debug` or `release`),
`release` (`<bundle id>@<version>+<build>`), device model and OS, Sentry's anonymous install id, and
the tag `workspaceId` while a workspace is linked.

**What is not sent:** default PII is off (`sendDefaultPii = false`), and `beforeSend` also drops
email, username, name, IP address, the device name and server name. No user id is set: the web
app's `link` bridge message doesn't carry the internal user id. No session replay, screenshots or
view hierarchy, no performance tracing (`tracesSampleRate = 0`), no failed-request capture, and no
web content (the WKWebView's pages and JavaScript aren't instrumented). Query strings and fragments
are stripped from every URL in breadcrumbs and events (they can carry tokens). In the Sentry project
settings, also turn on **Prevent Storing of IP Addresses**, since the server can see the sender's
address.

**dSYMs.** Crash stacks need the dSYMs to be symbolicated. Upload them after each release archive with
[`sentry-cli debug-files upload`](https://docs.sentry.io/cli/dif/) (needs a Sentry auth token in the
environment, never in the repo), pointing it at the archive's `dSYMs` folder, or upload them by hand
in Sentry. This isn't wired into the release scripts.

**Checks:** `MacTests/CrashReporterTests.swift` covers the empty-DSN path (no start) and the scrubbing.

## Known limitations

- **Web Push inside the web view**: WKWebView doesn't run the web app's push service worker. The
  apps use native APNs (above) instead; until the server sends APNs, the Mac's morning summary is the
  only proactive notification, and everything else works without push.
- **Live Activity Stop while suspended**: the Stop button ends the Live Activity immediately and
  posts the `stopTimer` event to the web view. If iOS has suspended the web view, the event is sent
  again when the app next becomes active; nothing is PATCHed natively, so the web app's timer keeps
  running server-side until then.
- **Keychain prompts on the Mac in development**: ad-hoc signatures change on every build, so macOS
  may ask once per build to let Taskeni read its Keychain item. Sign with a team instead (a free
  personal team works: `Config/Team.xcconfig` with `TASKENI_TEAM`, `TASKENI_SIGN_STYLE = Manual`,
  `TASKENI_SIGN_IDENTITY = Apple Development` and an empty `TASKENI_ENTITLEMENTS_SUFFIX`): the
  signature then stays the same across builds, so "Always Allow" sticks. Personal teams can't use
  push or App Groups, so those stay off. Gatekeeper's `spctl` rejects Development-signed apps; that's
  expected for builds made on this Mac, which run normally.
- Repeat rules typed in quick add ("every monday") can't be sent through the REST API; the first
  occurrence becomes the due date and the UI says so.
- `@person` and `#label` are sent as names, and the server matches them to members and the board's
  labels. If it can't match one, the task is created again with those words left in the title, and
  the UI says why.
