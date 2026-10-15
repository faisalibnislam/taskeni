# Taskeni for Mac, iPhone and iPad

Native shells around the Taskeni web app (https://app.taskeni.app), plus native features: a Mac
menu bar extra, an iOS Today list, quick add with the same natural-language syntax as the web app,
widgets, a Live Activity, Shortcuts/Siri/Spotlight, share extensions and notifications.
Swift 6 with strict concurrency, SwiftUI with AppKit/UIKit where needed. No third-party dependencies.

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
  macOS/Taskeni/           Mac app: WKWebView window, menu bar, Settings, hotkey, notifications
  macOS/TaskeniShare/      Mac share extension
  iOS/Taskeni/             iOS app: tabs Boards (web) · Today · Quick Add · Settings
  iOS/TaskeniShare/        iOS share extension
  iOS/TaskeniWidgets/      Due today (Home + Lock Screen), Quick add widget + Control, timer Live Activity
  iOS/Common/              intents shared by the app and widgets (open quick add, stop timer)
  scripts/                 make-icons.sh, render-icon.swift, notarize.sh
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

# iPhone / iPad app (Simulator)
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-iOS -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData build
xcrun simctl install booted build/DerivedData/Build/Products/Debug-iphonesimulator/Taskeni.app
xcrun simctl launch booted app.taskeni.ios            # add --demo-data --tab today for sample data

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
   ` TaskeniApp/1.0 (macOS)`, and `window.TaskeniNative` exists) and asks once to link this
   device. After **Allow**, it posts `{ type: "link", token, apiBase, workspaceId, workspaceName,
   userName }` to the `taskeni` message handler.
3. The app stores the token in the Keychain and refreshes its native screens and widgets.

"Link" buttons (Mac menu bar / Settings, iOS Boards banner / Settings) send the
`taskeni-native` event `{ type: "requestLink" }` to show the web app's prompt again.
**Unlink** in Settings calls `POST token/revoke` (and `devices/push/remove`), then forgets the token.
Signing out in the web app (`{ type: "unlinked" }`) does the same locally.

Fallback: Settings → *Advanced: paste a token* (Mac: disclosure in Account; iOS: tap the version
number five times) accepts a personal access token from Taskeni → Settings → API & AI agents.

The token is never written to UserDefaults, files or logs; the API client redacts it from its
descriptions. Bridge messages are accepted only from the main frame on the configured web app origin.

### Bridge contract (implemented in `TaskeniKit/Bridge/NativeBridge.swift`)

| Direction | Message |
| --- | --- |
| native → web (document start) | `window.TaskeniNative = { platform, version, deviceId, deviceName, linkedWorkspaceId }` |
| web → native | `link`, `unlinked`, `timer` (`started` with `taskKey, taskTitle, boardName, startedAt` ms / `stopped`), `badge` (`count`) |
| native → web | `window.dispatchEvent(new CustomEvent("taskeni-native", { detail: { type: "requestLink" } }))`, `{ type: "stopTimer", taskKey }` |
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

- **Main window**: the web app with a persistent website data store (sign-in survives restarts), a
  unified cream/ink title bar, Back/Forward/Reload (⌘[ ⌘] ⌘R), zoom, a standard Edit menu (undo,
  copy, paste work in web fields), ⌘F focuses the web app's search, Go menu (⇧⌘H/M/B/I).
  External links open in the default browser; downloads (CSV/JSON exports, attachments) go to
  ~/Downloads with a notification; file inputs use the open panel.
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

- **Boards**: the web app (persistent store, pull to refresh, safe areas, external links in
  SFSafariViewController, file uploads, downloads offered in the share sheet so they can be saved to
  Files). A banner offers linking when the device isn't linked yet.
- **Today**: my tasks due today and overdue (`GET tasks?mine=1&due=today`), swipe to complete or
  reopen, pull to refresh, tap to open in Boards. Badge on the tab.
- **Quick Add** (tab and sheet): natural-language line with chips, board picker. If the network is
  down, tasks go into a persistent **offline queue** shown under "Pending" and are sent when the
  connection returns (relative dates keep the day they were typed); refused items stay with the error
  until retried or removed.
- **Settings**: linked name/workspace, unlink, default board, push toggle, server, about.
- **Widgets**: Due today (small/medium, tap opens the task), Lock Screen counts (circular,
  rectangular, inline), Quick add (Home Screen button and a Control Center control).
- **Live Activity**: the web app's timer (`timer` messages) shows task key, title and an elapsed
  timer on the Lock Screen and in the Dynamic Island, with a **Stop** button.
- **Push**: registers for APNs and sends the token to `POST devices/push`. Taps open the payload's
  `path`; category `TASK` has **Mark done** (`PATCH tasks/<taskKey> {done:true}`). Badge from the
  payload or the web app's `badge` message.
- **Shortcuts / Siri / Spotlight**: Add Task (quick-add syntax, optional board/due/priority), Show
  Tasks Due Today, Open Task, Complete Task, with "Add a task in Taskeni"-style phrases.
- Dynamic Type, dark mode (cream ↔ #14130F), SF Symbols and VoiceOver labels/actions throughout.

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
| Distributing the Mac app | Developer ID signing + notarization (`scripts/notarize.sh`) |

### Notarizing the Mac app

```sh
# once: store credentials in the Keychain (prompts for an app-specific password)
xcrun notarytool store-credentials "taskeni-notary" --apple-id you@example.com --team-id ABCDE12345
# then
apple/scripts/notarize.sh            # archive → Developer ID export → notarize → staple → zip
```

The script reads credentials only from that keychain profile; nothing secret lives in the repo.

## Known limitations

- **Web Push inside the web view**: WKWebView doesn't run the web app's push service worker. The
  apps use native APNs (above) instead; until the server sends APNs, the Mac's morning summary is the
  only proactive notification, and everything else works without push.
- **Live Activity Stop while suspended**: the Stop button ends the Live Activity immediately and
  posts the `stopTimer` event to the web view. If iOS has suspended the web view, the event is sent
  again when the app next becomes active; nothing is PATCHed natively, so the web app's timer keeps
  running server-side until then.
- **Keychain prompts on the Mac in development**: ad-hoc signatures change on every build, so macOS
  may ask once per build to let Taskeni read its Keychain item. Choose "Always Allow".
- Repeat rules typed in quick add ("every monday") can't be sent through the REST API; the first
  occurrence becomes the due date and the UI says so.
- `@person` and `#label` are sent as names (the API has no member/label lists). If the server can't
  match one, the task is created again with those words left in the title, and the UI says why.
