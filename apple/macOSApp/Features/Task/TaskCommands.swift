import AppKit
import SwiftUI
import TaskeniKit

/// What the Task menu acts on: the task a task panel or page shows (`TaskScreen` publishes it
/// with `focusedSceneValue`), else the key window's selected task (`Router.inspectedTask`, which
/// My Tasks, Board and Home rows set).
struct TaskCommandTarget {
    let task: TaskDoc
    var canEdit: Bool
    /// Shows a step's sheet or confirmation (Snooze until a date, Move to Trash).
    var present: (TaskDialog) -> Void
}

extension FocusedValues {
    /// The task shown in the key window's panel or page, for the Task menu.
    @Entry var taskActions: TaskCommandTarget?
}

/// The Task menu (between Board and Inbox): the task menu's actions for the task in the key
/// window, each with its shortcut, always listed and disabled with no task (HIG, the-menu-bar.md:
/// every command is in the menu bar, and menus keep their items). Part of `TaskeniCommands`.
struct TaskCommands: Commands {
    @FocusedValue(\.taskActions) private var shown
    @FocusedValue(\.router) private var router: Router?
    /// A board with several tasks selected: Mark as Done (⌘↩) acts on all of them, as it did there.
    @FocusedValue(\.boardModel) private var board

    var body: some Commands {
        CommandMenu("Task") {
            TaskMenuBarItems(shown: shown, router: router, board: board)
        }
    }

    /// The panel's or page's task, else the window's selected task once the engine has it.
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

    private var engine: TaskEngine { .shared }
    private var target: TaskCommandTarget? { TaskCommands.target(shown: shown, router: router) }

    var body: some View {
        let target = self.target
        let task = target?.task
        let editable = task != nil && (target?.canEdit ?? false)
        let movable = editable && !(task?.homeHidden ?? true)
        let selected = (board?.selection.count ?? 0) > 1 ? board?.targets ?? [] : []
        if selected.isEmpty {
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
        snoozeMenu(task, enabled: editable)
        Divider()
        Button("Duplicate") { if let task { engine.duplicate(task) } }
            .disabled(!editable)
        // Saves at once (no further input), so no ellipsis (HIG, menus.md).
        Button("Save as Template") { if let task { engine.saveTemplate(task) } }
            .disabled(!editable)
        Button(task.map { $0.assigneeIds.contains(engine.me ?? "") } == true ? String(localized: "Unassign Me") : String(localized: "Assign to Me")) {
            if let task { engine.assignToMe(task) }
        }
        .disabled(!editable)
        Divider()
        // ⌥⌘C is here while there's a task, else on File › Copy Link to Page.
        Button("Copy Link") {
            guard let task else { return }
            Clipboard.copy(engine.url(task))
            AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
        }
        .keyboardShortcut(task == nil ? nil : KeyboardShortcut("c", modifiers: [.command, .option]))
        .disabled(task == nil)
        Divider()
        Button("Archive") {
            guard let task else { return }
            engine.archive(task)
            if let router, router.inspectedTask == task.ref || router.inspectedTask == task.id { router.inspectedTask = nil }
        }
        .disabled(!movable)
        Button("Move to Trash…") {
            // ⌘⌫ in a text field deletes to the start of the line, as everywhere on the Mac.
            if NSApp.currentEvent?.type == .keyDown, let text = NSApp.keyWindow?.firstResponder as? NSTextView {
                text.doCommand(by: #selector(NSResponder.deleteToBeginningOfLine(_:)))
                return
            }
            target?.present(.delete)
        }
        .keyboardShortcut(.delete, modifiers: .command)
        .disabled(!movable)
    }

    @ViewBuilder
    private func snoozeMenu(_ task: TaskDoc?, enabled: Bool) -> some View {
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
