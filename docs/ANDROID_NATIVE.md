# Taskeni for Android: research and plan

A completely native Android app for phones, foldables, tablets and Chromebooks, at parity with the
native iPhone/iPad app (`docs/IOS_REBUILD.md`), on the same backend with no server changes unless the
owner approves one.

Branch `claude/android-native-app-17a807`. Started 2026-11-23.

Companion files:
- `docs/android/research.md`: the full research, with a source URL for every version (checked
  2026-11-23 against Google Maven, Maven Central and developer.android.com).
- `docs/android/api-contract.md`: everything the app must say to the backend (REST, Convex calls,
  sign-in, push, offline), taken from the iOS app and the Convex code.

## 1. Where Android is today (November 2026)

| | Current |
| --- | --- |
| Latest Android | **Android 17, API 37** (16 Jun 2026); 37.1 and 37.2 minor SDKs exist |
| Google Play target | API 36 or higher for new apps and updates (since 31 Aug 2026). API 37 deadline not announced |
| 16 KB memory pages | Required for apps targeting 35+; updates without it are blocked from 1 Feb 2027. Only matters for native `.so` code |
| Large screens | Apps targeting 36+ can't lock orientation or resizability on screens ≥ 600dp; targeting 37 removes the opt-out |
| Edge-to-edge, predictive back | Mandatory for apps targeting 36 |
| Window size classes | Compact < 600, Medium < 840, Expanded < 1200, **Large < 1600, Extra-large ≥ 1600 dp** (desktop windows, external displays) |
| Desktop windowing | Freely resizable windows on tablets and connected displays; ChromeOS always resizable |
| Material | Material 3 1.5.0 ships **Material 3 Expressive** as stable: button groups, split/toggle buttons, floating toolbars, flexible app bars, wavy progress, expressive menus, list items, motion scheme. LoadingIndicator and shape morphing are still experimental |
| Timer on the lock screen | **Live Updates** (Android 16+): a promoted ongoing notification with a status-bar chip that counts up. The Android version of the iOS Live Activity |

### Toolchain and libraries (latest stable, verified)

| Area | Choice | Version |
| --- | --- | --- |
| Language | Kotlin (K2), coroutines, Flow | 2.4.21; coroutines 1.11.0 |
| Build | AGP (built-in Kotlin, no `kotlin-android` plugin), Gradle, JDK | 9.5.2, 9.9.2, 17 |
| UI | Jetpack Compose (BOM), Material 3 | BOM 2026.11.01 (UI 1.13.0, M3 1.5.0) |
| Adaptive | material3-adaptive (`adaptive-layout`, `adaptive-navigation3`), navigation suite | 1.3.0, 1.5.0 |
| Navigation | **Navigation 3** (`NavDisplay`, our own back stack, scene strategies for list-detail) | 1.2.2 |
| Architecture | ViewModel + `StateFlow` (UDF), Lifecycle | 2.11.1 |
| DI | Hilt (Google's recommendation) + `hilt-lifecycle-viewmodel-compose` | 2.60.1, 1.4.0 |
| Offline store | **Room 3** (KSP, coroutines-only) for tasks/boards/inbox; DataStore for preferences | 3.0.3, 1.3.0 |
| Background | WorkManager (sync, offline queue, widget refresh) | 2.12.0 |
| Network | OkHttp 5 + kotlinx.serialization (two small typed clients: REST and Convex HTTP) | 5.5.1, 1.13.0 |
| Live data (optional) | Convex Android client (WebSocket subscriptions; Rust core, 16 KB-ready) | 0.7.0 |
| Images | Coil 3 | 3.6.3 |
| Widgets | Glance + glance-material3 | 1.2.0 |
| Auth | Custom Tabs (browser OAuth), optional Credential Manager | 1.6.0 |
| Push | FCM (Firebase BoM) — needs server work, see §5 | 35.2.0 |
| Performance | Baseline + Startup Profiles, Macrobenchmark, ProfileInstaller, R8 full optimization | 1.5.0, 1.4.1 |
| Tests | JUnit, Compose UI tests, Robolectric (SDK 37), Roborazzi screenshots | 4.18.1, 1.79.0 |

Why these and not the alternatives: Navigation 3 is the Compose-first navigation Google calls
production-ready, and its `ListDetailSceneStrategy` gives phone/tablet/Chromebook two-pane layouts
for free; Room 3 is the version new apps should start on; Hilt is the Jetpack-recommended DI;
OkHttp + kotlinx.serialization keeps the network layer tiny (two transports, about 60 endpoints)
without Retrofit's reflection; Roborazzi gives fast JVM screenshots of every screen at several
window sizes, in addition to emulator screenshots.

## 2. What the backend gives Android (no server changes)

Full detail in `docs/android/api-contract.md`. In short:

- **Two transports, as on iOS:** REST `https://intent-heron-742.convex.site/api/v1/*` with a device
  token `tk_…`, and Convex function calls (`/api/query|mutation|action`) with a short-lived JWT
  traded for the device token. `sync:apply` (the single write path) handles board admin, list order,
  the timer, profile and settings.
- **Sign-in works unchanged:** email + password (with 2FA codes and password reset) and Google or
  Apple through the browser (a Custom Tab returning to `taskeni://auth-callback`). Native Apple
  sign-in is iOS-only; native Google one-tap would need a server change.
- **Gaps that need the owner's OK for a server change:**
  1. **Push** is APNs + Web Push only. FCM needs a device table, a route that accepts FCM tokens and
     an FCM sender beside the APNs one (about a day of server work, plus a Firebase project).
  2. **`devices:link`** accepts only `ios`/`macos`. Android can send `ios` (the device then shows as
     "· iPhone/iPad app" in Settings › API tokens) until a one-line server change adds `android`.
  3. **Native Google one-tap** (Credential Manager) needs a server provider that accepts Google ID
     tokens.
- **Live updates:** iOS polls. Android can poll the same way (open board every 20–60 s, everything
  on foreground) or subscribe through the Convex Android client with no server change.

## 3. Architecture

```
android/
  settings.gradle.kts, gradle/libs.versions.toml, build-logic/ (convention plugins)
  app/                    Activity, Application, NavDisplay, adaptive shell, deep links
  core/model              Plain Kotlin models (TaskSummary, Board, InboxItem, …)
  core/network            RestClient (OkHttp, tk_ token), ConvexClient (JWT session), errors, rate-limit
  core/database           Room 3: tasks, boards, lists, inbox, home snapshots, offline queue
  core/data               Repositories: offline-first, Flow out, optimistic writes, sync workers
  core/designsystem       TaskeniTheme (palette, type, shapes, motion), Lucide icons, components
  core/domain             Quick-add parser, due-text, recurrence, Keni applier (ports of the iOS engine)
  feature/signin, home, mytasks, inbox, boards, board, task, quickadd, search, settings,
          keni, team, reports, activity, analytics
  widget/                 Glance widgets (Due today, Due counts, Quick add)
  benchmark/              Macrobenchmark + Baseline Profile generator
```

- **Unidirectional data flow:** each screen has a ViewModel exposing one immutable `UiState`
  (`StateFlow`), events in, state out. Composables are stateless below the screen root.
- **Offline-first:** Room is the source of truth; screens read Flows from it. Network refreshes
  write into Room. Writes are optimistic (Room first), sent at once, queued in Room when offline and
  flushed by WorkManager with the same idempotency keys as iOS (`client_key`), rolled back with a
  snackbar on a hard failure. This goes further than iOS, which queues only quick-add creates.
- **Sync:** refresh on foreground and reconnect (throttled to 30 s), the open board on a 20/40/60 s
  back-off as iOS, pull-to-refresh, and periodic WorkManager sync for widgets.
- **Session:** device token and Convex refresh token encrypted with an Android Keystore key in
  DataStore; JWT renewed 60 s before expiry; `devices:confirmDeviceSession` after each device sign-in.
- **Ports from iOS (pure logic, unit-tested against the same cases):** quick-add parser, due text
  and relative dates, inbox grouping, board sort/calendar/timeline math, Keni applier.

## 4. Design

Proposed (owner to confirm, §7): **Material 3 Expressive with Taskeni's colours**, the same rule as
iOS ("our colours, the platform's everything else").

- **Colour:** the sage palette (light, dark, high contrast) mapped onto an M3 `ColorScheme`
  (`primary` = ink, `tertiary` = terracotta highlight, surfaces from the sage greys, status colours
  as on iOS). Dynamic colour off by default so the brand holds.
- **Type:** Roboto Flex / system for UI with M3's type scale; Geist for big titles, task names and
  numbers, as on iOS. Scales with font size up to 200%.
- **Icons:** Lucide (the web/iOS set, as vector drawables) in content and navigation.
- **Shape and motion:** M3 Expressive shapes, the expressive motion scheme (spring-based), reduced
  with "Remove animations".
- **Navigation by window size:** phone → navigation bar (Home, My Tasks, Inbox, Boards, Search);
  medium (foldable, small tablet) → navigation rail; expanded and wider (tablet, Chromebook,
  desktop window) → expanded rail with Boards and Workspace sections, and list-detail panes
  (Inbox › task, My Tasks › task, Boards › board › task).
- **Big screens and input:** keyboard shortcuts (with the system shortcuts helper), hover states,
  right-click = long-press menu, drag and drop of cards between columns and from other apps,
  resizable windows without restarts.
- **Accessibility:** TalkBack labels and custom actions for every swipe, 48dp targets, font scale to
  200%, contrast checked against the palette.

## 5. Notifications, widgets, system

- **Push:** FCM (after the server change) with the same payload as APNs; channels per kind
  (mentions, assignments, reminders, digest); a "Mark done" action. Until then, or if declined:
  WorkManager checks the Inbox every 15 min and posts local notifications.
- **Timer:** a Live Update (promoted ongoing notification with a counting chip) and a Stop action.
- **Widgets (Glance):** Due today (tick off in place), Due & overdue counts, Quick add.
- **App shortcuts:** New task, My tasks, Inbox, Start/stop timer.
- **Share target:** share text or a link into Quick add.
- **Per-app language** wired (English only at launch), themed monochrome icon, splash screen.

## 6. Phases

| Phase | Scope | Done when |
| --- | --- | --- |
| **0. Foundation** | Gradle project, design system, network + session, Room, adaptive shell, demo data | Builds, unit tests green |
| **1. Core** (first milestone) | Sign-in (email, Google, Apple, 2FA, workspace pick/create), Home, My Tasks, Inbox, Boards, a board in Board/List/Calendar views, the task page, Quick add, Search, Settings (profile, appearance, notifications, workspace switch, sign out) | Unit + Compose UI tests, Macrobenchmark, screenshots on phone/tablet/Chromebook sent |
| 2. Board depth | Table and Timeline views, board settings, sharing, automations, labels, list admin, timer + Live Update | |
| 3. Workspace | Keni AI (with the applier port), Team, Reports, Activity, Analytics, Trash, Import, full Settings (security, members, plan, integrations, developers) | |
| 4. System | FCM push (after the server change), widgets, shortcuts, share target, Baseline Profile tuning | |
| 5. Release | Play internal testing, store listing, release signing (owner's go-ahead at each step) | |

Each phase ends with tests, screenshots and the owner's review.

## 7. Open questions for the owner

Asked with clickable options on 2026-11-23; all answered (§8).

1. Application ID.
2. Minimum Android version.
3. Push provider (and whether the server change is OK).
4. Google Play Console account.
5. First distribution channel.
6. Google sign-in style.
7. Design direction.
8. Dynamic (wallpaper) colour.
9. Tablet/Chromebook navigation.
10. Live data (polling vs Convex subscriptions).
11. `devices:link` platform name.
12. Emulator images to install.

## 8. Owner's decisions (2026-11-23)

| Question | Decision |
| --- | --- |
| Application ID | **`app.taskeni.android`** (same pattern as `app.taskeni.ios` / `.mac`) |
| Minimum Android | **Android 12, API 31**. compileSdk 37, targetSdk 37 |
| Push | **FCM, with a small server change** (device table, token route, FCM sender). The server change is pushed only with the owner's OK |
| Play Console | **Personal account exists**. The 12-tester / 14-day closed test applies before production |
| Design | **Material 3 Expressive with Taskeni's colours** |
| Dynamic colour | **Off**: always the Taskeni palette |
| Tablets and Chromebooks | **Navigation rail + two panes** (list-detail), not a bottom bar |
| Google sign-in | **Browser flow, as on iOS** (Custom Tab); Apple the same way. No server change |
| Live data | **Polling first** (as iOS), Convex live subscriptions in a later phase |
| Device label | **Add `android` to `devices:link`** together with the FCM server change; send `ios` until then |
| Type | **System font for UI, Geist for titles, task names and numbers** |
| Icons | **Lucide**, as on the web and iOS |
| First milestone | **As proposed** (core features; Table, Timeline, Keni, Team, Reports, widgets, push later) |
| Emulators | **Install the Android 17 (API 37) image** and create phone, tablet and desktop-size emulators |
| Data while building | **Built-in demo data** (like iOS `--demo-data`); the real backend works for sign-in |
| First device installs | **Play internal testing**, uploaded only with the owner's go-ahead |

## 9. Built and verified (2026-11-24)

Phase 1 is built on `claude/android-native-app-17a807` (not pushed): sign-in, Home, My tasks, Inbox,
Search, Boards, a board in Board / List / Calendar views, the task page, Quick add and Settings, on the
foundation above, then a polish pass with the Android skills (adaptive, edge-to-edge, Navigation 3 and
navigation-event, Compose performance, R8, ANR, intent and permission security).

- **Tests:** 412 JVM tests (unit, view model, Robolectric Compose, Roborazzi screenshots) pass on the
  merged branch, including state restoration across recreation, shortcuts, intent validation and the
  avatar at 200% text. Macrobenchmark and Baseline Profile generator compile (`:benchmark`); they need a
  device to run.
- **Release build:** R8 full optimisation, 6.2 MB APK; `scripts/check-release-keeps.sh` confirms every
  `@Serializable` type keeps its serializer.
- **Devices:** Android 17 emulators (Pixel 10, Pixel Tablet, large desktop window), demo data, light and
  dark, via `scripts/tour.sh`.
- **Not verified yet:** a real device; signing in against production (every screen was checked on the
  sample data; the backend calls follow `docs/android/api-contract.md`); the Macrobenchmark numbers;
  TalkBack walked by hand; a Chromebook with a physical keyboard and mouse.

### Platform behaviour

| Area | What the app does |
| --- | --- |
| Navigation | Short navigation bar on phones; collapsed wide rail on medium windows and phones in landscape; expanded wide rail with labels and New task on tablets and desktop windows |
| Panes | List and task side by side on wide windows (list ~38%, 360–480dp, drag handle to resize); a book-posture foldable splits at the hinge; no back arrow on a task beside its list |
| Recreation | No `configChanges`: back stacks, tabs, drafts, dialogs, scroll positions and filters survive rotation, resize and fold |
| Keyboard | Ctrl+N, Ctrl+K/F, Ctrl+1–5, Ctrl+, , Ctrl+R/F5, Esc in the shell; board, calendar, card-move and Ctrl+Enter shortcuts in screens; all listed in the system helper (Meta+/) |
| Pointer | Tooltips on icon buttons, hand/grab/grabbing/resize cursors, right-click and Shift+F10 menus, mouse drag of cards, text dropped from other apps becomes a card |
| Insets | Edge to edge; lists clear the FAB and system bars; fields stay above the keyboard; snackbars above bars and FAB |
| Security | Validated launch intents, backups exclude the session and cache, HTTPS only (cleartext only to the emulator host in Debug), notification permission asked in context |


## 10. Release to Google Play internal testing (2026-11-24)

The owner's plan: merge everything into `main` after all tests pass, then release Android to Play
**internal testing** (with an iOS TestFlight build and the Mac download).

### What exists

| Item | State |
| --- | --- |
| Package name | `app.taskeni.android` (final: it can never change once on Play) |
| Version | Name from `VERSION`, code = git commit count (as the Apple builds); `-PversionCode=<n>` overrides. Play refuses a code it has seen, so every upload needs a new commit |
| Release build | `./gradlew :app:bundleRelease` → `app/build/outputs/bundle/release/app-release.aab` (R8, ~8.5 MB AAB, ~6.2 MB APK, targetSdk 37). Play notes the bundle has some native code from libraries and suggests uploading debug symbols; a warning only |
| Signing config | In `app/build.gradle.kts`, following the Involets convention: `~/.android-keys/taskeni-upload.jks`, alias `taskeni-upload`, password in `TASKENI_UPLOAD_PASSWORD` (path override `TASKENI_UPLOAD_STORE`). Without them a release is signed with the debug key (Play refuses it) |
| Play Console account | Owner's **personal** account "Airly.io" (ID 5446364968994450323), Google account faisalibnislam@gmail.com |
| **Taskeni app in Play Console** | Created 2026-11-24 with the owner's OK: name Taskeni, `app.taskeni.android`, App, Free, English (US), the two declarations accepted, Google's automatic protection left on. App ID 4972335439279822983 |
| **Play App Signing** | On (Google holds the app signing key; we keep the upload key). The first upload proved Play accepts our upload key |
| **Internal testing** | Active. Testers: the existing email list "Involets testers" (the owner's Google account). Opt-in link https://play.google.com/apps/internaltest/4701148231152177798 . Testers see the temporary name "app.taskeni.android (unreviewed)" until the store listing is set up and reviewed |
| **Releases** | `1.3.06 (644) first internal test`, built from `main` 4d7642d, published 2026-11-24 12:28. Build 643 (1.2.06) was uploaded by mistake and removed from the release; it stays in the bundle library, unused |

### Still to do (owner)

| Item | Why |
| --- | --- |
| **Store listing and app content** | Needed before review (and before the temporary name goes away): privacy policy URL (https://taskeni.app/privacy), Data safety form, app access (sign-in needed: give reviewers a test account), ads (none), content rating questionnaire, target audience (18+ / business), short and full description, icon, screenshots (in `.claude/android-screens/`). Internal testing did not need them |
| **More testers** | Add a "Taskeni testers" email list (up to 100) on the internal testing track |
| **Later scripted uploads** (optional) | A Google Cloud service account with Play Console access, its JSON key at `~/.android-keys/taskeni-play-service-account.json` (never in git), and either Gradle Play Publisher or a small Publishing API script |
| **Production** (later) | Personal accounts made after Nov 2023 need a closed test with 12 testers for 14 days first |

### Upload key (created 2026-11-24)

- File: `~/.android-keys/taskeni-upload.jks` (PKCS12, RSA 4096, valid until 2054, mode 600), alias
  `taskeni-upload`, subject `CN=Taskeni, OU=Android, O=Airly Studio`. Never in git.
- Password: a random 40-character password in the login Keychain, item **`taskeni-upload`** ("Taskeni
  Android upload key"); store and key share it. It was never printed.
- Sign a release: `export TASKENI_UPLOAD_PASSWORD=$(security find-generic-password -s taskeni-upload -w)`
  then `./gradlew :app:bundleRelease` (verified: `jarsigner -verify` says "jar verified", signer CN=Taskeni).
- Public fingerprints (for Play's upload-key check and, later, Firebase/Google sign-in if needed;
  Play App Signing will add Google's own app signing key fingerprints in the Console):
  - SHA-1 `9B:53:59:44:71:39:54:7D:88:A2:84:2A:A3:18:8F:AE:17:8E:B3:77`
  - SHA-256 `52:CC:43:1D:19:55:C6:F9:A6:84:61:B0:93:CF:50:FB:37:0A:51:EA:39:EC:9B:2F:03:67:3A:AD:FE:82:B9:EA`
- **Back it up:** copy the .jks and the password (Keychain item) somewhere safe off this Mac (for example
  the password manager). If it's lost, Play can reset the upload key, but only through a support request.

### Release steps

1. ~~Create the upload key~~ (done).
2. `export TASKENI_UPLOAD_PASSWORD=$(security find-generic-password -s taskeni-upload -w)` then
   `./gradlew :app:bundleRelease` from a committed tree on `main`; check with
   `scripts/check-release-keeps.sh`.
3. ~~Create the app, first upload, testers, roll out~~ (done 2026-11-24, build 644).
4. Later builds: the same AAB command from a newer `main` commit, then Play Console › Taskeni › Test and
   release › Internal testing › Create new release, upload, Next, Save and publish (or the
   service-account script). Testers get the update from the Play Store.
