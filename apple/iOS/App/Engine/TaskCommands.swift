import Foundation
import TaskeniKit

/// The task page's own store edits, ported from controller.jsx and taskExtrasVM (moving, copying,
/// snoozing and the rest of the task menu are `work…` in HomeCommands.swift):
/// each changes the store the way the web does, history lines included. Static and pure on
/// `AppState`, so they are tested without a server.
@MainActor
enum TaskOps {
    /// `logAct` on the task page: a history line, and the task counts as updated.
    static func log(_ s: inout AppState, _ id: String, _ text: String) {
        Engine.logAct(&s, id, text)
        s.tasks[id]?["updatedAt"] = .nowMs
    }

    static func patch(_ s: inout AppState, _ id: String, _ fields: Doc, log text: String? = nil) {
        guard s.tasks[id] != nil else { return }
        for (k, v) in fields { s.tasks[id]?[k] = v }
        s.tasks[id]?["updatedAt"] = .nowMs
        if let text { log(&s, id, text) }
    }

    /// Open tasks in a list (`listCount`).
    static func listCount(_ s: AppState, _ listId: String) -> Int {
        s.tasks.values.count { $0.str("listId") == listId && !$0.bool("archived") }
    }

    // MARK: who, where

    /// People who can be on this task: the workspace, or a private board's members (`assigneeRows`).
    static func people(_ s: AppState, board b: Doc) -> [Doc] {
        let ws = s.workspaces[b.string("wsId")] ?? s.workspace ?? [:]
        let members = Set(b.strings("memberIds"))
        return ws.strings("memberIds")
            .filter { b.str("visibility") == "workspace" || b.bool("stub") || members.contains($0) }
            .compactMap { s.users[$0] }.filter { !$0.bool("deleted") }
    }

    static func parent(_ s: AppState, _ t: Doc) -> Doc? { t.str("parentId").flatMap { s.tasks[$0] } }

    static func subtasks(_ s: AppState, of id: String) -> [Doc] {
        s.tasks.values.filter { $0.str("parentId") == id && !$0.bool("archived") }
            .sorted { ($0.num("createdAt") ?? 0, $0.id) < ($1.num("createdAt") ?? 0, $1.id) }
    }

    /// How history lines name another task: its key, or its title for a subtask or a task with no key yet.
    static func name(_ s: AppState, _ t: Doc) -> String {
        parent(s, t) != nil || t.string("key").isEmpty ? "\"" + t.string("title") + "\"" : t.string("key")
    }

    // MARK: placements (src/shared/placements.ts)

    static func placements(_ s: AppState, of id: String) -> [Doc] {
        s.placements.values.filter { $0.str("taskId") == id }.sorted { ($0.num("createdAt") ?? 0, $0.id) < ($1.num("createdAt") ?? 0, $1.id) }
    }

    static func placement(_ s: AppState, of id: String, on board: String) -> Doc? {
        s.placements.values.first { $0.str("taskId") == id && $0.str("boardId") == board }
    }

    /// Completing a task moves its cards on other boards into those boards' completion lists too.
    static func settlePlacements(_ s: inout AppState, _ id: String) {
        for p in placements(s, of: id) {
            guard let done = s.boards[p.string("boardId")]?.str("completionListId"), s.lists[done] != nil, p.str("listId") != done else { continue }
            let last = Engine.workColumnCount(s, done)
            s.placements[p.id]?["order"] = .num(last)
            s.placements[p.id]?["listId"] = .string(done)
            s.placements[p.id]?["listEnteredAt"] = .nowMs
        }
    }

    // MARK: done, move, copy

    /// `toggleDone`: returns the completion list's name when finishing it moved the task there.
    @discardableResult
    static func toggleDone(_ s: inout AppState, _ id: String) -> String? {
        guard let t = s.tasks[id] else { return nil }
        if t.bool("done") {
            patch(&s, id, ["done": false, "completedAt": .null], log: "reopened this task")
            return nil
        }
        patch(&s, id, ["done": true, "completedAt": .nowMs], log: "marked this complete")
        settlePlacements(&s, id)
        guard let to = s.boards[t.string("boardId")]?.str("completionListId"), let list = s.lists[to], t.str("listId") != to else { return nil }
        patch(&s, id, ["listId": .string(to), "order": .num(Engine.workColumnCount(s, to))], log: "moved this to " + list.string("name"))
        return list.string("name")
    }

    /// `deleteTask`: to Trash. One occurrence of a series is skipped, so it isn't made again.
    /// Returns whether it was an occurrence.
    @discardableResult
    static func delete(_ s: inout AppState, _ id: String) -> Bool {
        guard let t = s.tasks[id] else { return false }
        var occurrence = false
        if let sid = t.str("seriesId"), var series = s.series[sid], let day = t.str("occurrenceDate") {
            occurrence = true
            var made = series.doc("generated")
            made[day] = nil
            series["generated"] = .object(made)
            series["skipped"] = .strings(series.strings("skipped") + [day])
            s.series[sid] = series
        }
        s.tasks[id] = nil
        s.notifications.removeAll { $0.str("taskId") == id }
        return occurrence
    }

    // MARK: time tracking

    static func timer(_ t: Doc, of user: String) -> Double? {
        let r = t.doc("timer")
        return r.str("userId") == user && !user.isEmpty ? r.num("startedAt") : nil
    }

    private static func entry(_ user: String, _ minutes: Int) -> Doc {
        ["id": .string(UID.make("tl")), "userId": .string(user), "minutes": .num(minutes), "at": .nowMs]
    }

    /// Starts my timer on a task; one running on another task is stopped and its time saved there.
    static func startTimer(_ s: inout AppState, _ id: String, now: Double = Clock.nowMs) {
        guard s.tasks[id] != nil else { return }
        let me = s.userId
        for (other, t) in s.tasks where other != id {
            guard let at = timer(t, of: me) else { continue }
            s.tasks[other]?["timeLogs"] = .docs(t.docs("timeLogs") + [entry(me, TaskNumbers.timerMinutes(startedAt: at, now: now))])
            s.tasks[other]?["timer"] = .null
        }
        s.tasks[id]?["timer"] = ["userId": .string(me), "startedAt": .number(now)]
    }

    /// Stops my timer on a task and logs its time; returns the minutes logged.
    @discardableResult
    static func stopTimer(_ s: inout AppState, _ id: String, now: Double = Clock.nowMs) -> Int? {
        guard let t = s.tasks[id], let at = timer(t, of: s.userId) else { return nil }
        let mins = TaskNumbers.timerMinutes(startedAt: at, now: now)
        patch(&s, id, ["timeLogs": .docs(t.docs("timeLogs") + [entry(s.userId, mins)]), "timer": .null], log: "logged " + TaskNumbers.fmtMins(Double(mins)))
        return mins
    }

    static func logTime(_ s: inout AppState, _ id: String, minutes: Int) {
        guard let t = s.tasks[id] else { return }
        patch(&s, id, ["timeLogs": .docs(t.docs("timeLogs") + [entry(s.userId, minutes)])], log: "logged " + TaskNumbers.fmtMins(Double(minutes)))
    }

    static func removeTime(_ s: inout AppState, _ id: String, entry: String) {
        guard let t = s.tasks[id] else { return }
        patch(&s, id, ["timeLogs": .docs(t.docs("timeLogs").filter { $0.id != entry })], log: "removed a time entry")
    }

    static func toggleBillable(_ s: inout AppState, _ id: String, entry: String) {
        guard let t = s.tasks[id], let was = t.docs("timeLogs").first(where: { $0.id == entry }) else { return }
        let logs = t.docs("timeLogs").map { l -> Doc in
            guard l.id == entry else { return l }
            var n = l
            n["billable"] = was.bool("billable") ? nil : true
            return n
        }
        patch(&s, id, ["timeLogs": .docs(logs)], log: "marked \(TaskNumbers.fmtMins(was.num("minutes"))) " + (was.bool("billable") ? "not billable" : "billable"))
    }

    static func setEstimate(_ s: inout AppState, _ id: String, minutes: Int) {
        patch(&s, id, ["estimate": minutes > 0 ? .num(minutes) : .null], log: minutes > 0 ? "estimated " + TaskNumbers.fmtMins(Double(minutes)) : "cleared the estimate")
    }

    // MARK: checklists

    static func editChecklist(_ s: inout AppState, _ id: String, _ cl: String, _ change: (inout Doc) -> Void) {
        guard var lists = s.tasks[id]?.docs("checklists"), let i = lists.firstIndex(where: { $0.id == cl }) else { return }
        change(&lists[i])
        s.tasks[id]?["checklists"] = .docs(lists)
        s.tasks[id]?["updatedAt"] = .nowMs
    }

    static func addChecklist(_ s: inout AppState, _ id: String) {
        guard let lists = s.tasks[id]?.docs("checklists") else { return }
        patch(&s, id, ["checklists": .docs(lists + [["id": .string(UID.make("cl")), "title": .string("Checklist \(lists.count + 1)"), "items": .array([])]])],
              log: "added a checklist")
    }

    static func toggleItem(_ s: inout AppState, _ id: String, _ cl: String, _ item: String) {
        var line: String?
        editChecklist(&s, id, cl) { c in
            var items = c.docs("items")
            guard let i = items.firstIndex(where: { $0.id == item }) else { return }
            let done = !items[i].bool("done")
            items[i]["done"] = .bool(done)
            c["items"] = .docs(items)
            line = (done ? "checked" : "unchecked") + " \"" + items[i].string("text") + "\""
        }
        if let line { log(&s, id, line) }
    }

    /// Moves an item one place up (-1) or down (1).
    static func moveItem(_ s: inout AppState, _ id: String, _ cl: String, _ item: String, by delta: Int) {
        editChecklist(&s, id, cl) { c in
            var items = c.docs("items")
            guard let i = items.firstIndex(where: { $0.id == item }), items.indices.contains(i + delta) else { return }
            items.swapAt(i, i + delta)
            c["items"] = .docs(items)
        }
    }

    /// `addSteps`: Keni AI's suggested steps as a "Steps" checklist, or as subtasks.
    static func addSteps(_ s: inout AppState, _ id: String, _ steps: [String], asSubtasks: Bool) {
        guard let t = s.tasks[id], !steps.isEmpty else { return }
        if asSubtasks {
            for text in steps {
                let sub = Engine.addTask(&s, board: t.string("boardId"), list: t.string("listId"), title: text, extra: ["parentId": .string(id)])
                log(&s, sub, "created this from suggested steps")
            }
            return
        }
        let items = steps.map { text -> Doc in ["id": .string(UID.make("ci")), "text": .string(text), "done": false] }
        patch(&s, id, ["checklists": .docs(t.docs("checklists") + [["id": .string(UID.make("cl")), "title": "Steps", "items": .docs(items)]])],
              log: "added \(steps.count) suggested steps")
    }

    // MARK: labels (src/shared/core.ts)

    static let labelTones = ["blue", "teal", "lavender", "amber", "orange", "danger", "gray"]
    static let reservedLabels: Set<String> = ["priority", "due", "due date", "start", "start date", "assignee", "assignees", "list", "status", "done"]

    static func nextLabelTone(_ labels: [Doc]) -> String {
        let used = Set(labels.compactMap { $0.str("tone") })
        return labelTones.first { !used.contains($0) } ?? labelTones[labels.count % labelTones.count]
    }

    /// What's wrong with a label name on a board, or nil when it's fine (empty counts as fine).
    static func labelProblem(_ name: String, _ labels: [Doc], selfId: String? = nil) -> String? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines), key = n.lowercased()
        if n.isEmpty { return nil }
        if reservedLabels.contains(key) { return "“\(n)” is already a task field" }
        if labels.contains(where: { $0.id != selfId && $0.string("name").trimmingCharacters(in: .whitespaces).lowercased() == key }) { return "This board has that label" }
        return nil
    }

    // MARK: comments

    static func toggleReaction(_ s: inout AppState, _ id: String, _ comment: String, _ kind: String) {
        guard let i = s.comments[id]?.firstIndex(where: { $0.id == comment }), var c = s.comments[id]?[i] else { return }
        var r = c.doc("reactions")
        let was = r.strings(kind)
        r[kind] = .strings(was.contains(s.userId) ? was.filter { $0 != s.userId } : was + [s.userId])
        c["reactions"] = .object(r)
        s.comments[id]?[i] = c
    }

    static func editComment(_ s: inout AppState, _ id: String, _ comment: String, _ body: String) {
        guard let i = s.comments[id]?.firstIndex(where: { $0.id == comment }) else { return }
        s.comments[id]?[i]["body"] = .string(body)
        s.comments[id]?[i]["editedAt"] = .nowMs
    }

    /// `addPinComment`: feedback on a spot of an image, as a comment with the pin's place.
    static func addPin(_ s: inout AppState, _ id: String, attachment: String, x: Double, y: Double, _ body: String) -> Int {
        guard var t = s.tasks[id] else { return 0 }
        let me = s.userId
        let n = pins(s, id, attachment).map { $0.doc("pin").int("n") ?? 0 }.max().map { $0 + 1 } ?? 1
        s.comments[id, default: []].append(["id": .string(UID.make("c")), "authorId": .string(me), "body": .string(body), "createdAt": .nowMs, "editedAt": .null,
                                            "reactions": .object([:]), "pin": ["attachmentId": .string(attachment), "x": .number(x), "y": .number(y), "n": .num(n), "resolved": false]])
        var followers = t.strings("followers")
        if !followers.contains(me) { followers.append(me) }
        t["followers"] = .strings(followers)
        t["updatedAt"] = .nowMs
        s.tasks[id] = t
        let mentioned = Engine.mentions(in: body, s)
        for u in mentioned where u != me { Engine.notify(&s, u, "mention", t, "mentioned you on") }
        for u in followers where u != me && !mentioned.contains(u) { Engine.notify(&s, u, "comment", t, "left feedback on") }
        return n
    }

    static func pins(_ s: AppState, _ id: String, _ attachment: String) -> [Doc] {
        (s.comments[id] ?? []).filter { $0.doc("pin").str("attachmentId") == attachment }.sorted { ($0.doc("pin").num("n") ?? 0) < ($1.doc("pin").num("n") ?? 0) }
    }

    static func resolvePin(_ s: inout AppState, _ id: String, _ comment: String, _ resolved: Bool) {
        guard let i = s.comments[id]?.firstIndex(where: { $0.id == comment }), var pin = s.comments[id]?[i].doc("pin"), !pin.isEmpty else { return }
        pin["resolved"] = .bool(resolved)
        s.comments[id]?[i]["pin"] = .object(pin)
        log(&s, id, "\(resolved ? "resolved" : "reopened") pin \(pin.int("n") ?? 0)")
    }

    // MARK: files (src/shared/core.ts)

    nonisolated static func fileKind(_ name: String, _ mime: String?) -> String {
        let ext = name.split(separator: ".").last.map { $0.lowercased() } ?? "", m = mime ?? ""
        if m.hasPrefix("image/") || ["png", "jpg", "jpeg", "gif", "webp", "svg", "avif", "heic"].contains(ext) { return "image" }
        if ext == "pdf" || m == "application/pdf" { return "pdf" }
        if m.hasPrefix("video/") || ["mp4", "webm", "ogg", "mov"].contains(ext) { return "video" }
        if m.hasPrefix("text/") || ["txt", "md", "csv", "json", "js", "jsx", "ts", "tsx", "css", "html", "log", "yml", "yaml", "py", "rb", "go", "sh"].contains(ext) { return "text" }
        if ["fig", "sketch", "xd"].contains(ext) { return "design" }
        if ["doc", "docx", "xls", "xlsx", "ppt", "pptx"].contains(ext) { return "office" }
        return "other"
    }

    nonisolated static func isPreviewable(_ kind: String) -> Bool { ["image", "pdf", "video", "text"].contains(kind) }

    nonisolated static func fmtBytes(_ b: Double?) -> String {
        guard let b else { return "" }
        if b < 1024 { return "\(Int(b)) B" }
        if b < 1_048_576 { return String(format: b < 10240 ? "%.1f KB" : "%.0f KB", b / 1024) }
        return String(format: "%.1f MB", b / 1_048_576)
    }

    // MARK: votes (src/shared/votes.ts)

    static func voteCount(_ s: AppState, _ id: String) -> Int { (s.votes[id]?.strings("ids").count ?? 0) + (s.votes[id]?.int("pub") ?? 0) }

    static func voters(_ s: AppState, _ id: String) -> String {
        var parts = (s.votes[id]?.strings("ids") ?? []).compactMap { s.users[$0]?.string("name").split(separator: " ").first.map(String.init) }
        if let pub = s.votes[id]?.int("pub"), pub > 0 { parts.append(pub == 1 ? "1 visitor" : "\(pub) visitors") }
        guard let last = parts.last else { return "No votes yet" }
        return parts.count == 1 ? last : parts.dropLast().joined(separator: ", ") + " and " + last
    }

    static func toggleVote(_ s: inout AppState, _ id: String) {
        guard let t = s.tasks[id], s.boards[t.string("boardId")]?.bool("votes") == true else { return }
        var e = s.votes[id] ?? ["id": .string(id), "ids": .array([]), "pub": 0]
        let ids = e.strings("ids")
        e["ids"] = .strings(ids.contains(s.userId) ? ids.filter { $0 != s.userId } : ids + [s.userId])
        s.votes[id] = e
    }

    /// A stored custom value as text ("12", not "12.0").
    static func text(_ v: JSONValue?) -> String {
        switch v {
        case .string(let s): s
        case .number(let n): n == n.rounded() && abs(n) < 1e15 ? String(Int64(n)) : String(n)
        case .bool(let b): b ? "true" : "false"
        default: ""
        }
    }
}

/// An edit that can be taken back: what to put back, and what it had changed.
struct TaskUndo {
    let label: String
    fileprivate let inverse: [SyncOp]
    fileprivate let forward: [SyncOp]
    /// Tasks the edit removed, whole (their key, creation date and so on aren't in ops).
    fileprivate let removed: [String: Doc]

    private static let covered: Set<String> = ["tasks", "lists", "boards", "series", "comments", "categories", "stars", "placements"]

    init?(_ label: String, before: AppState, after: AppState) {
        let back = Sync.diff(after, before).filter { Self.covered.contains($0.c) }
        guard !back.isEmpty else { return nil }
        self.label = label
        inverse = back
        forward = Sync.diff(before, after).filter { Self.covered.contains($0.c) }
        removed = before.tasks.filter { after.tasks[$0.key] == nil }
    }

    func apply(to s: inout AppState) {
        Sync.apply(inverse, to: &s)
        for (id, t) in removed { s.tasks[id] = t }
    }

    /// Nothing has changed what this edit set since, so taking it back loses nobody's later work.
    func isLatest(in s: AppState) -> Bool {
        forward.allSatisfy { op in
            if op.c == "comments" {
                let there = s.comments.values.contains { $0.contains { $0.id == op.id } }
                return op.op == "del" ? !there : there
            }
            let doc: Doc? = op.c == "placements" ? s.placements[op.id] : op.c == "stars" ? s.stars[op.id].map { ["order": .number($0)] } : Sync.table(s, op.c)[op.id]
            guard op.op == "put" else { return doc == nil }
            guard let doc else { return false }
            let now = Sync.syncFields(op.c, doc)
            return (op.f ?? [:]).allSatisfy { $0.key == "wsId" || JSONValue.same(now[$0.key], $0.value) }
        }
    }
}

/// What server-only actions say in the sample workspace (DemoApp.jsx DEMO_NOTE).
struct TaskDemoNote: LocalizedError {
    var errorDescription: String? { "This is a live demo with sample data. Sign up free to use this in your own workspace." }
}

extension Engine {
    /// An edit with Undo.
    @discardableResult
    func undoable(_ label: String, _ change: (inout AppState) -> Void) -> TaskUndo? {
        let before = state
        edit(change)
        return TaskUndo(label, before: before, after: state)
    }

    func undo(_ u: TaskUndo, toasts: Toasts) {
        edit { u.apply(to: &$0) }
        toasts.push(Toast(title: "Undone: " + u.label))
    }

    /// The web's `finish`: the change with a toast that can undo it.
    func finish(_ label: String, toasts: Toasts, description: String? = nil, _ change: (inout AppState) -> Void) {
        guard let u = undoable(label, change) else { return }
        toasts.push(Toast(tone: .success, title: label, description: description, actionLabel: "Undo") { [weak self] in self?.undo(u, toasts: toasts) })
    }

    /// Calls a server function the way the web's screens do; in the sample workspace it says why not.
    func taskAction(_ name: String, _ args: [String: JSONValue]) async throws -> JSONValue {
        if isDemo { throw TaskDemoNote() }
        return try await action(name, args)
    }

    static func message(_ error: Error) -> String { (error as? LocalizedError)?.errorDescription ?? error.localizedDescription }

    /// Waits until the edits made so far are on the server. Returns why it refused them, if it did.
    func settled(timeout: Duration = .seconds(10)) async -> String? {
        if isDemo { return nil }
        let end = ContinuousClock.now + timeout
        while pendingCount > 0, ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(60)) }
        return pendingCount == 0 ? lastSyncError : nil
    }

    /// When I last looked at a task, for "Catch me up" (the newest 200 are kept).
    func markTaskSeen(_ id: String) {
        guard state.tasks[id] != nil else { return }
        edit { s in
            var seen = s.prefs.doc("seen")
            seen[id] = .nowMs
            if seen.count > 200 {
                for (k, _) in seen.sorted(by: { ($0.value.double ?? 0) > ($1.value.double ?? 0) }).dropFirst(200) { seen[k] = nil }
            }
            s.prefs["seen"] = .object(seen)
        }
    }
}

/// Stopping the timer from its Live Activity. The app may be starting in the background for this,
/// so it waits for the store, saves the time like the page's Stop button, and gives the edit a
/// moment to reach the server (it stays in the outbox if it can't).
@MainActor
enum TaskTimerStop {
    static func install() { TimerStopHandler.run = { await stop(taskKey: $0) } }

    static func stop(taskKey: String, engine current: () -> Engine? = { AppModel.shared.engine }) async {
        for _ in 0..<100 {
            if let engine = current(), engine.phase == .ready, let id = running(engine.state, taskKey) {
                engine.edit { TaskOps.stopTimer(&$0, id) }
                _ = await engine.settled()
                return
            }
            // Once the server has answered and no timer of mine runs there, there is nothing to stop.
            if let engine = current(), engine.phase == .ready, !engine.fromSavedCopy { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// My running timer's task: the one with this key, or whichever is running.
    static func running(_ s: AppState, _ key: String) -> String? {
        let mine = s.tasks.values.filter { TaskOps.timer($0, of: s.userId) != nil }
        return (mine.first { $0.string("key") == key } ?? mine.first)?.id
    }
}
