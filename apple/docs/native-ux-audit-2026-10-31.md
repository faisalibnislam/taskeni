# Taskeni iPhone and iPad UX audit

The native apps need a stronger hierarchy and more coherent platform behavior. The most consequential problem is how much interface appears before useful work: the captured iPhone Home screen shows a notification request and an oversized progress gauge before any task. The iPad portrait layout repeats this hierarchy inside a narrow content column. The source also contains custom navigation, sheets, forms, and gesture handling designed to reproduce the web interface.

The recommended direction is a calm, warm productivity app with Taskeni's sage palette and identity, native navigation and presentation behavior, readable typography, and compact summaries that put tasks within immediate reach.

## Scope and evidence

- Repository baseline: main, commit 2535eb9. The working tree was clean at the start.
- Scope: native iPhone and iPad app. Web and Mac behavior and design are protected.
- User brief: improve overall polish, navigation and layout, and touch interactions substantially while retaining the product structure. Quality references supplied by the user: Apple Music, Apple TV, Things, Netflix, and Craft. The user delegated final design judgment.
- Source inspection: Apple target configuration, app entry, routing and state, design foundations, custom controls and overlays, Home, My Tasks, board directory and board views, task detail, capture, Inbox, Search, Settings, sign-in, and current UI tests.
- Runtime evidence: current source built successfully and launched with Debug sample data on the iPhone 18 Pro and iPad Air 11-inch (M4) simulators, using the installed iOS 27.0 runtime. Screenshots below come from this build, not the older screenshots already in apple/docs.
- Validation: iOS Simulator Debug build passed; TaskeniKit passed 75 tests across eight suites. The build emits existing warnings, including actor-isolation warnings in Appearance.swift.
- Boundaries: screenshot inspection does not establish animation quality, physical-device responsiveness, VoiceOver correctness, or live backend correctness. No production data was changed. Authenticated UI tests were not run; they require a local backend and token. Landscape, window resizing, accessibility settings, and physical-device gestures remain to be tested during implementation.

The current source takes precedence over apple/README.md, which still describes some earlier web-shell architecture. In apple/project.yml, apple/App is included by Taskeni-iOS, while the current Mac application loads the web interface through its separate macOS sources. TaskeniKit and apple/Shared cross that boundary and need extra care.

## Findings

| Priority | Finding and evidence | Effect | Required direction |
| --- | --- | --- | --- |
| High | iPhone Home puts notification permission education and the large GlanceCard before YourTasksCard. See apple/App/Home/WebHomeView.swift:32 and :59 and the current Home screenshot. | The first viewport does not show a task despite having assigned work. | Keep Home, its summaries, and Keni, but put useful tasks in the initial viewport and make progress and permission education subordinate. |
| High | iPad uses a fixed 248-point sidebar, with Home cards wrapping at web-derived minimum widths. See apple/App/Shell/SplitShell.swift:16 and apple/App/Home/WebHomeView.swift:50. | On the captured 11-inch iPad in portrait, the gauge dominates a long stack and the top search prompt truncates. | Use native adaptive navigation and lay out content according to its actual remaining width. Treat portrait and narrow windows as designed layouts. |
| High | Phone navigation is five icon-only destinations plus separate AI and add buttons. See apple/App/Kit/TKShell.swift:56 and apple/iOS/Taskeni/TaskeniApp.swift:179. | Seven competing affordances occupy the bottom edge; destinations have no visible names. The fixed horizontal composition consumes approximately 356 points before any outer margin. | Restore labeled native tabs for the existing primary destinations. Separate destinations from actions; integrate compose and Keni into a coherent toolbar hierarchy. |
| High | Home and My Tasks share homePath. Tab selection calls Router.go, which clears the destination's path even when switching from another tab. See apple/App/Router.swift:11, :85, :100 and apple/iOS/Taskeni/TaskeniApp.swift:196, :248. | Code does not provide independent preserved stacks for those destinations. A return to a tab can lose the user's place. | Give destinations independent navigation state; preserve stack and scroll state on switching. Define deliberate active-tab reselection separately. Add behavioral regressions. |
| High | tkPage hides the system navigation bar. A retroactive UINavigationController extension takes over interactivePopGestureRecognizer for navigation controllers app-wide. See apple/App/Kit/TKShell.swift:8 and :31. | Native navigation behavior depends on a broad workaround, increasing gesture and presentation regression risk. | Restore native navigation bars and interactive back behavior; remove the override after replacement. Verify cancelled as well as completed back gestures. |
| High | Sheets, dialogs, and pickers use transparent fullScreenCover hosts and manual drag, scrim, and timed dismissal logic. See apple/App/Kit/TKOverlays.swift:8, :39, :100. | Keyboard avoidance, scroll-to-dismiss handoff, focus, layering, and draft protection require custom coordination. Gesture defects are a risk to verify, not proven by these screenshots. | Use system sheets, popovers, menus, alerts, and confirmation dialogs where appropriate. Preserve editing drafts and domain-specific picker semantics. |
| High | BoardScreen pins back, title, visibility, view switcher, search, filter, and quick filters above board content. See apple/App/Board/BoardScreen.swift:106. Inbox similarly renders several rows of controls before messages, visible in its current screenshot. | A large part of the screen is navigation and filtering rather than work. | Establish one primary title/action tier; disclose advanced filters and view selection through native menus or sheets. Preserve every capability. |
| Medium | TypeScale maps multiple web font sizes into a few phone sizes, while iPad keeps web metrics. See apple/App/Design/Theme.swift:169 and apple/iOS/Taskeni/TaskeniApp.swift:15. | Different semantic roles can become similarly sized on phone, while iPad remains comparatively dense. | Define a semantic native type scale, retain recognizable brand typography where useful, and test actual Dynamic Type layouts. |
| Medium | Theme, Web, and TK provide overlapping colors, sizing, and control conventions; WebFormStyle replaces native form layout globally. See apple/App/Design/Theme.swift, WebStyle.swift, WebFormStyle.swift, and apple/App/Kit/TKTokens.swift. | Screens carry a mixture of web cards, custom fields, custom system-like controls, and system views. | Establish one iOS design contract and migrate active native call sites coherently. Use native form semantics and consistent label, value, and action treatment. |
| Medium | Board directory cards reserve two description lines even when the description is absent. See apple/App/Boards/BoardsView.swift:130. | The current screenshot shows repeated large blank regions and low information density. | Use content-sized compact board rows/cards on iPhone; a measured grid on iPad. Preserve titles, privacy, stars, summaries, and actions. |
| Medium | PhoneShell adds 92 points of bottom clearance while several pages add another 120 points. See apple/iOS/Taskeni/TaskeniApp.swift:153 and apple/App/Boards/BoardsView.swift:54. | Layout compensation is scattered and can create excess blank scrolling space or inconsistent footer behavior. | Let native containers and composers own safe-area insets. Remove redundant spacer and padding workarounds only after checking every screen. |
| Medium | Task detail gives prominent space to creator metadata, seven property rows, and Copy link alongside completion. See apple/App/Task/TaskDetailView.swift:200 and :294; current task screenshot. | Useful content and actions compete, and properties read like a desktop form. | Make title, completion/status, relevant due date and people easy to scan; use a quieter compact property group and a coherent overflow menu. Keep rich content and comments. |
| Medium | Some directly drawn iPad controls use small frames: sidebar destinations are 36 points high and top-bar account/Inbox buttons are 36 by 36. See apple/App/Shell/SplitShell.swift:133, :173, :376, :396. | Touch ergonomics are inconsistent even though many TKIconButton call sites already provide 44-point targets. | Audit actual hit regions on both devices and keep compact visuals inside sufficiently large, non-overlapping touch targets. Do not assume all custom controls are undersized. |
| Medium | Table and timeline rely on fixed row heights and frozen title widths. See apple/App/Board/BoardTableView.swift:17 and BoardTimelineView.swift:12. | Accessibility text and small windows risk clipping or an unhelpfully small remaining data viewport. | Make dense views deliberately adaptive, with readable alternatives and accessible navigation while retaining all five board modes. |
| Medium | iPad assistant uses a fixed 440-point overlay; app state and router ownership are global even though a task WindowGroup exists. See apple/App/Shell/SplitShell.swift:39, apple/App/AppState.swift:26, and apple/iOS/Taskeni/TaskeniApp.swift:34. | Resizing and independent-window behavior need explicit verification. Existing code alone does not prove an observed multiwindow defect. | Adapt assistant presentation to available space; keep navigation, drafts, and presentation state isolated by scene where needed, while sharing domain data. |
| Medium | The iPad search hint displays Command-K while TaskeniCommands binds Search to Command-F. Existing UI tests query system tab bars and navigation bars that the current custom shell hides or replaces. | Visible affordances, keyboard behavior, and regression checks are not aligned. | Reconcile shortcuts and commands. Update UI tests to the implemented native experience, with offline fixtures that can run without production credentials. |

## Existing strengths to preserve

The app already has useful foundations: native SwiftUI content, independent board display modes, natural-language quick add, an offline capture queue, cached data, optimistic changes and Undo, drag and drop, prepared haptic generators, accessibility labels and actions in many components, some Reduce Motion handling, widgets, Live Activities, deep links, and keyboard commands.

Several comments describe earlier performance measurements and deferred view construction. They are historical implementation notes, not measurements from this audit. Re-measure before replacing these mechanisms; moving to native containers must preserve responsiveness.

## Design decision

Keep Home, My Tasks, Boards, Inbox, Search, Keni, and the secondary product areas. Improve the screen composition and native navigation around them.

- iPhone: labeled native tabs for Home, My Tasks, Boards, Inbox, and More; independent stacks; native title and toolbar treatment; a clear compose action; Keni available without a competing permanent bottom tile.
- iPad: native adaptive sidebar and content/detail navigation, a purposeful portrait composition, readable content widths, pointer and keyboard behavior, and safe transitions through compact window sizes.
- Home: compact context and useful work first. Keep progress and other insights available lower in the hierarchy. Permission education must not consume the first useful screen.
- Boards and Inbox: denser useful information with fewer repeated boxes and visible button rows. Keep essential actions evident; put secondary actions in recognizable native affordances.
- Visual character: warm sage surfaces, strong text hierarchy, restrained terracotta semantics, selective Keni yellow, and careful use of whitespace. Native materials belong in navigation and controls where useful.

This direction is consistent with Apple's guidance on [tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars), [sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars), and [sheets](https://developer.apple.com/design/human-interface-guidelines/sheets). Apple's [Liquid Glass adoption guidance](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass) supports reviewing custom navigation backgrounds and using system components; visual effects alone will not resolve the hierarchy issues.

## Current simulator evidence

All images use sample data. These are layout baselines, not production account screenshots.

| Screen | Screenshot |
| --- | --- |
| iPhone Home | [Open image](native-ux-audit/iphone-home.png) |
| iPad Home in portrait | [Open image](native-ux-audit/ipad-home.png) |
| iPhone board directory | [Open image](native-ux-audit/iphone-boards.png) |
| iPhone task detail | [Open image](native-ux-audit/iphone-task.png) |
| iPhone quick add with keyboard | [Open image](native-ux-audit/iphone-quickadd.png) |
| iPhone Inbox | [Open image](native-ux-audit/iphone-inbox.png) |

The complete implementation brief is in [Claude Code native UX prompt](claude-code-native-ux-prompt.md).
