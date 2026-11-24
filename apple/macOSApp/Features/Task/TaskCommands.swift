import AppKit
import SwiftUI
import TaskeniKit

/// What the Task menu acts on: the task a task panel or page shows, else the key window's
/// selected task (`Router.inspectedTask`, which My Tasks, Board and Home rows set).
struct TaskCommandTarget {
    let task: TaskDoc
    var canEdit: Bool
    /// Shows a step's sheet (Snooze until a date, Pick a due date, Move or Copy, Also Show On).
    var present: (TaskDialog) -> Void
}

extension FocusedValues {
    /// The task page's task (published for the whole window, so the Task menu keeps it while the
    /// toolbar or sidebar has focus).
    @Entry var taskActions: TaskCommandTarget?
    /// The task in the panel or page that holds keyboard focus. Wins over `taskActions`, so with a
    /// page and a different task in the panel, the menu acts on the one being worked in.
    @Entry var focusedTaskActions: TaskCommandTarget?
}

/// The Task menu (between Board and Inbox): the task menu's actions for the task in the key
/// window, always listed and disabled with no task (HIG, the-menu-bar.md: every command is in the
/// menu bar, including the context menu's, and menus keep their items). Part of `TaskeniCommands`.
struct TaskCommands: Commands {
    @FocusedValue(\.focusedTaskActions) private var focusedTask
    @FocusedValue(\.taskActions) private var pageTask
    @FocusedValue(\.router) private var router: Router?
    /// A board with several tasks selected: Mark as Done (⌘↩) acts on all of them, as it did there.
    @FocusedValue(\.boardModel) private var board
    /// My Tasks' or Search's selected rows: with several, Mark as Done and Move to Trash act on all.
    @FocusedValue(\.taskListSelection) private var list
    /// The Inbox's selected cards: there ⌘⌫ archives them (Inbox's own key), not the panel's task.
    @FocusedValue(\.inboxActions) private var inbox
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Task") {
            TaskMenuBarItems(shown: focusedTask ?? pageTask, router: router, board: board, list: list,
                             inboxHasSelection: inbox?.hasSelection ?? false, openWindow: openWindow)
        }
    }

    /// Which task the menu acts on, in order: the panel or page holding keyboard focus, the task
    /// page, else the window's selected task once the engine has it (the panel shows that one).
    @MainActor
    static func target(shown: TaskCommandTarget?, router: Router?) -> TaskCommandTarget? {
        if let shown { return shown }
        let engine = TaskEngine.shared
        guard let router, let key = router.inspectedTask, let t = engine.task(key) else { return nil }
        let canEdit = engine.myRole != "guest" || (engine.board(t.boardId)?.memberIds.contains(engine.me ?? "") ?? false)
        return TaskCommandTarget(task: t, canEdit: canEdit) { TaskDialogPresenter.present($0, task: t, router: router) }
    }
}

/// The Task menu's items. A view, so it reads the engine (observed) and updates with the task.
private struct TaskMenuBarItems: View {
    let shown: TaskCommandTarget?
    let router: Router?
    let board: BoardModel?
    let list: TaskListSelection?
    let inboxHasSelection: Bool
    let openWindow: OpenWindowAction

    private var engine: TaskEngine { .shared }

    var body: some View {
        let target = TaskCommands.target(shown: shown, router: router)
        // The engine's latest copy: a focused value can be a render behind.
        let task = target.flatMap { engine.task($0.task.id) } ?? target?.task
        let editable = task != nil && (target?.canEdit ?? false)
        let movable = editable && !(task?.homeHidden ?? true)
        let selected = (board?.selection.count ?? 0) > 1 ? board?.targets ?? [] : []
        let listed = list?.tasks ?? []
        if selected.isEmpty, listed.count > 1 {
            let allDone = listed.allSatisfy(\.done)
            Button(allDone ? String(localized: "Mark \(listed.count) Tasks as Not Done") : String(localized: "Mark \(listed.count) Tasks as Done")) {
                TaskBulk.setDone(listed, !allDone)
            }
            .keyboardShortcut(.return, modifiers: .command)
        } else if selected.isEmpty {
            Button(task?.done == true ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done")) {
                if let task { engine.setDone(task, !task.done) }
            }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!editable)
        } else {
            let allDone = selected.allSatisfy { board?.task($0)?.done == true }
            Button(allDone ? String(localized: "Mark \(selected.count) Tasks as Not Done") : String(localized: "Mark \(selected.count) Tasks as Done")) {
                board?.setDone(selected, !allDone)
            }
            .keyboardShortcut(.return, modifiers: .command)
        }
        dueMenu(task, target: target, enabled: editable)
        priorityMenu(task, enabled: editable)
        labelsMenu(task, enabled: editable)
        Button(task.map { $0.assigneeIds.contains(engine.me ?? "") } == true ? String(localized: "Unassign Me") : String(localized: "Assign to Me")) {
            if let task { engine.assignToMe(task) }
        }
        .disabled(!editable)
        snoozeMenu(task, target: target, enabled: editable)
        Divider()
        moveMenu(task, enabled: editable)
        Button("Move or Copy to Another Board…") { target?.present(.moveOrCopy) }
            .disabled(!movable)
        Button("Also Show On…") { target?.present(.place) }
            .disabled(!(movable && engine.canPlace && task?.parentId == nil))
        Divider()
        timerItem(task, enabled: editable)
        let following = task?.followers.contains(engine.me ?? "") == true
        Button(following ? String(localized: "Unfollow") : String(localized: "Follow")) {
            if let task { engine.toggleFollow(task) }
        }
        .disabled(task == nil)
        Button("Duplicate") { if let task { engine.duplicate(task) } }
            .disabled(!editable)
        // Saves at once (no further input), so no ellipsis (HIG, menus.md).
        Button("Save as Template") { if let task { engine.saveTemplate(task) } }
            .disabled(!editable)
        Divider()
        Button("Open in New Tab") {
            guard let task else { return }
            WindowTabs.host = NSApp.keyWindow
            openWindow(id: "place", value: WindowPlace(task: task.ref, asTab: true))
        }
        .disabled(task == nil)
        Divider()
        // ⌥⌘C is here while there's a task, else on File › Copy Link to Page.
        Button("Copy Link") {
            guard let task else { return }
            Clipboard.copy(engine.url(task))
            AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
        }
        .keyboardShortcut(task == nil ? nil : KeyboardShortcut("c", modifiers: [.command, .option]))
        .disabled(task == nil)
        Button("Copy Key") {
            guard let task else { return }
            Clipboard.copy(task.key)
            AppState.shared.toast = ToastMessage(text: String(localized: "Copied \(task.key)"), icon: "copy")
        }
        .disabled(task?.key.isEmpty ?? true)
        Button("Copy as Brief") { if let task { engine.copyBrief(task) } }
            .disabled(task == nil)
        if let task {
            ShareLink(item: engine.url(task), subject: Text(task.title)) { Text("Share") }
        } else {
            Menu("Share") {}.disabled(true)
        }
        Divider()
        Button("Archive") {
            guard let task else { return }
            engine.archive(task)
            if let router, router.inspectedTask == task.ref || router.inspectedTask == task.id { router.inspectedTask = nil }
        }
        .disabled(!movable)
        // A list's selection (My Tasks, Search) goes to Trash together, after asking (TaskBulk).
        // One task (the one the panel shows): no confirmation, since Trash keeps it for 30 days and Undo puts it back.
        let trashTitle = listed.count > 1 ? String(localized: "Move \(listed.count) Tasks to Trash…")
            : String(localized: "Move to Trash")
        Button(trashTitle) {
            // ⌘⌫ in a text field deletes to the start of the line, as everywhere on the Mac.
            if NSApp.currentEvent?.type == .keyDown, let text = NSApp.keyWindow?.firstResponder as? NSTextView {
                text.doCommand(by: #selector(NSResponder.deleteToBeginningOfLine(_:)))
                return
            }
            if listed.count > 1 { TaskBulk.trash(listed, router: router) } else { target?.present(.delete) }
        }
        // In the Inbox, ⌘⌫ archives the selected cards (its own key), so the menu lets it go.
        .keyboardShortcut(inboxHasSelection ? nil : KeyboardShortcut(.delete, modifiers: .command))
        .disabled(listed.count < 2 && !movable)
    }

    private func dueMenu(_ task: TaskDoc?, target: TaskCommandTarget?, enabled: Bool) -> some View {
        let today = engine.today
        return Menu("Due Date") {
            Button("Today") { if let task { engine.setDue(task, day: today, time: task.dueTime) } }
            Button("Tomorrow") { if let task { engine.setDue(task, day: DueText.add(1, to: today), time: task.dueTime) } }
            Button("Next Week") { if let task { engine.setDue(task, day: DueText.nextWeek(from: today), time: task.dueTime) } }
            Divider()
            Button("Pick a Date…") { target?.present(.due) }
            Divider()
            Button("Remove Due Date") { if let task { engine.setDue(task, day: nil, time: nil) } }
                .disabled(task?.dueDate == nil)
        }
        .disabled(!enabled)
    }

    private func priorityMenu(_ task: TaskDoc?, enabled: Bool) -> some View {
        Picker("Priority", selection: Binding(get: { task?.priority ?? "none" }, set: { p in if let task { engine.setPriority(task, p) } })) {
            ForEach(Palette.priorities, id: \.self) { p in
                Text(Palette.priority(p).label).tag(p)
            }
        }
        .disabled(!enabled)
    }

    private func labelsMenu(_ task: TaskDoc?, enabled: Bool) -> some View {
        let labels = task.flatMap { engine.board($0.boardId) }?.labels ?? []
        return Menu("Labels") {
            ForEach(labels, id: \.id) { l in
                Toggle(l.name, isOn: Binding(get: { task?.labelIds.contains(l.id) == true },
                                             set: { _ in if let task { engine.toggleLabel(task, l.id) } }))
            }
        }
        .disabled(!enabled || labels.isEmpty)
    }

    private func moveMenu(_ task: TaskDoc?, enabled: Bool) -> some View {
        let lists = task.flatMap { engine.board($0.boardId) }?.lists ?? []
        return Menu("Move To") {
            ForEach(lists) { l in
                Toggle(l.name, isOn: Binding(get: { task?.listId == l.id }, set: { _ in if let task { engine.move(task, toList: l.id) } }))
                    .disabled(task?.listId == l.id)
            }
        }
        .disabled(!enabled || lists.isEmpty)
    }

    @ViewBuilder
    private func timerItem(_ task: TaskDoc?, enabled: Bool) -> some View {
        if let task, let run = task.timer, run.userId == engine.me {
            Button("Stop Timer") { engine.stopTimer(task) }
        } else {
            Button("Start Timer") { if let task { engine.startTimer(task) } }
                .disabled(!enabled)
        }
    }

    private func snoozeMenu(_ task: TaskDoc?, target: TaskCommandTarget?, enabled: Bool) -> some View {
        Menu("Snooze") {
            if let task, task.isSnoozed(today: engine.today), let until = task.snoozedUntil {
                Button(String(localized: "Unsnooze (Until \(DueText.short(until)))")) { engine.snooze(task, until: nil) }
            } else {
                ForEach(SnoozePicks.picks(today: engine.today), id: \.date) { p in
                    Button("\(p.label) (\(DueText.short(p.date)))") { if let task { engine.snooze(task, until: p.date) } }
                }
                Divider()
                Button("Pick a Date…") { target?.present(.snooze) }
            }
        }
        .disabled(!enabled)
    }
}
