> **Superseded (2026-12-03):** this native app was removed. The iPhone and iPad app is now native
> navigation and lists around the bundled web app: see `docs/IOS_HYBRID_PLAN.md` and `apple/README.md`.

# iPhone and iPad app: native rebuild (2026-11)

The iPhone and iPad app's interface was rebuilt from scratch as a native iOS 26 app that follows
Apple's Human Interface Guidelines. This file is the design system, the navigation map, the owner's
decisions and what was verified. It replaces the "match the web" rules in `docs/IOS_NATIVE_GLASS.md`
for the iPhone and iPad app (the Mac app is unchanged).

Branch `ios-rebuild` (worktree `.claude/worktrees/ios-rebuild-5e4c0f`), cut from `ios-polish`.

## Owner's decisions

- **Scope:** new UI, same engine. Kept: `apple/TaskeniKit` (API client, models, offline queue),
  sign-in and session logic, the Convex backend, and the stores' data contracts with the server.
  No server changes.
- **Features:** everything the old app had, at parity. The inventory of the old app is in
  `docs/ios-rebuild/inventory/`.
- **Navigation:** Apple's standard: a tab bar on iPhone that becomes a sidebar on iPad
  (`TabView` with `.sidebarAdaptable`).
- **Tab bar:** always expanded, with every tab's label (owner, 2026-11-23). It never minimizes
  while scrolling (`.tabBarMinimizeBehavior(.never)`).
- **Type:** SF (system text styles, full Dynamic Type) everywhere. Geist only for big titles and task
  names. Bold Text works for both.
- **Icons:** the web app's Lucide icons everywhere, including the tab bar, sidebar, toolbars and menus.
- **Colours:** the current palette, light and dark, plus Increase Contrast. Everything else is
  Apple's: shapes and corner radii, concentric corners, system controls, sheets, lists, Liquid Glass
  on navigation and controls only, system motion and haptics. The web's radii, spacing and
  components are not matched.
- **Appearance:** the in-app Light / Dark / Automatic switch stays in Settings. Since 2026-11-24 it
  is per device (see below), no longer shared with the web.
- **Home:** keeps the web's Home cards (the At a glance gauge, the card deck, the glance wells and so
  on), rebuilt in native style.
- **Extensions:** widgets, the Live Activity and the share extension redesigned in the same language.
- **Mac app:** out of scope; it keeps compiling.

### 2026-11-24

1. **Toasts sit just under the top bar** of the page in front, never over the navigation bar's
   glass buttons. Each window has one `toastDriver()` (timer, VoiceOver announcement, undo
   registration); each tab's first page, every pushed page and the sheets that show toasts
   (Settings, Quick add, Keni AI on iPhone) are `toastHost()`s, and only the host that appeared
   last shows the capsule, so there is one toast at a time. Transitions unchanged
   (`.move(edge: .top)`, `.identity` with Reduce Motion, `.glassEffectTransition(.materialize)`).
2. **Half-height sheets use the system's Liquid Glass.** Sheets with a `.medium` detent use
   `groupedSheet()` (no page fill; rows keep `cellBackground()`), so the partial detent shows the
   glass sheet and it turns opaque at full height by itself. No `presentationBackground` anywhere.
3. **Keni's colour mark stays** as it is.
4. **Appearance is per device:** stored in the device's UserDefaults (Automatic by default),
   applied at launch, never read from or written to the account's `prefs.theme` (the web keeps its
   own setting; the server field is untouched).
5. **Workspace admin moves out of Settings.** The Settings sheet keeps your own settings (profile,
   sign-in and security, notifications, appearance, switch workspace, export my data, Quick add,
   help, sign out). Workspace Settings, Members, Plan, Integrations, API and Agents, and Data and
   Trash (workspace export, Import, Trash, as the web's "Data & Trash") live in the Workspace
   section: Home's Workspace card on iPhone (pushed pages), the sidebar's Workspace section on
   iPad. Every role sees them, as on the web and as before; each page limits what members and
   guests can change. `router.openSettings(page)` and links open admin pages there.
6. **Switches are olive in both modes** (`Palette.toggle`): 6.1:1 on a light card, 3.5:1 on a
   dark card (3.2:1 on a sheet's cell), the white knob 4.8:1 or better; deeper olive under
   Increase Contrast in light, the existing lighter olive in dark.
7. **Coloured icon tiles on every settings-type row** (`SettingsTile`): Settings, Board Settings.
   A task's detail rows stay plain (they're content).

## Code layout

```
apple/iOSApp/
  Engine/       AppState, Router, the stores (BoardStore, TimerStore, KeniStore, AccountStore, …)
                and logic with no views (dates, inbox grouping, board sort/timeline, toasts).
  Design/       Motion. Design/Shared/ is compiled into the widgets and share extension too:
                Palette, Typography (Geist + TypeSettings), Icons (Lucide), PlatformColors.
  Components/   Shared views: Avatar, BoardTile, TaskRow (+ swipe actions and context menu),
                due/priority/label parts, cards, empty states, toast, pickers, Markdown.
  Shell/        The app entry, RootView, MainView (tabs and sidebar), RouteView, root toolbar.
  Features/     One folder per screen family (Home, MyTasks, Inbox, Search, QuickAdd, Task,
                Boards, Board, BoardSettings, Keni, Team, Reports, Activity, Analytics,
                Settings, SignIn, …).
```

`apple/project.yml` builds the iOS target from `iOS/Taskeni`, `iOSApp`, `App/Resources`,
`iOS/Common` and `Shared`. Run `xcodegen` in `apple/` after adding or moving files (folders are
picked up automatically).

## Navigation map

| Place | iPhone | iPad (regular width) |
| --- | --- | --- |
| Home, My Tasks, Inbox, Boards | Tab bar | Sidebar tabs |
| Search | Search tab (role `.search`, last) | Sidebar search |
| A board | Boards › board (pushed) | Its own sidebar tab under **Boards** |
| Team, Reports, Activity, Analytics | Home › Workspace section (pushed) | Sidebar tabs under **Workspace** |
| A task | Pushed onto the current tab | Pushed onto the current tab; also "Open in New Window" |
| A teammate | Team › person (pushed) | same |
| Board settings | Board › Settings (pushed, `Route.boardSettings`) | same |
| Settings | Sheet from the account button | Sheet (page sizing) |
| Quick add | Sheet from **New Task** (+), zooms out of the button | same |
| Keni AI | Sheet from the Keni button | Inspector beside the page |

- Every tab's first page uses `.rootToolbar()`: Keni AI and New Task grouped, then the account
  button (opens Settings).
- `Router` (Engine/Router.swift) owns the selected tab, each tab's stack (`Route` values) and the
  sheets. `router.adapt(wide:)` moves the place between the iPhone and iPad layouts on size
  changes. Links (`openWebPath`) and launch arguments (`applyLaunchSection`) go through it.
- Pages inside a feature can push their own `Hashable` values with `navigationDestination(for:)`
  declared on the feature's root view (not inside a lazy container).

## Design system

### Colour (`Palette`, `Tone`)

The web's sage palette with light, dark and Increase Contrast values. Use roles, never hex:

| Role | Use |
| --- | --- |
| `Palette.background` | Grouped page behind lists, forms and cards (`.groupedPage()`) |
| `Palette.surface` | Cells (`.cellBackground()`), cards (`.card()`), sheets |
| `Palette.raised` | A well inside a card |
| `Palette.ink` / `.secondary` / `.tertiary` | Text and glyphs |
| `Palette.accent` / `.onAccent` | The tint (ink) and text on it |
| `Palette.highlight` | Terracotta: today, the one thing that needs attention. Never text in light mode |
| `Palette.danger/.success/.warning/.info` | Status text (4.5:1+); `…Fill` for washes |
| `Palette.keni` | Keni AI's yellow, ink text only |
| `Palette.priority(p)` | Priority dot and ink |
| `Tone.of(name)` | Label, avatar and board tones |
| `Palette.board(hex, id:)` | A board's pastel tile |

### Type

- System text styles for everything: `.body`, `.subheadline`, `.footnote`, `.caption`, `.headline`.
  No fixed sizes in UI text (avatar initials excepted).
- Geist only for: task names (`.taskName`, `.taskNameEmphasized`, `.taskNameSmall`), the task page
  title (`.taskTitle`), large navigation titles (applied app-wide by `GeistTitlesAppearance`), and
  Home's big titles and numbers (`.bigTitle`, `.bigNumber()`).
- Weights follow `docs/TYPE_SCALE.md` (iOS notes there): Regular by default, Medium for emphasis,
  Semibold for headings and the one primary action, no Bold. Large titles are Geist Medium.
- Geist scales with Dynamic Type relative to its system style and draws one face heavier with Bold
  Text (`TypeSettings`).

### Icons

- Lucide, from `App/Resources/TKIcons.json` (the web's DS.Icon set) plus `Lucide.nativeOnly`.
- In system controls (tabs, toolbars, menus, swipe actions, `Label`s): `Label("Title", lucide: "name")`
  or `Image(lucide: "name")`. They are template images the system sizes and tints.
- In content beside text: `Icon("name", size:, relativeTo:)`, which scales with Dynamic Type.
- A name missing from the set draws an SF circle placeholder; a unit test fails on unknown names.

### Shape, layout and materials

- System shapes: `RoundedRectangle(cornerRadius:style: .continuous)`, capsules, circles.
  Cards use `Metrics.cardRadius` (26, the same as inset-grouped sections) through `.card()`, which
  sets the container shape so inner elements can use `ConcentricRectangle()`.
- System spacing and list/form layout. `Metrics.touch` = 44: every tappable thing is at least 44pt.
- Liquid Glass only on navigation and controls (bars, toolbars, the toast, floating buttons). Never
  on content (cards, rows). System components bring their own glass.
- Lists: `List` with `.insetGrouped`/`.plain` styles, native swipe actions and context menus.
  Forms: `Form`. Sheets: `.sheet` with detents; `Button(role: .cancel/.confirm/.close)` in bars.

### Modals (2026-11-24, owner's "modals feel not properly designed")

- **Bars:** Cancel (`Button(role: .cancel)`, the system's glyph) or Close (`role: .close`) on the leading
  side; the confirming action trailing with `role: .confirm`, so the system draws it prominent. No full-width
  buttons at the bottom of a sheet when the bar has the action. Filter sheets apply as you go: Clear All
  leads, Done trails.
- **Detents:** `.medium` for short pickers and one-field sheets, `[.medium, .large]` for lists, `.large`
  for forms and editors. The grabber shows by itself when a sheet has more than one detent.
- **Unsaved edits:** `DiscardCancelButton` and `.confirmsDiscard(dirty, asking:)` (Components/Surfaces.swift):
  Cancel and swiping down both ask "Discard your changes?" from the Cancel button. Used by the description
  and checklist item editors, New Board and the automation rule editor. One-time secrets (API keys, tokens,
  webhook secrets, the calendar link) keep a Done-only bar and can't be swiped away.
- **Pickers from a control** (a task's assignees, dates, labels and estimate; Inbox and board filters;
  Team's and a person's assign and due buttons) use `.pickerPopover`: a popover from the control on iPad,
  a sheet with the picker's detents on iPhone.
- **Typing a name** (New List, Rename List, New Label, a task on a calendar day) uses `NameSheet`, never a
  text-field alert. Keni's Rename This Chat stays an alert, because Keni is itself a sheet on iPhone.
- **Confirmation dialogs** sit on the row or button that asked (`.confirmation(_:for:pending:)`), so iPad
  and iOS 26 draw them from their source. Exceptions: Keni's Delete This Chat (from the title menu, which
  can't anchor) and the Settings pages' shared `settingsConfirm`.
- **Alerts** are for errors and for confirming a step that can't be undone.

### Motion and haptics

- `Motion.standard` (`.smooth`), `Motion.move`, `Motion.snappy`, `Motion.flick` (momentum only).
  Use `Motion.perform {}` and `.motion(_:value:)`, which turn into a short fade with Reduce Motion.
- Haptics through `Haptics` (success, warning, error, tap, select) or `.sensoryFeedback`, only on
  meaningful moments (complete, move, error).

### Accessibility and quality bar

- Dynamic Type to AX5: layouts switch to stacked versions with `ViewThatFits` or
  `dynamicTypeSize.isAccessibilitySize`; no truncated labels that carry meaning.
- VoiceOver: every icon-only control has a label; rows combine into one element with actions
  (`accessibilityAction`) for swipe actions; headers have `.isHeader`.
- Reduce Motion (`Motion`), Reduce Transparency (system glass adapts), Increase Contrast (palette).
- Right-to-left: leading/trailing only, no `.left/.right`, no mirrored-meaning icons hard-coded.
- Fast: lazy containers for long lists, narrow observation (pass the values a view reads), no work
  in `body` (derive in stores, memoise as `InboxDerived` does).

## Components

| Component | File | Notes |
| --- | --- | --- |
| `Avatar`, `AvatarStack`, `WorkspaceTile`, `DataImage` | Components/People.swift | Photos are data URLs |
| `CompletionButton`, `DueStatus`, `DueBadge`, `PriorityFlag`, `LabelChip`, `BoardTile`, `KeniMark`, `ProgressTag` | Components/TaskParts.swift | |
| `TaskRow`, `TaskRowContent`, `.taskActions(_:)`, `TaskMenuItems` | Components/TaskRow.swift | Swipes: leading Done, trailing Tomorrow/Next week |
| `.groupedPage()`, `.cellBackground()`, `.card()`, `CardHeader`, `EmptyState`, `OfflineNotice`, `ToastOverlay` | Components/Surfaces.swift | |
| `PeoplePickerSheet`, `LabelPickerSheet`, `DatePickerSheet`, `BoardMenu`, `NameSheet`, `.pickerPopover` | Components/Pickers.swift | |
| `.confirmation(_:for:pending:)`, `DiscardCancelButton`, `.confirmsDiscard(_:asking:)` | Components/Surfaces.swift | Modals: see Design system › Modals |
| `MarkdownText` | Components/MarkdownText.swift | |
| `TaskeniSwitchStyle` | Components/Surfaces.swift | Switches on `Palette.toggle` (ink; olive in dark mode, where the near-white tint hid the white knob). Put on each `Toggle`, never on a container: menu pickers draw their options as toggles, and a container-wide style disabled them |
| `.buttonStyle(.prominent)`, `.prominentGlass` | Components/Surfaces.swift | Use instead of `.borderedProminent`/`.glassProminent`: the label takes `Palette.onAccent`, so it stays readable on the near-white dark-mode tint |

## Demo data and launch arguments (Debug)

`--demo-data` loads sample data with no network and no account (the session has no token);
`--section <name>` opens a screen; `--demo-scale N` makes long lists. Convex-backed screens (Settings,
Team, Reports, Analytics, Activity, Keni, board settings) use `#if DEBUG` fixtures in their feature
folders, only when `AppState.shared.isDemo` is true; edits in demo mode stay on the device.

| Sections (`Router.applyLaunchSection`) | Opens |
| --- | --- |
| `home`, `mytasks`, `inbox`, `search`, `boards` | The tabs |
| `board`, `board-board`, `board-list`, `board-table`, `board-calendar`, `board-timeline` | Marketing, in that view |
| `boardsettings` | Marketing's settings |
| `task` | TSK-12 |
| `quickadd` | New Task with a parsed draft |
| `keni` | Keni AI with a sample conversation and proposed changes |
| `team`, `person`, `reports`, `activity`, `analytics` | Workspace pages |
| `settings` (`account`), `settings.<page>` | Settings at a page: profile, security, notifications, appearance, workspace, members, plan, integrations, developers, data, trash, importData |
| `live-activity`, `widgets`, `widgets-empty`, `widgets-stale`, `widgets-signed-out`, `share-demo`, `share-signed-out` | Extension states (TimerStopObserver.applyDemoSection) |

Other Debug arguments: `--search-query <text>` (Search typed), `--team-tab today|boards|insights`,
`--task-focus <id>`, `--task-scroll <row id>`, `--task-sheet due|start|assignees|labels|description|log|estimate`.
Appearance for screenshots: `xcrun simctl ui <udid> appearance dark` (the app follows the system unless
Settings › Appearance chose Light or Dark); text size: `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`.

Screenshot tour: `apple/scripts/ios-screenshots.sh <out> <udid> <label> <derived-data>`, then
`swift apple/scripts/contact-sheet.swift <out.jpg> <title> <columns> <width> <pngs…>`.

## How it was built

The engine, design system, components and shell were written first (commits `5eef26e`–`70c7f54`).
Six parallel agents then rebuilt the screens in their own worktrees from the inventory, each with
its own UI tests and screenshots: Home/My Tasks/Inbox/Search/Quick add; the task page; Boards, the
five views and board settings; Keni, Team, Reports, Activity and Analytics; Settings, sign-in, Trash
and Import; widgets, the Live Activity and the share extension. Their branches were merged into
`ios-rebuild`, shared fixes applied (prominent buttons in dark mode, one-line task row details), the
Live Activity's Stop wired to the timer (`TimerStopObserver`, a gap in the old app), and the old UI
(`apple/App` except `App/Resources`) deleted.

## Parity notes

Everything in `docs/ios-rebuild/inventory/` is rebuilt, with these deliberate differences:

- Home's flip-card deck is a segmented card with rows (native control); Done Lately shows 4 tasks and a
  sheet with the rest.
- Quick add from a board column preselects the board but not the list (`state.add` takes no list);
  the column's own composer adds to its list.
- Keni's drag-to-reveal message times became a context menu (Copy, sent time) and a VoiceOver hint.
- Task labels: New Label… and Manage Labels sit in the Labels row's context menu (the shared picker
  doesn't create labels).
- Settings: no plan upgrade link (the old app had none; an outside purchase link risks App Review).
  Members › Workload opens Team.
- Share extension: picks the first board when there's no default (as the Add Task shortcut does).
- Not in the old app and not added: email digest settings, email-to-task, CSV import, Analytics CSV.

Known limits: in demo mode a card added on a board stays faded ("saving") because the store's quiet
reload doesn't refresh demo data; board settings use the full width on iPad; the minimal Dynamic
Island and StandBy weren't captured.

## Verified (2026-11-21, commit `d48d826`)

Builds (Xcode 27.2, iOS 27.2 SDK, deployment iOS 26.1): `Taskeni-iOS` (which embeds `TaskeniWidgets`
and `TaskeniShare-iOS`) and `Taskeni-macOS`, no errors and no Swift warnings in the app.

Tests, on fresh simulators created for this work (Rebuild iPhone 17 Pro, Rebuild iPad Air 11):

| Suite | iPhone 17 Pro | iPad Air 11 |
| --- | --- | --- |
| Unit tests (`Taskeni-iOSTests`) | 13 passed | 13 passed |
| UI tests (`Taskeni-iOSUITests`) | 60 run, 55 passed, 5 skipped | 60 run, 50 passed, 10 skipped |
| `swift test` in `apple/TaskeniKit` | 82 passed | |

Skipped tests are the opt-in screenshot tests (`TEST_RUNNER_TASKENI_TOUR`, `…_TASK_SHOTS`,
`…_BOARD_SHOTS_DIR`, `…_WORKSPACE_SHOTS`), the iPad-only sidebar test on iPhone, and the iPhone-only
tests (Home's Workspace rows, the extension tests, which drive SpringBoard and Safari) on iPad.
UI test classes: Shell, Home, Inbox, Task, Board, Workspace, Settings, Extensions, ScreenTour.

Screenshot set: 276 screens (32 on iPhone, 37 on iPad including portrait) × light/dark × default/
largest accessibility text size, taken with `apple/scripts/ios-screenshot-tour.sh` on a fresh iPhone
17 Pro and an iPad Pro 13 (landscape with the sidebar; portrait with the top tab bar), reviewed as
contact sheets and sent to the owner. Problems found in review and fixed: prominent buttons and
switches unreadable in dark mode, task row details stacking, the iPad sidebar laid over the page in
portrait, and the sidebar's bottom bar being invisible to VoiceOver.

Not verified: VoiceOver walked by hand (labels and actions were checked in code and through the UI
tests' accessibility queries), a real device, a signed-in account against production (all screens
were checked on the sample data; the engine and its server calls are unchanged), StandBy and the
minimal Dynamic Island.
