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
- **Type:** SF (system text styles, full Dynamic Type) everywhere. Geist only for big titles and task
  names. Bold Text works for both.
- **Icons:** the web app's Lucide icons everywhere, including the tab bar, sidebar, toolbars and menus.
- **Colours:** the current palette, light and dark, plus Increase Contrast. Everything else is
  Apple's: shapes and corner radii, concentric corners, system controls, sheets, lists, Liquid Glass
  on navigation and controls only, system motion and haptics. The web's radii, spacing and
  components are not matched.
- **Appearance:** the in-app Light / Dark / Automatic switch stays in Settings, shared with the web.
- **Home:** keeps the web's Home cards (the At a glance gauge, the card deck, the glance wells and so
  on), rebuilt in native style.
- **Extensions:** widgets, the Live Activity and the share extension redesigned in the same language.
- **Mac app:** out of scope; it keeps compiling.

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
| `PeoplePickerSheet`, `LabelPickerSheet`, `DatePickerSheet`, `BoardMenu` | Components/Pickers.swift | |
| `MarkdownText` | Components/MarkdownText.swift | |

## Demo data and launch arguments (Debug)

`--demo-data` loads sample data with no network; `--section <name>` opens a screen;
`--demo-scale N` makes long lists. Sections: `home`, `mytasks`, `inbox`, `search`, `boards`,
`board`, `board-board|list|table|calendar|timeline`, `boardsettings`, `task`, `team`, `person`,
`reports`, `activity`, `analytics`, `settings`, `settings.<page>`, `keni`, `quickadd`.

## Verified

To be filled in when the rebuild is complete.
