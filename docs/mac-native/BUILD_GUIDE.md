# Building a screen of the native Mac app

For everyone building part of the native Mac app (`apple/macOSApp`). Read
`docs/MAC_NATIVE.md` first: it has the owner's decisions, the navigation map and the plan. Then
read this guide, your area's inventory and the code it names.

## Sources of truth

- **What to build.** The web app is the parity target. Read:
  - `docs/mac-native/inventory/web-only.md`: what the iPhone/iPad app lacks.
  - `docs/ios-rebuild/inventory/*.md`: the rest. These docs describe the old iOS app; the current
    iOS code is in `apple/iOSApp/Features`.
  - The web code in `src/app-view/` when in doubt.
- **How it looks and behaves.**
  - `docs/IOS_REBUILD.md`, "Design system": colours, type and icons are shared with iOS.
  - This guide's "Mac idioms" section.
- **APIs.** Check every SwiftUI and AppKit API against the installed SDK (Xcode 27.2, macOS 27.2 SDK)
  before you use it:

  ```bash
  /Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX27.2.sdk/System/Library/Frameworks/SwiftUI.framework/Versions/A/Modules/SwiftUI.swiftmodule/arm64e-apple-macos.swiftinterface
  ```

  The deployment target is macOS 26.0. Gate anything newer with `#available`. Never invent an API.

## Design skills (the owner's instruction, 2026-11-23)

The owner asked for these four skills on iOS and the Mac. Read them before you build and check your
screens against them before you report:

- **apple-design** (Apple's HIG): `~/…/ClaudeCode/skills/apple-design/SKILL.md`. Run its five lenses
  on your screens with `designing-for-macos.md`, `windows.md`, `the-menu-bar.md`, `sidebars.md`,
  `toolbars.md`, `keyboards.md` and the component pages you use.
- **axiom:axiom-design**: its `skills/hig.md` and `skills/liquid-glass.md` (Axiom plugin).
- **liquid-glass**: `~/…/ClaudeCode/skills/liquid-glass/SKILL.md`, always with
  `references/availability-and-sdk27.md` and `references/appkit-and-mac-windows.md`.
- **liquid-glass-motion**: `~/…/ClaudeCode/skills/liquid-glass-motion/SKILL.md` and
  `references/reduce-motion.md` for any animation.

`~/…/ClaudeCode` is `~/Library/Application Support/RepliClaude/Data/A303D597-308D-4EFD-82F9-D4881194B215/ClaudeCode`.
In short: glass only on the functional layer (the system toolbar, sidebar, sheets and popovers
already have it), never on content; no fades on glass; every animation has a Reduce Motion
answer; every command is in the menu bar; Title Case for buttons and menu items. List what the
skills flagged and what you fixed in your report.

## Code layout

| Path | What |
| --- | --- |
| `apple/Common/Engine` | The shared engine: `AppState`, `Router`, the stores, models and demo data. Compiled into iOS and the Mac. |
| `apple/Common/Design` | Palette, Typography (Geist), Lucide icons, Motion. |
| `apple/macOSApp/Shell` | The app, windows, sidebar, toolbar, commands and inspector. **Owned by the integrator; don't edit.** |
| `apple/macOSApp/Components` | Mac components: `TaskRow`, `TaskRowContent`, `TaskMenuItems`, `Avatar`, `AvatarStack`, `WorkspaceTile`, `BoardTile`, `CompletionButton`, `DueStatus`, `DueBadge`, `PriorityFlag`, `LabelChip`, `ProgressTag`, `KeniMark`, `MarkdownText`, `EmptyState`, `CardHeader`, `.card()`, `.groupedPage()`, `OfflineNotice`, `ToastOverlay`, `.prominent`, `TaskeniSwitchStyle`, `.rowHighlight()`. Add new files freely. Edit existing ones only as your brief allows. |
| `apple/macOSApp/Features/<Area>` | One folder per screen family. Each currently holds a placeholder view with the name the shell uses. Replace it and keep that view's name and initializer. |
| `apple/MacTests`, `apple/MacUITests` | Unit and UI tests: one file per area (`<Area>Tests.swift`, `<Area>UITests.swift`). |

The type names match the iPhone/iPad app's (`TaskRow`, `DueBadge`, `EmptyState`, …). Code ported
from `apple/iOSApp/Features` therefore mostly compiles as it is. Re-shape it for the Mac; don't
transliterate it.

## Using code from iOSApp

- **Logic and demo files.** Changed 2026-11-23: the iOS session has a large edit pass in flight,
  so don't move anything out of `apple/iOSApp`. Copy the logic and demo fixtures you need into
  your `apple/macOSApp/Features/<Area>/` folder. The copies get unified into `apple/Common` after
  the iOS pass lands.
  - Prefix a copied type with `Mac` only if it would clash with a type in Common.
  - Check that the iOS app still builds: `apple/scripts/mac-build.sh ios`.
- **iOS view files.** Don't edit them. Another session owns the iOS UI. Copy what you need into
  `macOSApp`.
- **Common files.** Don't edit anything in `apple/Common/Engine` or `apple/Common/Design` (the
  iOS session's renames have to carry its edits cleanly). The exceptions are below. List every
  Common file you touched in your final report.
  - **Icons.** Add Lucide icons to `Common/Design/Shared/IconsExtra.swift`, at the end, in a block
    commented with your area's name. A name missing from the set draws a circle.
  - **`Router` and `AppState`.** Don't edit them. If you need more there, put it in an extension in
    a new file of your own, or ask in your report.

## Routing (`Router`, from `@Environment(Router.self)`)

| Call | What it does on the Mac |
| --- | --- |
| `router.openTask(key)` | Shows the task in the window's trailing panel. |
| `router.openTaskPage(key)` | Opens the task as a page in the content column, with Back (⌘[). |
| `router.openBoard(id)`, `router.go(.inbox)`, `router.openPerson(id)` | Navigate. |
| `router.currentPath.append(.boardSettings(id))` | Pushes a page onto the content column. |
| `router.openQuickAdd()`, `router.quickAddDraft`, `router.quickAddBoardID`, `router.quickAddListID` | Quick add. |
| `router.toggleAssistant()`, `router.assistantQuestion` | Keni AI in the panel. |
| `router.openSettings(.members)` | Opens a personal page in the Settings window, or a workspace page in Workspace Settings (the shell decides which). |
| `router.inspectedTask` | The task in the panel. Bind a `List(selection:)` of task keys to it. |
| `router.searchText` | The toolbar search field's text. |
| `router.showPalette` | The ⌘K command palette. |

Every window has its own `Router`. `AppState.shared.router` is the key window's.

## Mac idioms (the quality bar)

- **Lists.**
  - Use `List(selection:)` with tags, the system's selection and keyboard navigation (↑↓, Return),
    and `.contextMenu` on rows.
  - Single click selects (and shows the task in the panel). Double-click opens the page.
  - Use `Table` where the web shows a table: sortable, resizable, with columns the user can show
    or hide.
- **Keyboard first.**
  - Every action has a menu or toolbar command. Put shortcuts on page actions with
    `.keyboardShortcut`.
  - Use `.focusable`, `@FocusState`, `.onKeyPress` and `.onMoveCommand` for custom grids such as
    board columns.
  - Carry over the web's single-key shortcuts listed in the web-only inventory, never while a text
    field has focus.
  - Use `.help()` tooltips on icon-only buttons.
- **Toolbars.**
  - A page adds its own items with `.toolbar { ToolbarItem(placement: .primaryAction / .principal / .navigation) }`.
    For example, a board's view switcher is a segmented `Picker` in the toolbar.
  - Set `.navigationTitle` and `.navigationSubtitle` on every page.
  - The toolbar is the system's Liquid Glass. Don't add glass to content.
- **Sheets, popovers and menus.**
  - Use Mac-sized sheets with Cancel/Done buttons (`Button(role: .cancel)` /
    `.keyboardShortcut(.defaultAction)`).
  - Pickers and quick edits go in popovers (`.popover`), not sheets.
  - Confirm destructive actions with `.confirmationDialog`.
- **Forms.** `Form { … }.formStyle(.grouped)` for settings-like pages; controls at Mac sizes.
- **Hover.** `.onHover` and `.rowHighlight()` for custom rows. Show secondary row actions on hover
  and keep them in the context menu too.
- **Sizes.** The Mac's text styles are smaller: body is 13pt. Use text styles, never fixed sizes.
  - Icons: `Image(lucide:)` defaults to 17 (the Mac's bar size); content icons default to 16.
  - There's no 44pt touch rule. Use Mac control sizes (`.controlSize`).
- **Colour.** Use `Palette` roles only, never hex. The tint is `Palette.accent`. Prominent buttons
  use `.buttonStyle(.prominent)`, because the system's white label disappears on the near-white
  dark-mode tint.
- **Motion.**
  - Use `Motion.standard`, `.move` and `.snappy` through `Motion.perform`, `.motion(_:value:)` and
    `Binding.motion`.
  - With Reduce Motion, movement becomes a fade.
  - Use haptics through `Haptics`. They're no-ops on the Mac except alignment.
- **Accessibility.**
  - Every icon-only control gets a label.
  - Rows combine into one element, with `accessibilityAction`s for their actions.
  - Headers get `.isHeader`.
  - Layouts survive `--type-size xxxLarge`.
  - Never use `.left`/`.right`.
- **Speed.**
  - Use lazy containers for long lists.
  - Do no work in `body`: derive data in a store and memoise it.
  - Use `--demo-scale N` to test long lists.
- **Toasts.** Set `AppState.shared.toast = ToastMessage(text:…, undoTitle: "Undo", undo: { … })` for an
  edit's result.

## Demo data, launch arguments and screenshots (Debug)

- `--demo-data` loads sample data with no account and no network. Convex-backed screens use
  `#if DEBUG` fixtures, only when `AppState.shared.isDemo` is true.
- `--section <name>` opens a screen. The names are in `Router.applyLaunchSection`:
  - `home`, `mytasks`, `inbox`, `search`, `boards`;
  - `board`, `board-list`, `board-table`, `board-calendar`, `board-timeline`, `boardsettings`;
  - `task-page`, `panel-task`, `panel-keni`;
  - `team`, `person`, `reports`, `activity`, `analytics`, `timesheet`, `workload`,
    `workspace-settings`;
  - `palette`, `quickadd`, `settings.<page>`.

  For sections of your own, ask in your report.
- `--appearance light|dark` and `--type-size xxxLarge` are for screenshots.
- Build the Mac app: `apple/scripts/mac-build.sh build`. Test it:
  `apple/scripts/mac-build.sh test -only-testing:Taskeni-macOSUITests/<YourArea>UITests`.
  Check that iOS still compiles: `apple/scripts/mac-build.sh ios`.
  - Derived data goes to `/private/tmp/taskeni-dd-<your worktree folder>`.
- Take a screenshot: `apple/scripts/mac-screenshot.sh <out.png> --section inbox --appearance dark`.
  - It launches only your Debug build.
  - UI tests and screenshots take a lock, because worktrees share one screen.
  - Never `pkill Taskeni`: the owner's installed copy may be running.
- **Signing.** Copy `apple/Config/Team.xcconfig` from
  `/Volumes/Corsair/Github External/Airly Studio External/taskeni/.claude/worktrees/mac-native-redesign-0d11dc/apple/Config/Team.xcconfig`
  into your worktree. Git ignores it. Without it, test runs hang on a Keychain prompt.

## Committing

- Commit on your worktree's branch.
- **Don't commit `apple/Taskeni.xcodeproj`.** Run `git checkout -- apple/Taskeni.xcodeproj` before
  committing. The integrator regenerates it after merging.
- Don't change `VERSION` or `MARKETING_VERSION`, or anything under `src/` or `convex/`.
- **Done means:**
  - the Mac app builds with no Swift warnings in your files;
  - the iOS app still builds;
  - your UI tests pass;
  - screenshots of your screens in light, dark and dark + `--type-size xxxLarge` are in
    `/private/tmp/taskeni-shots/<area>/`;
  - a final report: what you built, what's left or deliberately different, the Common and
    Components files you touched, and the test results.
