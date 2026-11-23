# Web features the iPhone/iPad app lacks (the Mac app adds them)

Compiled 2026-11-23 from `src/app-view/**` and checked against `apple/iOSApp/Features/**`. Paths
below are under `src/app-view/` unless they start with `src/`.

**Where the data comes from.** "Store" means the shared synced store: writes go through
`api.sync.apply` operations; reads come from `api.app.workspaceCore`, `workspaceTasks`,
`workspacePlacements`, `workspaceVotes` and `coldTasks`. The engine already writes with
`ConvexClient.apply`, so a store-backed feature needs only a UI.

**Status.** "none" means the iOS app doesn't have it. "partial" means it has some of it, and the
entry says what's missing.

## Board

- **Swimlanes** (`features/board/Swimlanes.jsx`; controller `lanesVM`, `laneControl`, `moveTaskToLane`)
  - A Rows menu groups the Board view by assignee, priority, label or a dropdown field.
  - Lanes fold and show counts and totals.
  - Dropping a card in another lane changes that field.
  - Data: store; the choice is saved per board in `prefs.lanes`.
  - iOS: none.
- **Quick filters** (`board/QuickFilters.jsx`)
  - Mine, Due this week, Hide done.
  - Show older completed (`api.app.coldTasks`, done more than 60 days ago).
  - Show snoozed.
  - iOS: partial. It has the first three only.
- **Saved filters, due and done filters, sorting**
  - Saved filters are shared per board (`board.savedFilters`).
  - A due-range filter, and a done filter (any, open or done).
  - List and Table sort by list order, due date, priority, title, recently updated or votes.
  - iOS: partial. It has the Table sort only.
- **Calendar** (`board/BoardCalendar.jsx`)
  - Month, week and agenda layouts.
  - Drag a card onto a day to reschedule it.
  - Recurring tasks show their future occurrences, dashed.
  - An Unscheduled tray.
  - iOS: partial. It has the month layout only.
- **Guide view and legend** (`board/BoardGuide.jsx`, `GuideLegend.jsx`)
  - A Markdown guide that members edit and guests read.
  - It opens by itself once per version (`prefs.guideSeen`).
  - A legend of the lists (with their limits) and the labels.
  - Data: store (`board.guide`).
  - iOS: none.
- **Print** (`board/PrintBoard.jsx`): an ink-friendly Board or List view with the current filters.
  On the Mac this is `NSPrintOperation`. iOS: none.
- **Automations** (`board/Automations.jsx`; `api.automations.list/save/setEnabled/remove`)
  - iOS: partial (`BoardSettingsAutomations.swift`).
  - Missing: the "idle_in_list" trigger ("a task sits in a list for N days") and the Nudge stalled
    reviews recipe.
- **Email to this board** (`board/FormAndInbox.jsx`; `api.inbound.address/setAddress`): a private
  address; mail sent to it becomes tasks. iOS: none. (The request form exists on iOS.)
- **Votes**
  - Turn votes on per board; a votes column; sort by votes.
  - Visitors can vote on the request page (`setPublicVote`).
  - Data: store (`votes`).
  - iOS: none.
- **Custom fields and list totals**
  - Field types: text, number, select, date, checkbox, URL, formula.
  - Table columns for the fields.
  - A column total (sum or average) of a number field.
  - Data: store (`board.fields`).
  - iOS: none.
- **Task templates per board** (`openTemplates`, `saveTemplate`, `useTemplate`). iOS: none.
- **Archived items** (`openArchived`): restore archived tasks and lists. iOS: partial (lists only).
- **Board management**: Duplicate board, Move to category, manage categories, reorder the sidebar.
  iOS: partial (it shows categories, nothing more).
- **Board data**: CSV export and import, JSON export (`dataTransfer.js`;
  `api.dataExport.exportBoard`). iOS: none.
- **Inline header edits**: board name, description and visibility. iOS edits these in board
  settings only.

## Task

- **Subtasks**: add inline. iOS: partial (read-only).
- **Dependencies**: add or remove "blocked by". iOS: partial (read-only).
- **Repeats** (`openSeriesEditor`, `saveSerie`)
  - Weekly or monthly, an interval, weekdays, a time and an end.
  - Quick add's "every monday" opens it.
  - Data: store (`series`).
  - iOS: none.
- **Reminders**: times relative to the due date (`patchTask` with `reminder`). iOS: none (the Inbox
  "Remind me" only).
- **Custom field values and rollups.** iOS: none.
- **Attachments**
  - Add with a picker, drag and drop, or by pasting a screenshot (`FileDrop.jsx`, `uploadFiles`).
  - Remove, retry, download; set or clear the card cover.
  - Image feedback pins (`task/ProofImage.jsx`): add a pin, a numbered comment, resolve, Show resolved.
  - Data: store plus Convex storage (`api.account.generateUploadUrl`).
  - iOS: partial (view and Quick Look).
- **Checklists**: add, rename and delete checklists; reorder items; copy text. iOS: partial (items only).
- **Comments**
  - An @mention picker; ⌘↩ posts.
  - Edit or delete your own; quote in a reply; copy a link to a comment.
  - Reactions: Like, Agree, Great, Seen.
  - iOS: partial (add only).
- **Time tracking**: a billable flag per entry; a time rollup over subtasks. iOS: partial.
- **Task menu**
  - Snooze and unsnooze, Duplicate, Save as template, Copy as brief, Copy key.
  - Archive, Delete to Trash, Move or copy to another board.
  - "Also show on…" (`task/AlsoOn.jsx`, `placeTask`, `unplaceTask`).
  - iOS: none.
- **Task extras** (`task/TaskExtras.jsx`)
  - A "someone just updated this" notice.
  - Linked GitHub pull requests (`t.prs`).
  - Presence.
  - Keni's Catch me up (`api.ai.catchUpTask`) and Suggest steps (`api.ai.breakdown`).
  - iOS: none.

## Home, Inbox and Search

- **Search** (`people/ServerSearch.jsx`; `api.platform.search`)
  - Matches descriptions and comments, with snippets.
  - Keni search by meaning (`api.smartSearch.enabled/search`).
  - iOS: partial (REST `GET /tasks?q=` only).
- **Quick add**
  - Pasting several lines offers one task per line.
  - Keni pulls action items out of notes (`api.ai.parseNotes`).
  - Click a chip to keep its text as plain text.
  - iOS: partial.
- **Home, Inbox, Activity and Keni**: at parity on iOS.

## Workspace pages

- **Timesheet** (`reports/Timesheet.jsx`; `api.reports.timesheet`)
  - Hours per person per day for a week, with totals and the billable share.
  - Click a cell to see its entries; estimate vs logged per task.
  - CSV export.
  - iOS: none.
- **Reports**: the "Time in each column" chart. iOS: partial (cycle time, throughput and the overdue
  trend only).
- **Workload** (`people/Workload.jsx`, built from store data)
  - A people × weeks grid of open tasks and estimated hours.
  - Click a cell for its tasks; drag a chip onto another person to reassign it.
  - iOS: none.
- **Team, Person and Team analytics**: at parity on iOS.
- **Out of scope**
  - The operator admin panel (`src/admin`, ADMIN_EMAILS plus two-step verification).
  - The public request form and share pages (`f/[token]`, `s/[token]`). The app only configures them.

## Settings

- **Audit log** (`AuditTab.jsx`; `api.audit.list/exportRows`)
  - Business plan; owners and admins.
  - Filter by person and area; CSV export.
  - iOS: none.
- **Plan & billing** (`BillingTab.jsx`; `api.billing.*`). iOS shows the plan only; the Mac
  (direct download) can link out to buy.
- **Email cadence** (`NotificationsExtras.jsx`, `prefs.email`): a daily digest at 8:00, every
  notification, or off. iOS: none.
- **Data** (`DataExtras.jsx`)
  - Nightly backups and restore (`api.dataExport.backups`, `restoreFromBackup`).
  - CSV import and export.
  - iOS: partial (JSON export, Trello/Taskeni import, Trash).
- **Preferences**: start page, list density, collapsed sidebar. iOS: partial (appearance).
- **Email-to-task note** on Integrations (`WorkspaceExtras.jsx`). iOS: none.
- **At parity on iOS**: Slack, GitHub, calendar feed, MCP, REST tokens, webhooks, the Keni switch,
  two-step verification, sessions, workspaces, members.

## Global UI

- **Command palette ⌘K** (`Palette.jsx`)
  - Before you type: recent searches (with Clear), recent tasks and boards.
  - While you type, in this order: Actions, Boards, People (admins), Tasks (local and from the
    server), Keni search, then "Ask Keni AI about …".
  - iOS: none.
- **Keyboard layer** (`GlobalLayer.jsx`)
  - Focus and select with J/K, X and ⇧/⌘-click.
  - A bulk action bar: Move, Also show on…, Assign, Labels, Priority, Due, Done, Archive, Delete,
    Clear.
  - Pickers (`Pickers.jsx`).
  - A "?" shortcut sheet.
  - iOS: none.
- **Context menus** (`ContextMenus.jsx`, `contextMenuKinds.js`)
  - **Task, or the whole selection**: Open, Open in new tab, Done or Reopen, Assign to me, Assign…,
    a Due submenu, Priority, Snooze, Labels, Move to (a list or a board), Also show on, Remove from
    board, Duplicate, Save as template, Copy link, Copy key, Copy as brief, Add to selection,
    Archive, Delete.
  - **Other kinds**: list column, board canvas, board, sidebar category and section, sidebar item
    (Mark all as read), member, invite, notification, calendar day, workspace, comment, attachment,
    checklist item, table row, empty page and selected text.
  - iOS: partial.
- **Undo** (`app.undoLast`): ⌘Z or the toast's Undo button undoes every kind of action. iOS: partial.
- **Presence** (`Presence.jsx`; `api.presence`, a heartbeat every 10 s): avatars of the people on
  the same board or task. iOS: none.
- **Sync status**: "Saving… / Saved", and an offline banner while edits wait in the queue. iOS:
  partial.
- **Announcement banner** (`api.pricing.announcement`). iOS: none.
- **File drop**: paste or drop a file anywhere; dropping it on a list makes a task. iOS: none.

## Keyboard shortcuts (`features/keys.js`)

They don't fire while you type, except ⌘K and ⌘J. Two-key sequences (G then a letter) time out after
1.2 s. Task shortcuts act on the selection, else the open task, else the focused one.

| Keys | Action |
| --- | --- |
| ⌘K | Command palette |
| ⌘J | Keni AI panel |
| / | Search |
| ? | Shortcuts sheet |
| ⌘Z | Undo |
| Q | Quick add |
| G H, G M, G B, G I, G S | Home, My tasks, Boards, Notifications, Settings |
| J or ↓, K or ↑ | Next or previous task |
| → or ← | Next or previous list (Board view) |
| ↩ or O | Open the task |
| N | New task in this list |
| E | Edit the title |
| A | Assign to me, or unassign |
| D | Due date |
| L | Labels |
| M | Move |
| ⌘↩ | Done or reopen |
| X | Select |
| ⇧X | Select a range |
| ⌘A | Select all |
| Esc | Close, clear the selection, go back |

## Command palette actions

- **When tasks are targeted**: Mark done/reopen, Assign to me, Set due date, Move or copy to…,
  Also show on another board…, Labels, Set priority.
  - With a single task, also: Copy as brief and Copy link.
- **Always**
  - Create task…, Open My tasks, Go to Home, Open notifications, Go to board…, Open settings,
    Keni AI, Open Reports, Keyboard shortcuts.
  - "Switch to <workspace>", once for each of your other workspaces.
  - On a board: View as Board, List, Table, Calendar or Timeline.
  - Last: Undo (greyed out when there's nothing to undo).
