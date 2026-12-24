# Taskeni for iPhone and iPad: the fully native app

Status: on TestFlight (2026-12-03, build 852). Every screen is native on iPhone and iPad; the hybrid is removed. Left: real-device sign-in and sync checks, dark-mode pass, native Audit/Integrations/API settings tabs, the remaining Keni change kinds.
TestFlight builds 831–832 and was dropped by the owner the same day ("very very bad").

## What the owner asked for

- Fully native SwiftUI. No web view anywhere.
- A pixel copy of the web app: same design, features, functions and button sizes.
  - iPhone = the web's compact layout (< 600 px).
  - iPad = the web's tablet and expanded layout (sidebar, floating top bar, Keni docked), built
    natively.
- Every feature: all board views, Reports, Team monitoring, Keni AI, every settings tab.
- Sign-in: email + password, Sign in with Apple, Google. Email-code sign-in was considered and
  skipped (2026-12-03): the server has no such provider.
- Offline: cached data plus queued edits, like the web outbox.
- One TestFlight upload once everything is built (no phased uploads).
- Login must not hang: every sign-in step has a short timeout and shows its error at once.

## Architecture

### Data: mirror the web app's own engine

The web app does not use per-screen queries. It subscribes to a few workspace-wide queries, keeps
one store keyed by client ids, diffs edits into ops and sends them through one mutation. The
native app does exactly the same, so both always agree.

- **Client:** convex-swift (`ConvexClientWithAuth`, SPM `get-convex/convex-swift`), with a
  custom `AuthProvider` over Convex Auth.
- **Subscriptions** (`convex/app.ts`):
  - `app:bootstrap`, `app:myPrefs`
  - `app:workspaceCore {wsId}`, `app:workspaceTasks {wsId, cutoff}`, `app:workspaceComments`,
    `app:workspaceActivity {since}`, `app:workspaceVotes`, `app:workspacePlacements`,
    `app:workspaceThreads`
  - `app:myNotifications`
  - On demand: `app:coldCounts` and `app:coldTasks` (archived/finished > 60 days),
    `app:activityRange`
- **Results are whole snapshots, not deltas.** Decode leniently (`JSONValue` → typed models
  with defaults) into a `Store` (`@Observable`, maps by client id), like `ingest()` in
  `controller.jsx` L5169.
- **Writes:** `sync:apply {ops, batchId}` with ops `{c, id, op: put|del, f}`.
  - Valid `c` values: workspaces, members, users, boards, lists, series, tasks, comments,
    activity, notifications, invitations, categories, stars, votes, placements.
  - Last write wins per field. Chunks hold at most 400 ops, and batch ids are idempotent.
  - Port the diff and op rules from `src/app-view/sync.js` and the field whitelist from
    `convex/lib/service.ts`.
- **Offline:**
  - Store snapshots on disk (one JSON file per query in Application Support).
  - An outbox of pending batches on disk, replayed in order on reconnect.
  - Pending ops are re-applied over each incoming snapshot (the same reconcile as the web's
    `sync.js`).
- **Other public functions** are called directly:
  - `inbox.*` reminders; `team.*`; `reports.data` and `reports.timesheet`
  - `assistant.*` and `ai.*`; `platform.search` and `smartSearch.*`; `billing.status` (read
    only)
  - `audit.*`, `dataExport.*`, `presence.*`, `account.*` (2FA, invites, uploads, delete),
    `emails.*`
  - `automations.*`, `share.*`, `forms.*`, `slack.*`, `github.*`, `webhooks.*`, `rest.*`,
    `mcp.*`, `inbound.*`
- **Push:** REST `POST /api/v1/devices/push` with the device token (`devices.registerPush` is
  internal).

### Auth (Convex Auth; already working in Swift in `TaskeniKit/Convex/NativeAuth.swift`)

- **Password:** `auth:signIn {provider: "password", params: {flow: signIn|signUp, email, password, name?}}`.
  - Reset: flows `reset`, then `reset-verification` (an 8-digit emailed code).
- **Apple:** `provider: "apple-native"` with `{identityToken, nonce, name}` (AuthenticationServices).
- **Google:** OAuth through ASWebAuthenticationSession.
  1. `auth:signIn {provider: "google", params: {redirectTo: "/oauth/done?app=ios…"}}` returns
     `{redirect, verifier}`.
  2. Open `/oauth/start`. The Next route 302s to `taskeni://auth-callback?code=…`.
  3. Finish with `{params: {code}, verifier}`.
- **2FA:** a locked session must call `account:verifySecondStep {code}`. `app:bootstrap`
  reports `mfaRequired`.
- **Session:**
  - Use the device token: call `devices:link`, then sign in with `provider: "device"`, then
    `devices:confirmDeviceSession`.
  - The token survives refresh-token expiry and shows in Settings › Devices.
  - The refresh token is kept in the Keychain. The JWT is refreshed when < 60 s remain.
- **Timeouts:** 20 s per step, with a visible error and Try Again. No silent spinners.

### Design system (exact values from `src/styles/skin.css`, `src/styles/tokens/*` and `src/ds/*`; cross-check with the Android port in `android/.../designsystem/Colors.kt`)

- **Palette:** the "Summit / sage" skin in `src/styles/skin.css`, which overrides
  `tokens/colors.css`. Light and dark both come from skin.css.
  - Ink accent #1E2120; buttons are ink, not colored.
  - Keni yellow #F8E77F, with hover #F2DC5A.
- **Font:** Geist only, weights 300/400/500/600. The TTFs are in `apple/App/Resources/Fonts`.
  - Scale: 10, 11, 12, 13, 14, 15, 17, 20, 24, 30, 38, 48, 64.
  - Roles: title-lg 300/30, h1 300/32, h2 300/26, metric 300/44, body 400/14, body-sm 400/13,
    meta 400/12, label 500/12, eyebrow 500/11, chip 500/10.5.
  - Tracking: display -0.055em, tight -0.02em.
- **Radii:** xs 2, sm 3, md 4, control 5, xl 6, 2xl 7, card/panel/sheet/pill 8. Avatars are
  circles.
- **Controls:**
  - Button heights: sm 28, md 36, lg 44.
  - IconButton: 28, 32, 36, 44.
  - Input: 36 or 44.
  - Segmented control: track padding 2; items 32 (md) or 28 (sm).
  - Tag: 18 or 22. Checkbox: 15 or 18.
  - Nav item 36. Task row 44. Board column 296. Task card padding 12. Toast 340 wide.
- **Icons:** Lucide (80 inline paths in `src/ds/icon/Icon.jsx`). Generate an asset catalog of
  SVG symbol images from those paths (stroke 1.5, round caps), plus the Keni mark.
- **Touch:** on iPhone and iPad every hit target is at least 44 pt (the web's touch rule).
  Visuals keep the web sizes, and the hit area is padded out.

### Native chrome vs web look

The owner chose a pixel copy. Screens draw the web's own components (floating top bar, cards,
segmented controls, the bottom `MobileNav` on phone, the sidebar on iPad), with native behaviour
underneath:

- `NavigationStack` / `NavigationSplitView` for state and back swipes.
- Sheets for the web's bottom sheets; context menus for the web's "…" menus; swipe actions on
  rows; drag and drop with SwiftUI `draggable` / `dropDestination`.
- Dynamic Type scales the Geist scale (`relativeTo:`).
- VoiceOver labels; Reduce Motion and Reduce Transparency respected.

## Screens (web source → native)

| Screen | Web source |
|---|---|
| Sign in / Sign up / Reset / 2FA / Verify email | `src/auth-view/AuthScreen.tsx`, `(app)/verify` |
| Onboarding (who you are → workspace → invite → first board) | `onboardVM` controller L4420 |
| App shell: sidebar (iPad), MobileNav + More (iPhone), floating top bar, account popover, banners | `ShowApp.jsx`, controller L3692 |
| Home: At a glance gauge, Your tasks (focus carousel and list), MyHome cards, Inbox preview, Catch me up | `ScrHome.jsx`, `home/MyHome.jsx`, HomeExtras |
| My tasks: List/Calendar, filters, sort, groups | `ScrMy.jsx`, `myVM` L3087 |
| Inbox: tabs, filters, cards, reply, remind, archive | `inbox/InboxPage.jsx` |
| All boards / New board / Import from Trello | `ScrBoards.jsx` |
| Board: header, settings menu, toolbar, filters, rows (swimlanes); views Board, List, Table, Calendar, Timeline, Guide | `ScrBoard.jsx`, `boardVM` L1637–1861, Swimlanes, BoardCalendar, BoardGuide |
| Board dialogs: automations, share, request form + email-to-board, print, labels, custom fields, templates, archived items | features/board/* |
| Task detail: every field, Overview/Activity/Files, description, subtasks, dependencies, time, checklists, attachments, comments | `TaskOpen.jsx`, `taskVM` L2244–2570, task/* |
| Recurrence dialog | View.jsx `rec` |
| Reports: Overview, Timesheet | reports/* |
| Team monitoring: People, Today, Boards, Insights, Person page | team/*, HomeExtras |
| Activities | activity/ActivityPage.jsx |
| Members and invitations | `ScrMembers.jsx` |
| Search palette | Palette.jsx, `findVM` |
| Quick add (natural-language parse) | QuickAdd.jsx |
| Keni AI (threads, ask, proposals Apply/Discard/Undo, ~45 change kinds) | assistant/* (apply.js) |
| Settings, personal: profile, preferences, notifications, security (2FA), my account | settings/* |
| Settings, workspace: general, members, billing (read only), Keni AI, data & trash, audit, integrations, API | settings/* |
| Bulk select bar, undo, toasts, presence, sync status | GlobalLayer, controller |

The web's view models live in `controller.jsx` (5,317 lines) and `features/*`, about 24k lines
of JS in all. They are ported to Swift view models file by file. They are the source of truth
for behaviour, labels and copy.

## Build order (one branch, one upload at the end)

Steps 1 to 6 are done (2026-12-24). Left: the TestFlight upload, on the owner's word, and checks on real devices.

1. **Foundation:**
   - New target `Taskeni-iOS` (bundle `app.taskeni.ios`; same widgets and share extensions).
   - convex-swift, design tokens, Geist, the Lucide asset catalog, the DS components (Button,
     IconButton, Input, SearchField, SegmentedControl, Tabs, Tag, badges, Avatar, Checkbox,
     TaskListRow, TaskCard, BoardColumn, Toast, Sheet).
   - A preview gallery that renders each against the web at the same size.
2. **Engine:** auth provider, sign-in screens, subscriptions → Store, the ops diff, the outbox,
   offline cache, reconcile. Unit tests that port `sync.test.js`.
3. **Shell:** phone MobileNav + More, iPad sidebar + top bar, routing (web paths, deep links,
   universal links), workspace switcher.
4. **Core screens:** Home, My tasks, Inbox, All boards, Board (all six views), Task detail,
   Quick add, Search.
5. **The rest:** Members, Activities, Reports, Team, Keni AI, Settings (all tabs), Onboarding,
   bulk actions, presence, push.
6. **Polish and verification:**
   - Snapshot tests of each screen against web screenshots at the same width, in light and
     dark.
   - Accessibility, Dynamic Type, iPad multitasking sizes, iPhone Duo.
7. **Remove the hybrid:**
   - Remove `Taskeni-iOSShell`, `iOS/Shell`, `iOS/WebApp`, `ios-web/`, `nativeEngine.js`,
     `native-frame.css` and the `build:ios-web` script.
   - Upload to TestFlight.

## Working on it

- Run the app on the web demo's sample workspace: launch with `-demo` (Debug builds), e.g.
  `xcrun simctl launch <device> app.taskeni.ios -demo`.
- Web reference for any screen: `npm run build:ios-web`, serve `apple/iOS/WebApp` and open
  `/demo?at=/<path>` at 402 pt (phone) or 1180 pt (iPad) wide; measure with getComputedStyle.
- `-dark` shows the sample in the dark theme, `-open <web path>` starts on a screen, `-fixtures` fills Reports
  and Team with sample numbers, `--server-local` uses a Convex backend on this Mac (127.0.0.1:3212).
- Tests: `xcodebuild test -scheme Taskeni-iOS` (149 on 2026-12-24). Tests against the local backend run only with
  `TEST_RUNNER_TASKENI_LIVE=1`.
- A web card's border sits outside its padding, so a native card needs 1 pt more padding than the web's number.

## Open questions

None right now.
