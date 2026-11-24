import Foundation
import Observation
import TaskeniKit
import UniformTypeIdentifiers

/// The Mac's copy of the workspace's tasks, boards, comments and placements, and every edit the
/// task panel, the task page and the task menus make.
///
/// Reads come from the same Convex queries the web app subscribes to; each edit is shown at once,
/// then sent as field-level `sync:apply` operations (with a history line), as the web app's store
/// does (src/app-view/sync.js), through one serial queue. A failed write shows its error and
/// reads everything again. A read that started before a write is dropped and read again, so an
/// edit never flickers back. With `--demo-data` (Debug) edits stay on this Mac.
@MainActor
@Observable
final class TaskEngine {
    static let shared = TaskEngine()

    private(set) var tasks: [String: TaskDoc] = [:]
    private(set) var boards: [String: TaskBoardInfo] = [:]
    private(set) var series: [String: Doc] = [:]
    private(set) var comments: [String: [TaskComment]] = [:]
    private(set) var placements: [String: TaskPlacement] = [:]
    /// History lines written here that the task's next read doesn't carry yet.
    private(set) var localActivity: [String: [TaskActivityLine]] = [:]
    /// Files on their way up (or failed), by task id.
    private(set) var uploads: [String: [Upload]] = [:]
    private(set) var loadedAt: Date?
    private(set) var loadError: String?
    private(set) var pendingWrites = 0
    /// Bumped by every local change (stores and views watch it to know something changed).
    private(set) var revision = 0

    @ObservationIgnored private var keyIndex: [String: String] = [:]
    @ObservationIgnored private var rawLists: [Doc] = []
    @ObservationIgnored private var chain: Task<Void, Never>?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var writeGeneration = 0
    @ObservationIgnored private var refreshSoon: Task<Void, Never>?
    @ObservationIgnored private var uploadFiles: [String: URL] = [:]

    struct Upload: Identifiable, Equatable {
        let id: String
        let name: String
        var error: String?
    }

    private var app: AppState { AppState.shared }
    private var account: AccountStore { AccountStore.shared }

    var isDemo: Bool {
        #if DEBUG
        return app.isDemo
        #else
        return false
        #endif
    }

    var me: String? { meOverride ?? account.me?.id ?? app.home?.me.id }
    /// Tests act as a person without an account.
    @ObservationIgnored var meOverride: String?
    /// Tests give the engine an undo manager of their own (else the key window's).
    @ObservationIgnored var undoManagerOverride: UndoManager?
    /// True while Edit › Undo/Redo (or a toast's Undo) replays an edit: it isn't registered again.
    @ObservationIgnored private var replaying = false
    /// The last edit's toast (tests read it: signed out, the write's error replaces the app's).
    @ObservationIgnored private(set) var lastToast: ToastMessage?
    var wsId: String? { account.wsId }
    var today: String { app.today }

    // MARK: - lookups

    func task(_ ref: String) -> TaskDoc? {
        if let t = tasks[ref] { return t }
        if let id = keyIndex[ref] { return tasks[id] }
        return nil
    }

    func board(_ id: String) -> TaskBoardInfo? { boards[id] }

    func listName(_ listId: String) -> String? { rawLists.first { $0["id"]?.string == listId }?["name"]?.string }

    /// Boards a task can go to: the visible, unarchived ones, by name.
    var activeBoards: [TaskBoardInfo] {
        boards.values.filter { !$0.archived }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func subtasks(of id: String) -> [TaskDoc] {
        tasks.values.filter { $0.parentId == id && !$0.archived }.sorted { ($0.createdAt, $0.key) < ($1.createdAt, $1.key) }
    }

    func blockers(of t: TaskDoc) -> [TaskDoc] { t.blockedBy.compactMap { tasks[$0] }.filter { !$0.archived } }

    func blocking(_ t: TaskDoc) -> [TaskDoc] {
        tasks.values.filter { !$0.archived && $0.blockedBy.contains(t.id) }.sorted { $0.title < $1.title }
    }

    /// Tasks on the same board that could block this one.
    func blockerCandidates(for t: TaskDoc) -> [TaskDoc] {
        let blocking = Set(blocking(t).map(\.id))
        return tasks.values
            .filter { $0.boardId == t.boardId && !$0.archived && $0.id != t.id && !t.blockedBy.contains($0.id) && !blocking.contains($0.id) }
            .sorted { ($0.done ? 1 : 0, $0.title) < ($1.done ? 1 : 0, $1.title) }
    }

    func comments(of id: String) -> [TaskComment] { (comments[id] ?? []).sorted { $0.createdAt < $1.createdAt } }

    func placements(of id: String) -> [TaskPlacement] {
        placements.values.filter { $0.taskId == id && boards[$0.boardId].map { !$0.archived } == true }.sorted { $0.id < $1.id }
    }

    func seriesRule(_ t: TaskDoc) -> (rule: RecurrenceRule, paused: Bool)? {
        guard let sid = t.seriesId, let s = series[sid] else { return nil }
        return (RecurrenceRule(s["rule"] ?? .null, fallbackStart: t.dueDate ?? today), s["paused"]?.bool ?? false)
    }

    // MARK: - people

    func name(_ id: String) -> String {
        if let p = account.users[id] { return p.name }
        if id == me { return app.home?.me.name ?? String(localized: "You") }
        return String(localized: "Someone")
    }

    func firstName(_ id: String) -> String { name(id).split(separator: " ").first.map(String.init) ?? name(id) }

    func person(_ id: String) -> (name: String, color: String?, avatar: String?) {
        let p = account.users[id]
        return (p?.name ?? name(id), p?.color, p?.avatar)
    }

    /// Who can be assigned on a board: everyone on a workspace board, the members of a private one.
    func people(for board: TaskBoardInfo?) -> [String] {
        let ws = account.workspace?.memberIds ?? Array(account.users.keys)
        let pool = board?.visibility == "private" ? (board?.memberIds ?? ws) : ws
        return pool.filter { account.users[$0]?.deleted != true }
            .sorted { name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending }
    }

    var myRole: String? { me.flatMap { account.workspace?.roles?[$0] } }

    /// "Also show on…" is part of Pro and Business, and not for guests.
    var canPlace: Bool {
        if isDemo { return true }
        let plan = account.workspace?.plan ?? app.home?.workspace.plan ?? "free"
        return ["pro", "business"].contains(plan) && myRole != "guest"
    }

    // MARK: - reading

    /// Starts reading the workspace in the background if it hasn't been read yet.
    func warmUp() {
        guard loadedAt == nil, reading == nil else { return }
        Task { await self.refresh() }
    }

    /// Reads the workspace unless a read finished in the last few seconds.
    func ensureLoaded(maxAge: TimeInterval = 8) async {
        if let at = loadedAt, Date().timeIntervalSince(at) < maxAge { return }
        await refresh()
    }

    /// Reads the workspace's boards, tasks, comments and placements again. Reads asked for while
    /// one runs wait for it.
    func refresh() async {
        if let reading { await reading.value; return }
        let job = Task { await self.read() }
        reading = job
        await job.value
        reading = nil
    }

    private func read() async {
        #if DEBUG
        if isDemo {
            if loadedAt == nil { loadDemo() }
            loadedAt = .now
            return
        }
        #endif
        guard let client = app.session.convex() else { loadError = ConvexClient.Failure.signedOut.errorDescription; return }
        if account.me == nil || account.wsId == nil { await account.load() }
        guard let wsId = account.wsId else { return }
        let started = writeGeneration
        let args: [String: JSONValue] = ["wsId": .string(wsId)]
        do {
            async let coreQ = client.query("app:workspaceCore", args)
            async let tasksQ = client.query("app:workspaceTasks", args)
            async let commentsQ = client.query("app:workspaceComments", args)
            async let placedQ = try? client.query("app:workspacePlacements", args)
            let (core, all, notes, placed) = try await (coreQ, tasksQ, commentsQ, placedQ)
            // A write made while this read ran: its result may not include it. Read again shortly.
            guard started == writeGeneration, pendingWrites == 0 else { scheduleRefresh(); return }
            apply(core: core, tasks: all, comments: notes, placements: placed ?? .array([]))
            loadError = nil
            loadedAt = .now
        } catch {
            loadError = errorText(error)
        }
    }

    func apply(core: JSONValue, tasks all: JSONValue, comments notes: JSONValue, placements placed: JSONValue) {
        rawLists = core["lists"].array.map(\.object)
        var b: [String: TaskBoardInfo] = [:]
        for d in core["boards"].array.map(\.object) {
            let info = TaskBoardInfo(board: d, lists: rawLists)
            b[info.id] = info
        }
        boards = b
        series = Dictionary(core["series"].array.compactMap { d in d["id"].string.map { ($0, d.object) } }, uniquingKeysWith: { a, _ in a })
        var t: [String: TaskDoc] = [:]
        var keys: [String: String] = [:]
        for d in all.array {
            let doc = TaskDoc(d.object)
            guard !doc.id.isEmpty else { continue }
            t[doc.id] = doc
            if !doc.key.isEmpty { keys[doc.key] = doc.id }
        }
        tasks = t
        keyIndex = keys
        var c: [String: [TaskComment]] = [:]
        for d in notes.array {
            let cm = TaskComment(d)
            c[cm.taskId, default: []].append(cm)
        }
        comments = c
        placements = Dictionary(placed.array.compactMap { TaskPlacement($0.object) }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        localActivity = [:]
        revision += 1
    }

    /// Reads again in a moment (after a burst of edits).
    func scheduleRefresh(after seconds: Double = 1.5) {
        refreshSoon?.cancel()
        refreshSoon = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            await self.refresh()
        }
    }

    // MARK: - writing

    /// Shows a change to a task at once and queues its write (and a history line).
    ///
    /// With `undo` (the edit's menu name, "Change Priority"), the edit goes on the window's undo
    /// stack: Undo puts the changed fields back as they were (with `undoAct`, else `act`, as its
    /// history line), Redo applies them again. A toast's Undo button does the same as ⌘Z.
    func put(_ id: String, _ fields: Doc, act: String? = nil, extra: [JSONValue] = [], toast: ToastMessage? = nil,
             undo: String? = nil, undoAct: String? = nil) {
        guard var t = tasks[id] else { return }
        let before = Dictionary(uniqueKeysWithValues: fields.keys.map { ($0, t.raw[$0] ?? .null) })
        for (k, v) in fields { t.raw[k] = v }
        t.raw["updatedAt"] = .number(Date().ms)
        Motion.perform { tasks[id] = t }
        var ops: [JSONValue] = [ConvexClient.op("tasks", id, fields)]
        if let act { ops.append(activityOp(id, act)) }
        var toast = toast
        if let undo {
            if toast?.undo != nil {
                // The toast puts its Undo on the window's undo stack (ToastOverlay), and its Undo
                // button takes it off again.
                toast?.undoName = undo
                toast?.undo = { [weak self] in self?.replay { self?.put(id, before, act: undoAct ?? act) } }
            } else {
                undoable(undo, undo: { [weak self] in
                    self?.put(id, before, act: undoAct ?? act)
                }, redo: { [weak self] in
                    self?.put(id, fields, act: act)
                })
            }
        }
        send(ops + extra, board: t.boardId, toast: toast)
    }

    // MARK: - undo

    /// Puts an edit that shows no Undo toast on the window's undo stack (Edit › Undo “name”),
    /// unless it's being replayed. The closures run as a replay, so they don't register again;
    /// Redo is registered by `MacUndo` when the undo runs. (An edit whose toast has Undo sets the
    /// toast's `undoName` instead: the toast registers it.)
    @discardableResult
    func undoable(_ name: String, undo: @escaping @MainActor () -> Void, redo: @escaping @MainActor () -> Void) -> MacUndo.Token? {
        guard !replaying else { return nil }
        return MacUndo.register(name, undo: { [weak self] in self?.replay(undo) },
                                redo: { [weak self] in self?.replay(redo) },
                                in: undoManagerOverride ?? MacUndo.manager)
    }

    /// Several edits as one Undo step ("Add 3 Subtasks").
    func undoGroup(_ name: String, _ body: () -> Void) {
        MacUndo.group(name, in: undoManagerOverride ?? MacUndo.manager, body)
    }

    private func replay(_ body: () -> Void) {
        let was = replaying
        replaying = true
        body()
        replaying = was
    }

    /// A task just created here: Undo takes it away again (to Trash), Redo brings it back.
    @discardableResult
    func undoableCreate(_ name: String, id: String, board: String) -> MacUndo.Token? {
        var removed: TaskDoc?
        return undoable(name, undo: { [weak self] in
            guard let self, let doc = self.tasks[id] else { return }
            removed = doc
            Motion.perform { self.tasks[id] = nil }
            self.send([ConvexClient.deleteOp("tasks", id)], board: board)
        }, redo: { [weak self] in
            guard let self, let doc = removed else { return }
            Motion.perform { self.tasks[id] = doc }
            self.send([ConvexClient.op("tasks", id, doc.syncFields)], board: board)
        })
    }

    func activityOp(_ taskId: String, _ text: String) -> JSONValue {
        let line = TaskActivityLine(id: AccountStore.uid("a"), who: me.map(name) ?? String(localized: "You"), text: text, at: Date().ms)
        localActivity[taskId, default: []].append(line)
        return ConvexClient.op("activity", line.id, ["taskId": .string(taskId), "text": .string(text)])
    }

    func notifyOp(_ userId: String, kind: String, taskId: String, text: String) -> JSONValue {
        ConvexClient.op("notifications", AccountStore.uid("n"), ["userId": .string(userId), "kind": .string(kind), "taskId": .string(taskId), "text": .string(text), "read": false])
    }

    /// Queues operations after the ones already on their way.
    func send(_ ops: [JSONValue], board: String?, toast: ToastMessage? = nil) {
        revision += 1
        writeGeneration += 1
        if let toast {
            app.toast = toast
            lastToast = toast
        }
        guard !isDemo, !ops.isEmpty else { return }
        guard let client = app.session.convex() else {
            app.toast = ToastMessage(text: String(localized: "You're signed out. Sign in again to make changes."), isError: true)
            return
        }
        pendingWrites += 1
        let previous = chain
        chain = Task {
            await previous?.value
            defer { self.pendingWrites -= 1 }
            do {
                try await client.apply(ops)
                if self.pendingWrites == 1 {
                    self.writeGeneration += 1
                    self.scheduleRefresh(after: 0.8)
                    if let board { NotificationCenter.default.post(name: .taskeniBoardChanged, object: board) }
                    Task { await self.app.refreshHome() }
                }
            } catch {
                Haptics.warning()
                self.app.toast = ToastMessage(text: String(localized: "Couldn't save that change. \(errorText(error))"), isError: true)
                self.writeGeneration += 1
                self.scheduleRefresh(after: 0.2)
            }
        }
    }

    private func setComments(_ taskId: String, _ change: (inout [TaskComment]) -> Void) {
        var list = comments[taskId] ?? []
        change(&list)
        Motion.perform { comments[taskId] = list }
    }

    // MARK: - properties

    func setTitle(_ t: TaskDoc, _ title: String) {
        let v = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty, v != t.title else { return }
        put(t.id, ["title": .string(v)], act: "renamed this task", undo: String(localized: "Rename Task"))
    }

    func setDescription(_ t: TaskDoc, _ text: String) {
        guard text != t.description else { return }
        put(t.id, ["description": .string(text)], act: "updated the description", undo: String(localized: "Change Description"))
    }

    func setPriority(_ t: TaskDoc, _ p: String) {
        guard p != t.priority else { return }
        Haptics.select()
        put(t.id, ["priority": .string(p)], act: "set the priority to " + Palette.priority(p).label,
            undo: String(localized: "Change Priority"), undoAct: "set the priority to " + Palette.priority(t.priority).label)
    }

    func setDue(_ t: TaskDoc, day: String?, time: String?) {
        guard day != t.dueDate || time != t.dueTime else { return }
        var f: Doc = ["dueDate": .from(day), "dueTime": .from(day == nil ? nil : time)]
        // A reminder needs a due date.
        if day == nil, t.reminder != "none" { f["reminder"] = "none"; f["remindedFor"] = .null }
        if day != t.dueDate { f["remindedFor"] = .null }
        func act(_ day: String?, _ time: String?) -> String {
            day.map { "set the due date to " + DueText.short($0) + (time.flatMap(DueText.time).map { " at \($0)" } ?? "") } ?? "removed the due date"
        }
        put(t.id, f, act: act(day, time), undo: String(localized: "Change Due Date"), undoAct: act(t.dueDate, t.dueTime))
    }

    func setStart(_ t: TaskDoc, _ day: String?) {
        if let day, let due = t.dueDate, day > due {
            app.toast = ToastMessage(text: String(localized: "The start date is after the due date. Pick one on or before \(DueText.short(due))."), isError: true)
            return
        }
        func act(_ day: String?) -> String { day.map { "set the start date to " + DueText.short($0) } ?? "removed the start date" }
        put(t.id, ["startDate": .from(day)], act: act(day), undo: String(localized: "Change Start Date"), undoAct: act(t.startDate))
    }

    func setAssignees(_ t: TaskDoc, _ ids: [String]) {
        guard ids != t.assigneeIds else { return }
        let added = ids.filter { !t.assigneeIds.contains($0) }
        var followers = t.followers
        for id in ids where !followers.contains(id) { followers.append(id) }
        let notes = added.filter { $0 != me }.map { notifyOp($0, kind: "assigned", taskId: t.id, text: "assigned you to") }
        put(t.id, ["assigneeIds": .array(ids.map(JSONValue.string)), "followers": .array(followers.map(JSONValue.string))],
            act: "changed the assignees", extra: notes, undo: String(localized: "Change Assignees"))
    }

    func toggleAssignee(_ t: TaskDoc, _ id: String) {
        setAssignees(t, t.assigneeIds.contains(id) ? t.assigneeIds.filter { $0 != id } : t.assigneeIds + [id])
    }

    /// A: assign to me, or unassign me.
    func assignToMe(_ t: TaskDoc) {
        guard let me else { return }
        let mine = t.assigneeIds.contains(me)
        var followers = t.followers
        if !mine, !followers.contains(me) { followers.append(me) }
        put(t.id, ["assigneeIds": .array((mine ? t.assigneeIds.filter { $0 != me } : t.assigneeIds + [me]).map(JSONValue.string)),
                   "followers": .array(followers.map(JSONValue.string))],
            act: mine ? "unassigned themselves" : "assigned this to themselves",
            toast: ToastMessage(text: mine ? String(localized: "Unassigned you") : String(localized: "Assigned to you"), icon: "user"),
            undo: mine ? String(localized: "Unassign Me") : String(localized: "Assign to Me"),
            undoAct: mine ? "assigned this to themselves" : "unassigned themselves")
    }

    func toggleLabel(_ t: TaskDoc, _ labelId: String) {
        let ids = t.labelIds.contains(labelId) ? t.labelIds.filter { $0 != labelId } : t.labelIds + [labelId]
        put(t.id, ["labelIds": .array(ids.map(JSONValue.string))], act: "changed the labels", undo: String(localized: "Change Labels"))
    }

    /// A new label on the task's board (in the first colour the board isn't using), on this task.
    func createLabel(_ t: TaskDoc, name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, var b = boards[t.boardId] else { return }
        if let problem = BoardAdmin.labelProblem(clean, others: b.labels.map(\.name)) {
            app.toast = ToastMessage(text: problem, isError: true)
            return
        }
        let label = LabelTag(id: AccountStore.uid("lb"), name: clean, tone: BoardAdmin.nextTone(after: b.labels.map(\.tone)))
        b.labels.append(label)
        let json: JSONValue = .array(b.labels.map { ["id": .string($0.id), "name": .string($0.name), "tone": .string($0.tone)] })
        b.raw["labels"] = json
        boards[b.id] = b
        guard var task = tasks[t.id] else { return }
        task.labelIds.append(label.id)
        tasks[t.id] = task
        send([ConvexClient.op("boards", b.id, ["labels": json]),
              ConvexClient.op("tasks", t.id, ["labelIds": .array(task.labelIds.map(JSONValue.string))]),
              activityOp(t.id, "changed the labels")], board: b.id,
             toast: ToastMessage(text: String(localized: "Label “\(clean)” added to \(b.name)"), icon: "tag"))
    }

    /// Moves the task to a list on its board, completing or reopening it at the completion list.
    func move(_ t: TaskDoc, toList listId: String) {
        guard listId != t.listId, let b = boards[t.boardId], let to = b.lists.first(where: { $0.id == listId }) else { return }
        let from = b.lists.first { $0.id == t.listId }
        Haptics.select()
        let order = Double(tasks.values.filter { $0.listId == listId && !$0.archived }.count)
        var f: Doc = ["listId": .string(listId), "order": .number(order)]
        var act = "moved this from \(from?.name ?? "another list") to \(to.name)"
        var note = String(localized: "Moved to \(to.name)")
        if b.completionListId == listId, !t.done {
            f["done"] = true
            f["completedAt"] = .number(Date().ms)
            act = "completed this task by moving it to \(to.name)"
            note = String(localized: "Completed: \(to.name) is this board’s completion list")
        } else if b.completionListId == t.listId, t.done {
            f["done"] = false
            f["completedAt"] = .null
            act = "reopened this task by moving it to \(to.name)"
            note = String(localized: "Reopened: moved out of \(from?.name ?? "the completion list")")
        }
        let before = t
        put(t.id, f, act: act, toast: ToastMessage(text: note, icon: "columns-3", undoTitle: String(localized: "Undo"), undo: { [weak self] in
            self?.put(before.id, ["listId": .string(before.listId), "order": .number(before.order), "done": .bool(before.done),
                                  "completedAt": before.raw["completedAt"] ?? .null], act: "moved this back to \(from?.name ?? "its list")")
        }), undo: String(localized: "Move"), undoAct: "moved this back to \(from?.name ?? "its list")")
    }

    /// Done or reopened; done moves it to the board's completion list (and its cards elsewhere).
    func setDone(_ t: TaskDoc, _ done: Bool) {
        guard done != t.done else { return }
        var f: Doc = ["done": .bool(done), "completedAt": done ? .number(Date().ms) : .null]
        var extra: [JSONValue] = []
        var text = done ? String(localized: "Completed \(t.key)") : String(localized: "Reopened \(t.key)")
        if done, let b = boards[t.boardId], let c = b.completionListId, c != t.listId, let to = b.lists.first(where: { $0.id == c }) {
            f["listId"] = .string(c)
            f["order"] = .number(Double(tasks.values.filter { $0.listId == c }.count))
            extra.append(activityOp(t.id, "moved this to \(to.name)"))
            text = String(localized: "Completed and moved to \(to.name)")
        }
        if done {
            for p in placements(of: t.id) {
                guard let pb = boards[p.boardId], let c = pb.completionListId, c != p.listId else { continue }
                var moved = p
                moved.listId = c
                placements[p.id] = moved
                extra.append(ConvexClient.op("placements", p.id, ["listId": .string(c)]))
            }
        }
        let before = t
        var toast = ToastMessage(text: text, icon: done ? "circle-check" : "rotate-ccw")
        if done {
            toast.undoTitle = String(localized: "Undo")
            toast.undo = { [weak self] in
                let back: Doc = ["done": false, "completedAt": .null, "listId": .string(before.listId), "order": .number(before.order)]
                self?.put(before.id, back, act: "reopened this task")
            }
        }
        put(t.id, f, act: done ? "marked this complete" : "reopened this task", extra: extra, toast: toast,
            undo: done ? String(localized: "Mark as Done") : String(localized: "Mark as Not Done"),
            undoAct: done ? "reopened this task" : "marked this complete")
    }

    func setReminder(_ t: TaskDoc, _ value: String) {
        guard value != t.reminder else { return }
        let labels = ["none": "removed the reminder", "0": "set a reminder on the due date", "1": "set a reminder 1 day before",
                      "2": "set a reminder 2 days before", "7": "set a reminder 1 week before"]
        put(t.id, ["reminder": .string(value), "remindedFor": .null], act: labels[value] ?? "set a reminder",
            undo: String(localized: "Change Reminder"), undoAct: labels[t.reminder] ?? "set a reminder")
    }

    func setCustom(_ t: TaskDoc, field: TaskBoardInfo.Field, _ value: JSONValue) {
        var c = t.custom
        if c[field.id] == value { return }
        c[field.id] = value
        let empty = value.isNull || value == .string("")
        put(t.id, ["custom": .object(c)], act: "set \(field.name)" + (empty ? " to empty" : ""), undo: String(localized: "Change \(field.name)"))
    }

    func toggleFollow(_ t: TaskDoc) {
        guard let me else { return }
        let on = t.followers.contains(me)
        put(t.id, ["followers": .array((on ? t.followers.filter { $0 != me } : t.followers + [me]).map(JSONValue.string))],
            toast: ToastMessage(text: on ? String(localized: "You won't get updates about \(t.key)") : String(localized: "You'll get updates about \(t.key)"),
                                icon: on ? "bell-off" : "bell"),
            undo: on ? String(localized: "Unfollow") : String(localized: "Follow"))
    }

    // MARK: - checklists

    private func editChecklists(_ t: TaskDoc, act: String? = nil, toast: ToastMessage? = nil, undo: String? = nil, _ change: (inout [TaskChecklist]) -> Void) {
        guard let current = tasks[t.id] else { return }
        var lists = current.checklists
        change(&lists)
        put(t.id, ["checklists": .array(lists.map(\.json))], act: act, toast: toast, undo: undo)
    }

    @discardableResult
    func addChecklist(_ t: TaskDoc, title: String? = nil) -> String {
        let id = AccountStore.uid("cl")
        let name = title ?? "Checklist \(t.checklists.count + 1)"
        editChecklists(t, act: "added a checklist", undo: String(localized: "Add Checklist")) { $0.append(TaskChecklist(id: id, title: name, items: [])) }
        return id
    }

    func renameChecklist(_ t: TaskDoc, _ id: String, to title: String) {
        let v = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        editChecklists(t, undo: String(localized: "Rename Checklist")) { lists in if let i = lists.firstIndex(where: { $0.id == id }) { lists[i].title = v } }
    }

    func deleteChecklist(_ t: TaskDoc, _ id: String) {
        guard let c = t.checklists.first(where: { $0.id == id }) else { return }
        let before = t.checklists
        editChecklists(t, act: "deleted the checklist \(c.title)",
                       toast: ToastMessage(text: String(localized: "Checklist deleted"), icon: "trash", undoTitle: String(localized: "Undo"), undo: { [weak self] in
                           guard let self, let now = self.tasks[t.id] else { return }
                           self.editChecklists(now) { $0 = before }
                       }), undo: String(localized: "Delete Checklist")) { $0.removeAll { $0.id == id } }
    }

    func addItem(_ t: TaskDoc, to checklistId: String?, text: String) {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        let item = TaskChecklist.Item(id: AccountStore.uid("ci"), text: v, done: false)
        editChecklists(t, undo: String(localized: "Add Item")) { lists in
            if let checklistId, let i = lists.firstIndex(where: { $0.id == checklistId }) { lists[i].items.append(item) }
            else if lists.isEmpty { lists.append(TaskChecklist(id: AccountStore.uid("cl"), title: "Checklist", items: [item])) }
            else { lists[0].items.append(item) }
        }
    }

    func toggleItem(_ t: TaskDoc, _ item: TaskChecklist.Item) {
        Haptics.select()
        editChecklists(t, act: (item.done ? "unchecked" : "checked") + " \"\(item.text)\"",
                       undo: item.done ? String(localized: "Uncheck Item") : String(localized: "Check Item")) { lists in
            for ci in lists.indices { if let ii = lists[ci].items.firstIndex(where: { $0.id == item.id }) { lists[ci].items[ii].done.toggle() } }
        }
    }

    func editItem(_ t: TaskDoc, _ item: TaskChecklist.Item, text: String) {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty, v != item.text else { return }
        editChecklists(t, undo: String(localized: "Edit Item")) { lists in
            for ci in lists.indices { if let ii = lists[ci].items.firstIndex(where: { $0.id == item.id }) { lists[ci].items[ii].text = v } }
        }
    }

    func deleteItem(_ t: TaskDoc, _ item: TaskChecklist.Item) {
        let before = t.checklists
        editChecklists(t, toast: ToastMessage(text: String(localized: "Item deleted"), icon: "trash", undoTitle: String(localized: "Undo"), undo: { [weak self] in
            guard let self, let now = self.tasks[t.id] else { return }
            self.editChecklists(now) { $0 = before }
        }), undo: String(localized: "Delete Item")) { lists in for ci in lists.indices { lists[ci].items.removeAll { $0.id == item.id } } }
    }

    /// Moves an item up (-1) or down (+1) in its checklist, or to an index.
    func moveItem(_ t: TaskDoc, _ item: TaskChecklist.Item, by delta: Int) {
        editChecklists(t, undo: String(localized: "Move Item")) { lists in
            for ci in lists.indices {
                guard let i = lists[ci].items.firstIndex(where: { $0.id == item.id }) else { continue }
                let j = i + delta
                guard lists[ci].items.indices.contains(j) else { return }
                lists[ci].items.swapAt(i, j)
            }
        }
    }

    func moveItems(_ t: TaskDoc, checklist: String, from: IndexSet, to: Int) {
        editChecklists(t, undo: String(localized: "Move Item")) { lists in
            if let ci = lists.firstIndex(where: { $0.id == checklist }) { lists[ci].items.move(fromOffsets: from, toOffset: to) }
        }
    }

    // MARK: - subtasks and dependencies

    /// A new task on the same board and list, under this one.
    func addSubtask(_ t: TaskDoc, title: String) {
        let v = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        let id = create(board: t.boardId, list: t.listId, title: v, extra: ["parentId": .string(t.id)], act: "created this task")
        undoableCreate(String(localized: "Add Subtask"), id: id, board: t.boardId)
        send([activityOp(t.id, "added subtask \"\(v)\"")], board: t.boardId)
    }

    /// Creates a task (shown at once; the server gives it its key). Returns its id.
    @discardableResult
    func create(board: String, list: String, title: String, extra: Doc = [:], act: String) -> String {
        let id = AccountStore.uid("t")
        let now = Date().ms
        var f: Doc = [
            "boardId": .string(board), "listId": .string(list), "order": .number(Double(tasks.values.filter { $0.listId == list }.count)),
            "title": .string(title), "description": "", "assigneeIds": [], "priority": "none", "labelIds": [],
            "startDate": .null, "dueDate": .null, "dueTime": .null, "done": false, "completedAt": .null, "checklists": [], "attachments": [],
            "coverAttachmentId": .null, "seriesId": .null, "occurrenceDate": .null, "followers": .array(me.map { [.string($0)] } ?? []), "archived": false,
        ]
        for (k, v) in extra { f[k] = v }
        var local = f
        local["id"] = .string(id)
        local["key"] = ""
        local["createdAt"] = .number(now)
        local["createdBy"] = .from(me)
        local["updatedAt"] = .number(now)
        Motion.perform { tasks[id] = TaskDoc(local) }
        send([ConvexClient.op("tasks", id, f), activityOp(id, act)], board: board)
        return id
    }

    func addBlocker(_ t: TaskDoc, _ other: TaskDoc) {
        put(t.id, ["blockedBy": .array((t.blockedBy + [other.id]).map(JSONValue.string))], act: "marked this blocked by " + (other.parentId == nil ? other.key : "\"\(other.title)\""),
            undo: String(localized: "Add Blocker"))
    }

    func removeBlocker(_ t: TaskDoc, _ other: TaskDoc) {
        put(t.id, ["blockedBy": .array(t.blockedBy.filter { $0 != other.id }.map(JSONValue.string))], act: "removed blocker " + (other.parentId == nil ? other.key : "\"\(other.title)\""),
            undo: String(localized: "Remove Blocker"))
    }

    // MARK: - repeats

    /// Makes the task recurring (a new series from it), or changes its series' schedule.
    func saveSeries(_ t: TaskDoc, rule: RecurrenceRule) {
        if let sid = t.seriesId, var s = series[sid] {
            s["rule"] = rule.json
            s["ended"] = false
            series[sid] = s
            send([ConvexClient.op("series", sid, ["rule": rule.json, "ended": false]),
                  activityOp(t.id, "changed the recurring schedule for this and future occurrences")], board: t.boardId,
                 toast: ToastMessage(text: String(localized: "Schedule updated"), icon: "repeat"))
            revision += 1
            return
        }
        let sid = AccountStore.uid("s")
        let occurrence = t.dueDate ?? rule.startDate
        let template: JSONValue = [
            "title": .string(t.title), "description": .string(t.description), "assigneeIds": .array(t.assigneeIds.map(JSONValue.string)),
            "labelIds": .array(t.labelIds.map(JSONValue.string)), "priority": .string(t.priority),
            "checklists": .array(t.checklists.map { c in ["title": .string(c.title), "items": .array(c.items.map { ["text": .string($0.text)] })] }),
        ]
        let f: Doc = ["boardId": .string(t.boardId), "listId": .string(t.listId), "rule": rule.json, "template": template, "paused": false, "ended": false,
                      "skipped": [], "generated": .object([occurrence: .string(t.id)])]
        series[sid] = f.merging(["id": .string(sid)]) { a, _ in a }
        var tf: Doc = ["seriesId": .string(sid), "occurrenceDate": .string(occurrence)]
        if t.dueDate == nil { tf["dueDate"] = .string(rule.startDate) }
        guard var task = tasks[t.id] else { return }
        for (k, v) in tf { task.raw[k] = v }
        tasks[t.id] = task
        send([ConvexClient.op("series", sid, f), ConvexClient.op("tasks", t.id, tf), activityOp(t.id, "made this task recurring")], board: t.boardId,
             toast: ToastMessage(text: String(localized: "Recurring schedule added"), icon: "repeat"))
    }

    func detachSeries(_ t: TaskDoc) {
        put(t.id, ["seriesId": .null, "occurrenceDate": .null], act: "stopped this task repeating",
            toast: ToastMessage(text: String(localized: "This task no longer repeats"), icon: "repeat"))
    }

    func setSeriesPaused(_ t: TaskDoc, _ paused: Bool) {
        guard let sid = t.seriesId, var s = series[sid] else { return }
        s["paused"] = .bool(paused)
        series[sid] = s
        send([ConvexClient.op("series", sid, ["paused": .bool(paused)])], board: t.boardId,
             toast: ToastMessage(text: paused ? String(localized: "Series paused") : String(localized: "Series resumed"), icon: "repeat"))
    }

    /// Skips the next occurrence after today (removing its task if it was already made).
    func skipNext(_ t: TaskDoc) {
        guard let sid = t.seriesId, var s = series[sid], let (rule, _) = seriesRule(t) else { return }
        let skipped = (s["skipped"]?.array ?? []).compactMap(\.string)
        guard let next = rule.occurrences(max: 400).first(where: { $0 > today && !skipped.contains($0) }) else {
            app.toast = ToastMessage(text: String(localized: "Nothing left to skip"), icon: "repeat")
            return
        }
        var ops: [JSONValue] = []
        var generated = s["generated"]?.object ?? [:]
        if let made = generated[next]?.string, made != t.id, tasks[made] != nil {
            tasks[made] = nil
            ops.append(ConvexClient.deleteOp("tasks", made))
            generated[next] = nil
        }
        s["skipped"] = .array((skipped + [next]).map(JSONValue.string))
        s["generated"] = .object(generated)
        series[sid] = s
        ops.insert(ConvexClient.op("series", sid, ["skipped": s["skipped"]!, "generated": .object(generated)]), at: 0)
        send(ops, board: t.boardId, toast: ToastMessage(text: String(localized: "Skipped \(DueText.short(next))"), icon: "repeat"))
    }

    func endSeries(_ t: TaskDoc) {
        guard let sid = t.seriesId, var s = series[sid] else { return }
        s["ended"] = true
        series[sid] = s
        send([ConvexClient.op("series", sid, ["ended": true])], board: t.boardId, toast: ToastMessage(text: String(localized: "Series ended"), icon: "repeat"))
    }

    // MARK: - time

    func startTimer(_ t: TaskDoc) {
        guard let me else { return }
        var ops: [JSONValue] = []
        // One timer per person: another one running stops and logs its time.
        for other in tasks.values where other.id != t.id && other.timer?.userId == me {
            let minutes = Self.minutes(since: other.timer!.startedAt)
            var o = other
            o.timeLogs = other.timeLogs + [TimeLog(id: AccountStore.uid("tl"), userId: me, minutes: minutes, at: Date().ms)]
            o.raw["timer"] = .null
            tasks[o.id] = o
            ops.append(ConvexClient.op("tasks", o.id, ["timer": .null, "timeLogs": o.raw["timeLogs"]!]))
            ops.append(activityOp(o.id, "logged " + TimerStore.format(minutes)))
        }
        let timer: JSONValue = ["userId": .string(me), "startedAt": .number(Date().ms)]
        guard var task = tasks[t.id] else { return }
        task.raw["timer"] = timer
        tasks[t.id] = task
        ops.insert(ConvexClient.op("tasks", t.id, ["timer": timer]), at: 0)
        send(ops, board: t.boardId, toast: ToastMessage(text: String(localized: "Timer started on \(t.key)"), icon: "timer"))
        followTimer()
    }

    func stopTimer(_ t: TaskDoc) {
        guard let me, let run = t.timer, run.userId == me else { return }
        let minutes = Self.minutes(since: run.startedAt)
        let logs = t.timeLogs + [TimeLog(id: AccountStore.uid("tl"), userId: me, minutes: minutes, at: Date().ms)]
        put(t.id, ["timer": .null, "timeLogs": .array(logs.map(\.json))], act: "logged " + TimerStore.format(minutes),
            toast: ToastMessage(text: String(localized: "\(TimerStore.format(minutes)) logged"), icon: "clock"))
        followTimer()
    }

    /// The menu bar's timer follows.
    private func followTimer() {
        guard !isDemo else { return }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            await TimerStore.shared.refresh()
        }
    }

    func logTime(_ t: TaskDoc, minutes: Int) {
        guard let me, minutes > 0 else { return }
        let logs = t.timeLogs + [TimeLog(id: AccountStore.uid("tl"), userId: me, minutes: minutes, at: Date().ms)]
        put(t.id, ["timeLogs": .array(logs.map(\.json))], act: "logged " + TimerStore.format(minutes),
            toast: ToastMessage(text: String(localized: "\(TimerStore.format(minutes)) logged"), icon: "clock"),
            undo: String(localized: "Log Time"), undoAct: "removed a time entry")
    }

    func removeLog(_ t: TaskDoc, _ log: TimeLog) {
        let before = t.timeLogs
        put(t.id, ["timeLogs": .array(t.timeLogs.filter { $0.id != log.id }.map(\.json))], act: "removed a time entry",
            toast: ToastMessage(text: String(localized: "Time entry removed"), icon: "trash", undoTitle: String(localized: "Undo"), undo: { [weak self] in
                self?.put(t.id, ["timeLogs": .array(before.map(\.json))])
            }), undo: String(localized: "Remove Time Entry"), undoAct: "restored a time entry")
    }

    func toggleBillable(_ t: TaskDoc, _ log: TimeLog) {
        let logs = t.timeLogs.map { l -> TimeLog in var n = l; if l.id == log.id { n.billable.toggle() }; return n }
        put(t.id, ["timeLogs": .array(logs.map(\.json))], act: (log.billable ? "marked " : "marked ") + TimerStore.format(log.minutes) + (log.billable ? " not billable" : " billable"),
            undo: String(localized: "Change Billable"))
    }

    func setEstimate(_ t: TaskDoc, minutes: Int?) {
        let m = minutes.flatMap { $0 > 0 ? $0 : nil }
        guard m != t.estimate else { return }
        put(t.id, ["estimate": m.map { .number(Double($0)) } ?? .null], act: m.map { "estimated " + TimerStore.format($0) } ?? "cleared the estimate",
            undo: String(localized: "Change Estimate"))
    }

    static func minutes(since ms: Double) -> Int { max(1, Int(((Date().ms - ms) / 60_000).rounded())) }

    // MARK: - comments

    /// Posts a comment as me: I follow the task; the people mentioned and the followers hear.
    func addComment(_ t: TaskDoc, body: String, pin: TaskComment.Pin? = nil) {
        let clean = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let me else { return }
        let c = TaskComment(id: AccountStore.uid("c"), taskId: t.id, authorId: me, body: clean, createdAt: Date().ms, pin: pin, pending: !isDemo)
        setComments(t.id) { $0.append(c) }
        var f: Doc = ["taskId": .string(t.id), "body": .string(clean), "reactions": [:]]
        if let pin { f["pin"] = pin.json }
        var ops: [JSONValue] = [ConvexClient.op("comments", c.id, f)]
        var followers = t.followers
        if !followers.contains(me) {
            followers.append(me)
            ops.append(ConvexClient.op("tasks", t.id, ["followers": .array(followers.map(JSONValue.string))]))
            if var task = tasks[t.id] { task.followers = followers; tasks[t.id] = task }
        }
        let people = people(for: boards[t.boardId]).map { (id: $0, name: name($0)) }
        let mentioned = Mentions.mentioned(in: clean, people: people)
        for id in mentioned where id != me { ops.append(notifyOp(id, kind: "mention", taskId: t.id, text: "mentioned you on")) }
        for id in followers where id != me && !mentioned.contains(id) {
            ops.append(notifyOp(id, kind: "comment", taskId: t.id, text: pin == nil ? "commented on" : "left feedback on"))
        }
        Haptics.success()
        send(ops, board: t.boardId, toast: ToastMessage(text: pin.map { String(localized: "Pin \($0.n) posted") } ?? String(localized: "Comment posted"), icon: "message-square"))
    }

    func editComment(_ c: TaskComment, body: String) {
        let v = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty, v != c.body else { return }
        setComments(c.taskId) { list in if let i = list.firstIndex(where: { $0.id == c.id }) { list[i].body = v; list[i].editedAt = Date().ms } }
        send([ConvexClient.op("comments", c.id, ["body": .string(v)])], board: tasks[c.taskId]?.boardId)
    }

    func deleteComment(_ c: TaskComment) {
        setComments(c.taskId) { $0.removeAll { $0.id == c.id } }
        send([ConvexClient.deleteOp("comments", c.id)], board: tasks[c.taskId]?.boardId, toast: ToastMessage(text: String(localized: "Comment deleted"), icon: "trash"))
    }

    func toggleReaction(_ c: TaskComment, _ key: String) {
        guard let me else { return }
        var r = c.reactions
        var list = (r[key] ?? []).filter { $0 != me }
        if !(c.reactions[key] ?? []).contains(me) { list.append(me) }
        r[key] = list
        var next = c
        next.reactions = r
        setComments(c.taskId) { all in if let i = all.firstIndex(where: { $0.id == c.id }) { all[i].reactions = r } }
        Haptics.select()
        send([ConvexClient.op("comments", c.id, ["reactions": next.reactionsJSON])], board: tasks[c.taskId]?.boardId)
    }

    func setPinResolved(_ c: TaskComment, _ resolved: Bool) {
        guard var pin = c.pin else { return }
        pin.resolved = resolved
        setComments(c.taskId) { all in if let i = all.firstIndex(where: { $0.id == c.id }) { all[i].pin = pin } }
        send([ConvexClient.op("comments", c.id, ["pin": pin.json]), activityOp(c.taskId, (resolved ? "resolved" : "reopened") + " pin \(pin.n)")],
             board: tasks[c.taskId]?.boardId)
    }

    // MARK: - attachments

    /// Uploads files to the task (Convex storage), each shown at once with a spinner.
    func upload(_ t: TaskDoc, files: [URL]) {
        for file in files { upload(t, file: file, id: AccountStore.uid("f")) }
    }

    func retryUpload(_ t: TaskDoc, _ id: String) {
        guard let file = uploadFiles[id] else {
            app.toast = ToastMessage(text: String(localized: "Pick the file again: the original selection is gone."), isError: true)
            return
        }
        uploads[t.id]?.removeAll { $0.id == id }
        upload(t, file: file, id: id)
    }

    func dismissUpload(_ taskId: String, _ id: String) {
        uploads[taskId]?.removeAll { $0.id == id }
        uploadFiles[id] = nil
    }

    private func upload(_ t: TaskDoc, file: URL, id: String) {
        let name = file.lastPathComponent
        uploadFiles[id] = file
        uploads[t.id, default: []].append(Upload(id: id, name: name))
        Task {
            do {
                let scoped = file.startAccessingSecurityScopedResource()
                defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: file)
                guard data.count <= 50 * 1024 * 1024 else { throw UploadError.tooBig }
                let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                var storageId: String?
                if !isDemo {
                    guard let client = app.session.convex() else { throw ConvexClient.Failure.signedOut }
                    guard let target = try await client.mutation("account:generateUploadUrl").string.flatMap(URL.init(string:)) else { throw UploadError.failed }
                    var req = URLRequest(url: target)
                    req.httpMethod = "POST"
                    req.setValue(mime, forHTTPHeaderField: "Content-Type")
                    let (body, response) = try await URLSession.shared.upload(for: req, from: data)
                    guard let http = response as? HTTPURLResponse, http.statusCode < 300,
                          let sid = (try? JSONDecoder().decode(JSONValue.self, from: body))?["storageId"].string else { throw UploadError.failed }
                    storageId = sid
                }
                let a = TaskAttachment(id: id, name: name, mime: mime, size: Double(data.count), storageId: storageId, uploaderId: me, uploadedAt: Date().ms, url: file)
                uploads[t.id]?.removeAll { $0.id == id }
                uploadFiles[id] = nil
                guard let now = tasks[t.id] else { return }
                put(t.id, ["attachments": .array((now.attachments + [a]).map(\.json))], act: "attached \(name)",
                    toast: ToastMessage(text: String(localized: "Uploaded \(name)"), icon: "paperclip"))
                // Keep the local file as the preview until the server's URL arrives.
                if var task = tasks[t.id], var list = task.raw["attachments"]?.array, let i = list.firstIndex(where: { $0["id"].string == id }) {
                    var o = list[i].object
                    o["url"] = .string(file.absoluteString)
                    list[i] = .object(o)
                    task.raw["attachments"] = .array(list)
                    tasks[t.id] = task
                }
            } catch {
                if let i = uploads[t.id]?.firstIndex(where: { $0.id == id }) {
                    uploads[t.id]?[i].error = (error as? UploadError)?.text ?? String(localized: "Couldn't upload this file. Check your connection and try again.")
                }
            }
        }
    }

    enum UploadError: Error {
        case tooBig, failed
        var text: String {
            switch self {
            case .tooBig: String(localized: "Files can be up to 50 MB.")
            case .failed: String(localized: "Couldn't upload this file.")
            }
        }
    }

    func removeAttachment(_ t: TaskDoc, _ a: TaskAttachment) {
        var f: Doc = ["attachments": .array(t.attachments.filter { $0.id != a.id }.map(\.json))]
        if t.coverAttachmentId == a.id { f["coverAttachmentId"] = .null }
        let before = t
        put(t.id, f, act: "removed \(a.name)", toast: ToastMessage(text: String(localized: "Attachment removed"), icon: "trash", undoTitle: String(localized: "Undo"), undo: { [weak self] in
            self?.put(before.id, ["attachments": .array(before.attachments.map(\.json)), "coverAttachmentId": .from(before.coverAttachmentId)], act: "attached \(a.name)")
        }), undo: String(localized: "Remove Attachment"), undoAct: "attached \(a.name)")
    }

    func toggleCover(_ t: TaskDoc, _ a: TaskAttachment) {
        let on = t.coverAttachmentId == a.id
        put(t.id, ["coverAttachmentId": on ? .null : .string(a.id)],
            toast: ToastMessage(text: on ? String(localized: "Cover removed") : String(localized: "\(a.name) is the card's cover"), icon: "layout-grid"),
            undo: on ? String(localized: "Remove Cover") : String(localized: "Make Cover"))
    }

    // MARK: - the task menu

    func snooze(_ t: TaskDoc, until day: String?) {
        let before = t.snoozedUntil
        put(t.id, ["snoozedUntil": .from(day)], act: day.map { "snoozed this until " + DueText.short($0) } ?? "unsnoozed this",
            toast: ToastMessage(text: day.map { String(localized: "Snoozed until \(DueText.short($0))") } ?? String(localized: "Task unsnoozed"),
                                icon: "moon", undoTitle: String(localized: "Undo"), undo: { [weak self] in
                                    self?.put(t.id, ["snoozedUntil": .from(before)], act: before == nil ? "unsnoozed this" : "snoozed this until " + DueText.short(before!))
                                }),
            undo: day == nil ? String(localized: "Unsnooze") : String(localized: "Snooze"),
            undoAct: before.map { "snoozed this until " + DueText.short($0) } ?? "unsnoozed this")
    }

    func duplicate(_ t: TaskDoc) {
        var extra: Doc = [:]
        for k in ["description", "assigneeIds", "priority", "labelIds", "startDate", "dueDate", "dueTime", "estimate", "custom", "parentId", "blockedBy"] {
            if let v = t.raw[k] { extra[k] = v }
        }
        extra["checklists"] = .array(t.checklists.map { c in
            TaskChecklist(id: AccountStore.uid("cl"), title: c.title, items: c.items.map { .init(id: AccountStore.uid("ci"), text: $0.text, done: false) }).json
        })
        extra["attachments"] = .array(t.attachments.filter { $0.storageId != nil }.map { a in var n = a; n.id = AccountStore.uid("f"); return n.json })
        let id = create(board: t.boardId, list: t.listId, title: t.title + " (copy)", extra: extra, act: "duplicated this from \(t.key)")
        app.toast = ToastMessage(text: String(localized: "Task duplicated"), icon: "copy", undoTitle: String(localized: "Undo"),
                                 undoName: String(localized: "Duplicate"), undo: { [weak self] in
            Motion.perform { self?.tasks[id] = nil }
            self?.send([ConvexClient.deleteOp("tasks", id)], board: t.boardId)
        })
    }

    func saveTemplate(_ t: TaskDoc) {
        guard var b = boards[t.boardId] else { return }
        let tpl: JSONValue = [
            "id": .string(AccountStore.uid("tt")), "name": .string(t.title), "title": .string(t.title), "description": .string(t.description),
            "priority": .string(t.priority), "labelIds": .array(t.labelIds.map(JSONValue.string)), "estimate": t.estimate.map { .number(Double($0)) } ?? .null,
            "custom": .object(t.custom),
            "checklists": .array(t.checklists.map { c in ["title": .string(c.title), "items": .array(c.items.map { .string($0.text) })] }),
            "subtasks": .array(subtasks(of: t.id).map { .string($0.title) }),
        ]
        let templates = JSONValue.array(b.templates + [tpl])
        b.raw["templates"] = templates
        boards[b.id] = b
        send([ConvexClient.op("boards", b.id, ["templates": templates])], board: b.id,
             toast: ToastMessage(text: String(localized: "Saved as a template on \(b.name)"), icon: "layout-grid"))
    }

    func brief(_ t: TaskDoc) -> String {
        let b = boards[t.boardId]
        return TaskBrief.make(task: t, board: b, listName: b?.lists.first { $0.id == t.listId }?.name, names: { [weak self] in self?.name($0) ?? "Someone" },
                              subtasks: subtasks(of: t.id), parent: t.parentId.flatMap { tasks[$0] }, blockers: blockers(of: t),
                              comments: comments(of: t.id), url: url(t))
    }

    func copyBrief(_ t: TaskDoc) {
        Clipboard.copy(brief(t))
        app.toast = ToastMessage(text: String(localized: "Brief copied"), icon: "copy")
    }

    func url(_ t: TaskDoc) -> URL { app.taskURL(t.boardId, t.id) }

    func archive(_ t: TaskDoc) {
        put(t.id, ["archived": true], act: "archived this task",
            toast: ToastMessage(text: String(localized: "Task archived"), icon: "archive", undoTitle: String(localized: "Undo"), undo: { [weak self] in
                self?.put(t.id, ["archived": false], act: "restored this task", toast: ToastMessage(text: String(localized: "Task restored"), icon: "archive-restore"))
            }), undo: String(localized: "Archive"), undoAct: "restored this task")
    }

    /// Restores an archived task (the header's Restore).
    func unarchive(_ t: TaskDoc) {
        put(t.id, ["archived": false], act: "restored this task", undo: String(localized: "Restore"), undoAct: "archived this task")
    }

    /// Moves the task to Trash (30 days). Undo puts it straight back.
    func trash(_ t: TaskDoc) {
        var ops: [JSONValue] = []
        if let sid = t.seriesId, var s = series[sid], let occ = t.occurrenceDate {
            var generated = s["generated"]?.object ?? [:]
            generated[occ] = nil
            let skipped = (s["skipped"]?.array ?? []) + [.string(occ)]
            s["generated"] = .object(generated)
            s["skipped"] = .array(skipped)
            series[sid] = s
            ops.append(ConvexClient.op("series", sid, ["generated": .object(generated), "skipped": .array(skipped)]))
        }
        Motion.perform { tasks[t.id] = nil }
        ops.append(ConvexClient.deleteOp("tasks", t.id))
        let restore = t.syncFields
        send(ops, board: t.boardId, toast: ToastMessage(text: String(localized: "Moved to Trash"), icon: "trash", undoTitle: String(localized: "Undo"),
                                                        undoName: String(localized: "Move to Trash"), undo: { [weak self] in
            Motion.perform { self?.tasks[t.id] = t }
            self?.send([ConvexClient.op("tasks", t.id, restore)], board: t.boardId, toast: ToastMessage(text: String(localized: "Task restored"), icon: "archive-restore"))
        }))
    }

    /// Moves tasks to another board's list. Comments, files, history and the key stay; labels
    /// follow by name.
    func moveToBoard(_ t: TaskDoc, board boardId: String, list listId: String) {
        guard let to = boards[boardId] else { return }
        let from = boards[t.boardId]
        let labels = t.labelIds.compactMap { id -> String? in
            guard let l = from?.labels.first(where: { $0.id == id }) else { return nil }
            return to.labels.first { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == l.name.trimmingCharacters(in: .whitespaces).lowercased() }?.id
        }
        var f: Doc = ["boardId": .string(boardId), "listId": .string(listId), "order": .number(Double(tasks.values.filter { $0.listId == listId }.count)),
                      "labelIds": .array(labels.map(JSONValue.string)), "parentId": .null]
        if to.visibility == "private" { f["assigneeIds"] = .array(t.assigneeIds.filter { to.memberIds.contains($0) }.map(JSONValue.string)) }
        for p in placements(of: t.id) where p.boardId == boardId { placements[p.id] = nil }
        let before = t
        put(t.id, f, act: "moved this from \(from?.name ?? "another board") to \(to.name)",
            toast: ToastMessage(text: String(localized: "Moved to \(to.name)"), icon: "columns-3", undoTitle: String(localized: "Undo"), undo: { [weak self] in
                self?.put(before.id, ["boardId": .string(before.boardId), "listId": .string(before.listId), "order": .number(before.order),
                                      "labelIds": .array(before.labelIds.map(JSONValue.string)), "parentId": .from(before.parentId),
                                      "assigneeIds": .array(before.assigneeIds.map(JSONValue.string))], act: "moved this back to \(from?.name ?? "its board")")
            }), undo: String(localized: "Move to Board"), undoAct: "moved this back to \(from?.name ?? "its board")")
    }

    /// Copies the task to another board's list as a new task (a new key; no comments or history).
    @discardableResult
    func copyToBoard(_ t: TaskDoc, board boardId: String, list listId: String) -> String? {
        guard let to = boards[boardId] else { return nil }
        let from = boards[t.boardId]
        let labels = t.labelIds.compactMap { id -> String? in
            guard let l = from?.labels.first(where: { $0.id == id }) else { return nil }
            return to.labels.first { $0.name.lowercased() == l.name.lowercased() }?.id
        }
        let extra: Doc = [
            "description": .string(t.description), "priority": .string(t.priority), "labelIds": .array(labels.map(JSONValue.string)),
            "assigneeIds": .array((to.visibility == "private" ? t.assigneeIds.filter { to.memberIds.contains($0) } : t.assigneeIds).map(JSONValue.string)),
            "startDate": .from(t.startDate), "dueDate": .from(t.dueDate), "dueTime": .from(t.dueTime),
            "checklists": .array(t.checklists.map { c in TaskChecklist(id: AccountStore.uid("cl"), title: c.title, items: c.items.map { .init(id: AccountStore.uid("ci"), text: $0.text, done: $0.done) }).json }),
            "attachments": .array(t.attachments.filter { $0.storageId != nil }.map(\.json)),
            "estimate": t.estimate.map { .number(Double($0)) } ?? .null,
        ]
        let id = create(board: boardId, list: listId, title: t.title, extra: extra, act: "copied this from \(t.key)")
        undoableCreate(String(localized: "Copy to Board"), id: id, board: boardId)
        app.toast = ToastMessage(text: String(localized: "Copied to \(to.name)"), icon: "copy")
        return id
    }

    /// "Also show on…": the same task in a column of another board.
    func place(_ t: TaskDoc, board boardId: String, list listId: String) {
        guard boardId != t.boardId, !placements(of: t.id).contains(where: { $0.boardId == boardId }), let b = boards[boardId] else { return }
        let p = TaskPlacement(id: AccountStore.uid("pl"), taskId: t.id, boardId: boardId, listId: listId, order: Double(tasks.values.filter { $0.listId == listId }.count))
        placements[p.id] = p
        send([ConvexClient.op("placements", p.id, ["taskId": .string(t.id), "boardId": .string(boardId), "listId": .string(listId), "order": .number(p.order)])],
             board: boardId, toast: ToastMessage(text: String(localized: "Also shows on \(b.name)"), icon: "copy-plus", undoTitle: String(localized: "Undo"),
                                                undoName: String(localized: "Also Show On"), undo: { [weak self] in
                 self?.unplace(p)
             }))
    }

    func unplace(_ p: TaskPlacement) {
        placements[p.id] = nil
        send([ConvexClient.deleteOp("placements", p.id)], board: p.boardId,
             toast: ToastMessage(text: String(localized: "No longer shows on \(boards[p.boardId]?.name ?? String(localized: "that board"))"), icon: "x"))
    }

    // MARK: - demo

    #if DEBUG
    func loadDemo() {
        let d = TaskDemo.snapshot(today: today)
        apply(core: d.core, tasks: d.tasks, comments: d.comments, placements: d.placements)
        TaskDemo.seedPeople()
    }
    #endif
}

