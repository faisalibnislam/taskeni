# Inventory: Task page, Boards, Board views, Board admin, Timer

Source root: `apple/` (paths below relative to it). Line refs are `file:line` at the time of writing. "Kit" = TaskeniKit. "UI-free" = no SwiftUI view types (may still import SwiftUI for animation helpers).

Conventions seen everywhere: optimistic edit then background write, rollback + toast on failure (`state.toast = ToastMessage(text:, isError:)`), haptics via `Haptics.select/tap/success/warning`, tokens `TK.*`, sheets via `.tkSheet`, full-screen covers via `.tkPageCover`, confirms via `.tkConfirm`. Route to a task is `Route.task(key-or-id)` (NavigationLink value); `router.openBoard(id)` opens a board.

---------------------------------------------------------------------------
## 1. Screens, sheets, sections
---------------------------------------------------------------------------

### 1.1 BoardsView (All boards) — App/Boards/BoardsView.swift
- Purpose: board directory. Reached via the Boards root tab (`.tkRootToolbar`, `.tkBarScroll`); `router.boardsPath` is its nav stack.
- Data: per board card (`HomeData.BoardGlance` from `state.home?.boards`, fallback `state.boards`): BoardTile (icon+color), category tag, lock if private, star, name, description (2 lines reserved), "N tasks · M done", "· K overdue" (danger). Sorted by name (localizedCaseInsensitive). Adaptive grid min 280 (iPhone) / 300 (iPad regular); 1 column on phone.
- Header: "New board" button (hidden for role `guest`; `AccountStore.shared.myRole`), segmented Active/Archived (`showArchived`). At accessibility type sizes New board stacks under title.
- Controls:
  - Tap card -> `router.openBoard(id)`. a11y id `board.card.<id>`.
  - Star button -> `toggleStar` (optimistic via `starOverrides`, then `BoardAdmin.setStarred`, `state.refreshHome()`; failure reverts + `errorAlert`). Label "Star/Unstar <name>".
  - ellipsis Menu + long-press contextMenu = `BoardMenu`: Open, Star/Unstar (`BoardAdmin.setStarred`+`refreshHome`), Board settings (opens `BoardSettingsView` in `.tkPageCover`), Copy link (`state.server.appURL(path:"/b/<id>")` -> `Clipboard.copy`, toast "Link copied"). `BoardMenu` also used by iPad sidebar.
  - Archived tab: rows (tile 60% opacity, name, "Restore" -> `BoardAdmin.setArchived(id,false)`); empty "No archived boards".
  - Pull to refresh: `state.refreshAll()` + `admin.load()`.
  - New board -> `NewBoardSheet` cover; on create `router.openBoard(newId)`.
- States: loading = 4 skeleton cards while `state.home == nil`; empty = TKEmptyState "No boards yet / Start from a template" + "New board"; error = `errorAlert($error)`.
- iPad: padding 32, taller top pad, smaller New board button; grid min 300.

### 1.2 NewBoardSheet — App/Boards/BoardSettingsView.swift:50
- Form: BoardTile preview + name field (autofocus); "Start from" (NavigationLink -> `TemplatePicker`, rows = tile, name, lists joined " · ", check; a11y hint = template detail); "Visible to" `WebPicker` (workspace = "Everyone here" / private = "Only people I add"; default `AccountStore.shared.workspace?.defaultVisibility`); footer "Lists: ..."; `BoardLookPicker` (colour grid from `BoardStyle.palette`, random initial; icon grid from `BoardAdmin.icons`, 40 icons). Changing template sets icon to template icon.
- Actions: Cancel; Create (disabled when name blank, spinner while working) -> `BoardAdmin.createBoard(name:template:color:icon:visibility:)`, `Haptics.success`, dismiss, `onCreated(id)`. Errors `errorAlert`.

### 1.3 BoardScreen (one board) — App/Board/BoardScreen.swift
- Purpose: host for the 5 views. Reached via `Route` board (`router.openBoard`, Boards tab, home cards, task breadcrumb). `RouteView` keys screen by boardId. Owns one `BoardStore`.
- Nav bar: title = board name (`store.detail?.name` -> `glance?.name` -> `state.boards` -> "Board"); subtitle "Private board" when private; inline title. Trailing: star toggle (`BoardAdmin.setStarred` + `state.refreshHome`, tint warning when starred, labels "Star/Unstar board"); iPad only (non-compact) and people present: "Invite" -> opens settings cover; fixed spacer; More menu; "New task" (+) a11y id `board.newTaskButton` -> `router.quickAddBoardID = boardId; router.showQuickAdd = true`.
- More menu: New list (sheet `TKNameForm` -> `store.addList`), Copy link + Share… (`ShareSheet([store.webURL])`, medium/large detents), Invite people + Board settings (both -> `BoardSettingsView` in `.tkPageCover` inside NavigationStack).
- Header bar (`.tkHeaderBar`, scrolls nothing; hidden/folded to nothing while `composing` = board view && `store.composingInList`):
  - iPhone: description (2 lines; tap toggles full, markdown via `Text(.init)`); no visibility chip.
  - iPad: chip "Private"/"Workspace visible" + 1-line description.
  - View switcher: `TKSegmented` over `BoardViewKind.webOrder` (Board, List, Table, Calendar, Timeline) -> `switchView` sets `store.view` (persisted per board in UserDefaults `boardView.<id>`). Accessibility sizes: "View: X" Menu with Picker. iPad: segmented in horizontal scroll w/ edge fade.
  - Search field "Search this board" -> `store.search` (max 240pt on iPad) + Filter button ("Filter" / "Filter · N", a11yValue "N on"/"Off") -> `BoardFilterSheet`.
  - iPad only: quick pills Mine / Due this week / Hide done (`store.mine/dueThisWeek/hideDone`). On phone the same toggles live under "Quick" in the filter sheet.
  - Active filter chips (when `filtersActive` && !composing): "Assigned to me", "Due this week", "Hiding done", each label name, person name, priority label; tap removes (label "Remove filter X"); "Clear all" -> `store.clearFilters()`.
  - Failed adds strip (max 120pt, scrollable): per `store.failedAdds`: "Not saved · <list>", draft title, Retry -> `store.retryAdd`.
- Sheets: New list; Filters (`BoardFilterSheet`); share.
- Lifecycle: `.task { store.load() }`; `.onAppear startLiveUpdates`, `.onDisappear stopLiveUpdates`; reload quietly when Quick Add sheet closes (`router.showQuickAdd` false), when `router.boardsPath` shrinks (back from task), on `.taskeniSetBoardView` notification (object=boardId, userInfo["view"]=raw -> switchView), on `.taskeniBoardChanged` (object=boardId; posted by BoardAdmin after any write).
- Content states: error and no detail -> `EmptyState(cloud-off, "Couldn't open <name>", message, "Try again" -> load)`; no detail -> `BoardSkeleton(view)` (columns skeleton for Board; panel-row skeleton otherwise; shimmer sweep, none with Reduce Motion; a11y label "Loading the board"); else the view, `.transition(.opacity).id(store.view)`. Pull-to-refresh (`store.load(quietly:true)`) on List/Calendar/Timeline/Table, NOT on Board (horizontal scroll).
- `BoardFilterSheet` (`.tkSheet "Filters"`, max 560pt): groups Quick (Assigned to me, Due this week, Hide done), Assignees (people w/ avatar), Labels (tone dot), Priority (urgent/high/medium/low, excludes none); checkbox rows write `store.peopleFilter/labelFilter/priorityFilter` (Sets of ids / priority values) and the quick bools; "Clear all" (disabled if none) -> `store.clearFilters()`; "Done" dismiss.
- `TKNameForm` (shared one-field sheet: new list, rename list, calendar new task): autofocus after 0.3s, confirm in nav bar, dirty-guard.
- `Shimmer` modifier (public, reused elsewhere).
- iPhone vs iPad: `compact = !router.wide`; header content, quick pills, Invite button, paddings (16 vs 32) differ.

### 1.4 Board view — columns (BoardColumnsView) — App/Board/BoardColumnsView.swift
- Shows: horizontal ScrollView of list columns + "Add another list" ghost column; snaps (`.viewAligned`). Column width: iPhone `min(max(avail-56,260),340)` (next list peeks); iPad 296, gap 16 (12 phone). Side content margins 32 iPad / `TK.pagePad`.
- Column: header = ink dot, list name, count (or `count/wipLimit`, danger when over), completion-list tag icon (a11y "Completes tasks moved here") when `list.id == store.completionListId`, + button (a11y "Add a task to <list>"), ellipsis ("<list> options"). Cards in LazyVStack (8pt gap) inside a vertical ScrollView sized to content up to screen; composer/"Add task" row pinned under it (outside scroll). Empty: dashed box "No tasks yet" / "No matching tasks" when filters/search active.
- Card (`BoardCard`): optional cover image (76pt, AsyncImage `coverUrl`), label chips, title (5 lines, strike + ink3 when done), priority flag + due chip, `CardMeta` (right-aligned: files count with paperclip, checklist done/total, subtasks done/total, green when complete, AvatarStack of assignees). Pending (id prefix `pending-`) = 60% opacity, non-tappable. Drag lift = rotate -1.4°, drag shadow. a11y: combined element, hint "Opens the task".
- Actions:
  - Tap card -> NavigationLink `Route.task(key or id)` + `tkZoomSource`.
  - Long-press contextMenu: Mark done/not done (`store.setDone`), Move to > other lists (`store.move(id,to:,index:nil)`), Move to top / Move to bottom (`store.move` index 0 / nil) when applicable.
  - Drag & drop: `.draggable(task.id)` (payload = task id String, preview card width-24); drop on a card = `store.move(id, to:list, index: destination)` (before target; after it if coming from above within same list); drop anywhere else on column (header, gaps, empty) = `store.move(id,to:list,index:nil)` (end); column highlights (`targeted`, hero wash + ink border) via legacy `.dropDestination(isTargeted:)`.
  - Inline composer (`adding`): multi-line TextField (a11y id `board.newTask`), Return (newline stripped) = submit, "Add task" (disabled blank) -> `store.addTask(text, list:)` and stays focused; "Cancel". Focus state writes `store.composingInList` and `TKComposerFocus.shared.on` (header folds). Scrolls to newly added card.
  - Column ellipsis -> sheet with "Add a task" and "Rename list" -> `TKNameForm` -> `store.renameList(id,to:)`.
  - "Add another list" -> `TKNameForm` -> `store.addList`.
- States: no per-view empty beyond column text; no pull to refresh (poller covers).

### 1.5 Board view — List (BoardListView) — App/Board/BoardListView.swift
- Shows: per list a collapsible section header (chevron, name, count; a11y "<list>, N tasks", hint hides/shows) and a white panel of rows. Folded state is local `@State` (`folded` set, not persisted). iPad padding 32, dense rows.
- Row (`BoardListRow`): checkbox button (a11y "Mark done/not done", `Haptics.success` + `store.setDone`), priority dot (a11y "<Priority> priority"), title (1 line dense/iPad, 2 lines phone; strike when done), checklist done/total (dense only), up to 2 label chips (dense only), due chip, first assignee avatar (24) or spacer. Combined element + custom accessibility action Mark done/not done.
- Actions: tap row -> task (zoom source); long-press `boardTaskMenu` (see 1.9); per-list "Add task" row -> inline TextField "New task in <list>" -> `store.addTask(title,list:)` (Return keeps field open; blur with empty text closes). No drag and drop. Pull-to-refresh.
- Empty list text "No tasks in this list yet."; bottom padding 120.

### 1.6 Board view — Table (BoardTableView) — App/Board/BoardTableView.swift
- Shows: fixed left Title column (170 phone / 300 iPad; check circle `CheckCircle`+title 2 lines) and sideways-scrolling columns: List(120), Assignees(110 AvatarStack), Due(104 DueChip), Start(96 `DueText.label`), Priority(96 tinted flag pill), Labels(150, first 2 chips), Checklist(88 done/total, green when complete), Key(84). Empty cell "—" (a11y "None"). Row height 48, header 38. Panel with xxl corners/xs shadow.
- Sort: title-header button (label "Sort by <sort>") -> sheet "Sort by" with `Sort` = List (board list order then `order`), Due date (dueDate/dueTime, undated last), Priority (urgent>high>medium>low>none then order), Title (localized case-insensitive), Newest (createdAt desc). Sort is local `@State` (not persisted; default List).
- Actions: tap title -> task; check circle -> `store.setDone`; long-press `boardTaskMenu`; no inline cell editing, no drag, no column customisation/resizing.
- Perf: rows windowed via `BoardRowWindow`/`BoardScrollWindow`; rows from `store.tableRows(sortedBy:)` (cached).
- Empty: `EmptyState(table-2, "No matching tasks"/"No tasks yet", "Try clearing the filters."/"Add a task with the + button.")`. Pull to refresh.

### 1.7 Board view — Calendar (BoardCalendarView) — App/Board/BoardCalendarView.swift
- Shows: month card (header "Month Year" with numericText transition, "Today" button when not current month, prev/next arrows), weekday initials (locale first weekday), 7-col grid of days (52pt cells; selected = filled accent circle; today = ring; up to 3 dots under day = tasks due that day, grey when done, red triangles instead of dots when day is past and has open tasks (overdue); a11y "<label>, N tasks[, overdue]", selected trait). Below: agenda for selected day (title "Weekday, Month d", "Add" button, tasks sorted by dueTime as list rows panel, or "Nothing due this day."), then collapsible "No due date N" section (undated, not done).
- Actions: tap day selects; horizontal drag >40pt on grid shifts month; arrows `shift(±1)`; Today resets month+selection to `store.today`; "Add" -> sheet "New task on <date>" (`TKNameForm`) -> `store.addTask(title, list: store.lists.first, due: day)` (disabled if no lists); rows use `BoardListRow` + task link + `boardTaskMenu`. Uses `store.visibleTasks` (filters apply). Months computed in UTC gregorian with device first weekday. No drag-to-reschedule. Pull to refresh.

### 1.8 Board view — Timeline (BoardTimelineView) — App/Board/BoardTimelineView.swift
- Shows: left fixed name column (240 iPad / 172 phone; title + list name) with "N tasks" header; right horizontally scrolling grid: header with month abbreviation on 1st/first day + day numbers (today highlighted accent chip), weekend shading, day hairlines, a today line (highlight, 2pt); bars from start to due (one day if only one date), colour per list (`BoardStyle.palette[(listIndex*5+2) % count]`), done bars 45% opacity, strike; title inside bar only if width >= 64; a11y "<title>, N day(s)". Opens scrolled to today-2 days. Footer text "N task(s) has/have no dates, so ... shown." Scaled metrics (dayWidth 34, rowHeight 46, headerHeight 50) follow Dynamic Type.
- Actions: tap name or bar -> task; long-press `boardTaskMenu`; no drag/resize of bars, no zoom. Pull to refresh.
- Empty: `EmptyState(chart-column, "Nothing on the timeline yet", "Give tasks a start or due date and they show up here as bars.")`.
- Range: first day = min(start/due, today) - 7; last = max(...)+21; dayCount clamped 30...400. Sort: open first, by start, then order; done last.

### 1.9 Shared task context menu — `BoardTaskMenuItems` / `.boardTaskMenu` (BoardCard.swift:70-)
Mark done/not done (`store.setDone`), Move to > lists with check on current (`store.move(...,index:nil)`), Copy link (`store.taskURL(task)` -> `Clipboard.copy`, toast "Link copied"), Share… (`ShareSheet`, medium/large). Used by List, Table, Calendar, Timeline. Columns view uses its own `cardMenu` (adds Move to top/bottom, no Copy/Share).

### 1.10 TaskDetailView (task page) — App/Task/TaskDetailView.swift
- Purpose: full task. Reached by `Route.task(key)` from board views, home, notifications, search, refs, deep links, `openWindow(value: key)` (multi-window on iPad/Mac). Tab bar hidden (`.hidesTabBar()`). Nav title = task key, inline. Toolbar: spinner while saving; More menu.
- Load: shows `state.taskDetailCache[key]` immediately, then `state.taskDetail(key)`; also `state.boardDetail(boardId)` (people/labels/lists for pickers) and `timers.entries(key)`. Caches detail back on change. `RecentTasks.add(key:title:detail:)` on each load. Pull to refresh. Page below description is built one runloop later (`restShown`) for push-transition speed.
- States: loading skeleton (5 property rows); error `EmptyState(triangle-alert, "Couldn't open <key>", msg, "Try again")` only if nothing cached; save failures toast + reload. `canEdit == false` disables title, properties, buttons, checklist ops, time controls.
- Layout: single column cards (max 860, padding 12 phone / 32 iPad regular), a11y id `task.card` on the container.
- Focus/flash: `router.taskFocus[key|id|d.key]` values `"c-<commentId>"`, `"a-<activityId>"` (also expands History), `"tf-assignees"`, `"tf-due"` -> scroll to middle and pale amber flash fading ~2s (reduce motion = no fade animation).
- More menu: Open on board (`router.openBoard`), Open in new window (if `supportsMultipleWindows`: `openWindow(value: key)`), Copy link (`state.taskURL(boardId,id)` + toast), Share… (`ShareSheet`).
- Comment composer pinned (`safeAreaInset(.bottom)`), a11y id `task.composer`, placeholder "Add a comment…", send label "Send comment".
- Full property/section breakdown in section 2.

### 1.11 Pickers — App/Task/Pickers.swift (all shown in `.tkSheet`, dismiss with `\.tkDismiss`)
- `DueDateSheet(due,time,today,showsTime,title,onSave)`: `DueTimePanel` (quick shortcuts + month grid + optional time); every pick saves immediately and sheet stays open; picking a time with no date sets date = today; Clear removes date+time. Used for Due ("Due date", with time) and Start ("Start date", no time, no shortcuts).
- `PeoplePickerSheet(people,selected,onSave)`: search "Search people", rows avatar+name+check, tap toggles and saves immediately (`Haptics.select`); spinner while board people not loaded; "No one matches" empty.
- `LabelPickerSheet(labels,boardId,selected,manage,onSave)`: checkbox rows with `LabelChip`, toggles by label NAME and saves immediately; one-time tip per board (`@AppStorage("labelTipSeen")` comma list of boardIds, dismissable); inline "New label" row (if `boardId != nil`): validates with `BoardAdmin.labelProblem`, creates via `BoardAdmin.setLabels(board.labels + [new])` with `BoardAdmin.nextTone(after:)`, auto-selects; "Manage labels" row -> closes sheet then opens `BoardLabelsView` in a page cover (reloads `state.boardDetail(refresh:true)` on dismiss). Only when `d.canEdit`.
- `DescriptionEditorSheet(text,onSave)`: `TKTextArea` (min 6 lines), markdown hint, Save in nav bar (disabled when unchanged), dirty-guard on close.
- `DurationSheet(estimate,text,save)`: single field placeholder "1h 30m", help text; buttons Cancel and "Log time"/"Save estimate"; autofocus.
- Priority sheet (inline in TaskDetailView) and "Move to list" sheet: see 2.

### 1.12 Other task-page sheets/dialogs (private to TaskDetailView)
- `ChecklistItemSheet`: rename field (1...4 lines), Save (toolbar), Delete (destructive-subtle button + confirmationDialog "Delete this checklist item? This can't be undone."), dirty-guard.
- Generic delete confirm `.tkConfirm` "…can't be undone" (used for checklist item delete and time-entry delete).
- Quick Look preview for files (`.quickLookPreview($preview)`).
- `ShareSheet` (UIActivityViewController wrapper).

### 1.13 BoardSettingsView — App/Boards/BoardSettingsView.swift:154 (in `.tkPageCover` + NavigationStack; also reached from BoardsView menu and task breadcrumb? no—only Boards menu and BoardScreen More/Invite)
- Fields: name (with live tile), description ("What this board is for", 2-5 lines), Lists (-> `BoardListsView`, shows count), Labels (-> `BoardLabelsView`, count), Visible to (`WebPicker`: "Everyone here"/"Only people added"; hidden for guests), People (only when private -> `BoardPeopleView`, count), Starred toggle (`admin.setStarred`), then (non-guest) Automations (`BoardAutomationsView`), Request form (`BoardFormView`), Share with clients (`BoardShareLinksView`, only if not private); `BoardLookPicker` (colour, icon); Archive board (`tkConfirm`; `admin.setArchived(true)`; toast "Board archived" with Undo -> `setArchived(false)`; then `leaveBoard`: dismiss + `router.boardsPath = []`); Delete board… (only `admin.canDelete(b)`; confirm "Deleted for everyone, for good."; `admin.delete`; toast "Board deleted").
- Save (toolbar, hidden until dirty `hidesUntilEnabled`, disabled if name blank) -> `admin.update(boardId, {name,description,color,icon, visibility(non-guest)})`, toast "Board saved". Cancel dismisses.
- Loading: spinner until `BoardAdmin.board(id)`; `.task` calls `admin.load()` if needed.
- `BoardListsView`: lists in order with up/down chevrons (`admin.reorderLists`), completion tick, "Limit N" meta, tap row -> `ListEditSheet`; "Add list" -> `TKNameForm` -> `admin.addList`; footer "Tasks moved to the ticked list are marked done."; Archived section with Restore (`admin.updateList(l, ["archived": false])`).
- `ListEditSheet`: name; toggle "Limit open tasks" + stepper 1...99 (`wipLimit`, null when off); toggle "Moving a task here completes it" (`admin.update(boardId, completionListId: id/null)`); "Archive list" (`updateList archived:true`). Save -> `admin.updateList(list, {name, wipLimit})` then completion update.
- `BoardLabelsView`: label rows (LabelChip), swipe Delete (`TKSwipeAction`, `admin.setLabels(filtered)`), "Add label"; tap -> `LabelEditSheet` (name with `labelProblem` validation: reserved names/duplicates; colour list from `labelTones` blue/teal(Green)/lavender/amber(Yellow)/orange/danger(Red)/gray). Footer "tasks lose it too".
- `BoardPeopleView`: all `AccountStore.members` toggle membership (`admin.setMembers`; cannot remove the last member); footer "Owners and admins always see it."

### 1.14 Sharing (BoardSharingView.swift)
- `BoardShareLinksView` ("Share with clients", reached from settings): states loading spinner / not allowed by plan ("Client share links aren't included…") / private board message / normal. Normal: "New link" section: expiry `WebPicker` 7/30/90 days/Never (default 30), Toggle "Show assignee names" (first names only), "Create link" -> `convex.mutation("share:create", {boardId, expiresInDays|null, showPeople})` (returns `id`,`token`; token remembered locally in `UserDefaults["shareLinkTokens"]` map id->token since server stores only a fingerprint); "Your new link" section (URL `appURL(/s/<token>)`, ShareLink, Copy link). "Active links" list from `convex.query("share:list",{boardId})` -> `{allowed, privateBoard, links:[{id,prefix,createdAt,expiresAt,showPeople,views}]}`; row "…/s/<prefix>…" + "Created d · expires d|never expires · N views · shows names"; swipe Revoke (confirm "Revoke this link?" -> `share:revoke {id}`, toast) and Copy (only if token remembered). Plan errors via `planAwareError`. Pull to refresh. Read-only, no sign-in, never shows comments/files/descriptions.
- `BoardFormView` ("Request form"): `forms:forBoard {boardId}` -> null or `{token,enabled,title,intro,listId,fieldIds}`; toggle "Accept requests"; Form title; intro (3-8 lines); "New requests go to" list picker; "Also ask for" toggles of custom fields (excluding "Requester email"); Public link section (`/f/<token>`, ShareLink, Copy, "New link" w/ confirm -> `forms:rotate {boardId}`); Save/Create -> `forms:save {boardId,enabled,title,intro,listId,fieldIds}` (returns token). Defaults title "Request for <board>".
- Members/roles: there is NO per-user role UI. Access = visibility (workspace vs private + `memberIds` via `BoardPeopleView`; "Owners and admins always see it"), guests (`myRole == "guest"`) lose visibility/automations/forms/share controls. Sharing the board URL is `Copy link`/`Share…` of `/b/<id>`.

### 1.15 Automations (BoardAutomationsView.swift)
- List screen ("Automations"): rules (name, plain-English `describe(facts)`, "Ran N times · last <relative>" or red "Last run failed: <err>", On/Off toggle -> `automations:setEnabled {id,enabled}` optimistic), swipe Delete -> `automations:remove {id}` toast "Rule deleted"; "Recipes" section (up to 6 generated by `AutomationRule.recipes`); toolbar "New rule". Data: `automations:list {boardId}`. Pull to refresh. Empty "No rules yet. Start from a recipe or write your own." Footer "Every run is logged in the task's activity."
- `AutomationEditor` (cover): name; When: trigger picker (+ list picker for moved_to_list/created_in_list, label picker for label_added); 1-3 actions ("Then"/"And"), each: Action type picker + parameter (assign/unassign: person; add/remove_label: label; set_priority: priority; set_due: stepper days 0...365 ("Due today"/"Due in N days"); move_to_list: list; comment: text; notify: who (assignees/followers/creator/person id) + optional message; mark_done: none); "Remove this action" (if >1), "Add an action" (<3); toggle On; Save -> `automations:save {id?,boardId,name(default "Untitled rule"),enabled,trigger,actions}`; plan errors via `planAwareError(feature:"Automations")`. Defaults via `fillDefaults` (first list/label, me).
- Model: see 4.8.

---------------------------------------------------------------------------
## 2. Task page — every property and how it is edited
---------------------------------------------------------------------------
Edits that go through `apply(TaskEdit)` -> `state.session.api().editTask(key, edit)` (PATCH /api/v1/tasks/:task, only changed fields; edits serialised through `editTask` chain; on success `load()` + `state.refreshHome()`; on failure toast + `load()`). `TaskEdit` fields only: title, description, priority, dueDate, dueTime, startDate, assignees, labels, list, done (`Patch<.keep/.set/.clear>`).

Sections in order (cards): 1) header 2) properties + action row 3) description 4) checklists 5) time 6) Blocked by 7) Subtasks 8) Part of 9) Files 10) Comments 11) History.

| Item | Display | Edit |
|---|---|---|
| Breadcrumb | board tile+name, ">" list name, key (hidden for subtasks); both buttons -> `router.openBoard(boardId)` | none |
| Title | multi-line TextField (id `task.title`, label "Title"), 22/28pt | Return or blur or onDisappear -> `saveTitle` -> TaskEdit.title (skips if empty (restores), unchanged, or already pending) |
| Created by | avatar + "<name> created this on <date>" | none |
| Status / done | "Mark done"/"Mark not done" TKButton (primary/secondary), toast "Completed/Reopened <key>", `Haptics.success` | TaskEdit.done |
| Copy link | TKButton -> `Clipboard.copy(d.url)` toast "Link copied" | - |
| Timer-by-other tag | "<FirstName> is tracking time" when `d.timer.startedAt != nil` and not mine | - |
| Assignees (row id `property.assignees`) | AvatarStack + name or "N people"; placeholder "Assign" | PeoplePickerSheet from `board.people` -> TaskEdit.assignees (ids) |
| Priority (`property.priority`) | dot + label; "No priority" | priority sheet (`Theme.priorities` rows, check on current) -> TaskEdit.priority (`none/low/medium/high/urgent`) |
| Labels (`property.labels`) | FlowLayout of `LabelChip` (`labelTags`); "Add labels" | LabelPickerSheet (by NAME) -> TaskEdit.labels; create/manage labels inline |
| Start date (`property.start date`) | `DueText.label`; "Add a date" | DueDateSheet(showsTime:false) -> TaskEdit.startDate set/clear |
| Due date (`property.due date`) | `DueChip(due,time,today,done)`; "Add a date" | DueDateSheet -> TaskEdit.dueDate + dueTime set/clear |
| List (`property.list`) | list name; row not tappable until board loaded | "Move to list" sheet (`TKMenuRow` per `board.lists`, completion list has circle-check icon, current checked) -> TaskEdit.list, toast "Moved to <name>", `Haptics.select` |
| Time row (`property.time`) | shown if estimate or tracked > 0; "Xh Ym of Zh" / "X tracked" | read-only here (see Time) |
| Description | `MarkdownText` (inline markdown, `- `/`* ` bullets, `- [ ]`/`- [x]` boxes, `#` headings bold; cached by source) ; empty = dashed "Add a description. What does done look like? Markdown works." | Add/Edit button or tap placeholder -> `DescriptionEditorSheet` -> TaskEdit.description. Card hidden if empty and not editable |
| Checklists | one card per checklist (title, done/total, progress bar, items with checkbox, strike when done) | toggle item: optimistic + `api.setChecklistItem(key, item:, done:)`; long-press item contextMenu Rename (sheet) / Delete (confirm): `api.setChecklistItem(key, item:, text:|remove:true)` optimistic, reload on failure; "Add an item" inline field (Return adds and keeps typing; Done button) -> `api.addChecklistItem(key, text:, checklist:)` (nil checklist id = first/new; temp item id `pending-<uuid>`, reload gets real id). If none exist and editable: "Checklist" card with Add an item. NO create/rename/delete checklist (whole list), NO reorder, NO convert-to-subtask, NO item assignee/due |
| Time tracking | "Time" card: "<tracked> tracked[ of <est>]" (danger when over), bar (`TKBar`, danger over estimate), 3 buttons (see below), up to 6 entries (duration, "<user> · <relative>", delete x for own entries with confirm), "N earlier entries" text | `TimerStore` (see 4.2). Timer button: start/stop (label "Stop · <live elapsed via Text(timerInterval:)>"); "Log" -> DurationSheet; "Est./Estimate" -> DurationSheet. Whole card only if canEdit or tracked>0 or estimate set |
| Blocked by (dependencies) | "Blocked by" card list (circle-alert icon, count if >1) rows w/ checkbox (read), title, key, chevron -> `Route.task(r.key)` | READ-ONLY; no add/remove dependency UI |
| Subtasks | card with "N of M done" + progress bar, rows (no key) -> `Route.task` | READ-ONLY; no add subtask UI |
| Part of (parent) | card with parent row -> its task | read-only |
| Files / attachments | rows: kind icon (image=eye, video=monitor, else file-text), name, size (`.byteCount`), spinner while downloading; tap -> download to `tmp/Files/<id>/<name>` via `URLSession.shared.download` then Quick Look (share/save/markup from there); error toast "Couldn't open <name>. Check your connection and try again." | READ-ONLY; NO upload/delete/camera/photo picker, NO image pins, NO cover set/clear |
| Comments | "Comments (N)"; avatar, "You"/name, relative time, "· edited", `MarkdownText` body; empty "No comments yet. Mention someone with @their name."; each flashable `c-<id>` | Add only: pinned composer -> `api.addComment(taskKey, body:)`, clears, `Haptics.success`, reload. NO @mention autocomplete UI (typed text only), NO like/react, NO edit, NO delete, NO threads |
| History / activity | collapsible "History" (chevron, a11y value Expanded/Collapsed); rows "<who> <text>" + relative time, stable ids `a-<id>`; opened to a row when focus starts `a-` | read-only |
| Recurrence | NOT PRESENT | - |
| Reminders | NOT PRESENT (no task-level reminder UI in these files) | - |
| Custom fields | NOT PRESENT on task page (board `fields` only used by Request form field picker) | - |
| Duplicate / Archive / Delete task | NOT PRESENT | - |
| Move to another board | NOT PRESENT (only list move within board) | - |
| Live Activity / timer | `TimerStore.running` -> `TimerActivityController` (4.3) | start/stop only |
| Share / copy link | More menu + status row (see 1.10) | - |
| Open in window | More menu (iPad/Mac) | `openWindow(value: key)` |

Timer UI details: `toggleTimer`: running-here -> `timers.stop()` -> toast "<fmt> logged"; else `timers.start(taskId,key,title,board)` + `Haptics.tap`; then `load()`; busy spinner; errors toast. Start while another task's timer runs stops that one and logs its time. a11y labels: "Start timer", "Stop timer and log the time", "Log time", "Remove <fmt> entry". `saveDuration`: log requires >0 min else toast "Enter a duration such as 45m or 1h 30m"; estimate empty clears.

Accessibility identifiers (complete grep for these files): `task.card`, `task.title`, `task.composer`, `property.<label lowercased>` (assignees, priority, labels, start date, due date, list, time), `board.newTask` (column composer field), `board.newTaskButton` (board + toolbar), `board.card.<boardId>` (BoardsView). Nothing else in Board/Boards/Task/TimerActivityController.

iPhone vs iPad on task page: horizontal padding 12/32, title font (titleLg/h2), property label column 104/116 (stacked label-over-value at accessibility sizes), composer `wide` style, "Open in new window" only with multiple windows.

---------------------------------------------------------------------------
## 3. Board views summary matrix
---------------------------------------------------------------------------
| View | Shows | Allows |
|---|---|---|
| Board (columns) | lists as columns, cards w/ cover, labels, priority, due, checklist/subtask/file counts, assignees; WIP count; completion marker | tap open; hold menu; drag cards between/within lists (reorder); per-list inline add; rename list; add list; no pull-to-refresh |
| List | collapsible list panels, one-line rows | checkbox done; tap open; hold menu (move/copy/share); per-list add; collapse |
| Table | row per task, columns List/Assignees/Due/Start/Priority/Labels/Checklist/Key | sort (5 modes); done circle; open; hold menu; read-only cells |
| Calendar | month grid w/ due-date dots; day agenda; undated list | pick day, month paging (swipe/arrows/Today); add task due that day (first list); open; hold menu |
| Timeline | bars start->due per task, coloured by list, weekends/today line | scroll; open; hold menu; read-only bars |
Common: search (title or key, case-insensitive), filters (mine, due this week = not done & due <= today+7 (`dueThisWeek`), hide done, labels (any), people (any), priority (any)), per-board remembered view, 20s live poll, pending (`pending-`) optimistic tasks, failed-add drafts with Retry, subtasks (`parentId != nil`) excluded from every view. Board settings fields: name, description, colour, icon, visibility, members (private), lists (name, order, WIP limit, completes-task flag, archive/restore), labels (name, tone), starred, archive/delete, automations, request form, client share links.

Automation model: trigger types `moved_to_list`(listId), `created_in_list`(listId), `label_added`(labelId), `completed`, `checklist_completed`, `due_passed`. Action types (max 3 per rule): `assign`/`unassign`(userId), `add_label`/`remove_label`(labelId), `set_priority`(priority), `set_due`(days 0-365 from run), `move_to_list`(listId), `mark_done`, `comment`(text), `notify`(who: assignees|followers|creator|userId; optional text). Rule: id, name, enabled, trigger, actions, runs, lastRunAt, lastError. Runs are logged in task activity.

---------------------------------------------------------------------------
## 4. Engine (non-UI types, stores, functions)
---------------------------------------------------------------------------
Dependency key: [UI-free] no SwiftUI view types; [SwiftUI] uses view types/modifiers.

### 4.1 BoardStore — App/Board/BoardStore.swift  (`@MainActor @Observable final class`; imports SwiftUI/UIKit but only for animation helper `tkWithAnimation(TK.Motion.*)`, `Haptics`, `UIApplication.shared.applicationState`; otherwise UI-free and reusable)
- `enum BoardViewKind: String, CaseIterable` (:7) cases board,list,calendar,timeline,table; `webOrder` (Board, List, Table, Calendar, Timeline); `label`, `icon` (SF symbol names). [UI-free]
- `init(boardId:state:api: TaskeniAPI? = nil)` (:~95) api defaults `state.session.api()`; restores view from `UserDefaults "boardView.<id>"`; captures `sessionRevision = state.webRevision` (all writes/loads no-op if session changed).
- `struct FailedAdd: Codable, Identifiable {id, title, listId, due, clientKey}` (:21); persisted in `state.failedBoardAdds[boardId]` via `state.keepFailedAdds(_:board:)`. `retryAdd(_:)` resends with the same `clientKey` (server dedupes).
- State: `detail: BoardDetail?` (didSet rebuilds `peopleById`, `labelsById`, `listNames`), `tasks: [BoardTask]` (top-level only; didSet -> `refilter()`), `error: String?`, `loading: Bool`, `pendingEdits: Set<String>`, `view: BoardViewKind` (persisted), `search`, `mine`, `dueThisWeek`, `hideDone`, `labelFilter/peopleFilter/priorityFilter: Set<String>`, `composingInList`.
- Reads: `lists`, `today` (`state.today`), `me` (`state.home?.me.id`), `completionListId`, `canEdit` (always true), `people(_ ids)`, `labels(_ ids)`, `listName(_ id)`, `filtersActive`, `activeFilterCount`, `clearFilters()`, `visibleTasks`, `tasks(in:)` (sorted by `order`), `tableRows(sortedBy:)`, `timeline()`, `webURL`, `taskURL(_:)`.
- `refilter()` (private): runs `filtered()`; rebuilds `byList` (grouped by listId, sorted by order); bumps `visibleRevision` if `visibleTasks` changed. `filtered()` rules: hideDone drops done; mine requires `assigneeIds` contains me; dueThisWeek keeps not-done with dueDate <= `DueText.add(7, to: today)`; label/people filters intersect (any-of); priority filter membership; search = trimmed lowercase substring of title or key.
- Caches: `tableCache(sort, revision, listIds, rows)`, `timelineCache(revision, today, value)` keyed on `visibleRevision`.
- `load(quietly: Bool = false) async -> Bool` (:~176): skips when session changed or edits pending; DEBUG demo (`state.isDemo`/`boardDetails`/`demoBoardTasks`) and `--slow-load`; `api.boardDetail(boardId, tasks: true)`; discards result if superseded (loadRevision/editRevision/pendingEdits/cancel); only assigns when changed; filters out subtasks; error only set when `detail == nil` (`state.message(for:)`); returns false on failure.
- `startLiveUpdates()` / `stopLiveUpdates()`: poll Task; interval 20s, +20 per unchanged poll up to 60, back to 20 on change, 60 after failure; waits while `!state.isOnline` or app not `.active`.
- `move(_ taskId, to listId, index: Int?)`: ignores `pending-` ids/pending edits; computes siblings by `order`; no-op if same slot; optimistic re-number (`order = index`) of target list; auto-sets `done = true` when moving into completion list and `done = false` when moving out of it; haptics; `api.moveTask(key, list:, index:)`; success haptic when completing; rollback single task + toast "Couldn't move <key>. <msg>".
- `setDone(_ id, _ done)`: optimistic; `api.setDone(key, done)`; then `state.refreshHome()`; rollback + toast.
- `addTask(_ title, list:, due:, clientKey:)`: `QuickAdd.parse(text, context: QuickAddContext(today, members, labels))` (kit) -> priority, due date/time, assignees, labels; temp `BoardTask(id:"pending-<uuid>")` appended; `api.createTask(NewTask(board,list,title,assignees,dueDate,dueTime,priority(nil if none),labels(names),clientKey))`; `state.refreshHome()`; on failure removes temp, appends `FailedAdd`, toast "Couldn't add the task. Your draft is kept on this board".
- `addList(_:)`: `api.addList(board:name:)`, success haptic, `load(quietly:)`. `renameList(_ id, to:)`: optimistic on `detail.lists`, `api.renameList(id, name:)`, rollback + toast.
- `beginEdit/finishEdit` (private): per-task write lock; `finishEdit` triggers a quiet reload when none pending.
- `fail(_:_:)` private: warning haptic + error toast (only if session unchanged).

### 4.2 TimerStore — App/Task/TimerStore.swift (`@MainActor @Observable`, `static let shared`; imports only Foundation/Observation/TaskeniKit; calls `TimerActivityController` under `#if os(iOS)`) [UI-free]
- `struct Running {taskId, key, title, board, startedAt: Date}`; `struct Entry {id, userId, userName, minutes, at: Date, mine}`; `private(set) var running: Running?`.
- `refresh() async`: GET /home via `api.sendRaw(.home)`; parses `running_timer {id,key,title,board,started_at(ms)}` into `running`.
- `entries(_ keyOrId) async throws -> [Entry]`: GET `.taskDetail(keyOrId)` raw -> `time_logs [{id,user_id,user_name,minutes,at,mine}]`.
- `start(taskId:key:title:board:) async throws`: if another task running, stop it first (log minutes) in the same op batch; op `tasks/<id> {timer:{userId,startedAt(ms)}}` via `ConvexClient.apply` (sync.apply, like web).
- `stop() async throws -> Int?`: refreshes if needed; minutes = `max(1, round(elapsed/60))`; ops: `tasks/<id> {timer:null, timeLogs: existing + new}` + `activity/<uid> {taskId, text:"logged <fmt>"}`; sets running nil; returns minutes.
- `log(minutes:taskId:key:)`: appends entry (id `AccountStore.uid("tl")`, userId, minutes, at) and activity "logged <fmt>". `remove(_ entry, taskId:key:)`: filters out, activity "removed a time entry". `setEstimate(_ minutes: Int?, taskId:)`: `tasks.estimate` number/null + activity "estimated <fmt>"/"cleared the estimate".
- Statics: `format(_ minutes) -> "0m|45m|2h|1h 30m"`, `parse(_ text) -> Int` ("45", "45m", "1h 30m", "1.5h"; plain number = minutes; 0 if unreadable), `minutes(since:)`.
- Private: `stopOps`, `rawLogs` (reads logs via REST then re-stores in `{id,userId,minutes,at}` shape: read-modify-write of whole `timeLogs` array), `entry`, `activity`, `client()` (`app.session.convex()`), `set(_:)` (updates `running` and starts/ends Live Activity: `TimerActivityController.start(TimerInfo(taskKey,taskTitle,boardName,startedAt))` / `endAll()`).
- Note: timer/estimate/time-log writes go over Convex `sync.apply` ops (collection names `tasks`, `activity`), not REST.

### 4.3 TimerActivityController — iOS/Taskeni/Support/TimerActivityController.swift (30 lines) [UI-free; ActivityKit]
- `@MainActor final class`, `static let shared`. `start(_ info: TimerInfo) async`: ends other activities, no-op if one already exists for `info.taskKey`, requires `ActivityAuthorizationInfo().areActivitiesEnabled`, `Activity.request(attributes: TimerActivityAttributes(taskKey, taskTitle, boardName), content: ContentState(startedAt), pushType: nil)` (no push updates; the widget counts up from `startedAt`). `stop(taskKey: String?)` ends matching with `.immediate`. `endAll(except:)`. `TimerInfo` and `TimerActivityAttributes` live in TaskeniKit/shared (widget extension also uses them).

### 4.4 BoardAdmin — App/Boards/BoardAdmin.swift (`@MainActor @Observable`, `static let shared`) [UI-free]
- Models (Codable): `Label {id,name,tone}`, `Board {id,wsId,name,description,visibility,memberIds,archived,icon,color,labels,completionListId,listOrder,creatorId}`, `List {id,boardId,name,order,archived,wipLimit: Double?}`, `Template {id,name,detail,icon,lists,labels,tasks}`.
- Static data: `labelTones` (blue, teal=Green, lavender, amber=Yellow, orange, danger=Red, gray), `reservedLabelNames` (priority, due, due date, start, start date, assignee, assignees, list, status, done), `templates` (blank, sprint, design, campaign, general; each with lists/labels/sample tasks), `icons` (40 lucide names).
- Pure functions: `labelProblem(_ name, others:) -> String?` (reserved: "“X” is already a task field"; dup (case-insens): "This board has that label"), `nextTone(after:)`.
- State: `boards`, `lists`, `starred: Set`, `loaded`; queries `board(_)`, `lists(of:)` (non-archived sorted by order), `archivedLists(of:)`, `archivedBoards`, `canDelete(_)` (`account.canManage || creatorId == me`).
- `load()`: Convex query `app:workspaceCore {wsId}` -> `boards`, `lists`, `stars`.
- Writes (all `ConvexClient.apply(ops)` = sync.apply, then `load()`, `app.refreshAll()`, post `.taskeniBoardChanged` with boardId): `createBoard(name:template:color:icon:visibility:) -> id` (ops: boards doc with labels/listOrder/completionListId = last list, lists docs; then sample tasks via `api.createTask`), `update(_ boardId, _ fields)`, `setArchived`, `delete` (deleteOp), `setStarred` (`stars/<boardId>` op {order: now ms} / delete), `addList(_ boardId, name:)` (appends to `listOrder`), `updateList(_ list, _ fields)`, `reorderLists(_ boardId, _ ids)` (list `order` + board `listOrder` incl. archived at end), `setLabels(_ boardId, _ labels)`, `setMembers(_ boardId, _ ids)`.
- `Notification.Name.taskeniBoardChanged` ("app.taskeniBoardChanged").

### 4.5 BoardTimeline — BoardTimelineView.swift:~190 [UI-free value type; uses `DueText`]
- `init(tasks:today:)`: dated = has startDate or dueDate; `firstDay = add(-7, min(earliest start/due, today))`; `lastDay = add(21, max(latest, today))`; `dayCount = clamp(days(first->last), 30, 400)`; `todayIndex`, `firstWeekday` (UTC gregorian), `undatedCount`; `rows: [Row{task,start(days from first),span(>=1)}]`: start = startDate ?? dueDate; end = max(due ?? start, start); sorted by (done?1:0, start, order).

### 4.6 Table sort & windowing — BoardTableView.swift
- `BoardTableView.Sort` enum (list, due, priority, title, recent) with `sorted(_:listOrder:)` [UI-free]; `rank` urgent0 high1 medium2 low3 none4. `columns` metadata.
- `BoardRowWindow` (enum): `rows(in:rowsTop:rowHeight:) -> Range<Int>` (12-row blocks, one spare block each side), `days(in:dayWidth:)` (16-day blocks), consts `block`, `dayBlock`, `initial`. [UI-free, CGRect only]
- `BoardScrollWindow` (`@MainActor @Observable`): `rows`, `days`. Pure render-perf aid; a rebuild may drop it if it uses native lazy lists.

### 4.7 Calendar math — BoardCalendarView.swift [UI-free parts are private statics]
- UTC gregorian `cal` with device `firstWeekday`; `startOfMonth`, `monthDays()` (nil-padded so day 1 lands on its weekday), `weekdaySymbols()` (rotated very-short symbols), grouping `Dictionary(grouping: visibleTasks.filter dueDate != nil, by: dueDate)`; overdue = day < today and any open task.

### 4.8 Automations model — BoardAutomationsView.swift [UI-free]
- `BoardFacts {name, lists, labels, fields, isPrivate}` + `static load(_ boardId) async throws` (Convex `app:workspaceCore`; lists ordered by board `listOrder`, non-archived), `listName`, `labelName`.
- `AutomationRule` (id, name, enabled, trigger, actions[Action], runs, lastRunAt, lastError); `triggers`, `actionTypes` label tables; `init(JSONValue)`; `triggerJSON`, `actionsJSON` (only fields relevant to the type); `describe(facts) -> "When a task <when>: <what>."`; `static recipes(facts, me:) -> [AutomationRule]` (Review handoff, Triage new tasks, Escalate overdue work, Checklist done -> review, Bugs are high priority, Tell the requester it's done, Start work -> assign me; first 6; list/label picked by regex on names `review|qa|check`, `progress|doing|active`, `bug|issue|defect`).
- `planAwareError(_ error, feature:)`: maps "part of the Pro plan" to "<feature> aren't included in this workspace's plan."

### 4.9 TaskDetailView helpers
- `MarkdownText.render(_:) -> AttributedString` (:~1157; static cache 400 entries; inline-only markdown with list/heading/checkbox line preprocessing) [uses AttributedString only, view wrapper is SwiftUI].
- `TaskDetail.Activity.stableID`.
- `FocusGeometry` (class), `PropertyPressStyle`, `TimeButtonLabel` [SwiftUI].
- `TaskDetailView.apply/saveTitle/move/toggle/editItem/addItem/load/open(url...)` are view-private but contain the edit orchestration a rebuild must replicate: serialised edit queue (`editTask` chain, `editCount`, `saving`), webRevision guard, optimistic checklist changes, title save debouncing (`savedTitle`, `pendingTitle`), reload-after-write.

### 4.10 DueText (App/Design/Components.swift:31; shared) [UI-free]
`date(_:)` (UTC yyyy-MM-dd, memoised), `string(_ Date)`, `local(_ Date)`, `days(from:to:)`, `label(_ due, today:)` (Today/Tomorrow/Yesterday/weekday for 2-6 days/"MMM d"/with year), `time(_ hhmm)`, `add(_ days, to:)` (UTC +86400*n), `nextWeek(from:)`. All board/timeline/calendar date math uses it; dates are calendar days, never timezone-shifted.

---------------------------------------------------------------------------
## 5. TaskeniKit API methods and AppState/Router members used
---------------------------------------------------------------------------
TaskeniAPI (`state.session.api()` / `requireAPI()`), all in `TaskeniKit/Sources/TaskeniKit/API/AppModels.swift`:
- `boardDetail(_ board, tasks: Bool)` -> `BoardDetail` (+`tasks: [BoardTask]?`)
- `moveTask(_ keyOrId, list:, index:)`, `setDone(_ key, _ done)`, `createTask(NewTask)`, `addList(board:name:)`, `renameList(_ list, name:)`
- `editTask(_ keyOrId, TaskEdit)` (title, description, priority, dueDate, dueTime, startDate, assignees, labels, list, done)
- `addChecklistItem(_ key, text:, checklist:)`, `setChecklistItem(_ key, item:, done:|text:|remove:)`
- `addComment(_ key, body:)`
- `sendRaw(.home)`, `sendRaw(.taskDetail(keyOrId))` (TimerStore raw reads)
- Models: `BoardDetail(.List)`, `BoardTask`, `TaskDetail` (+Checklist/Item, Ref, File, Comment, Activity, Timer), `TaskEdit`, `Patch`, `NewTask`, `Person`, `LabelTag`, `HomeData.BoardGlance`, `QuickAdd.parse/QuickAddContext/QuickAddMember/QuickAddLabel`, `TimerInfo`, `TimerActivityAttributes`, `APIError.missingToken`, `JSONValue`.
ConvexClient (`state.session.convex()`): `apply([op])` with `ConvexClient.op(collection, id, fields)` / `deleteOp(collection,id)`; `query("app:workspaceCore")`, `query("share:list")`, `query("forms:forBoard")`, `query("automations:list")`; `mutation("share:create"|"share:revoke"|"forms:save"|"forms:rotate"|"automations:save"|"automations:setEnabled"|"automations:remove")`. Collections written: `tasks` (timer, timeLogs, estimate), `activity`, `boards`, `lists`, `stars`.
AppState members: `shared`, `session`, `server.appURL(path:)`, `server.taskURL`, `taskURL(boardId,taskId)`, `home` (`.me.id`, `.boards`), `boards`, `boardDetails` (cache), `boardDetail(_ id, refresh:)`, `taskDetail(_ key)`, `taskDetailCache`, `today`, `isOnline`, `isDemo`/`demoBoardTasks` (DEBUG), `webRevision`, `failedBoardAdds`, `keepFailedAdds`, `refreshHome()`, `refreshAll()`, `message(for:)`, `toast: ToastMessage?`.
AccountStore: `shared`, `me`, `wsId`, `workspace?.defaultVisibility`, `myRole`, `canManage`, `members`, `users`, `static uid(_ prefix)`.
Router: `openBoard(_)`, `boardsPath`, `showQuickAdd`, `quickAddBoardID`, `wide`, `taskFocus[key]`. NotificationCenter: `.taskeniSetBoardView`, `.taskeniBoardChanged`.
Other shared helpers: `Haptics`, `Clipboard.copy`, `RecentTasks.add`, `ShareSheet`, `EmptyState`/`TKEmptyState`, `BoardTile`, `BoardStyle.palette/hex`, `Theme.priorities`, `TK.priority(_)`, design kit (`TKButton`, `TKSegmented`, `TKSearchField`, `TKSheet`, `TKSwipe`, `TKStepper`, `WebPicker`, `settingsPage/settingsActions`), `DueTimePanel`, `BoardLabelsView` (used by task label manager).
