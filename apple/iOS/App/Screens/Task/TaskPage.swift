import Observation
import SwiftUI
import TaskeniKit

/// What the open task shows on top of itself: dialogs, pickers, the file preview. One at a time.
enum TaskSheet: Identifiable {
    /// "Change this occurrence or the series?" for an edit of a repeating task.
    case scope(patch: Doc, label: String)
    case reschedule(String)
    /// The Repeats dialog; a rule prefills it (quick add's "every monday").
    case repeats(Doc?)
    case logTime, estimate
    case move, place, snooze, labels, completion

    var id: String {
        switch self {
        case .scope: "scope"
        case .reschedule: "reschedule"
        case .repeats: "repeats"
        case .logTime: "log"
        case .estimate: "estimate"
        case .move: "move"
        case .place: "place"
        case .snooze: "snooze"
        case .labels: "labels"
        case .completion: "completion"
        }
    }
}

/// The open task's state and commands: `taskVM`'s handlers with the web's words. Views read the
/// task from the store and call these.
@MainActor
@Observable
final class TaskPage {
    enum Field { case assignees, labels, start, due }
    enum Cover: Identifiable {
        case preview(String), camera
        var id: String { switch self { case .preview(let a): "preview:" + a; case .camera: "camera" } }
    }

    let id: String
    @ObservationIgnored let engine: Engine
    @ObservationIgnored let router: Router
    @ObservationIgnored let toasts: Toasts

    var tab = "overview"
    var popover: Field?
    var sheet: TaskSheet?
    var cover: Cover?
    var confirm: TKConfirm?
    var editingTitle: String?
    /// A comment being written, and who it might mention.
    var comment = ""
    var commentCaret = 0
    var commentFocused = false
    /// The comment being edited.
    var editingComment: (id: String, body: String)?
    /// Scrolls to a comment ("c-…") or an activity line ("a-…") and flashes it.
    var focus: String?
    /// "… just updated this task": a teammate changed it while it was open.
    var remoteNote: String?
    @ObservationIgnored private var seen: Set<String> = []

    init(id: String, engine: Engine, router: Router, toasts: Toasts) {
        self.id = id; self.engine = engine; self.router = router; self.toasts = toasts
        seen = Set((engine.state.activity[id] ?? []).map(\.id))
    }

    var state: AppState { engine.state }
    var task: Doc? { state.tasks[id] }
    var board: Doc { state.boards[task?.string("boardId") ?? ""] ?? [:] }

    // MARK: presenting

    /// Shows a dialog, closing an open popover first (two can't be up at once).
    func show(_ s: TaskSheet) { after { $0.sheet = s } }
    func ask(_ c: TKConfirm) { after { $0.confirm = c } }

    private func after(_ present: @escaping @MainActor (TaskPage) -> Void) {
        guard popover != nil || sheet != nil else { present(self); return }
        popover = nil
        sheet = nil
        Task { try? await Task.sleep(for: .milliseconds(450)); present(self) }
    }

    func toast(_ title: String, _ description: String? = nil, tone: Toast.Tone = .info) {
        toasts.push(Toast(tone: tone, title: title, description: description))
    }

    func fail(_ title: String, _ error: Error) { toast(title, Engine.message(error), tone: .error) }

    func copy(_ text: String, _ said: String, tone: Toast.Tone = .info) { UIPasteboard.general.string = text; toast(said, tone: tone) }

    // MARK: edits

    func edit(_ change: (inout AppState) -> Void) { engine.edit(change) }

    /// What a teammate changing makes worth a notice (controller `ingest`).
    static func watched(_ t: Doc?) -> Doc? {
        guard let t else { return nil }
        return ["title", "description", "dueDate", "dueTime", "assigneeIds", "listId", "done", "priority", "labelIds", "checklists"]
            .reduce(into: [:]) { $0[$1] = t[$1] ?? .null }
    }

    /// The task changed on screen: say who did it, unless it was me (here, in Keni AI, or an Undo).
    func changed(from old: Doc?, to new: Doc?) {
        let news = (state.activity[id] ?? []).filter { !seen.contains($0.id) }
        seen.formUnion(news.map(\.id))
        guard !engine.isDemo, let old, let new, !JSONValue.same(.object(old), .object(new)) else { return }
        remoteNote = Self.whoChanged(news, me: state.userId, waiting: engine.pendingCount > 0, users: state.users) ?? remoteNote
    }

    /// The first name to show, or nil when the change was mine. An edit made here is still on its way
    /// to the server when it shows, and one from someone else usually brings their history line.
    static func whoChanged(_ news: [Doc], me: String, waiting: Bool, users: [String: Doc]) -> String? {
        if let other = news.last(where: { $0.str("userId") != me }) {
            return users[other.string("userId")]?.string("name").split(separator: " ").first.map(String.init) ?? "A teammate"
        }
        return news.isEmpty && !waiting ? "A teammate" : nil
    }

    /// `scopedEdit`: on a repeating task, asks whether the change is for this one or the series.
    func scoped(_ patch: Doc, _ label: String) {
        guard let t = task else { return }
        if TaskRecurrence.series(state, of: t) != nil { show(.scope(patch: patch, label: label)) } else { applyScoped(patch, label, future: nil) }
    }

    func applyScoped(_ patch: Doc, _ label: String, future: Bool?) {
        edit { TaskRecurrence.scopedPatch(&$0, id, patch, label: label, future: future) }
        if future == true { toast("Series template updated", tone: .success) }
    }

    func saveTitle() {
        let v = (editingTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        editingTitle = nil
        if !v.isEmpty, v != task?.string("title") { scoped(["title": .string(v)], "renamed this task") }
    }

    func setAssignees(_ ids: [String]) { engine.setAssignees(id, ids) }

    func setLabels(_ ids: [String], _ log: String = "changed the labels") { scoped(["labelIds": .strings(ids)], log) }

    /// The New label field: makes it on the board and ticks it here.
    func createLabel(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines), b = board
        guard !n.isEmpty, TaskOps.labelProblem(n, b.docs("labels")) == nil else { return }
        let lid = UID.make("lb")
        edit { $0.boards[b.id]?["labels"] = .docs(b.docs("labels") + [["id": .string(lid), "name": .string(n), "tone": .string(TaskOps.nextLabelTone(b.docs("labels")))]]) }
        setLabels((task?.strings("labelIds") ?? []) + [lid], "added the label " + n)
    }

    func setStart(_ iso: String) {
        if let due = task?.str("dueDate"), iso > due {
            toast("Start date is after the due date", "Pick a start date on or before " + T.fmtLong(due) + ".", tone: .error)
            return
        }
        edit { TaskOps.patch(&$0, id, ["startDate": .string(iso)], log: "set the start date to " + T.fmtLong(iso)) }
    }

    func clearStart() { edit { TaskOps.patch(&$0, id, ["startDate": .null], log: "removed the start date") } }

    func setDue(_ iso: String) {
        guard let t = task else { return }
        if TaskRecurrence.series(state, of: t) != nil { show(.reschedule(iso)) } else { reschedule(iso, future: false) }
    }

    func reschedule(_ iso: String, future: Bool) {
        edit { TaskRecurrence.reschedule(&$0, id, to: iso, future: future) }
        toast("Rescheduled to " + T.fmtLong(task?.str("dueDate")), tone: .success)
        if future { toast("Series moved", tone: .success) }
    }

    func clearDue() { edit { TaskOps.patch(&$0, id, ["dueDate": .null, "dueTime": .null], log: "removed the due date") } }

    func setDueTime(_ hhmm: String?) {
        if hhmm == nil && task?.str("dueTime") == nil { return }
        edit { TaskOps.patch(&$0, id, ["dueTime": .from(hhmm)], log: hhmm.map { "set the due time to " + T.fmtTime($0) } ?? "removed the due time") }
    }

    func setReminder(_ value: String, _ label: String) {
        edit { TaskOps.patch(&$0, id, ["reminder": .string(value), "remindedFor": .null], log: value == "none" ? "removed the reminder" : "set a reminder " + label.lowercased()) }
        if value != "none", !engine.isDemo { Task { await AppModel.shared.askForNotificationsOnce() } }
    }

    func setField(_ field: Doc, _ value: JSONValue) {
        let empty = value == .null || value == ""
        edit { s in
            var custom = s.tasks[id]?.doc("custom") ?? [:]
            custom[field.id] = value
            TaskOps.patch(&s, id, ["custom": .object(custom)], log: "set " + field.string("name") + (empty ? " to empty" : ""))
        }
    }

    // MARK: done, move, copy, archive, delete

    func toggleDone(_ task: String) {
        var moved: String?
        edit { moved = TaskOps.toggleDone(&$0, task) }
        guard let moved else { return }
        toasts.push(Toast(tone: .success, title: "Completed and moved to " + moved, description: moved + " is this board’s completion list.",
                          actionLabel: "Change list") { [weak self] in self?.show(.completion) })
    }

    func move(to list: String) {
        guard let to = state.lists[list], let t = task else { return }
        if let limit = to.int("wipLimit"), limit > 0, t.str("listId") != list {
            let n = state.tasks.values.count { $0.str("listId") == list && !$0.bool("archived") && $0.str("parentId") == nil }
            if n >= limit { toast(to.string("name") + " is over its limit", "It now has \(n + 1) tasks. The limit is \(limit).", tone: .error) }
        }
        engine.moveTask(id, to: list, index: nil, toasts: toasts)
    }

    func moveOrCopy(toBoard b: String, list: String, copy: Bool) {
        guard let t = task, let to = state.boards[b] else { return }
        if copy {
            engine.finish("Copied to " + to.string("name"), toasts: toasts) { TaskOps.copyToBoard(&$0, id, board: b, list: list) }
        } else if t.str("boardId") == b {
            move(to: list)
        } else {
            engine.finish("Moved to " + to.string("name"), toasts: toasts) { TaskOps.moveToBoard(&$0, id, board: b, list: list) }
        }
    }

    func place(on b: String, list: String) {
        guard let to = state.boards[b], let l = state.lists[list],
              let u = engine.undoable("Show on " + to.string("name"), { TaskOps.place(&$0, id, board: b, list: list) }) else { return }
        toasts.push(Toast(tone: .success, title: "Also shows on " + to.string("name"),
                          description: "In \(l.string("name")). It’s the same task, so changes show on both boards.", actionLabel: "Undo") { [engine, toasts] in engine.undo(u, toasts: toasts) })
    }

    func unplace(_ p: Doc) {
        let name = state.boards[p.string("boardId")]?.string("name")
        guard let u = engine.undoable("Remove from " + (name ?? "board"), { $0.placements[p.id] = nil }) else { return }
        toasts.push(Toast(title: "No longer shows on " + (name ?? "that board"), actionLabel: "Undo") { [engine, toasts] in engine.undo(u, toasts: toasts) })
    }

    func snooze(_ iso: String?) {
        engine.finish(iso.map { "Task snoozed until " + T.fmtShort($0) } ?? "Task unsnoozed", toasts: toasts) { TaskOps.setSnooze(&$0, id, iso) }
    }

    func duplicate() { edit { TaskOps.duplicate(&$0, id) }; toast("Task duplicated", tone: .success) }
    func saveTemplate() { edit { TaskOps.saveTemplate(&$0, id) }; toast("Template saved", tone: .success) }

    /// The board a link to the task opens on: its home, or (home private to me) one it's placed on.
    var linkBoard: String {
        guard let t = task else { return "" }
        return board.bool("stub") ? TaskOps.placements(state, of: id).first?.str("boardId") ?? t.string("boardId") : t.string("boardId")
    }

    var link: URL { AppModel.shared.server.appURL(path: "/b/\(linkBoard)/t/\(id)") }
    func copyLink() { copy(link.absoluteString, "Link copied") }
    func copyBrief() { copy(TaskOps.brief(state, id, url: link.absoluteString), "Brief copied", tone: .success) }

    func archive() {
        edit { TaskOps.patch(&$0, id, ["archived": true], log: "archived this task") }
        close()
        toasts.push(Toast(title: "Task archived", actionLabel: "Undo") { [engine, toasts, id] in
            engine.edit { TaskOps.patch(&$0, id, ["archived": false], log: "restored this task") }
            toasts.push(Toast(tone: .success, title: "Task restored"))
        })
    }

    func askDelete() {
        ask(TKConfirm(title: "Delete this task?", message: "You can restore it for 30 days.", action: "Move to Trash") { [weak self] in self?.delete() })
    }

    private func delete() {
        var occurrence = false
        let undo = engine.undoable("Delete task") { occurrence = TaskOps.delete(&$0, id) }
        close()
        let restore = "from Settings → Data & Trash for 30 days."
        toasts.push(Toast(title: "Moved to Trash",
                          description: occurrence ? "This one occurrence only; the schedule is unchanged. Restore it " + restore : "You can restore it " + restore,
                          actionLabel: undo == nil ? nil : "Undo", action: undo.map { u in { [engine, toasts] in engine.undo(u, toasts: toasts) } }))
    }

    func close() { if router.current == .task(id) { router.back() } }

    // MARK: time

    func toggleTimer() {
        guard let t = task else { return }
        if TaskOps.timer(t, of: state.userId) == nil { edit { TaskOps.startTimer(&$0, id) }; return }
        var mins: Int?
        edit { mins = TaskOps.stopTimer(&$0, id) }
        if let mins { toast(TaskNumbers.fmtMins(Double(mins)) + " logged", tone: .success) }
    }

    // MARK: comments

    func postComment() {
        let body = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        engine.addComment(id, body, toasts: toasts)
        comment = ""
        commentFocused = false
    }

    func askDeleteComment(_ c: String) {
        ask(TKConfirm(title: "Delete your comment?", message: "It will be removed from this task for everyone.", action: "Delete comment") { [weak self] in
            guard let self else { return }
            self.edit { $0.comments[self.id]?.removeAll { $0.id == c } }
        })
    }

    // MARK: links

    func open(_ other: Doc) { router.go(.task(other.id)) }

    /// `showOnBoard`: the board the task shows on.
    func openBoard(_ b: String) {
        if case .board(let below, _) = router.stack.dropLast().last ?? router.root, below == b { close() } else { router.go(.board(b, view: nil)) }
    }
}
