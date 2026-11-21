# iPhone and iPad: native iOS 26 chrome (Liquid Glass)

Approved by the owner on 2026-11-20. Work happens on branch `ios-polish`, on top of the 2026-11-19 fixes (`docs/audits/2026-11-19-ios-overhaul.md`).

## Rule

**System chrome, Taskeni content.**

- Tab bars, sidebars, navigation bars, toolbars, sheets and menus are the system's, so iOS 26 draws them in Liquid Glass.
- Glass goes only on the navigation and controls layer, never on board columns, cards, rows or Home's dashboard cards.
- Taskeni keeps its colours, page background, card corners and Geist for content.
- The minimum is iOS 26.1, so there is no pre-26 drawn fallback.
- `App/` is compiled only into the iPhone/iPad app (the Mac target builds `macOS/` and `Shared/`), so these changes don't reach the Mac.

## Owner's decisions (2026-11-20): "as native as possible, keeping our colours"

| Question | Decision |
| --- | --- |
| Platforms | iPhone and iPad. The Mac app and the web stay as they are for now. |
| Typeface | San Francisco (system text styles, Dynamic Type) for UI: controls, rows, labels, sections. Geist stays for content: big headings and task titles. |
| Icons | SF Symbols in system chrome; Lucide stays inside pages and cards. |
| Lists | My tasks, Inbox, Search, Activities, Members and Settings become system `List`s (inset grouped, swipe actions, context menus, pull to refresh) on the sage page with white rows. Home's dashboard cards and the board's columns stay custom. |
| Buttons | System button styles (`.borderedProminent`, `.bordered`, glass), tinted Taskeni ink for primary and Keni yellow for AI. |
| Accent | Taskeni ink for tint everywhere: toggles, selection, links, the selected tab. |
| Task page | Native grouped sections: the title on top, grouped rows for Assignees, Priority, Labels, dates, List and Time, then sections for the description, checklist and comments. |
| Reviews | Screenshots after each phase, then wait for the owner's look. |
| Corners (2026-11-21) | "Match the rounded corner from web app in all platform, roundness consistency is important": every corner takes the web component's radius, overriding the system's shapes wherever SwiftUI allows. |
| iPad navigation (2026-11-21) | "iPad should have bottom bar too": the iPhone's bottom tab bar on iPad, in both orientations, replacing the sidebar. |

## Phase 1: Navigation

- **One shell for both devices.** A system `TabView` with one `NavigationStack` per tab (the router already keeps a path per section), using `.tabViewStyle(.sidebarAdaptable)`:
  - **iPhone tab bar:** Home, My tasks, Boards, Inbox, and Search (`Tab(role: .search)`). It uses `.tabBarMinimizeBehavior(.onScrollDown)`.
  - **iPad sidebar:** the same tabs, plus a Boards section with one tab per board, and a Workspace section with Team, Activity, Reports, Members and Settings.
  - **Team, Activity, Reports, Members and Settings on iPhone** are hidden from the tab bar. They're reached from the account menu in each tab root's toolbar.
- **Toolbars.** Each tab root's toolbar has Add a task (+), Keni AI and the account menu. Nothing floats over the tab bar.
- **Deleted:**
  - `TKMobileNav`, the gradient fade under it and the `tkBarRoom`/`barRoom` inset.
  - `SplitShell` and `WebSidebar`.
  - The custom Keni AI side panel.
- **Keni AI** is an `.inspector` on iPad and a sheet on iPhone.
- **System navigation bars everywhere.**
  - `tkPage()` no longer hides the bar.
  - Pages use `.navigationTitle` with large titles that collapse into the bar, and `.navigationSubtitle` where a subtitle exists.
  - Screen actions are `ToolbarItem`/`ToolbarItemGroup` items.
  - `TKBackButton` and the `UINavigationController` gesture extension are removed, so the system back button and back swipes work as they do in any app.
  - A custom bar stays only where one is truly needed (the board's view switcher, search and filter), drawn with `safeAreaBar` and a scroll edge effect.
- **Settings.**
  - On iPhone it's a native grouped `Form`, pushed from the account menu inside the current tab's stack.
  - On iPad it's the Settings tab.
  - `tkPageCover` presents a sheet.

## Phase 2: Presentations

- **Native `.sheet` with detents:**
  - Quick add opens at `.medium` on iPhone and as a form sheet on iPad.
  - Search and Share are native sheets too.
  - No `presentationBackground` and no `TKSheetPanel`, so sheets get glass and the iOS 26 corners.
- **Menus** become `Menu` and `.contextMenu`, with press and hold on cards and rows.
- **`.confirmationDialog`** for destructive actions, attached to the button that opens it.
- **`.swipeActions`** on `List` rows wherever `TKSwipe` is used in lists.

## Phase 3: Controls

- **Floating buttons** use `.buttonStyle(.glass)` and `.glassProminent`. Groups of nearby glass buttons go inside `GlassEffectContainer`.
- **The board view switcher** (Board, List, Table, Calendar, Timeline) becomes a native segmented `Picker` or a toolbar `Menu`.
- **Native `Toggle` and `Picker`** replace the custom ones.

## Phase 4: Type hierarchy

- Bars and tabs use system text automatically.
- `TK.Font` tokens snap to Apple's text-style sizes (34, 28, 22, 17, 15, 13, 12, 11) with Dynamic Type, keeping Geist for content.

## Checks for each phase

- **Accessibility settings:** Reduce Transparency, Increase Contrast, Reduce Motion, and the largest Dynamic Type sizes (via launch arguments).
- **Performance:** Instruments on board scrolling and dragging.
- **UI tests:** update them as identifiers change (`nav.back`, `tab.*`, `topbar.*`), and keep the screenshot tour.
- **Simulators:** iPhone 17 and iPad Air 11", portrait and landscape. Send the owner screenshots after each phase.
- **Rules:** no TestFlight upload without the owner's go-ahead, no version change, and HANDOFF.md updated after each change.

## Status

- **Phase 1:** done (`2fbcd13`).
- **Phase 2:** done (`d5ef1e1`).
- **Phase 3:** done (`2a24941`).
- **Phase 4:** built and run on both simulators (2026-11-21); screenshots sent to the owner.

### Phase 1 as built

- **Shell:** `App/Shell/AppShell.swift`. One `TabView` (`sidebarAdaptable`; iPad opens with the sidebar beside the page when the window is landscape-wide and with the top tab bar in portrait, where an open sidebar covers the page, `tabBarMinimizeBehavior(.onScrollDown)`). Tabs: Home, My tasks, Boards, Inbox (with the unread badge), Search (`Tab(role: .search)`). The iPad sidebar adds Starred, each category and Boards (one tab per board, no repeats) and Workspace (Team monitoring for managers, Activities, Reports, Members, Settings), hidden from the tab bar.
- **Router:** My tasks has its own path (`myTasksPath`). `Route.section(AppSection)` pushes a workspace page inside the current tab on iPhone; `go(_:)` decides (sidebar tab on iPad, push on iPhone; Team analytics is always pushed). `showSettings`/`showSearch` are now requests the shell turns into `go(.settings)`/`go(.search)`.
- **Toolbars:** `tkRootToolbar()` on each tab's first page: workspace tile (leading), Add a task and Keni AI, then the account menu (Settings, Team monitoring, Activities, Reports, Members). Pushed pages get only the back button and their own items.
- **Titles:** every page uses `.navigationTitle`; the drawn titles, `TKBackButton`, `webPageTitle`/`webPageChrome` and the custom `SettingsPage` header are gone. Pushed settings pages, the task page, a team member's page and the board use inline titles (the board's is large on iPad, where the tab bar takes the bar's centre).
- **Board:** its title row is now the navigation bar (title, "Private board" subtitle, Star, Invite on iPad, More, New task). On iPad the name heads the board's own bar instead of the bar's centred title: the iPad tab bar takes the centre, the leading side cut it to "M…", and a collapsing large title tracked a list's scroll view and drew faded. Its own bar (view switcher, search, Filter, quick filters) is a `safeAreaBar` with the hard scroll-edge effect, and folds away while a task is being typed into a list.
- **Settings on iPhone:** pushed from the account menu, as a native grouped `Form` on the sage page (`tkNativeRows` drops the drawn chevrons that doubled the system's).
- **Search:** `.searchable` in the Search tab, always showing under the title (`navigationBarDrawer(displayMode: .always)`). The Search tab is the TabView's last tab. On the iOS 27.2 simulator the system didn't treat it as a search-role tab (not set apart in the tab bar, no bottom field), so an automatic field stayed hidden until pulled down. Home reads its width with a `GeometryReader` instead of writing state from `onGeometryChange`, which is known to break the search tab (Axiom `26-ref`).
- **Keni AI:** an `.inspector` on the `TabView` on iPad, a sheet on iPhone. The inspector binding only lets the app open it: with the sidebar showing, iPadOS presented it by itself at launch and wrote `true` back. Don't move the inspector inside the tabs' `NavigationStack`s: there every push crashed on iPhone (`NavigationColumnState.boundPathChange`).
- **Deleted:** `SplitShell`, `TopBar`, `AccountMenu`, `WebSidebar`, `PhoneShell`, `TKMobileNav`, `TKMoreMenu`, `TKNavItem`, `TKBarCompact`, `TKTopBar`, `TKBackButton`, the `UINavigationController` gesture extension, the bar-room inset, the keyboard-hide button and the Search and Settings sheets. `SplitShell.swift` is now `RouteView.swift` (`RouteView`, `WorkspacePage`, `ToastHost`).

- **Found and fixed while testing:**
  - Every push crashed on iPhone while Keni's inspector sat inside the tabs' stacks (now on the `TabView`).
  - Home hung the iPad at launch at accessibility text sizes: with no sidebar beside it in portrait, Home took its two-column layout, whose measuring never settled at those sizes. Accessibility sizes now stack Home's cards in one column, and Home measures the scroll view's width rather than its own content's.
  - A link or launch straight to Team showed Home for non-managers on iPad (the Team tab only existed for managers); it now exists while it's the page shown.

### Phase 1 follow-ups (not done yet)

- The iOS 26 bottom search field (search-role tab that morphs into the field) didn't engage on the 27.2 simulator; worth retrying on a device and on later SDKs.

- The iPad sidebar has no press-and-hold board menu (star, settings) as the old sidebar did; it comes with Phase 2's `.contextMenu` work.
- Quick add is still the custom panel (Phase 2).
- **Largest text (AX3) with Increase Contrast, iPhone:** the system tab bar, navigation bars and toolbars hold up. Taskeni content truncates: Home's notification card buttons ("Tur…", "Not…"), the board's view switcher ("B…") and its Filter button. The switcher goes native in Phase 3; the buttons with Phase 4's type work.
- Not run for this phase yet: Reduce Transparency, Reduce Motion, and Instruments on board scrolling and dragging.

### Phase 2 as built

- **Sheets** (`App/Kit/TKOverlays.swift`): every `tkSheet` (45 call sites) is a system `.sheet` in its own navigation bar, with the title inline and the iOS 26 close button (`Button(role: .close)`). On iPhone menus and pickers open at `.medium` (pull up for `.large`), forms at `.large`; on iPad they're form sheets fitted to their content, without detents. No `presentationBackground`, so they get Liquid Glass and the system corners. The custom stage, scrim, drag handle and `TKSheetPanel` are deleted.
- **Quick add** (`tkPanel`): a system sheet at `.medium` on iPhone and a fitted form sheet on iPad (detents there made it a full-height page sheet). Its header and footer no longer paint their own white bands.
- **Forms** (`tkPageCover`, 20 call sites): system sheets with native grouped forms on the sage page; no custom background or corners. Their Cancel / Save (`settingsActions`, 21 pages) are real toolbar items in the cancellation and confirmation slots instead of an overlay drawn in the corner.
- **Confirmations and notices** (`tkConfirm`, `tkAlert`): system alerts, with the destructive role where it applies and a text field where one is needed. They stay alerts rather than source-anchored confirmation dialogs: most are asked from page buttons, and on iPad an unanchored dialog would point at the whole page.
- **Menus:** system `Menu`s and `.contextMenu`s replace the custom sheets of rows:
  - the board's More (in the bar) and a task's More;
  - press and hold on task rows (My tasks, Home, Search), with Reschedule and Priority as submenus;
  - press and hold on tasks in the board's List, Table, Calendar and Timeline views, with Move to as a submenu;
  - press and hold and the ⋯ button on boards in All boards, and press and hold on boards in the iPad sidebar;
  - press and hold on invitations (Members) and on checklist items (Rename, Delete).
- **Not in Phase 2:** swipe actions move to `.swipeActions` when the lists become system `List`s (Phase 3); `TKSwipe` stays until then. Quick add's own header and its checkbox-style toggles go native in Phase 3.

### Phase 3 as built

- **Controls in the kit** (`App/Kit/TKControls.swift`, `App/Design/WebFormStyle.swift`), so every call site changed at once:
  - `TKButton` (73 uses): system button styles. Primary is `.borderedProminent` in Taskeni ink, secondary `.bordered`, subtle `.borderless`, Keni AI `.borderedProminent` in Keni yellow with dark ink, destructive in red. Labels use the system font; icons stay Lucide. On iPhone small buttons keep the regular control size, for 44pt targets.
  - `TKIconButton` (26): round system buttons in the same styles, with the count badge.
  - `TKSegmented` (17, including the board's view switcher): a native segmented `Picker`.
  - `WebPicker` (25): a native menu `Picker` in forms; as a filter, a bordered "Board: All boards ⌄" button opening the same menu.
  - `TKCheckbox`: a Reminders-style check circle.
  - `TKSearchField`: the system search field look (filled capsule, magnifier, clear button).
  - `WebToggleStyle`: the system switch, tinted ink.
- **App-wide:** the tint is Taskeni ink; every `Form` is a native grouped form (`WebFormStyle` is no longer the default).
- **System lists** (inset grouped, white rows on the sage page): My tasks (a section per due group), Search (Recent, Boards, Tasks), Inbox (a section per task's updates), Activities (a section per day). Members and Settings were already forms. Each list's filters and summary sit in its first section header, which isn't clipped to a row's rounded corners.
- **Native swipe actions** inside lists (`tkInList`): Done on the leading edge and Tomorrow / Next week on the trailing edge for tasks; Read / Unread and Archive for Inbox cards. Home's cards, outside lists, keep the drawn swipes.
- **Task page:** grouped sections in the inset-grouped look (white, 24pt corners, on the sage page): the title, the details with Mark complete and Copy link, the description, each checklist, time, links, files, comments and activity. It keeps its scroll view rather than a `List`, so jumping to a comment and the page's measurements still work.
- **Settings pages** keep 24pt clear at the end, so a focused field isn't left at the keyboard's edge (native forms scroll it only that far).
- **Not in Phase 3:** the Inbox tabs (Activity, Bookmarks, @Mentioned) and Quick add's header are still drawn; type is Phase 4.

### Phase 4 as built

- **One scale on both devices, at Apple's text-style sizes** (`TK.Font` in `App/Kit/TKTokens.swift`). The iPhone's 1.2× factor and the iPad's web sizes (`TypeScale.factor`, `TypeScale.scaled`) are gone, so iPhone and iPad text is the same size at the same Dynamic Type setting, as in system apps. Every style scales with Dynamic Type.
- **UI is San Francisco**, through the system text styles (so it gets SF's optical sizes and tracking):

  | Token | Text style | Default size |
  | --- | --- | --- |
  | `headline` | Headline | 17 semibold |
  | `body`, `bodyMedium` | Body | 17 |
  | `secondary`, `secondaryMedium` | Subheadline | 15 |
  | `label` (medium), `meta` | Footnote | 13 |
  | `caption` (medium), `captionRegular` | Caption 1 | 12 |

  Caption 2 (11pt) is left to the system's tab bar.
- **Content stays Geist**, at Apple's sizes and relative to the matching text style:

  | Token | Use | Size, relative to |
  | --- | --- | --- |
  | `display` | big numbers | 34 light, Large Title |
  | `displaySm`, `title` | figures, page and task titles | 28 light, Title 1 |
  | `heading`, `number` | names and section heroes, stat figures | 22, Title 2 |
  | `taskTitle`, `taskTitleMedium` | a task in a list row (My tasks, Search, Inbox, Trash, Analytics, `TaskRow`) | 17, Body |
  | `taskTitleSm`, `taskTitleSmMedium` | a task on a card (board cards, the List, Table and Timeline views and the board composer, Home's and Team's cards, Activities, subtasks, Quick add, Workload) | 15, Subheadline |

- **Bars and tabs use system text.** `iOS/Taskeni/Appearance.swift`, which put Geist into navigation titles, large titles, tab bar items, segmented controls, search fields and bar buttons, is deleted.
- **Icons:** Lucide icons are drawn 10% over their web size on both devices (`TypeScale.icon`), as they sit next to 17pt text now; before, only the iPhone's were.
- **Largest text (AX-L), iPhone:** Home's notification card now wraps its title and both buttons in full ("Turn on", "Not now"), where Phase 1 truncated them.
- **Known, not changed:** the board Timeline's task column (172pt on iPhone, fixed 46pt rows) truncates longer titles, as it did before; it doesn't grow with Dynamic Type. The iPad screenshot tour's landscape captures come out sideways and cropped to a portrait frame (an XCUITest limit), so review iPad from the portrait captures.

### After Phase 4: the bottom tab bar on iPad (2026-11-21)

- **The owner asked for the bottom bar on iPad too**, and chose it over keeping the sidebar in landscape. iPad now navigates as iPhone does: Home, My tasks, Boards, Inbox and Search in a bottom tab bar in both orientations; a board opens inside Boards with a back button; Team, Activities, Reports, Members and Settings are pushed from the account menu.
- **How:** iPadOS has no bottom placement for a regular-width tab bar (it draws one at the top, or a sidebar). `AppShell` gives the `TabView` the compact width class, so it takes its iPhone layout, and gives each tab's `NavigationStack` the real width class back, so pages keep their iPad layouts (Home's two columns, the board's wider header). Keni's inspector and the sheets sit outside the override, so Keni is still an inspector beside the page on iPad. The style is `.tabBarOnly`.
- **Removed:** the iPad sidebar (the board tabs grouped by Starred and category, the Workspace section), its board context menu and board-settings sheet (both still on All boards), `wideAtLaunch`/`defaultAdaptableTabBarPlacement`, the board's iPad title row in its own bar (the name is the navigation bar's inline title on both devices), `Router.usesSidebar`, and the iPad's tabbed Settings page (`WebSettingsTabs`): Settings is the native grouped form on iPad too, pushed from the account menu. `Router.wide` now says only that pages should take their wider layouts; `go(.board(id))` opens the board inside Boards, and workspace pages are always pushed.
- **Tests:** `IPadLayoutUITests.testTabBarSitsAtTheBottom` (portrait and landscape); the page-text helpers now leave out the tab bar instead of a sidebar column; the router unit tests check boards and workspace pages open the same way on both devices. `TaskeniUITests`' tab-bar flows no longer skip on iPad (they still need a local backend token).

### Corner radii match the web (2026-11-21)

- **The web's real scale is skin.css's, not tokens/radii.css:** xs 2, sm 3, md 4, lg 5, xl 6, 2xl 7, 3xl/4xl/pill 8 (skin.css loads later and redefines the variables; the size comments in radii.css are out of date). `TK.R` already had that scale; it now also names each component's radius (`TK.R.button(size)`, `field(height:)`, `segmentTrack`/`segmentThumb`, `checkbox`, `menuItem`, `tooltip`, `popover`, `list`, `dialog`, `tile(size)`), and the iPhone-only 10pt control corner is gone. Corners are the same on iPhone and iPad; only touch sizes differ.
- **System shapes overridden:**
  - Buttons and icon buttons keep the system styles with `.buttonBorderShape(.roundedRectangle(radius:))`: 4 / 5 / 6 by size (iOS 26 drew capsules and circles).
  - The segmented control is drawn again (`TKSegmented`, track 5, thumb 4 or 3); the system one is a capsule.
  - The search field is 6, not a capsule; fields are 5 at 36pt and 6 at 44pt on both devices.
  - The checkbox is the web's rounded square (3), not a check circle.
  - Sheets use `presentationCornerRadius(8)`, the web's dialog corner (`tkSheet`, `tkPanel`, `tkPageCover`, Keni, sign-in, analytics, import).
  - Lists: `TKWebList` (`App/Kit/TKWebList.swift`) replaces the inset-grouped `List` in My tasks, Inbox, Activities and Search. It is still a system `List` (`.grouped`, so cells don't clip), with each section drawn as a white group with the web's list corner (7) in the rows' backgrounds, hairlines inset to the text; swipe actions, context menus and pull to refresh stay. Rows that sit on the page mark themselves `.tkListPlain()`.
  - Forms: every `Form` uses `WebFormStyle` again (white groups with the web's settings corner, 8), app-wide and in sheets; menu pickers in it show their label on the left (`WebPicker` as a `LabeledContent`).
- **Other corners brought to the web's:** task page sections 24 → 8; comment box and send button 23 / circle → 5; Home's date tile is a flush 58pt strip clipped by the ticket's 7, as on the web; list and table containers and Boards tiles 8 → 7; tooltips 10 → 4; menu rows 5 → 4; date-picker cells 5 → 4; attachment row 6 → 5 and icon 5 → 4; Keni's question bubble 8 → 6, proposed changes 8 → 5, link box 5 → 4; workspace tiles and square avatars use the web's min(5, size / 4); the toolbar account avatar is a rounded square, as the web's account button; the share extension's button 14 → 6.
- **Mac:** the menu bar's native views use `MacTheme.R`: rows 8 → 4, tab switcher track 8 → 5 and thumb 6 → 4, quick add field 10 → 6, timer banner 10 → 6, board dot 2.5 → 2; the window's error page button 10 → 6. The window itself is the web app.
- **Web:** `InfoTip` used an undefined `--radius-full`; it's `--radius-md` now.
- **Still the system's (no way to set a radius without dropping the system control):** the tab bar, toolbar buttons (Liquid Glass), `Menu` and context menus, alerts, the share sheet, and the Mac's windows and popovers.
- **Web inconsistencies left as they are (the web is the reference):** cards and panels are 8 in some places and 7 (`--radius-2xl`) in others; "pill" is 8px in the tokens but 999px (a true capsule) on filter chips; generated screens hard-code px values; the Home focus deck is 10.
