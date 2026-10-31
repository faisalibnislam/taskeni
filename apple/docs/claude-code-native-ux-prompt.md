# Claude Code prompt for Taskeni native iPhone and iPad UX

Act as a senior Apple platform product designer and SwiftUI engineer. Substantially improve the execution, polish, and interaction quality of Taskeni's native iPhone and iPad apps. Implement and verify the changes in this repository.

The owner likes the web and Mac apps. Keep their design and behavior unchanged. Keep the native product structure and existing capabilities, while making the native apps feel carefully designed for iPhone and iPad.

The quality ambition is an app worthy of design recognition. Treat that as a standard of care, coherence, and craft; do not claim an award or guarantee one. The owner cited Apple Music, Apple TV, Things, Netflix, and Craft's iPhone app as experiences they enjoy, and delegated final design judgment. Use their clarity, responsive interaction, hierarchy, and attention to detail as inspiration. Create Taskeni's own expression.

## Read first and establish scope

Work in /Users/faisalislam/Documents/GitHub/Airly Studio/taskeni.

Read AGENTS.md, CLAUDE.md, apple/project.yml, apple/docs/native-ux-audit-2026-10-31.md, and its screenshot evidence before designing. Check the current branch and working tree and preserve unrelated changes. Revalidate findings against current code; the audit baseline was commit 2535eb9 on 2026-10-31.

Read the app entry and routes:

- apple/iOS/Taskeni/TaskeniApp.swift and Appearance.swift
- apple/App/Router.swift and AppState.swift
- apple/App/Shell/SplitShell.swift
- apple/App/Kit/TKShell.swift, TKOverlays.swift, TKControls.swift, TKTokens.swift, TKSwipe.swift
- apple/App/Design/Theme.swift, WebStyle.swift, WebFormStyle.swift, Platform.swift, Components.swift, and TaskActions.swift

Then inspect the actual screen implementations under apple/App, especially Home, Task, QuickAdd, Board, Boards, Inbox, Search, Assistant, Settings, and SignIn. Inspect remaining screens as part of the final consistency sweep.

The current app target starts from TaskeniApp.swift and compiles apple/App into Taskeni-iOS. The current Mac target uses its separate web-view implementation and does not compile apple/App as its main UI. Verify this source graph before editing; apple/README.md contains older architecture descriptions.

Allowed work: native UI and focused supporting state, navigation, accessibility, performance, and tests in apple/App and apple/iOS/Taskeni; native documentation and native UI tests. Make project configuration changes only when required and preserve target membership and signing configuration.

Protect src, public, design-reference, the Mac app, backend contracts, production data, authentication semantics, authorization, billing, storage, queue behavior, and shared extension contracts. Use web design files as read-only brand references. Any unavoidable TaskeniKit or apple/Shared change must be minimal, justified, and tested for every consumer. Preserve widgets, Live Activities, share extension, Shortcuts, push routing, and the Mac app.

This is local implementation work. Leave versions unchanged. Do not release, archive for distribution, upload to TestFlight, commit, tag, push, or deploy unless subsequently requested. Prefer local fixtures over real-account writes. If backend work unexpectedly becomes necessary, first read convex/_generated/ai/guidelines.md and explain why the native work requires it; do not expand into backend redesign.

## Product and design decisions

Make the native experience calm, warm, readable, and fast. Preserve Taskeni's sage identity, board colors, terracotta status accents, and Keni identity. Let actual work lead each screen.

Retain Home, My Tasks, Boards, Inbox, Search, Keni, team and activity views, reporting and analytics, members, settings, and existing task/board capabilities. You may reorder content within screens, reduce repeated decoration, improve action placement, and progressively disclose advanced controls. Do not remove features to make screenshots look cleaner.

Use native navigation, sheets, popovers, menus, forms, alerts, and interaction behavior as the foundation. Keep custom branded components for content where they add value. Check current Apple documentation and the installed SDK before choosing APIs; the repository app target currently supports iOS/iPadOS 26.1 and later. Use standard system material behavior where appropriate. Keep primary content surfaces legible and restrained.

Choose one semantic native typography system. Preserve Geist for brand expression and content where it reads well; let system navigation and controls follow platform conventions. Use intentional title, body, label, and metadata roles instead of applying a phone multiplier to web font sizes. Start from familiar native reading metrics, approximately 17-point body text and legible supporting text, then tune through actual screenshots. Dynamic Type, Bold Text, wrapping, and accessibility sizes must work.

Define shared native spacing, surface, divider, corner, icon, button, field, pressed, selected, disabled, loading, focus, and feedback rules. Consolidate active use of overlapping Theme/Web/TK styles enough to prevent inconsistent screens. Avoid a broad rewrite of untouched infrastructure solely to rename types.

Use size, placement, grouping, and contrast to establish hierarchy. Reserve strong fills for the current primary action and meaningful states. Avoid turning every metadata item into a chip or every region into a shadowed card. Use SF Symbols for standard platform chrome and keep Taskeni-specific marks where appropriate.

## Navigation and state

On iPhone, replace the fixed custom bottom composition with a native labeled TabView for the existing primary destinations: Home, My Tasks, Boards, Inbox, and More. Make More a real navigable destination for existing secondary areas, rather than a tab-shaped button that opens a modal menu. Keep Search easy to discover and reach from the relevant native toolbar or More screen. Keep a clear compose action accessible from primary work screens. Keep Keni easy to reach through a consistent native toolbar affordance and its contextual Home action, without competing as a separate permanent bottom tile.

Give every tab its own NavigationStack and path. In particular, separate Home and My Tasks paths. Switching tabs must preserve each stack, list position, query, filters, and any in-progress draft that should persist. Treat reselection of the active tab as a distinct, intentional behavior. Preserve routes from links, search, notifications, widgets, share extension, and shortcuts, including comment and property focus.

Restore native navigation titles, back buttons, and interactive back gestures. Remove the retroactive UINavigationController gesture override when the native replacement is working. Verify an edge swipe that completes and one that cancels, especially alongside row swipes and horizontally scrolling boards.

On iPad, replace the fixed web-like shell with native adaptive sidebar and content/detail navigation, using NavigationSplitView or an appropriate system tab/sidebar arrangement. Retain familiar destinations, starred boards, and board categories. Use the available content width after navigation to determine layout. Design portrait, landscape, narrow windows, and sidebar collapse deliberately.

Keep selections and presented task context when crossing regular/compact widths. Do not bounce the user to Home, lose the selected board, or present duplicate task details during resizing. Support pointer hover, secondary click, focus, keyboard commands, Escape, and discoverable shortcut hints. Reconcile the existing Command-K hint with the actual Search shortcut.

Preserve opening a task in a separate iPad window. Keep navigation, focus, draft, and modal state scoped to the relevant scene, while sharing account and domain data. Verify independent windows; make focused ownership changes where needed, rather than rebuilding the entire data architecture.

## Home and My Tasks

Home must show useful work immediately. In the current sample-data baseline, the notification card and gauge push all tasks below the iPhone's initial viewport. Fix that composition.

Create a concise native title/context area and a compact summary of overdue and upcoming work, followed immediately by a useful task or short task list. Keep the existing progress information and other Home capabilities available with lower visual priority. Keep Catch me up visible but secondary to the user's work.

At default text size, when assigned tasks exist, at least one complete actionable task must appear in the initial viewport on a small supported iPhone, a standard iPhone, a large iPhone, and an 11-inch iPad in portrait. Notification permission education must not defeat this condition. At accessibility sizes, prioritize readable content and sensible scroll order rather than shrinking type to satisfy the same density.

Keep notification education contextual and compact, and request permission only after an explicit relevant action. Do not turn it into a startup system permission prompt.

Make My Tasks an excellent daily task list: readable titles, quiet board context, clear due/priority signals, reliable completion targets, and understandable group headings. Retain all filtering, sorting, rescheduling, and task actions. Use a compact filter summary and native filter affordances instead of an ever-growing horizontal ribbon. Keep Home overview and My Tasks comprehensive list distinct.

## Boards and board modes

Make the board directory efficient to browse on phone. Remove reserved blank description space for boards without descriptions. Use content-sized rows or compact cards, with readable board name, privacy, meaningful counts, star, and overflow actions. Avoid nested interactive buttons inside a larger button. On iPad, use an adaptive grid or list with deliberate card proportions and a useful density.

Reduce the board header's vertical burden. Show the board identity, current mode, and primary action clearly; move advanced view selection and filters into native menus, toolbars, or sheets. Preserve all five modes: Board, List, Calendar, Timeline, and Table. Preserve archived boards, board creation, templates, settings, sharing, automation, ordering, stars, and role restrictions.

Keep the phone Kanban experience legible, with coherent horizontal paging and vertical scrolling inside columns. Tapping opens a task; completion and overflow actions must not also navigate. Dragging and dropping must not accidentally trigger a tap, menu, or back gesture. Provide accessible alternatives to drag and drop.

Make Calendar, Table, and Timeline useful within the available width. Keep understandable headers, readable task labels, clear selection, and deliberate horizontal scrolling. Fixed row heights must adapt at larger text sizes or offer an equivalent readable presentation. Retain each mode's functionality and remembered selection.

## Task detail

Build a coherent native task detail experience with strong title hierarchy, obvious status/completion, readable description, useful property grouping, checklists, subtasks and dependencies, files, time tracking, comments, and history. Preserve all existing editing and permission behavior.

Make due date, assignees, priority, list, and labels easy to inspect and edit without letting equal-weight property rows overwhelm the content. Move secondary metadata and utilities, such as creator details and Copy link, into a quieter hierarchy. Keep completion prominent and distinguish it from sharing utilities.

Use native menus or anchored popovers for small choices on iPad and appropriately sized sheets for richer edits. Keep date-only values, due times, locale display, recurrence, and natural-language parsing semantics correct; presentation changes must not reinterpret stored dates or timezone rules.

Keep the comment composer integrated with the safe area and keyboard. Support multiline input, mentions and existing comment behavior, scrolling to the focused comment, and dismissal without accidental submission. Preserve edits across ordinary navigation and presentation transitions. Show a clear saving or failed state when relevant and prevent duplicate mutations.

## Quick add and presentation

Replace custom transparent full-screen sheet hosts with system presentations where appropriate. Use proper sheet sizing, scroll handoff, keyboard avoidance, grabber behavior, interactive dismissal, and accessibility focus. Use anchored popovers on iPad when the action benefits from its source context. Alerts and confirmations should use the corresponding native patterns.

Keep one coherent presentation route per scene so adjacent sheets do not compete or require hard-coded delays to chain. Present a replacement only after dismissal completes. Protect meaningful unsaved drafts with restoration or a discard confirmation where appropriate.

Quick add must remain exceptionally fast. Preserve the natural-language parser, live interpretation, board context and default board, repeat capture, offline queue, retry/removal, and server error behavior. Focus the field at a reliable presentation lifecycle point. Keep Create task visible with the software keyboard and large text. Make explicit properties understandable to people who do not know the syntax.

Keep the typed draft when a request fails. Prevent duplicate submission and distinguish queued offline work from server-created work. Dismissal and cancellation must not create tasks. Do not change parser or queue semantics as a side effect of polishing the sheet.

## Inbox and remaining screens

Reduce the control wall above Inbox content. Establish clear message grouping, unread state, and hierarchy. Keep Activity, Bookmarks, Mentioned, search, filters, reply, like, bookmark, remind, mark read, archive, and bulk actions available, with secondary controls disclosed through recognizable native affordances. Keep Undo and errors reliable.

Make Search feel native, with useful focus, typing, cancellation, clear, recent searches, loading, results, and no-results behavior. Preserve keyword/smart-search behavior already supported by the implementation and permissions.

Bring Settings into a native grouped hierarchy. On iPad, replace the wide horizontal strip of settings categories with a clear navigation/detail organization. Preserve all account, security, workspace, member, appearance, integration, API, plan, data, and sign-out capabilities, including hidden advanced debug controls and role restrictions.

Review sign-in and onboarding, Keni, team and person views, workload, reports, analytics, activity, import, Trash, and board administration for consistency with the new foundations. Reuse the new patterns and retain their real functionality. Keep native authentication and provider rules intact. Preserve Keni's proposal review and acceptance controls and distinguish generated text, proposed actions, execution, and errors.

## Touch, motion, accessibility, and performance

Use immediate, restrained pressed feedback; coherent selection; physically understandable transitions; and sparse meaningful haptics. Audit existing feedback before adding more. Confirm irreversible or consequential actions appropriately. Do not communicate success before a mutation has the corresponding accepted or explicitly pending state.

Prefer native swipe actions and context menus when they fit. If a custom gesture remains necessary, justify it and verify tap, long press, horizontal swipe, vertical scroll, back swipe, cancellation, and pointer behavior. A gesture-only action needs an accessible alternative.

Provide at least a 44-by-44-point effective touch region for ordinary interactive targets on both iPhone and iPad, with enough separation to avoid overlap. A larger invisible hit region is acceptable only if it does not steal neighboring touches. Account for smaller displayed affordances that already have larger hit regions.

Test VoiceOver labels, roles, values, actions, heading order, modal focus, and focus restoration; Dynamic Type through accessibility sizes; Bold Text; Increase Contrast; Reduce Transparency; and Reduce Motion. Ensure text and essential UI contrast in light and dark appearances. Color must not be the only status signal. Apply Reduce Motion consistently, including direct animations and content transitions.

Keep keyboard and safe-area behavior local to the active scene. Reassess the window-wide keyboard-dismiss tap recognizer and global appearance overrides; avoid broad gesture interception when native focus and scrolling behavior can do the job.

Preserve cached content during refresh, optimistic changes with rollback, Undo, offline capture, and clear recovery states. Scope observations, use stable identity and lazy containers where useful, avoid synchronous file/network work on the main thread, and cancel obsolete asynchronous work. Keep deferred construction or caching that actually helps, and re-measure before removing it.

Measure launch-to-useful-content, first and subsequent tab switches, task opening, long-list scrolling, and sheet/keyboard transitions on consistent devices and data. Use Instruments or available runtime evidence to identify hitches. Report measured results with device, build configuration, and method. Simulator screenshots alone are not proof of smooth motion or physical-device performance.

## Implementation workflow

1. Establish the source/build baseline and a screen/capability inventory. Capture comparable before screenshots and a few interaction recordings using sample/local data. Mark existing limitations.
2. Write a concise native design contract and implementation sequence in the Apple docs. Specify iPhone and iPad layouts, action placement, type, surfaces, navigation preservation, and presentation behavior. Make the design calls using this brief, then continue implementing without waiting for routine design approval.
3. Implement the shell, independent routing, native presentation foundations, and semantic design primitives. Migrate Home, My Tasks, task detail, capture, boards, and Inbox through complete flows.
4. Complete the remaining screen consistency sweep. Remove superseded active styling, obsolete spacing workarounds, and gesture overrides only after checking their replacements. Avoid leaving half the app on the old interaction system.
5. Add focused behavior tests and run the verification matrix below. Inspect screenshots at normal device scale and exercise the interactions; fix the issues you find. Do another visual consistency pass before delivery.

Prefer a cohesive, measured implementation over a few isolated attractive screens. Reuse the current data and domain logic. Do not stop at a proposal, design tokens, mock screenshots, or a compiling shell.

## Verification requirements

Use installed simulator destinations, not assumed device names. The following commands illustrate the current project entry points:

~~~sh
xcodebuild -project apple/Taskeni.xcodeproj -scheme Taskeni-iOS \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /private/tmp/taskeni-native-ux-build \
  CODE_SIGNING_ALLOWED=NO build

swift test --package-path apple/TaskeniKit \
  --scratch-path /private/tmp/taskeni-native-ux-tests
~~~

Regenerate the checked-in Xcode project with XcodeGen only if project.yml changes require it, and inspect the generated diff. Preserve versions, bundle IDs, target membership, signing, and entitlements. Run the existing release consistency check if project metadata changes.

Existing Debug fixtures support --demo-data and sections such as home, boards, inbox, search, task, and quickadd. Reuse them, but inspect which operations and screens are actually stubbed. Extend isolated local fixtures when needed for editable boards, loading/error/offline states, role variants, long titles, many tasks, and deterministic tests. Do not treat screenshots of fixtures as backend verification. Keep fixtures and test-only controls out of Release behavior.

Current UITests require a local backend/token and contain selectors for an older shell. Update them to the new native UI using meaningful accessibility identifiers. Make core navigation, layout, and presentation tests run against isolated fixtures without production credentials. Keep authenticated integration tests separate and report skipped coverage accurately.

Verify at least these behaviors:

- Navigate from a scrolled Home list into a task, switch to My Tasks and open another task, then return to each tab. Each stack, task context, and scroll position remain correct.
- Open a board and all five modes; filter, clear filters, open a task, return, complete and undo, reschedule, and use both accessible and drag/drop movement where supported. View and selection state persist.
- Quick add opens from Home and a board with correct context. Parse the example syntax, switch board, create exactly once in local data, repeat capture, cancel, dismiss with a draft, retry after failure, and exercise offline capture and reconnect. Drafts and queue entries behave correctly.
- Task title and property edits, checklists, comments, timer, file presentation, overflow, and Undo retain existing behavior; keyboard and presentation changes do not trigger unrelated actions.
- Open an Inbox notification to the correct task/comment/property; reply and use read/archive/bookmark/remind flows with error recovery.
- Deep links, push-route handling, widget/shortcut routes, Search results, Keni presentation, and Settings routes reach the right place in both compact and regular layouts.
- Resize iPad across compact/regular widths with a task and with a sheet open. Test sidebar collapse, portrait/landscape, a narrow multitasking window, hardware keyboard, pointer, and a second task window.
- Exercise interactive back completion/cancellation, sheet scrolling/dismissal, dirty-draft protection, and gestures near screen edges. No double action, unexpected navigation, or lost draft.

Layout and accessibility matrix:

| Dimension | Required coverage |
| --- | --- |
| Devices | Smallest supported iPhone layout, standard and large iPhone; 11-inch and larger iPad |
| OS | Minimum deployment runtime when available and newest available runtime |
| Layout | Phone portrait and landscape; iPad portrait, landscape, sidebar expanded/collapsed, narrow resizable window |
| Appearance | Light and dark; Increase Contrast and Reduce Transparency |
| Text | Default, larger ordinary text, and accessibility sizes; Bold Text |
| Input | Touch, software keyboard, iPad hardware keyboard, pointer, VoiceOver |
| Data | Empty, typical, long titles/content, many tasks, loading, cached refresh, failure, offline/pending, restricted roles |

Cover representative combinations intelligently and report exactly which were exercised. If a runtime, physical device, account, or tool is unavailable, continue independent work and identify the specific remaining check. Do not claim a physical-device performance or accessibility pass based on compilation.

## Acceptance and delivery

The result must retain the product's structure and capabilities, put meaningful work in the first Home viewport at default text size, provide independent native navigation stacks, adapt deliberately to iPad windows, and use a coherent interaction and visual system throughout the native app.

Primary actions must be discoverable, touchable, and stable with the keyboard visible. Content must clear navigation and composers through correct safe-area ownership. Native gestures, focus, accessibility, data integrity, offline behavior, and Undo must survive the redesign. The web and Mac app must remain unchanged.

Deliver the implemented native changes, a short design rationale, an updated screen/capability inventory, before/after screenshots for key screens on both devices, a concise interaction and accessibility verification record, exact test/build outcomes, measured performance observations, and any remaining limitations. Explicitly list any touched files outside native UI and why.

Perform a final diff audit for web/Mac changes, accidental feature loss, version/signing churn, hard-coded demo assumptions, dead active styles, duplicated presentations, and inaccessible controls. Address problems before finishing.
