import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

// Actions on one or several `TaskSummary` rows (My Tasks, Search, Home): Mark as Done, Due Date,
// Priority and Move to Trash, each one step on the window's undo stack (Edit › Undo, ⌘Z), the
// selection's ⌘C, and what the menu bar learns about a list's selection.

/// Edits on a set of tasks, each one step on the window's undo stack named for the edit. An edit
/// that shows a toast puts its Undo there (`ToastMessage.undoName`: the toast registers it for
/// ⌘Z); one with no toast registers with `MacUndo` itself.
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
        let message: (String, String)? = changed.count > 1
            ? (done ? String(localized: "Completed \(changed.count) tasks") : String(localized: "Marked \(changed.count) tasks as not done"),
               done ? "circle-check" : "rotate-ccw")
            : done ? (String(localized: "Completed \(changed[0].key)"), "circle-check") : nil
        record(done ? String(localized: "Mark as Done") : String(localized: "Mark as Not Done"), toast: message,
               undo: { apply(!done) }, redo: { apply(done) })
    }

    /// Moves the tasks' due date to `day` (nil removes it).
    static func reschedule(_ tasks: [TaskSummary], to day: String?) {
        let changed = tasks.filter { $0.dueDate != day }
        guard !changed.isEmpty else { return }
        let redo: @MainActor () -> Void = {
            for t in changed { AppState.shared.reschedule(t, to: day) }
        }
        redo()
        let undo: @MainActor () -> Void = {
            for t in changed {
                var s = t
                s.dueDate = day
                AppState.shared.reschedule(s, to: t.dueDate)
            }
        }
        let what = day.map { d -> String in
            let label = DueText.label(d, today: AppState.shared.today)
            return ["Today", "Tomorrow", "Yesterday"].contains(label) ? label.lowercased() : label
        }
        let text = changed.count > 1
            ? what.map { String(localized: "Moved \(changed.count) tasks to \($0)") } ?? String(localized: "Removed \(changed.count) due dates")
            : what.map { String(localized: "Moved \(changed[0].key) to \($0)") } ?? String(localized: "Due date removed")
        record(day == nil ? String(localized: "Remove Due Date") : String(localized: "Change Due Date"), toast: (text, "calendar"),
               undo: undo, redo: redo)
    }

    /// Sets the tasks' priority. One task changes quietly (⌘Z still undoes it); several show a
    /// toast with Undo.
    static func setPriority(_ tasks: [TaskSummary], _ priority: String) {
        let changed = tasks.filter { $0.priority != priority }
        guard !changed.isEmpty else { return }
        let redo: @MainActor () -> Void = {
            for t in changed { AppState.shared.setPriority(t, priority) }
        }
        redo()
        let undo: @MainActor () -> Void = {
            for t in changed {
                var s = t
                s.priority = priority
                AppState.shared.setPriority(s, t.priority)
            }
        }
        let message: (String, String)? = changed.count > 1
            ? (String(localized: "Set \(changed.count) tasks to \(Palette.priority(priority).label)"), "flag") : nil
        record(String(localized: "Change Priority"), toast: message, undo: undo, redo: redo)
    }

    /// Moves the tasks to Trash (restorable for 30 days; Undo and the toast put them back). Like a
    /// board, it asks first only for five or more tasks (HIG, alerts.md: no alert for an action
    /// undo covers; a large batch is worth a second look).
    static func trash(_ tasks: [TaskSummary], router: Router?) {
        guard !tasks.isEmpty else { return }
        guard tasks.count >= BoardModel.confirmDeleteAt else {
            Task { @MainActor in
                await TaskEngine.shared.ensureLoaded(maxAge: 60)
                moveToTrash(tasks, router: router)
            }
            return
        }
        let alert = NSAlert()
        alert.messageText = tasks.count == 1
            ? String(localized: "Move “\(tasks[0].title)” to Trash?")
            : String(localized: "Move \(tasks.count) Tasks to Trash?")
        alert.informativeText = String(localized: "You can undo this, or restore them from Workspace Settings › Trash for 30 days.")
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
        let text = docs.count == 1 ? String(localized: "Moved to Trash") : String(localized: "Moved \(docs.count) tasks to Trash")
        record(String(localized: "Move to Trash"), toast: (text, "trash"),
               undo: { restores.forEach { $0() } }, redo: { for d in docs { engine.trash(d) } })
    }

    /// Shows the edit's toast with Undo (which also puts it on ⌘Z), or, with no toast, registers
    /// the edit on the undo stack directly.
    private static func record(_ name: String, toast: (text: String, icon: String)?,
                               undo: @escaping @MainActor () -> Void, redo: @escaping @MainActor () -> Void) {
        if let toast {
            AppState.shared.toast = ToastMessage(text: toast.text, icon: toast.icon, undoTitle: String(localized: "Undo"),
                                                 undoName: name, undo: undo)
        } else {
            MacUndo.register(name, undo: undo, redo: redo)
        }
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
            Label(n >= BoardModel.confirmDeleteAt ? String(localized: "Move \(n) Tasks to Trash…") : String(localized: "Move \(n) Tasks to Trash"), lucide: "trash")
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
