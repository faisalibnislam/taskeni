import SwiftUI
import TaskeniKit

/// A task's "…" button (controller.jsx `taskMenu`).
struct TaskMenu: View {
    let task: Doc
    var selects = false
    @Environment(WorkMenuState.self) private var shared: WorkMenuState?
    @State private var own = WorkMenuState()

    var body: some View {
        Menu { TaskMenuItems(task: task, menus: shared ?? own, selects: selects) } label: { BoardIconLabel(icon: "ellipsis", secondary: true) }
            .boardMenuSlop()
            .accessibilityLabel(Text("Task actions for \(task.string("title"))"))
            .modifier(TaskMenuOwnSheets(shared: shared != nil, own: own))
    }
}

extension View {
    /// The same menu on a long press or right-click, for rows and cards. `open` replaces what "Open task"
    /// does; `nudge` adds Nudge.
    func taskContextMenu(_ id: String, selects: Bool = false, open: (() -> Void)? = nil, nudge: (() -> Void)? = nil) -> some View {
        modifier(TaskContextMenu(id: id, task: nil, selects: selects, open: open, nudge: nudge))
    }

    /// For a task as a board shows it (placed there, its list and order are the placement's).
    func taskContextMenu(_ task: Doc, selects: Bool) -> some View { modifier(TaskContextMenu(id: task.id, task: task, selects: selects, open: nil, nudge: nil)) }
}

private struct TaskContextMenu: ViewModifier {
    let id: String
    let task: Doc?
    let selects: Bool
    let open: (() -> Void)?
    let nudge: (() -> Void)?
    @Environment(Engine.self) private var engine
    @Environment(WorkMenuState.self) private var shared: WorkMenuState?
    @State private var own = WorkMenuState()

    func body(content: Content) -> some View {
        content.contextMenu {
            if let t = task ?? engine.state.tasks[id] { TaskMenuItems(task: t, menus: shared ?? own, selects: selects, held: true, open: open, nudge: nudge) }
        } preview: {
            // The task as a small card, whatever its row looks like. Previews don't get the environment.
            if let t = task ?? engine.state.tasks[id] { BoardCardView(card: BoardCard(t, engine.state)).frame(width: 280).padding(1) }
        }
        .modifier(TaskMenuOwnSheets(shared: shared != nil, own: own))
    }
}

/// A screen without `workMenus` still shows what its menus open: the sheets exist only while one is up,
/// so long lists don't carry them on every row.
private struct TaskMenuOwnSheets: ViewModifier {
    let shared: Bool
    let own: WorkMenuState

    func body(content: Content) -> some View {
        content.background { if !shared && own.isShowing { Color.clear.workMenus(own) } }
    }
}

/// The app's task menu, for a `Menu` or a `contextMenu` (`held`). It moves between the lists of the
/// board it's on first, then everything the web has in the card's "…" and right-click menus. On a task
/// that's part of the selection it acts on the whole selection.
struct TaskMenuItems: View {
    let task: Doc
    let menus: WorkMenuState
    var selects = false
    var held = false
    var open: (() -> Void)?
    var nudge: (() -> Void)?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state, picked = menus.selected.filter { s.tasks[$0] != nil }
        let ids = selects && picked.count > 1 && picked.contains(task.id) ? picked : [task.id]
        let tasks = ids.compactMap { s.tasks[$0] }, many = ids.count > 1
        if many { Section("\(ids.count) selected tasks") { BoardMenuButton("Clear selection", "x") { menus.selected = [] } } }
        if held && !many {
            BoardMenuButton("Open task", "maximize-2") { if let open { open() } else { router.openTask(task.id, engine) } }
            if selects { select }
        }
        move(ids, tasks, many)
        change(ids, tasks, many)
        if !many { copy }
        if !tasks.contains(where: { $0.bool("homeHidden") }) { leave(ids, many) }
    }

    /// A card placed on this board moves among this board's lists; the task's home stays.
    @ViewBuilder private func move(_ ids: [String], _ tasks: [Doc], _ many: Bool) -> some View {
        let s = engine.state, placement = task.str("_placement").flatMap { s.placements[$0] }
        let boardId = placement?.string("boardId") ?? task.string("boardId"), board = s.boards[boardId] ?? [:]
        let here = tasks.allSatisfy { $0.str("boardId") == boardId || Engine.placement(s, of: $0.id, on: boardId) != nil } && !board.bool("stub")
        let hidden = tasks.contains { $0.bool("homeHidden") }
        Section("Move to") {
            if here {
                ForEach(board.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }, id: \.id) { l in
                    let current = !many && l.id == task.str("listId")
                    BoardMenuButton(l.string("name"), current ? "check" : "arrow-right") {
                        if many { engine.workMoveToList(ids, l.id, toasts: toasts) } else { engine.moveTask(task.id, to: l.id, index: nil, toasts: toasts, changeList: menus.openCompletion) }
                    }
                    .disabled(current)
                }
            }
            if !hidden { BoardMenuButton("Move or copy to another board…", "columns-3") { menus.open(.move, ids) } }
            if engine.workCanPlace, !hidden, !tasks.allSatisfy({ Engine.isSubtask(s, $0) }) { BoardMenuButton("Also show on…", "copy-plus") { menus.open(.place, ids) } }
            if !many, let placement, !Engine.isGuest(s) { BoardMenuButton("Remove from " + board.string("name"), "x") { engine.unplace(placement.id, toasts: toasts) } }
        }
    }

    private func change(_ ids: [String], _ tasks: [Doc], _ many: Bool) -> some View {
        let today = T.todayISO(), done = tasks.allSatisfy { $0.bool("done") }, mine = tasks.allSatisfy { $0.strings("assigneeIds").contains(engine.state.userId) }
        let n = many ? " \(ids.count) tasks" : ""
        return Section {
            BoardMenuButton(many ? (done ? "Reopen" : "Mark done") + n : done ? "Mark incomplete" : "Mark complete", "circle-check") {
                if many { engine.workSetDone(ids, !done, toasts: toasts) } else { engine.toggleDone(task.id, toasts: toasts, changeList: menus.openCompletion) }
            }
            BoardMenuButton(mine ? "Unassign me" : "Assign to me", "user") { engine.workAssignToMe(ids, toasts: toasts) }
            BoardMenuButton("Assign…", "users") { menus.open(.assign, ids) }
            if let nudge, !many { BoardMenuButton("Nudge", "bell", action: nudge) }
            Menu {
                BoardMenuButton("Today", "calendar") { engine.workSetDue(ids, today, toasts: toasts) }
                BoardMenuButton("Tomorrow", "calendar") { engine.workSetDue(ids, T.addDays(today, 1), toasts: toasts) }
                BoardMenuButton("Next week", "calendar-days") { engine.workSetDue(ids, WorkSnooze.nextMonday(today), toasts: toasts) }
                Divider()
                BoardMenuButton("Pick a date…", "calendar-days") { menus.open(.due, ids) }
                BoardMenuButton("Remove due date", "x") { engine.workSetDue(ids, nil, toasts: toasts) }.disabled(tasks.allSatisfy { $0.string("dueDate").isEmpty })
            } label: { BoardMenuLabel("Due date", "calendar") }
            Menu {
                ForEach(WorkPicker.priorities, id: \.0) { p, label in
                    BoardMenuButton(label, tasks.allSatisfy { $0.string("priority", "none") == p } ? "check" : "flag") { engine.workSetPriority(ids, p, toasts: toasts) }
                }
            } label: { BoardMenuLabel("Priority", "flag") }
            BoardMenuButton("Labels…", "tag") { menus.open(.labels, ids) }
            if tasks.contains(where: { WorkSnooze.isSnoozed($0, today) }) {
                BoardMenuButton(many ? "Unsnooze" : "Unsnooze (until \(T.fmtShort(task.str("snoozedUntil"))))", "moon") { engine.workSnooze(ids, nil, toasts: toasts) }
            }
            Menu {
                ForEach(WorkSnooze.picks(today), id: \.label) { p in BoardMenuButton(p.label, "moon") { engine.workSnooze(ids, p.date, toasts: toasts) } }
                BoardMenuButton("Pick a date…", "calendar-days") { menus.open(.snooze, ids) }
            } label: { BoardMenuLabel("Snooze until…", "moon") }
        }
    }

    private var copy: some View {
        let key = task.string("key")
        return Section {
            if selects && !held { select }
            BoardMenuButton("Duplicate", "copy") { engine.workDuplicate(task.id, toasts: toasts) }
            BoardMenuButton("Save as template", "layout-grid") { engine.workSaveTemplate(task.id, toasts: toasts) }
            BoardMenuButton("Copy link", "link") { engine.workCopyLink(task.id, toasts: toasts) }
            if !Engine.isSubtask(engine.state, task), !key.isEmpty {
                BoardMenuButton("Copy " + key, "copy") {
                    UIPasteboard.general.string = key
                    toasts.push(Toast(title: key + " copied"))
                }
            }
            BoardMenuButton("Copy as brief", "copy") { engine.workCopyBrief(task.id, toasts: toasts) }
        }
    }

    private var select: some View {
        BoardMenuButton(menus.selected.contains(task.id) ? "Remove from selection" : "Add to selection", "check") { menus.toggle(task.id) }
    }

    /// Archive and Trash belong to the home board, so a task whose home is private to me has neither.
    private func leave(_ ids: [String], _ many: Bool) -> some View {
        let gone = {
            menus.selected.removeAll(where: ids.contains)
            // The task's own page closes with it.
            if case .task(let shown) = router.current, ids.contains(shown) { router.back() }
        }
        return Section {
            BoardMenuButton("Archive" + (many ? " \(ids.count) tasks" : ""), "folder") { gone(); engine.workArchive(ids, toasts: toasts) }
            BoardMenuButton(many ? "Move \(ids.count) tasks to Trash" : "Delete", "trash", role: .destructive) {
                menus.confirm = TKConfirm(title: many ? "Move \(ids.count) tasks to Trash?" : "Delete this task?",
                                          message: many ? "You can restore them for 30 days." : "You can restore it for 30 days.", action: "Move to Trash") {
                    gone()
                    engine.workTrash(ids, toasts: toasts)
                }
            }
        }
    }
}

enum TaskLinks {
    static func url(for t: Doc) -> URL { ServerConfig.production.appURL(path: "/b/\(t.string("boardId"))/t/\(t.id)") }
}
