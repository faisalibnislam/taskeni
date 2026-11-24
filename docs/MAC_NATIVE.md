# Mac app: native redesign (2026-11)

> **Not shipping (owner, 2026-11-24).** The native Mac app described here shipped only as 1.3.06.
> The owner then chose the web-view app again, to match the web exactly, and it ships from 1.3.07.
> `main` has the web-view app (`apple/macOS/Taskeni`). The native app's code (`apple/macOSApp`,
> `MacTests`, `MacUITests`) lives only on branch `claude/mac-native-redesign-0d11dc`.
> `apple/Common` stays on `main` for iOS.

The Mac app's main window is the web app in a `WKWebView` today. This redesign replaces it with a
native macOS 26 app in SwiftUI (AppKit where SwiftUI has no answer), the way the iPhone/iPad app
was rebuilt (`docs/IOS_REBUILD.md`). This file holds the owner's decisions, the inventory of what
the current app does, the navigation map, the plan and what was verified.

Branch `claude/mac-native-redesign-0d11dc` (worktree `.claude/worktrees/mac-native-redesign-0d11dc`),
cut from the iOS rebuild branch after its merge of `main` (`b43c119`).

## Owner's decisions (asked 2026-11-23)

| Question | Decision |
| --- | --- |
| Feature scope | **Everything native.** Full parity with the web app, web-only pages included (Automations, request forms, swimlanes, quick filters, print, Timesheet, audit log, billing, …). |
| Where a task opens | **Inspector beside the list** (trailing panel). Double-click or ⌘O opens it as a full page; Open in New Window/Tab from the menu. |
| Keni AI | **Trailing panel, ⌘J** (and a toolbar button). It takes the task panel's place while open. |
| Menu bar | **Keep the status item and its panel, redesigned** in Liquid Glass. Global shortcut, right-click menu and the timer title keep working. (SwiftUI `MenuBarExtra` can't be opened from code: in the macOS 27.2 SDK it only has `isInserted`.) |
| Shared code | **Move the iOS engine into a shared folder now**, with small `#if` switches, and tell the iOS session. |
| Settings | **Split.** The Settings window (⌘,) holds personal things: General, Account and security, Notifications, Appearance, Shortcuts. Workspace admin (Workspace, Members, Plan & billing, Integrations, Developers, Data, Trash, Audit log, Import) is a page in the main window's sidebar. |
| Inbox | **Mail-style.** Updates grouped by task in a list; the selected task with its comments in the trailing panel, reply there. Keys ↑↓, E, U, R, B. |
| Global quick-add shortcut | **Floating Liquid Glass bar mid-screen** (Spotlight-style). The menu bar panel keeps its own quick add field. |
| Sign-in | **Native sign-in** (email + password, Sign in with Apple, Google, sign up, reset). Already-linked Macs stay signed in. |
| Windows | **Windows + tabs.** ⇧⌘N, ⌘T, a task or board in a new window or tab, every window and tab restored. |
| Delivery | **All at once**, with the full screenshot set at the end. |
| Mac App Store build | **Not now.** Direct download with Sparkle; the native app is kept sandbox-friendly. |
| Icons | **Lucide everywhere**, as on iPhone (template images tinted by the system). |
| Board rows in the sidebar | **Colour tile + Lucide icon**, grouped Starred → categories → the rest, with open counts. |
| Dock icon | **A setting, on by default** (off = menu bar only). |
| Old web-view window | **Removed** once the native window is done. Open in Browser stays in the menus. |

Carried over from the iOS rebuild (`docs/IOS_REBUILD.md`): SF for UI text, Geist for big titles and
task names; the Taskeni palette (light, dark, Increase Contrast); in-app Light/Dark/Automatic shared
with the web; Liquid Glass only on navigation and controls, never on content; system controls,
lists, sheets and motion; Reduce Motion substitutes instead of cuts.

## Inventory: the current Mac app

Code: `apple/macOS/Taskeni` (about 3,900 lines), plus `apple/Shared` (App Intents, `TKMotion`) and
`apple/TaskeniKit`.

### Main window (`MainWindow/`) — the web app

- `MainWindowController`: one window or native tab = one `WKWebView` on the web app, transparent
  title bar, window buttons moved into the web sidebar (`WindowButtons`), drag and double-click
  zones posted by the page (`MacShell.jsx`), page zoom, back/forward, reload.
- `WindowManager`: several windows and native tabs sharing one sign-in; its own save/restore of
  windows, tabs, frames and pages (AppKit restoration is skipped after Quit); opened hidden at
  login; the last window kept alive while hidden (Dock badge, timer).
- `WebBridge`: messages from the page — `link`/`unlinked` (device token), `timerStarted/Stopped`,
  `badge`, `boards` (Go/Dock menus), `shell`, `windowDrag`, `titlebarDoubleClick`.
- `OAuthSignIn`: Google/Apple sign-in in the default browser, finishing through a link.
- **Everything the web app does is reachable here**, so parity means the web app's full feature
  set. The iPhone/iPad inventory (`docs/ios-rebuild/inventory/`) covers most of it; the web-only
  delta is in `docs/mac-native/inventory/web-only.md`.

### Menus (`MainMenu.swift`, built in code)

| Menu | Items |
| --- | --- |
| Taskeni | About (version without build), Check for Updates… (Sparkle), Settings… ⌘,, Services, Hide ⌘H, Hide Others ⌥⌘H, Show All, Quit ⌘Q |
| File | New Task ⌘N, New Window ⇧⌘N, New Tab ⌘T, Quick Add… (shows the global shortcut), Open in Browser, Copy Link to Page ⇧⌘C, Close Window ⌘W |
| Edit | Undo, Redo, Cut, Copy, Paste, Paste and Match Style, Delete, Select All, Search Taskeni… ⌘F |
| View | Board ⌘1, List ⌘2, Table ⌘3, Calendar ⌘4, Timeline ⌘5, Toggle Sidebar ⌃⌘S, Reload ⌘R, Reload Ignoring Cache ⌥⌘R, Actual Size ⌥⌘0, Zoom In ⌘+, Zoom Out ⌘−, Enter Full Screen ⌃⌘F |
| Go | Back ⌘[, Forward ⌘], Home ⇧⌘H, My Tasks ⇧⌘M, Notifications ⇧⌘I, Boards ⇧⌘B, Search, then every board grouped like the sidebar, the first nine on ⌥⌘1–9, with colour swatches |
| Window | Minimize ⌘M, Zoom, Taskeni Window ⌘0, Bring All to Front |
| Help | Get an API Token…, Keyboard Shortcuts (the web's "?" sheet) |

Dock menu: New Task, New Window, Due Today (up to 12 open tasks, opens them), Boards submenu.
Dock badge: unread notifications.

### Menu bar (`MenuBar/`)

- `StatusItemController`: the Taskeni mark (template). Click or the global shortcut toggles an
  `NSPopover`; right-click shows a menu (Quick Add, Stop timer, Open Taskeni, Settings…). While a
  timer runs the title shows "TSK-12 0:12", ticking each second. Lists reload every minute while
  the popover is open.
- `MenuBarPanel` (fixed size): header (Taskeni, refresh ⌘R, Open Taskeni ⌘O, ⋯ menu with
  Settings… ⌘, and Quit ⌘Q); `QuickAddBar`; the running timer card with Stop; a sliding tab thumb
  over Today / Upcoming / Inbox (⌃⌘1–3) with counts; Today = Overdue + Due today; Upcoming = the
  next 7 days by day; Inbox = recent notifications and "Show all in Taskeni"; empty, error and
  loading states; a "Link your Taskeni account" state when signed out.
- `MenuTaskRow`: circle completes (optimistic, strikes through until the next load), click or
  Return opens the task, calendar button (hover/focus) and context menu: Today, Tomorrow, Next week,
  Pick a date… (inline date picker), Remove due date, Open in Taskeni, Copy key, Copy link.
- `MenuInboxRow`: actor avatar, text, task, time, unread dot; click marks read and opens.
- `QuickAddBar`: one field parsing dates, times, !priority, #labels and @people into animated chips;
  board pill picker; Return adds; "Added" confirmation; a retry with the same client key.

### Settings (`Settings/MacPreferencesView.swift`, its own window)

- Account: linked state and token hint, Test connection, Unlink this Mac… (revokes the token),
  Link this Mac…, Default board picker, manual token paste (hidden fallback).
- General: Open at login (`SMAppService`), global quick-add shortcut on/off + recorder + Reset,
  Morning summary on/off + time + Send now, a notice when notifications are off.
- Server (hidden; Debug, a non-production server, or ⌥ held): production/local/custom URLs.

### System integration (`Support/`, `AppDelegate`)

- `HotKey` (Carbon `RegisterEventHotKey`) for the global quick add.
- `Notifier`: local notifications (task created from the share extension, morning summary,
  errors); clicking opens the link. `DailySummaryScheduler`: "N tasks due today" at a set time,
  catching up after sleep.
- `PushRegistrar`: APNs registration, device token sent to `POST /api/v1/devices/push`.
- `taskeni://` links: quick add, open a path, open a task by key, add a task (share hand-off);
  http(s) links open in a window.
- Sparkle: daily checks in Release, Check for Updates…; appcast from taskeni.app.
- Share extension (`macOS/TaskeniShare`): page or text → task on the default board (direct with the
  shared Keychain, else hand-off through `taskeni://add`).
- App Intents (`Shared/TaskeniIntents.swift`): Add Task, Show Tasks Due Today, Open Task,
  Complete Task, with a board entity.
- Launch arguments (Debug): `--demo-data`, `--server local`, `--token`, `--open /b/<board>`.

### Tests

`MacTests/AppModelTests.swift`: 4 tests of `AppModel`'s stale-response guards. No UI tests.

## Navigation map

One window = `NavigationSplitView` (sidebar | content) with an `.inspector` (trailing panel), a
unified Liquid Glass toolbar, and its own `MacRouter` (each window and tab navigates on its own).

| Sidebar | Content | Inspector |
| --- | --- | --- |
| Home | Home cards (At a glance, Your tasks, Inbox, My week, …) | Selected task / Keni |
| My Tasks | Grouped task list (Overdue, Today, Next 7 days, Later, No date) with filters and sort | Selected task / Keni |
| Inbox (badge) | Mail-style list grouped by task, tabs All / Bookmarks / @Mentioned / Assigned / Archive, filters | The selected task with its updates and a reply box |
| Search (⌘F) | Toolbar search field; results by type | Selected task |
| **Boards** section: each board (tile + icon, grouped Starred → categories → others) | The board in Board / List / Table / Calendar / Timeline (toolbar segmented control, ⌘1–5), swimlanes, quick filters | Selected task / Keni |
| Boards (all) | Board grid with Active / Archived | — |
| **Workspace** section: Team, Reports, Activity, Analytics, Timesheet, Workspace settings | The page | Selected person or task |

- Task full page: double-click, ⌘O or Return opens the task in the content column with Back (⌘[).
  Open in New Window (⌥⌘O) / New Tab.
- Board settings, Automations, Forms: pages pushed in the board's content (toolbar ⋯ menu).
- Sheets: Quick add (⌘N, from the toolbar's + button), pickers, confirmations.
- Settings scene (⌘,): General, Account, Notifications, Appearance, Shortcuts.
- Floating quick-add bar: an `NSPanel` (non-activating, Liquid Glass), the global shortcut.
- Menu bar: the status item and its panel, redesigned.
- Sign-in: a window shown instead of the main window when signed out.

### Commands and keyboard

- Standard: `SidebarCommands`, `InspectorCommands` (⌃⌘I), `ToolbarCommands`, text editing, Find.
- File: New Task ⌘N, New Board…, New Window ⇧⌘N, New Tab ⌘T, Quick Add (global), Open Task ⌘O,
  Open in New Window ⌥⌘O, Open in Browser, Copy Link to Page ⌥⌘C (Task › Copy Link's while a task
  is targeted; ⇧⌘C is Show Colors), Print Board ⌘P, Close ⌘W.
- View: Show Keni AI ⌘J, Command Palette ⌘K, Reload ⌘R (also the page in front: board, Inbox,
  workspace page; no ⇧⌘R anywhere), Toggle Sidebar ⌃⌘S, Show Task Panel ⌃⌘I.
- Go: Back ⌘[, Home ⇧⌘H, My Tasks ⇧⌘M, Inbox ⇧⌘I, Boards ⇧⌘B, Search ⌘F, the workspace pages,
  Workspace Settings, Switch Workspace ▸, boards ⌥⌘1–9.
- Menu order after Go: Board, Task, Inbox, Workspace, Keni AI.
- Board: views ⌘1–5, filters, Saved Filters ▸, sort, rows, selection actions (Mark Done,
  Priority ▸, …), Star Board.
- Task (`Features/Task/TaskCommands.swift`, the panel's or page's task, else `inspectedTask`):
  Mark Done ⌘↩, Snooze ▸, Duplicate, Save as Template, Assign to Me, Copy Link ⌥⌘C, Archive,
  Move to Trash… ⌘⌫. Text editors take ⌘↩ (post, save) only while they have focus.
- Inbox: tabs ⌃⌘1–5, Archive ⌃⌘A, Mark as Read ⇧⌘U, Bookmark ⇧⌘L; in the list E archive,
  U read/unread, R reply, B bookmark, ↑↓.
- Workspace: Team tabs ⌥⇧⌘1–4, Previous/Next Week ⌥⌘[ / ⌥⌘], the page's filters.
- The web app's single-key shortcuts carried over where they don't clash with typing
  (from `src/app-view/features/keys.js`; table in the web-only inventory).
- Focus: lists and boards are keyboard-navigable (`focusable`, `onMoveCommand`, `focusedValue`),
  Tab moves between sidebar, content and inspector.

## Code layout

```
apple/Common/        Compiled into the iOS and Mac apps (moved from apple/iOSApp, 2026-11-23)
  Engine/            AppState, stores, models with no views (was iOSApp/Engine)
  Design/            Motion; Design/Shared (Palette, Typography, Icons, PlatformColors) also goes
                     into the iOS widgets and share extension
apple/macOSApp/      The native Mac app
  Shell/             App entry (SwiftUI App + AppKit delegate), windows, MacRouter, toolbar, commands
  Features/          One folder per screen family (Home, MyTasks, Inbox, Search, Task, Board, …)
  Components/        Mac components (rows, tiles, inspector parts, glass controls)
  MenuBar/           Status item, panel, floating quick-add bar
  Settings/          The Settings scene
  Support/           Hotkey, notifications, push, Sparkle, links, Dock
apple/macOS/Taskeni  Info.plist, entitlements and assets only (the web-view window is deleted)
```

## Plan

1. Inventory and decisions (this file). ✅
2. Shared engine: `iOSApp/Engine` and `iOSApp/Design` moved to `apple/Common`, compiling on both
   (`#if` for haptics, clipboard, `NSImage` icons, Live Activity, app-active checks). ✅
3. Mac shell: SwiftUI `App` with an AppKit delegate, windows and tabs restored after Quit, a
   router per window, sidebar, toolbar, inspector, menu bar commands. ✅
4. Screens at parity, built in parallel and merged: Home, My Tasks, Search, ⌘K palette, quick add,
   Inbox (Mail-style), Keni AI panel, task panel and page, Boards and the five board views, board
   settings, Team, 1:1, Reports, Activity, Analytics, Timesheet, Workload, Workspace Settings. ✅
5. Web-only features from `docs/mac-native/inventory/web-only.md`: in, per area (see each area's
   "different or missing" below). ✅ with the gaps listed.
6. Native sign-in, Settings window, menu bar panel and floating quick-add bar; Dock setting,
   notifications, push, Sparkle; the old web-view window deleted. ✅
7. Owner's design skills (apple-design/HIG, axiom-design, liquid-glass, liquid-glass-motion):
   two audits, all findings fixed. ✅ Tests ✅, screenshots ✅ (light and dark), Instruments: see
   Verified.

## Verified

- 2026-11-23, after merging the Task panel and page and Board settings: Mac unit tests 29/29 and
  UI tests 21/21 pass (`apple/scripts/mac-build.sh test`).
- 2026-11-24, all seven areas merged plus the audit fixes: **264 of 266** Mac tests pass (unit and
  UI). The two failures (`InboxUITests.testTabsChipsAndFilters`,
  `SettingsUITests.testEachPaneShowsItsSettings`) reproduce only while another project's
  "Folevi Dev quit unexpectedly" dialog covers the middle and right of the screen (screenshot taken
  inside the test); every other step of both passes. iOS app builds; `TaskeniKit` 82 tests pass.
- Liquid Glass and motion audit: glass only on the toolbar (system), toast, bulk bar, quick-add
  bar, menu bar panel header and the Drop to Attach hint; never faded (`.materialize`); no
  materials on content (comment and filter bars use `safeAreaBar`); every animation through
  `Motion` (Reduce Motion gets a fade or nothing).
- HIG audit: every command in the menu bar (Go, Board, Task, Inbox, Workspace menus, always
  listed, disabled out of context), one key per command, Copy Link ⌥⌘C (⇧⌘C is Colors), priority
  shown without colour when Differentiate Without Colour is on, icon buttons at least 22 pt
  (`.buttonStyle(.icon)`), Title Case, sheets instead of text-field alerts, inline errors.
- Performance (2026-11-24, `--demo-scale 2000`: about 2,000 board cards and Inbox rows):
  Instruments' Time Profiler shows every long screen idle once drawn, no hangs over 250 ms, and the
  window up in about 1.4 s at scale 0 and at 2000. `PerformanceUITests` scrolls each screen down
  and up 8 × 1,500 pt under `XCTHitchMetric`, 3 runs: **0 hitches** on board columns, table, list,
  Inbox and My Tasks; CPU 2.5 s (columns), 1.8 s (table), 2.3 s (list), 2.2 s (Inbox), 0.3 s
  (My Tasks, whose sample data isn't scaled) per run.
- Screenshots: `apple/scripts/mac-screenshot-tour.sh <dir>` takes 36 screens in light and dark
  (main window, sign-in, Settings window panes, menu bar panel, quick-add bar) with contact sheets.

## Owner's design decisions of 2026-11-24 (from the iOS review)

The owner settled these after an apple-hig and liquid-glass review of iOS; the Mac follows them.

Done on the Mac:
- **Switches** use `TaskeniSwitchStyle` (`Palette.toggle`) everywhere, including the Settings
  window's General and Notifications panes and the webhook and Slack event lists. They turn olive
  in light mode too once the iOS change to `Palette.toggle` is merged.
- **Coloured icon tiles** on settings-type rows: Workspace Settings already had them; Board
  Settings' page list now has them too (`BoardSettingsPage.tone`, same tones as Workspace).
  Settings window rows stay plain. The window is a Mac preferences window with toolbar tabs.
  Task detail rows stay plain.
- **Workspace admin** (Workspace, Members, Plan, Integrations, API & Agents, Import, Trash) was
  already in the main window's Workspace Settings, reached from the sidebar's Workspace section.
  The Settings window (⌘,) holds only personal preferences.
- **Toasts** sit at the top of the page, just under the toolbar, and never cover its glass.
- **Sheets** don't paint a page colour behind their content: the ⌘K palette and quick add now
  use the system's sheet material.
- **The colour Keni mark** stays in the toolbar (`keni-ai` is drawn as a colour image).
- **Action names**: Mark as Done / Mark as Not Done, Mark as Read / Unread, Mark All as Read,
  Remove Due Date, Next Week, Copy Link (⌥⌘C), in menus, buttons, VoiceOver actions and the
  palette.
- **Charts**: Throughput by Person is stacked by hand, with a 1.5 pt line between people, so
  segments don't rely on colour. The board sparklines (Every Board at a Glance) draw Done solid,
  Open dashed and Overdue dotted, with the same strokes in their legend. Other multi-series charts
  already differ by mark shape (bars and a line) or have gaps (the stacked bars).

Waiting for the iOS session's push. These use shared code it is changing in `apple/Common`:
- each priority's own glyph (chevrons-up, chevron-up, minus, chevron-down, `PriorityLook.icon`);
- filled star, bookmark and alarm icons for the "on" state, with `.isSelected` (`filled:`);
- toast Undo on the window's UndoManager so ⌘Z reaches it (`ToastMessage.undoName`);
- `Palette.series` for chart colours;
- appearance stored per device (the owner's decision 1). That logic lives in `AccountStore` and
  only the iOS session changes it.

## Best native Mac pass (owner, 2026-11-24)

The owner asked for "the best native Mac app possible" using apple-hig, swiftui-animation,
swiftui-expert and axiom-macos plus research. Five reviews (HIG, macOS platform, SwiftUI
correctness/performance, motion, research on Things/OmniFocus/Linear/Apple apps and macOS 26–27)
are in `docs/mac-native/reviews/2026-11-24-*.md`.

Shared groundwork (`63be750`): `TaskDragItem` (`Components/TaskTransfer.swift`, own type
`app.taskeni.task`, then the web link, then "KEY Title — link" text) for every drag and copy of a
task; `MacUndo` (`Support/MacUndo.swift`) puts edits on the key window's undo stack (⌘Z/⇧⌘Z,
named "Undo Mark as Done"); the "New Taskeni Task" Service is declared in Info.plist.

Built in four areas in parallel, then merged (2026-11-24):
- **Board** (`BoardTransfer.swift`): every task drag is a `TaskDragItem`; in-app targets take only
  that type, so a stray card never opens Quick Add or pastes an id. Cards dropped on a sidebar
  board move there (⌥: Also Show On). Undo for moves, drops, done, priority, dates, people,
  labels, archive and trash (1–4 tasks go to Trash without a question; 5+ confirm). ⌘C/⌘X/⌘V
  (text lines paste as tasks). Single clicks select at once (double-click opens). Cards, calendar
  days and timeline rows are Equatable views. Selected vs keyboard-focused cards look different
  and grey out in a background window; ⇧-arrows extend, Edit › Deselect All (⇧⌘A). Insertion
  line while dragging; moved cards scroll into view and flash; counts roll.
- **Lists, Inbox, Home** (`TaskListActions.swift`, `DayClock.swift`): My Tasks and Search
  multi-select (⌘/⇧-click, ⇧-arrows) with bulk Mark as Done, Due Date, Priority, Copy Links, Move
  to Trash, all undoable; rows copy and drag as tasks; Home's task rows take keyboard focus (Space
  shows, Return opens); Inbox Delete/⌘⌫ archives and selects the next card; filled bookmark and
  reminder icons; cached Activity and My Tasks; dates refresh past midnight.
- **Task**: the Task menu acts on the focused task (panel vs page) and on list multi-selections,
  and gains Due Date, Priority, Labels, Move To, Also Show On, Timer, Follow, Share, Copy Key/
  Brief, Open in New Tab; every field edit is undoable; no single-task trash confirmation;
  attachments: Space for Quick Look, drag out as files; Handoff `app.taskeni.task.view`; Writing
  Tools on the description and comments; checklists, subtasks and comments animate.
- **Shell** (`Updater.swift`, `PageLink.swift`): Taskeni › Check for Updates…, update toggles in
  Settings › General (no updater in Debug or with sample data); links that launch the app are
  queued until a window is ready; commands never act on a hidden window; Edit › Find… (⌘F)
  focuses the page's own field, Go › Search Taskeni is ⌥⌘F; open sheets don't block Quit; the
  menu bar panel is a non-activating panel (Taskeni no longer jumps forward; the macOS 27
  expanded-interface path is built but off, `usesExpandedInterfaceSession`, until checked by
  hand); tab restoration without sleeps; Services › New Taskeni Task; Handoff
  `app.taskeni.page.view`; Reply from task notifications; Keni's answer arrives in one step.
- **Lead**: Edit › Undo/Redo name the edit ("Undo Mark as Done", `UndoCommands.swift`); toasts
  with `undoName` go on ⌘Z; task drags offer text before the bare link; the Handoff types are
  declared in the Mac Info.plist.

Polish from `docs/mac-native/reviews/2026-11-24-polish.md` (macos-app-design, axiom-macos):
secondary text at the Mac's 11 pt (was 10 pt); Mac-only text greys with three visible levels;
dark board columns and cards a step apart (`Palette.card`); single-initial small avatars with a
matching ring; compact Table rows; the ⌘K palette hugs its results with Title Case headers and
36 pt rows; contrast-aware hover and selection washes; Home's card links; window minimum
960×600; Settings panes in two heights (600/400); the window's toolbar actions and the page's in
separate groups; denser task panel properties; About credits; ⌘/ opens Settings › Shortcuts;
system sheet material for the Analytics sheet. Set aside: an olive accent (row 3) and a
monochrome Keni toolbar glyph (row 7), which go against the owner's ink accent and colour-Keni
decisions; the menu bar panel's content height (row 14); board search scopes (row 21); spacing
and radius tokens (row 23).

Deferred, because they need shared code or a new target (to agree with the iOS session):
- Tasks in Spotlight and Shortcuts as `IndexedEntity`, `supportedModes` instead of the deprecated
  `openAppWhenRun` (`apple/Shared/TaskeniIntents.swift`).
- Mac widgets and Control Center/menu bar controls (a macOS widget target in `project.yml`).
- Animating server reloads (`BoardStore.load`).
- Menu bar values as observable controllers so menus stop rebuilding on every render.
- App text size (open question below); a separate Debug bundle ID.

## Modals and type (owner, 2026-11-24)

Owner: the modals "work, but they feel like they are not properly designed", and some fonts are
too bold for macOS. Type follows `docs/TYPE_SCALE.md` (macOS column).

- **One dialog system** (`Components/Dialogs.swift`):
  - `DialogSheet` is a title at top left (Title 3, 15 pt Semibold) with an optional Callout
    subtitle and a grouped form on the sheet's own material. Sizes are small 440, form 520 and
    large 680, either fitted or scrolling.
  - `DialogButtons` puts extra or destructive actions on the left, then Cancel (Esc) and the
    default button (Return, disabled until the input is valid) at bottom right.
  - Popovers get `DialogPopoverTitle` and `.dialogPopover`.
  - About 60 sheets, 15 popovers and the alerts moved to these (board, task, board settings,
    workspace settings, account, quick add, Home and Analytics task sets).
  - Fixes along the way:
    - disabled default buttons had invisible labels;
    - the task dialog presenter could crash in a constraint loop;
    - sheets that showed their title only in `.navigationTitle` showed no title;
    - My Tasks asked before deleting a single task. It now asks at 5 or more, like boards; fewer go
      to Trash with Undo.
- **Screenshots:** before and after (light) and after (dark) in
  `.claude/mac-native-screens/modals/`, with side-by-side `compare-*.jpg` sheets.
  `ModalTourUITests` opens each modal through the Debug-only `--modal <name>` argument
  (`Support/DebugModal.swift`).
- **Weights:**
  - macOS `.headline` is Bold, so it is gone from the Mac app; headings are `.body` Semibold.
  - Semibold is kept only for headings, sheet titles, unread rows and the toast's Undo.
  - Chips, counts, totals, names in tables and small section labels are Medium. Everything else is
    Regular.
  - No Bold, Heavy or Black anywhere.
- **Release build:** it had stopped compiling. The Mac code read Debug-only sample-data members of
  the shared `AppState` (`isDemo`, `demoBoardTasks`) and the Debug-only `DebugModal.once`.
  `Support/ReleaseDemoStubs.swift` answers "no" in Release. `xcodebuild … -configuration Release`
  now succeeds.

## Known gaps and differences

- Board: voting itself (counts only), formula fields shown as stored, editing custom-field values
  only by lane drops, no dragging timeline bars, task templates from the board.
- Task: teammates' changes arrive by polling every 15 s, not a live subscription; uploads show a
  spinner, not a percentage.
- Timesheet and Workload have only been run on sample data.
- Sign in with Apple uses the web flow (the app has no Sign in with Apple entitlement).
- Restoring an archived board brings back lists and tasks, not comments or files.
- Duplicate copies to unify into `apple/Common` (they were copied while the iOS pass was in
  flight): `BoardField` (board settings) vs `BoardViewField` (board), `RecurrenceRule` (task) vs
  `BoardRecurrenceRule`, two CSV ports, the demo fixtures.
- No Forward (⌘]) history yet: the router keeps only a back stack.
- To check by hand: the menu bar panel on macOS 27 (and flip `usesExpandedInterfaceSession` if it
  behaves), window and tab restoration with real saved state, dragging attachments into Finder
  and Mail, and Handoff both ways. The Mac continues `app.taskeni.task.view` and
  `app.taskeni.page.view` (`onContinueUserActivity` → `MacAppDelegate.continueActivity`); the iOS
  app must declare and continue the same types.
- The Debug build shares `app.taskeni.mac` defaults with an installed Taskeni, so UI tests write
  view preferences there.

## Open questions for the owner

- **Large text.** macOS has no Dynamic Type: `.dynamicTypeSize` doesn't change the Mac's text
  styles, so `--type-size xxxLarge` screenshots look the same as normal ones. The Mac way is an
  app text size (View › Bigger / Smaller / Actual Size, ⌘+ ⌘− ⌘0, as in Mail and Notes). That
  means every font in the Mac app takes its size from a scale factor. Ask before building it;
  until then the screenshot set is light and dark only.
