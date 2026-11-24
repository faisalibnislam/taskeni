import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

// Actions on one or several `TaskSummary` rows (My Tasks, Search, Home): Mark as Done, Due Date,
// Priority and Move to Trash, each one step on the window's undo stack (Edit › Undo, ⌘Z), the
// selection's ⌘C, and what the menu bar learns about a list's selection.

/// Edits on a set of tasks, each registered with `MacUndo` as one step named for the edit.
@MainActor
enum TaskBulk {
    /// Marks the tasks done (or not done). Only tasks not already in that state change.
    static func setDone(_ tasks: [TaskSummary], _ done: Bool) {
        let changed = tasks.filter { $0.done != done }
        guard !changed.isEmpty else { return }
        // `toggleDone` flips the state the summary carries, so each call sets an absolute value.
        let apply: @MainActor (Bool) -> Void = { value in
            for t in changed {
                var s = t
                s.done = !value
                AppState.shared.toggleDone(s)
            }
        }
        apply(done)
        let token = MacUndo.register(done ? String(localized: "Mark as Done") : String(localized: "Mark as Not Done"),
                                     undo: { apply(!done) }, redo: { apply(done) })
        if changed.count > 1 {
            toast(done ? String(localized: "Completed \(changed.count) tasks") : String(localized: "Marked \(changed.count) tasks as not done"),
                  icon: done ? "circle-check" : "rotate-ccw", token: token)
        } else if done {
            toast(String(localized: "Completed \(changed[0].key)"), icon: "circle-check", token: token)
        }
    }

    /// Moves the tasks' due date to `day` (nil removes it).
    static func reschedule(_ tasks: [TaskSummary], to day: String?) {
        let changed = tasks.filter { $0.dueDate != day }
        guard !changed.isEmpty else { return }
        for t in changed { AppState.shared.reschedule(t, to: day) }
        let undo: @MainActor () -> Void = {
            for t in changed {
                var s = t
                s.dueDate = day
                AppState.shared.reschedule(s, to: t.dueDate)
            }
        }
        let redo: @MainActor () -> Void = {
            for t in changed { AppState.shared.reschedule(t, to: day) }
        }
        let token = MacUndo.register(day == nil ? String(localized: "Remove Due Date") : String(localized: "Change Due Date"), undo: undo, redo: redo)
        let what = day.map { d -> String in let l = DueText.label(d, today: AppState.shared.today); return ["Today", "Tomorrow", "Yesterday"].contains(l) ? l.lowercased() : l }
        if changed.count > 1 {
            toast(what.map { String(localized: "Moved \(changed.count) tasks to \($0)") } ?? String(localized: "Removed \(changed.count) due dates"),
                  icon: "calendar", token: token)
        } else {
            toast(what.map { String(localized: "Moved \(changed[0].key) to \($0)") } ?? String(localized: "Due date removed"),
                  icon: "calendar", token: token)
        }
    }

    /// Sets the tasks' priority.
    static func setPriority(_ tasks: [TaskSummary], _ priority: String) {
        let changed = tasks.filter { $0.priority != priority }
        guard !changed.isEmpty else { return }
        for t in changed { AppState.shared.setPriority(t, priority) }
        let undo: @MainActor () -> Void = {
            for t in changed {
                var s = t
                s.priority = priority
                AppState.shared.setPriority(s, t.priority)
            }
        }
        let redo: @MainActor () -> Void = {
            for t in changed { AppState.shared.setPriority(t, priority) }
        }
        let token = MacUndo.register(String(localized: "Change Priority"), undo: undo, redo: redo)
        if changed.count > 1 {
            toast(String(localized: "Set \(changed.count) tasks to \(Palette.priority(priority).label)"), icon: "flag", token: token)
        }
    }

    /// Asks, then moves the tasks to Trash (restorable for 30 days; Undo puts them back).
    static func trash(_ tasks: [TaskSummary], router: Router?) {
        guard !tasks.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = tasks.count == 1
            ? String(localized: "Move “\(tasks[0].title)” to Trash?")
            : String(localized: "Move \(tasks.count) tasks to Trash?")
        alert.informativeText = String(localized: "You can restore them from Workspace Settings › Trash for 30 days.")
        let button = alert.addButton(withTitle: String(localized: "Move to Trash"))
        button.hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        let run: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .alertFirstButtonReturn else { return }
            Task { @MainActor in
                await TaskEngine.shared.ensureLoaded(maxAge: 60)
                moveToTrash(tasks, router: router)
            }
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window, completionHandler: run)
        } else {
            run(alert.runModal())
        }
    }

    private static func moveToTrash(_ tasks: [TaskSummary], router: Router?) {
        let engine = TaskEngine.shared
        let docs = tasks.compactMap { engine.task($0.id) ?? engine.task($0.key) }
        guard !docs.isEmpty else { return }
        // `trash` leaves its restore in the toast it shows; keep each one for Undo.
        var restores: [@MainActor () -> Void] = []
        for d in docs {
            engine.trash(d)
            if let undo = AppState.shared.toast?.undo { restores.append(undo) }
        }
        if let router, let shown = router.inspectedTask, docs.contains(where: { $0.ref == shown || $0.id == shown }) {
            router.inspectedTask = nil
        }
        let token = MacUndo.register(String(localized: "Move to Trash"),
                                     undo: { restores.forEach { $0() } },
                                     redo: { for d in docs { engine.trash(d) } })
        toast(docs.count == 1 ? String(localized: "Moved to Trash") : String(localized: "Moved \(docs.count) tasks to Trash"),
              icon: "trash", token: token)
    }

    private static func toast(_ text: String, icon: String, token: MacUndo.Token) {
        AppState.shared.toast = ToastMessage(text: text, icon: icon, undoTitle: String(localized: "Undo"), undo: { MacUndo.undo(token) })
    }
}

/// The context menu for several selected tasks: Mark as Done, Due Date, Priority, Move to Trash.
struct TaskBulkMenu: View {
    let tasks: [TaskSummary]
    @Environment(Router.self) private var router

    var body: some View {
        let n = tasks.count
        let allDone = tasks.allSatisfy(\.done)
        let today = AppState.shared.today
        Button { TaskBulk.setDone(tasks, !allDone) } label: {
            Label(allDone ? String(localized: "Mark \(n) Tasks as Not Done") : String(localized: "Mark \(n) Tasks as Done"),
                  lucide: allDone ? "rotate-ccw" : "circle-check")
        }
        Menu {
            Button("Today") { TaskBulk.reschedule(tasks, to: today) }
            Button("Tomorrow") { TaskBulk.reschedule(tasks, to: DueText.add(1, to: today)) }
            Button("Next Week") { TaskBulk.reschedule(tasks, to: DueText.nextWeek(from: today)) }
            if tasks.contains(where: { $0.dueDate != nil }) {
                Divider()
                Button("Remove Due Date", role: .destructive) { TaskBulk.reschedule(tasks, to: nil) }
            }
        } label: {
            Label("Due Date", lucide: "calendar")
        }
        Picker(selection: Binding(get: { Set(tasks.map(\.priority)).count == 1 ? tasks[0].priority : "" },
                                  set: { TaskBulk.setPriority(tasks, $0) })) {
            ForEach(Palette.priorities, id: \.self) { p in
                Text(Palette.priority(p).label).tag(p)
            }
        } label: {
            Label("Priority", lucide: "flag")
        }
        Divider()
        Button { Clipboard.copy(TaskDragItem.text(tasks.map(TaskDragItem.init))) } label: {
            Label(String(localized: "Copy \(n) Links"), lucide: "link")
        }
        Divider()
        Button(role: .destructive) { TaskBulk.trash(tasks, router: router) } label: {
            Label(String(localized: "Move \(n) Tasks to Trash…"), lucide: "trash")
        }
    }
}

// MARK: - The menu bar

/// The tasks selected in a list of task rows (My Tasks, Search), for the Task menu: with several
/// selected, Mark as Done (⌘↩) acts on all of them, as it does for a board's selection. A
/// reference type, so the focused value stays the same object and the menu observes only what it
/// reads.
@MainActor @Observable
final class TaskListSelection {
    /// The selected tasks' keys (their `ref`), in list order.
    var refs: [String] = []
    /// Every task the list can show; read when the menu asks, so done states are current.
    @ObservationIgnored var source: @MainActor () -> [TaskSummary] = { [] }

    /// The selected tasks as the list shows them now.
    var tasks: [TaskSummary] {
        guard !refs.isEmpty else { return [] }
        let all = source()
        return refs.compactMap { r in all.first { $0.ref == r } }
    }
}

extension FocusedValues {
    /// My Tasks' or Search's selected tasks (see `TaskListSelection`).
    @Entry var taskListSelection: TaskListSelection?
}

// MARK: - Copy

/// ⌘C of a selection of tasks: one pasteboard item per task, each with Taskeni's own type, the
/// link and "KEY Title — link". The first item's text holds every task (one per line), because
/// text views paste only the first item's text.
enum TaskCopy {
    static func providers(_ items: [TaskDragItem]) -> [NSItemProvider] {
        items.enumerated().map { i, item in
            let text = i == 0 ? TaskDragItem.text(items) : item.plainText
            let provider = NSItemProvider()
            let data = try? JSONEncoder().encode(item)
            provider.registerDataRepresentation(forTypeIdentifier: UTType.taskeniTask.identifier, visibility: .all) { done in
                done(data, nil)
                return nil
            }
            let url = item.url.dataRepresentation
            provider.registerDataRepresentation(forTypeIdentifier: UTType.url.identifier, visibility: .all) { done in
                done(url, nil)
                return nil
            }
            let utf8 = Data(text.utf8)
            provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { done in
                done(utf8, nil)
                return nil
            }
            return provider
        }
    }
}
