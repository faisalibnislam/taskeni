# Taskeni for iPhone and iPad: native frame + web pages (plan)

Status: built on 2026-12-03 (all phases) and sent to TestFlight. See "What was built" at the end.
Model: Folevi's iOS rebuild (`folevi/docs/NATIVE_APP_PLAN.md`), adapted to Taskeni.

## Where we start

Taskeni has two iOS apps today (`apple/project.yml`):

- `Taskeni-iOSShell` (on TestFlight, build 721): one WKWebView showing app.taskeni.app, plus native
  sign-in sheets, widgets, push, App Intents, the share extension and the timer Live Activity. Every
  screen is the web app, which is why it doesn't feel like an iPhone app.
- `Taskeni-iOS` (`apple/iOSApp/`, about 21,600 lines): the all-native SwiftUI app, set aside on
  2026-11-24 because it drifted from the web and had no live sync (it polls over HTTP).

The hybrid keeps the good parts of each: native navigation and list screens that feel like iOS, with
the web app still doing all data work and drawing the heavy screens.

## Decisions (owner, 2026-12-03)

| Question | Decision |
| --- | --- |
| Native screens | The app frame (tab bar, navigation bars, iPad sidebar, sign-in, onboarding), the list screens (Home, My tasks, Inbox, Search, boards list) and Keni AI chat |
| Web screens | Boards in all five views, task detail, Settings, Team monitoring, Reports, Activity, Trash, import, and anything not listed above |
| Data | Through the web view, like Folevi: one JavaScript data layer (Convex live queries, the IndexedDB offline store and outbox); native screens ask it over a bridge. No native data layer |
| Web code | Bundled in the app (a static export served from inside the app), like Folevi; not loaded from app.taskeni.app |
| Old native app | Reuse its screens and design pieces where they fit, then delete `iOSApp/` and the shell target |
| iPad | The web app's own tablet layout (its sidebar, top bar, Home dashboard) in the bundled app; changed from a native sidebar on 2026-12-03 after the owner tried it |
| Mac | Out of scope; the Mac app stays the web-view app. Shared Swift code stays Mac-ready |
| Purchases | No prices, plan upgrades or buy links in the app; people upgrade on the web |
| Rollout | Phases, each one a TestFlight build the owner tries before the next |

## How it fits together

```
┌──────────────────────── Native (SwiftUI) ────────────────────────┐
│ Tab bar: Home · My tasks · Inbox · Search      iPad: sidebar      │
│ List screens  ── watch/query/command ──┐      Keni AI chat sheet  │
│ Board / task screens host the web view │                           │
└────────────────────────────────────────┼──────────────────────────┘
                                         ▼
┌──────────── One WKWebView per window (bundled web app) ───────────┐
│ Engine: Convex client, live queries, offline store and outbox     │
│ Page: board views, task detail, settings (drawn without web chrome)│
└───────────────────────────────────────────────────────────────────┘
```

### One web view, two jobs

As in Folevi (`PageViewHost.swift`), each window has one `WKWebView`:

1. **Engine.** It runs the web app's data layer. Native screens subscribe to lists and send commands
   through it. When no web screen is open it is parked behind the native screens, still attached to
   the window so WebKit doesn't throttle it.
2. **Page.** When you open a board or a task, that screen adopts the web view as its content, under a
   native navigation bar. The web app draws only the page (no sidebar, no top bar of its own).

One web view keeps memory low and avoids two Convex connections. Rejected, as Folevi did: a separate
hidden engine view, one web view per screen, and JavaScriptCore (no IndexedDB, fetch or WebCrypto).

### Bundled web app

- A static export of the app screens (`src/app/(app)`, which is already a client-only app: every
  route renders `AppEntry`) built by a new `npm run build:ios-web`, copied into the app.
- Served by a `WKURLSchemeHandler` at a fixed origin (for example `taskeni-app://app`). The origin
  must never change after release, because IndexedDB (the offline store and outbox) belongs to it.
  Folevi kept `capacitor://localhost` for the same reason.
- Faster first launch, works offline from the first run, and no code is downloaded (App Review 2.5.2).
- The cost: web changes reach iOS only with an app update, and old app versions keep running old web
  code against the live backend. See "Old clients" under Risks.

### Bridge

Two message channels, both accepted only from the main frame of the app's own origin:

1. **Engine protocol** (new). The contract lives in TypeScript (`src/app-view/engine/protocol.ts`) and
   Swift types are generated from it. Shared JSON fixtures are checked by both Vitest and Swift Testing.
   - Native → engine: `hello`, `watch` / `unwatch` (live list subscriptions that send diffs), `query`
     (one-off reads), `command` (create, complete, move and reassign tasks, mark read, and so on).
   - Engine → native: `reply`, `update` (diffs for a watch), and events: `engine.ready`,
     `sync.status`, `toast`, `navigate.request`, `page.ready`, `page.meta`, `gate.changed`.
   - Batched once per frame; large payloads go through the scheme handler instead of `postMessage`.
2. **Platform bridge** (exists). `TaskeniKit/Bridge/NativeBridge.swift` and `src/shared/nativeShell.ts`
   already carry timer, badge, link, Apple sign-in and navigation messages. Keep them.

### What the web app changes in "native frame" mode

A document-start script sets `<html data-native-frame>` and `window.TaskeniNative.frame = true`
(extending today's `window.TaskeniNative`). In that mode `AppEntry`:

- renders only the providers, the engine and the routed page (board views, task detail, settings);
- drops its sidebar, top bar, command palette and its own mobile navigation;
- sends toasts, upgrade gates and navigation to native as events instead of drawing them;
- hides prices, upgrade buttons and buy links (and strips purchase hints from server messages);
- takes safe-area and bar sizes from native as insets, so the two are never added together (Folevi
  had this bug).

### Navigation

- Native owns the back stack. Web history stays a single entry; WebKit's back gesture is off.
- Opening a board or task from a native list pushes a native screen that adopts the web view, with
  the iOS zoom transition. A touch-down on a row sends `page.prepare` so the page is ready on touch-up.
- A link inside a web page (for example, to another task) sends `navigate.request`. Native snapshots
  the current page as a still image, pushes a new screen and moves the web view there.
- External links open in `SFSafariViewController`, as today.
- Universal links and `taskeni://` URLs go through one Swift router that mirrors the web's routes,
  with shared route fixtures so the two can't drift.

### Sign-in

Native sign-in screens, reusing the old app's `SignIn` views and the shell's `OAuthSignIn` /
`AppleSignIn`. Credentials go to the engine (`command: auth.signIn`), so Convex Auth in the web app
keeps owning the session. Native screens never hold a Convex token. Widgets, intents and the share
extension keep their per-device REST token in the shared Keychain, as today.

### Native-only features (unchanged in kind)

Widgets, the Quick Add control, the timer Live Activity, push with actions, App Intents and Siri,
home-screen quick actions, and the share extension all stay native and keep using the REST API with
the device token. New: the engine can push a widget snapshot whenever its data changes, so widgets
stay fresh without a separate fetch.

## Reuse from the old native app

Lift these from `apple/iOSApp/` and `apple/Common/`, rewired from `AppState` and the HTTP client to the
engine:

- Design tokens and components (`Common/Design`, `iOSApp/Features/Components`)
- Row views and sections from Home, My tasks, Inbox, Search and the boards list
- Keni chat views (`iOSApp/Features/Keni`), with `KeniStore` / `KeniApplier` replaced by engine commands
- Sign-in views

Delete the rest once the hybrid reaches parity: the native board views, task detail, settings, team,
analytics and reports, `AppState`, the HTTP data layer the app used (`TaskeniKit/Convex` stays only if
extensions still need it) and the duplicated models (`BoardField` / `BoardViewField` and the rest).

## Phases

Each phase ends with a TestFlight build for the owner to try. TestFlight uploads still need the
owner's go-ahead each time.

### Phase 0: spike (go/no-go)

Prove the risky parts in a throwaway target before building anything else:

- The static export loads from the scheme handler, signs in (email, Google, Apple), connects to
  Convex and syncs live.
- The offline outbox survives being offline and an app relaunch.
- Content-process termination reloads the page and loses no edits.

If bundling fails on auth or Convex, fall back to loading app.taskeni.app (the shell's approach) and
keep the rest of the plan.

### Phase 1: native frame around the web app

- New target `Taskeni-iOS` replacing `Taskeni-iOSShell` (same bundle ID `app.taskeni.ios`, so it
  updates the TestFlight app in place).
- The bundled web app, the scheme handler, the engine protocol (`hello`, `engine.ready`,
  `navigate.request`, `toast`) and native-frame mode on the web.
- Native tab bar, navigation bars and sign-in. Every tab still shows a web page for now.
- All existing native integrations carried over from the shell.
- One-time migration: before the old shell's data is left behind, make sure its outbox is sent
  (the old origin was app.taskeni.app; the new one is the bundle's).

### Phase 2: native lists

- `watch` subscriptions with diffs for Home, My tasks, Inbox, Search and the boards list.
- Native list screens built from the reused rows, with swipe actions (complete, snooze, move) as
  engine commands.
- A launch snapshot, so the last lists draw instantly while the engine starts.
- Boards and tasks open as web pages inside native screens, with the zoom transition.

### Phase 3: Keni AI chat and iPad

- Native Keni chat sheet over engine commands, with Apply and one Undo, as on the web.
- iPad: sidebar (Home, My tasks, Inbox, boards) with the board or task in the main area; phone layout
  in narrow windows, Split View and Slide Over.

### Phase 4: clean-up and App Store

- Delete `iOSApp/`, the old shell target and their leftovers.
- App Review notes: the native features (answers 4.2), no downloaded code (2.5.2), no purchases
  (3.1.1), Sign in with Apple (4.8), account deletion in the app (5.1.1(v)).
- Submission to App Review happens only with the owner's go-ahead.

## Testing

Headless first, without taking over the owner's screen:

- Vitest: engine handlers and the protocol fixtures; native-frame rendering of `AppEntry`.
- Swift Testing: decoding the generated protocol types against the same fixtures, the router, the
  list diffing, and snapshot tests of the native list screens rendered off-screen.
- Playwright: the web app in native-frame mode against a fake host (as Folevi's
  `native-chrome.spec.ts`).
- Interactive UI tests (XCUITest) only in an isolated session or with the owner's permission.
- Before each TestFlight build: an upgrade test from the previous build that checks offline data and
  pending edits survive.

## Risks

- **Old clients.** Bundled web code means old app versions talk to the current Convex backend.
  Convex function changes must stay backward compatible, and the app needs a minimum-version check
  that asks people to update when that's impossible.
- **Auth at a new origin.** Convex Auth must work from the bundle's origin (tokens stored per origin,
  OAuth callbacks through `ASWebAuthenticationSession`). Phase 0 proves this.
- **Memory and process kills.** One web view per window; reload and resubscribe when WebKit kills the
  content process; edits are safe because the outbox writes to IndexedDB first.
- **Two navigations.** Native owns the stack; the web never navigates on its own in native-frame mode.
- **Scope creep.** Task detail and the board views stay web on purpose; going native there would
  bring back the drift that ended the old app.

## Open questions for later

- Which tabs exactly (Home, My tasks, Inbox, Search, plus a Boards tab or boards inside Home?).
- Whether Settings should get a native top level with web pages under it.
- Whether the Mac app adopts the engine bridge after iOS ships.

## What was built (2026-12-03)

All phases in one pass, on the existing `Taskeni-iOSShell` target (same bundle ID, so it updates the
TestFlight app in place):

- **Bundle**: `ios-web/` (entry, page router for /signin, /signup, /verify, /invite and the sample
  `/demo`, shims for `next/dynamic`, `next/navigation` and `@sentry/nextjs`) built by
  `vite.ios.config.mts`; served by `AppScheme` at `taskeni-app://app`. Checked in the simulator:
  secure context, WebCrypto, IndexedDB and localStorage all work at that origin.
- **Engine**: `src/app-view/features/nativeEngine.js` (watches: home, my, inbox, boards, search, keni;
  commands: go, openTask, toggleDone, markRead, archive, star, addTask, signOut, undo, keni.ask,
  keni.apply, keni.discard, keni.new) and `apple/iOS/Shell/Engine.swift`.
- **Native frame**: `AppFrame` (`TabView` with `.sidebarAdaptable`, sidebar by default on iPad with
  every board), `ListScreens` (Home, My Tasks, Inbox with tabs and swipe actions, Boards, Search,
  account menu), `KeniChat` (Keni AI and the New Task sheet), `WebScreen` (web pages under native bars),
  `WebPlacement` (the one web view).
- **Removed**: the old native app (`iOSApp/`, its tests and engine) and the `Taskeni-iOS` scheme.

Different from the plan:

- **Sign-in stays the web page** (full screen, before the native frame), not native screens: it
  already runs Google and Apple sign-in natively and covers two-step codes, resets and invites.
- **Native screens were written new** (smaller, on the engine's rows) rather than lifted from the old
  app, whose views were tied to its own data layer; the old app was then deleted.
- **Not done yet**: a launch snapshot (lists draw from the engine once the page is up, a second or
  two), widget snapshots pushed from the engine (widgets still fetch over REST), shared contract
  fixtures between Vitest and Swift (each side has its own tests), and moving pages between screens
  on in-page links (a link inside a web page stays in that screen).
- **Sign in again once**: the shell kept its session at app.taskeni.app; the bundled app has its own
  origin, so testers sign in once after updating, and edits made offline in the old build and never
  synced stay behind.

**iPad (owner, 2026-12-03, after trying build 831):** the native iPad layout (stretched lists and a
sidebar without the web's Reports, Team monitoring, Activities and Members) was dropped. iPad shows the
web app's own tablet layout in the bundled app (`ShellModel.usesNativeFrame` is iPhone only), with the
web's swipe back; billing stays read-only there (`BillingTab`, any `TaskeniNative` on iOS).
