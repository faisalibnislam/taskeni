import Foundation
import Observation
import TaskeniKit

/// The task page's data and edits: the detail (shown from the cache at once, then refreshed), the
/// board it lives on (lists, people and labels for the pickers) and its time entries.
///
/// Every property edit is shown at once, then sent as a `TaskEdit` PATCH through one serial queue
/// (an edit waits for the one before it), as the old page did. When the last queued edit lands the
/// task is read again; a failed edit shows its error and reads the task again, which puts back
/// what the server has (or, when that read fails too, what the page had before the edit).
/// Checklist items, comments and time go through their own endpoints, also optimistically.
/// With `--demo-data` (Debug) edits stay on the device.
@MainActor
@Observable
final class TaskPageModel {
    let key: String
    private(set) var detail: TaskDetail?
    private(set) var board: BoardDetail?
    private(set) var error: String?
    /// Time entries, newest first.
    private(set) var entries: [TimerStore.Entry] = []
    /// Comments sent from this page that the task's next read doesn't carry yet.
    private(set) var localComments: [TaskLocalComment] = []
    private(set) var timerBusy = false
    /// Edits sent and not yet answered (the toolbar shows a spinner while there are any).
    private(set) var pendingEdits = 0
    /// The title the server last confirmed (the field compares against it).
    private(set) var savedTitle = ""
    #if DEBUG
    /// The demo's running timer (no server to keep it).
    private(set) var demoTimerStart: Date?
    #endif

    @ObservationIgnored private var chain: Task<Void, Never>?
    @ObservationIgnored private var pendingTitle: String?
    @ObservationIgnored private var loading: Task<Bool, Never>?

    private var state: AppState { AppState.shared }
    private var timers: TimerStore { TimerStore.shared }

    init(key: String) {
        self.key = key
        if let cached = AppState.shared.taskDetailCache[key] {
            detail = cached
            savedTitle = cached.title
            board = AppState.shared.boardDetails[cached.boardId]
        }
    }

    var saving: Bool { pendingEdits > 0 }
    var canEdit: Bool { detail?.canEdit ?? false }

    var isDemo: Bool {
        #if DEBUG
        return state.isDemo
        #else
        return false
        #endif
    }

    var myId: String? { AccountStore.shared.me?.id ?? state.home?.me.id }

    var url: URL? {
        guard let d = detail else { return nil }
        if let s = d.url, let u = URL(string: s), u.scheme != nil { return u }
        return state.taskURL(d.boardId, d.id)
    }

    // MARK: reading

    /// Reads the task (and its board and time entries). Returns whether the read worked. Reads
    /// asked for while one runs wait for it rather than starting another.
    @discardableResult
    func load() async -> Bool {
        if let running = loading { return await running.value }
        let task = Task { await self.read() }
        loading = task
        let ok = await task.value
        loading = nil
        return ok
    }

    private func read() async -> Bool {
        do {
            var d = try await state.taskDetail(key)
            #if DEBUG
            // The demo's task comes back fresh on every read: keep the edits made here.
            if isDemo, let mine = detail { d = mine }
            #endif
            // Comments the server now has leave the local list.
            let known = Set(d.comments.map(\.body))
            localComments.removeAll { $0.sent && known.contains($0.body) }
            detail = d
            savedTitle = d.title
            error = nil
            state.taskDetailCache[key] = d
            RecentTasks.add(key: d.key, title: d.title, detail: d.parent.map { "in \($0.title)" } ?? "\(d.key) · \(d.board)")
            if let b = await state.boardDetail(d.boardId) { board = b }
            if !isDemo {
                entries = (try? await timers.entries(d.key.isEmpty ? d.id : d.key)) ?? entries
            } else if entries.isEmpty {
                entries = Self.demoEntries
            }
            return true
        } catch is CancellationError {
            return false
        } catch {
            if detail == nil { self.error = state.message(for: error) }
            return false
        }
    }

    // MARK: property edits (the serial queue)

    /// Shows the edit at once, then sends it after any edit still on its way.
    func apply(_ edit: TaskEdit, success: String? = nil) {
        guard !edit.isEmpty, var d = detail, d.canEdit else { return }
        let before = d
        Self.applyLocally(edit, to: &d, board: board)
        set(d)
        if isDemo {
            if let success { state.toast = ToastMessage(text: success) }
            return
        }
        guard let api = state.session.api() else {
            set(before)
            state.toast = ToastMessage(text: String(localized: "You're signed out. Sign in again to make changes."), isError: true)
            return
        }
        let revision = state.webRevision
        let taskKey = d.key.isEmpty ? d.id : d.key
        pendingEdits += 1
        let previous = chain
        chain = Task {
            await previous?.value
            defer { self.pendingEdits -= 1 }
            guard revision == self.state.webRevision else { return }
            do {
                _ = try await api.editTask(taskKey, edit)
                guard revision == self.state.webRevision else { return }
                if let success { self.state.toast = ToastMessage(text: success) }
                // Read again once the queue is empty, so a later edit isn't undone on screen.
                if self.pendingEdits == 1 {
                    await self.load()
                    await self.state.refreshHome()
                }
            } catch {
                guard revision == self.state.webRevision else { return }
                Haptics.warning()
                self.state.toast = ToastMessage(text: self.state.message(for: error), isError: true)
                if await self.load() == false, self.pendingEdits == 1 { self.set(before) }
            }
        }
    }

    /// Saves the title if it changed (empty titles aren't saved; the field puts the old one back).
    /// Returns the title the field should show.
    @discardableResult
    func saveTitle(_ text: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let d = detail else { return text }
        guard !t.isEmpty else { return d.title }
        guard t != savedTitle, t != pendingTitle else { return t }
        pendingTitle = t
        var e = TaskEdit()
        e.title = .set(t)
        apply(e)
        if isDemo { savedTitle = t; pendingTitle = nil; return t }
        let submitted = chain
        Task {
            await submitted?.value
            if self.pendingTitle == t { self.pendingTitle = nil }
        }
        return t
    }

    func setDone(_ done: Bool) {
        guard let d = detail else { return }
        var e = TaskEdit()
        e.done = .set(done)
        apply(e, success: done ? String(localized: "Completed \(d.key)") : String(localized: "Reopened \(d.key)"))
    }

    func move(to list: BoardDetail.List) {
        guard let d = detail, list.id != d.listId else { return }
        Haptics.select()
        var e = TaskEdit()
        e.list = .set(list.id)
        apply(e, success: String(localized: "Moved to \(list.name)"))
    }

    func setPriority(_ p: String) {
        guard detail?.priority != p else { return }
        Haptics.select()
        var e = TaskEdit()
        e.priority = .set(p)
        apply(e)
    }

    func setDue(_ day: String?, time: String?) {
        var e = TaskEdit()
        e.dueDate = day.map { .set($0) } ?? .clear
        e.dueTime = time.map { .set($0) } ?? .clear
        apply(e)
    }

    func setStart(_ day: String?) {
        var e = TaskEdit()
        e.startDate = day.map { .set($0) } ?? .clear
        apply(e)
    }

    func setAssignees(_ ids: Set<String>) {
        guard let d = detail, ids != Set(d.people.map(\.id)) else { return }
        var e = TaskEdit()
        // Keep the order people were assigned in; new ones after.
        let kept = d.people.map(\.id).filter(ids.contains)
        e.assignees = .set(kept + ids.subtracting(kept).sorted())
        apply(e)
    }

    /// Labels by name (the API's labels are names).
    func setLabels(_ names: Set<String>) {
        guard let d = detail, names != Set(d.labels) else { return }
        var e = TaskEdit()
        let kept = d.labels.filter(names.contains)
        e.labels = .set(kept + names.subtracting(kept).sorted())
        apply(e)
    }

    func setDescription(_ text: String) {
        guard let d = detail, text != d.description else { return }
        var e = TaskEdit()
        e.description = .set(text)
        apply(e)
    }

    /// A new label on the task's board, added to the task at once.
    func createLabel(_ name: String) async {
        guard let d = detail else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = board?.labels ?? []
        guard !clean.isEmpty else { return }
        if let problem = BoardAdmin.labelProblem(clean, others: existing.map(\.name)) {
            state.toast = ToastMessage(text: problem, isError: true)
            return
        }
        let tone = BoardAdmin.nextTone(after: existing.map(\.tone))
        let label = LabelTag(id: AccountStore.uid("lb"), name: clean, tone: tone)
        if !isDemo {
            do {
                try await BoardAdmin.shared.setLabels(d.boardId, (existing + [label]).map { BoardAdmin.Label(id: $0.id, name: $0.name, tone: $0.tone) })
                if let b = await state.boardDetail(d.boardId, refresh: true) { board = b }
            } catch {
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
                return
            }
        }
        if board?.labels.contains(where: { $0.name == clean }) != true { board?.labels.append(label) }
        setLabels(Set(d.labels + [clean]))
    }

    /// The edit as it will look once saved, for showing it before the server answers.
    static func applyLocally(_ e: TaskEdit, to d: inout TaskDetail, board: BoardDetail?) {
        if case .set(let v) = e.title { d.title = v }
        if case .set(let v) = e.description { d.description = v }
        if case .set(let v) = e.priority { d.priority = v }
        switch e.dueDate { case .set(let v): d.dueDate = v; case .clear: d.dueDate = nil; case .keep: break }
        switch e.dueTime { case .set(let v): d.dueTime = v; case .clear: d.dueTime = nil; case .keep: break }
        switch e.startDate { case .set(let v): d.startDate = v; case .clear: d.startDate = nil; case .keep: break }
        if case .set(let ids) = e.assignees {
            let pool = (board?.people ?? []) + d.people
            let people = ids.compactMap { id in pool.first { $0.id == id } }
            d.people = people
            d.assignees = people.map(\.name)
        }
        if case .set(let names) = e.labels {
            d.labels = names
            let pool = (board?.labels ?? []) + d.labelTags
            d.labelTags = names.map { n in pool.first { $0.name == n } ?? LabelTag(id: n, name: n, tone: "gray") }
        }
        if case .set(let id) = e.list, let list = board?.lists.first(where: { $0.id == id }) {
            d.listId = id
            d.list = list.name
            if board?.completionListId == id { d.done = true }
        }
        if case .set(let v) = e.done { d.done = v }
    }

    private func set(_ d: TaskDetail) {
        detail = d
        state.taskDetailCache[key] = d
    }

    // MARK: checklists

    func toggle(_ item: TaskDetail.Checklist.Item) {
        guard var d = detail, d.canEdit, !item.id.hasPrefix("pending") else { return }
        Haptics.select()
        for ci in d.checklists.indices {
            if let ii = d.checklists[ci].items.firstIndex(where: { $0.id == item.id }) { d.checklists[ci].items[ii].done.toggle() }
        }
        set(d)
        guard !isDemo else { return }
        let taskKey = d.key
        Task {
            do {
                _ = try await state.session.requireAPI().setChecklistItem(taskKey, item: item.id, done: !item.done)
            } catch {
                Haptics.warning()
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
                await load()
            }
        }
    }

    /// Renames (text) or deletes (remove) an item: shown at once, then saved.
    func edit(_ item: TaskDetail.Checklist.Item, text: String? = nil, remove: Bool = false) {
        guard var d = detail, d.canEdit else { return }
        let clean = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remove, (clean ?? "").isEmpty || clean == item.text { return }
        for ci in d.checklists.indices {
            if remove { d.checklists[ci].items.removeAll { $0.id == item.id } }
            else if let ii = d.checklists[ci].items.firstIndex(where: { $0.id == item.id }) { d.checklists[ci].items[ii].text = clean ?? item.text }
        }
        set(d)
        if remove { state.toast = ToastMessage(text: String(localized: "Item deleted"), icon: "trash") }
        guard !isDemo, !item.id.hasPrefix("pending") else { return }
        let taskKey = d.key
        Task {
            do {
                _ = try await state.session.requireAPI().setChecklistItem(taskKey, item: item.id, text: remove ? nil : clean, remove: remove ? true : nil)
            } catch {
                Haptics.warning()
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
                await load()
            }
        }
    }

    /// Adds an item to a checklist (nil: the first one, or a new one when there's none).
    func addItem(_ text: String, to checklist: String?) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, var d = detail, d.canEdit else { return }
        let temp = TaskDetail.Checklist.Item(id: "pending-\(UUID().uuidString)", text: clean, done: false)
        if let checklist, let i = d.checklists.firstIndex(where: { $0.id == checklist }) { d.checklists[i].items.append(temp) }
        else if d.checklists.isEmpty { d.checklists.append(TaskDetail.Checklist(id: "pending", title: String(localized: "Checklist"), items: [temp])) }
        else { d.checklists[0].items.append(temp) }
        set(d)
        Haptics.tap()
        if isDemo {
            // Give it a real id so it can be ticked.
            if var dd = detail {
                for ci in dd.checklists.indices {
                    if let ii = dd.checklists[ci].items.firstIndex(where: { $0.id == temp.id }) { dd.checklists[ci].items[ii].id = "demo-\(UUID().uuidString)" }
                }
                set(dd)
            }
            return
        }
        let taskKey = d.key
        let target = checklist == "pending" ? nil : checklist
        Task {
            do {
                _ = try await state.session.requireAPI().addChecklistItem(taskKey, text: clean, checklist: target)
                await load()
            } catch {
                Haptics.warning()
                state.toast = ToastMessage(text: String(localized: "Couldn't add the item. \(state.message(for: error))"), isError: true)
                await load()
            }
        }
    }

    // MARK: comments

    /// Sends a comment. Returns false when it couldn't be sent (the composer keeps the text).
    func addComment(_ body: String) async -> Bool {
        let clean = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let d = detail else { return false }
        let local = TaskLocalComment(body: clean, sent: isDemo)
        localComments.append(local)
        guard !isDemo else { Haptics.success(); return true }
        do {
            _ = try await state.session.requireAPI().addComment(d.key.isEmpty ? d.id : d.key, body: clean)
            if let i = localComments.firstIndex(where: { $0.id == local.id }) { localComments[i].sent = true }
            Haptics.success()
            await load()
            return true
        } catch {
            localComments.removeAll { $0.id == local.id }
            Haptics.warning()
            // Kept until dismissed: an error that vanishes on a timer is easy to miss.
            state.toast = ToastMessage(text: String(localized: "Couldn't send your comment. \(state.message(for: error))"), isError: true)
            return false
        }
    }

    // MARK: time

    /// When this person's timer started on this task (nil when it isn't running here).
    var myTimerStart: Date? {
        #if DEBUG
        if isDemo { return demoTimerStart }
        #endif
        guard let d = detail else { return nil }
        if let t = d.timer, let ms = t.startedAt, t.userId != nil, t.userId == myId { return Date(ms: ms) }
        if let r = timers.running, r.taskId == d.id { return r.startedAt }
        return nil
    }

    /// Someone else's timer on this task ("Marco is tracking time").
    var otherTimerOwner: String? {
        guard let d = detail, let t = d.timer, t.startedAt != nil, t.userId != myId else { return nil }
        return d.people.first { $0.id == t.userId }?.name.split(separator: " ").first.map(String.init) ?? String(localized: "Someone")
    }

    /// Starts the timer here, or stops it and logs the time. The Live Activity follows
    /// `TimerStore.running`.
    func toggleTimer() {
        guard let d = detail, !timerBusy else { return }
        let running = myTimerStart != nil
        #if DEBUG
        if isDemo {
            if let start = demoTimerStart {
                let m = TimerStore.minutes(since: start)
                demoTimerStart = nil
                addDemoEntry(m)
                state.toast = ToastMessage(text: String(localized: "\(TimerStore.format(m)) logged"), icon: "clock")
            } else {
                demoTimerStart = .now
                Haptics.tap()
            }
            return
        }
        #endif
        timerBusy = true
        Task {
            defer { timerBusy = false }
            do {
                if running {
                    if let m = try await timers.stop() { state.toast = ToastMessage(text: String(localized: "\(TimerStore.format(m)) logged"), icon: "clock") }
                } else {
                    try await timers.start(taskId: d.id, key: d.key, title: d.title, board: d.board)
                    Haptics.tap()
                }
                await load()
            } catch {
                Haptics.warning()
                state.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }

    func logTime(_ text: String) {
        guard let d = detail else { return }
        let minutes = TimerStore.parse(text)
        guard minutes > 0 else {
            state.toast = ToastMessage(text: String(localized: "Enter a duration such as 45m or 1h 30m"), isError: true)
            return
        }
        if isDemo {
            addDemoEntry(minutes)
            state.toast = ToastMessage(text: String(localized: "\(TimerStore.format(minutes)) logged"), icon: "clock")
            return
        }
        Task {
            do {
                try await timers.log(minutes: minutes, taskId: d.id, key: d.key)
                state.toast = ToastMessage(text: String(localized: "\(TimerStore.format(minutes)) logged"), icon: "clock")
                await load()
            } catch {
                state.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }

    /// An empty or unreadable text clears the estimate.
    func setEstimate(_ text: String) {
        guard var d = detail else { return }
        let minutes = TimerStore.parse(text)
        let before = d
        d.estimateMinutes = minutes > 0 ? Double(minutes) : nil
        set(d)
        guard !isDemo else { return }
        Task {
            do {
                try await timers.setEstimate(minutes > 0 ? minutes : nil, taskId: d.id)
                await load()
            } catch {
                set(before)
                state.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }

    func remove(_ entry: TimerStore.Entry) {
        guard var d = detail else { return }
        let before = (entries, d)
        entries.removeAll { $0.id == entry.id }
        d.trackedMinutes = max(0, d.trackedMinutes - Double(entry.minutes))
        set(d)
        guard !isDemo else { return }
        Task {
            do {
                try await timers.remove(entry, taskId: d.id, key: d.key)
                await load()
            } catch {
                entries = before.0
                set(before.1)
                state.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }

    private func addDemoEntry(_ minutes: Int) {
        guard var d = detail else { return }
        entries.insert(TimerStore.Entry(id: UUID().uuidString, userId: myId ?? "", userName: state.home?.me.name ?? "You", minutes: minutes, at: .now, mine: true), at: 0)
        d.trackedMinutes += Double(minutes)
        set(d)
    }

    private static var demoEntries: [TimerStore.Entry] {
        [TimerStore.Entry(id: "te1", userId: "u_priya", userName: "Priya Shah", minutes: 45, at: .now.addingTimeInterval(-5_400), mine: true),
         TimerStore.Entry(id: "te2", userId: "u_marco", userName: "Marco Ruiz", minutes: 30, at: .now.addingTimeInterval(-90_000), mine: false)]
    }
}

/// A comment sent from this page, shown until the task's next read carries it.
struct TaskLocalComment: Identifiable, Equatable {
    let id = UUID()
    let body: String
    let at = Date()
    var sent: Bool
    /// Its row's identity, to scroll to it once sent.
    var focusID: String { "l-\(id.uuidString)" }
}
