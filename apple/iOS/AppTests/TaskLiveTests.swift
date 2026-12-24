import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// The task page's edits against a real Convex backend on this Mac (see LiveBackendTests). A second
/// device reads everything back, so what's checked is what the server kept.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TASKENI_LIVE"] == "1"))
@MainActor
struct TaskLiveTests {
    private let server = ServerConfig.localDev

    private func wait(_ what: Comment, seconds: Double = 20, _ until: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !until() {
            if Date() > end { Issue.record("Timed out: \(what)"); throw CancellationError() }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func device(_ auth: NativeAuth, _ ws: String) async throws -> Engine {
        let link = try await auth.link(workspace: ws, deviceId: "ios-" + UUID().uuidString.lowercased(), deviceName: "Test", platform: "ios")
        let e = Engine(http: KitClient(server: server, deviceToken: link.token), deploymentURL: KitClient.cloudURL(for: server.apiURL).absoluteString,
                       storage: FileManager.default.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString))
        await e.start()
        try await wait("a device's data") { e.phase == .ready && e.state.workspace != nil }
        return e
    }

    private func saved(_ e: Engine, _ what: Comment) async throws {
        try await wait(what) { e.pendingCount == 0 }
        #expect(e.rejected == nil, "\(what): \(e.rejected ?? "")")
        e.rejected = nil
    }

    @Test func timeFilesSchedulesPinsAndTrashReachTheServer() async throws {
        let auth = NativeAuth(server: server), email = "task-\(UUID().uuidString.prefix(8).lowercased())@taskeni.test"
        let password = "Local-" + UUID().uuidString.prefix(12) + "7a"
        guard case .ready = try await auth.signUp(name: "Task Test", email: email, password: password) else { Issue.record("Sign-up"); return }
        let ws = UID.make("ws")
        try await auth.createWorkspace(id: ws, name: "Task test", timezone: "UTC")
        let a = try await device(auth, ws), auth2 = NativeAuth(server: server), toasts = Toasts()
        _ = try await auth2.signIn(email: email, password: password)
        let b = try await device(auth2, ws)

        var made = KeniApply.Ids()
        a.edit { s in _ = KeniApply.store(["type": "create_board", "name": "Launch", "newId": "new:b", "listIds": ["new:l1", "new:l2", "new:l3"]], &made, &s) }
        let board = try #require(made.real("new:b")), list = try #require(made.real("new:l1"))
        var id = ""
        a.edit { id = Engine.addTask(&$0, board: board, list: list, title: "Ship it") }
        try await saved(a, "the board and the task")
        try await wait("the task on the other device") { b.state.tasks[id] != nil }
        let there = { b.state.tasks[id] ?? [:] }

        // Timer, entries, billable, estimate.
        a.edit { TaskOps.startTimer(&$0, id, now: Clock.nowMs - 12 * 60_000) }
        try await wait("the running timer") { TaskOps.timer(there(), of: b.state.userId) != nil }
        a.edit { TaskOps.stopTimer(&$0, id) }
        a.edit { TaskOps.logTime(&$0, id, minutes: 45); TaskOps.setEstimate(&$0, id, minutes: 120) }
        a.edit { s in TaskOps.toggleBillable(&s, id, entry: s.tasks[id]?.docs("timeLogs").last?.id ?? "") }
        try await saved(a, "the time")
        try await wait("the logged time") { TaskNumbers.logged(there()) == 57 && there().docs("timeLogs").contains { $0.bool("billable") } }
        #expect(TaskOps.timer(there(), of: b.state.userId) == nil)
        #expect(there().num("estimate") == 120)

        // A schedule, then a change for this one and following.
        a.edit { TaskRecurrence.save(&$0, id, rule: TaskRecurrence.defaultRule(for: $0.tasks[id] ?? [:])) }
        a.edit { TaskRecurrence.scopedPatch(&$0, id, ["priority": "high"], label: "set the priority to High", future: true) }
        try await saved(a, "the schedule")
        try await wait("the series") { TaskRecurrence.series(b.state, of: there())?.doc("template").str("priority") == "high" }

        // A file, uploaded for real, with a pin on it.
        let file = try TaskUploads.scratch("hello.txt")
        try Data("Hello from the task page".utf8).write(to: file)
        TaskUploads.shared.add(file, to: id, engine: a, toasts: toasts)
        try await wait("the upload") { TaskUploads.shared.of(id).isEmpty || TaskUploads.shared.of(id).contains { $0.error != nil } }
        #expect(TaskUploads.shared.of(id).first?.error == nil)
        try await wait("the file on the other device") { there().docs("attachments").first?.str("url") != nil }
        let att = try #require(there().docs("attachments").first)
        let copy = try await TaskUploads.shared.download(att)
        #expect(copy.lastPathComponent == "hello.txt")
        #expect(try String(contentsOf: copy, encoding: .utf8) == "Hello from the task page")
        a.edit { _ = TaskOps.addPin(&$0, id, attachment: att.id, x: 0.5, y: 0.5, "Tighter") }
        try await saved(a, "the pin")
        try await wait("the pin") { b.state.comments[id]?.first?.doc("pin").int("n") == 1 }
        a.edit { s in TaskOps.resolvePin(&s, id, s.comments[id]?.first?.id ?? "", true) }
        try await wait("the resolved pin") { b.state.comments[id]?.first?.doc("pin").bool("resolved") == true }

        // Trash and back, with its key.
        let key = there().string("key")
        let undo = try #require(a.undoable("Delete task") { TaskOps.delete(&$0, id) })
        try await saved(a, "the delete")
        try await wait("the task gone") { b.state.tasks[id] == nil }
        a.undo(undo, toasts: toasts)
        try await saved(a, "the undo")
        try await wait("the task back") { b.state.tasks[id] != nil }
        #expect(there().string("key") == key)
        try await wait("its comments back") { b.state.comments[id]?.count == 1 }

        // Keni AI: applying waits for the server, and a refusal is reported on the change.
        let ok = await a.applyKeni([["type": "create_list", "boardId": .string(board), "name": "Later", "line": "List"], ["type": "share_link", "boardId": .string(board), "undoable": false, "line": "Link"]], picked: [0, 1])
        #expect(ok.results[0] == .applied)
        if case .failed(let why) = ok.results[1] { #expect(!why.isEmpty) } else { #expect(ok.links.count == 1) }
        let status = try await a.keniStatus()
        #expect(status.canManage)
        await #expect(throws: (any Error).self) { try await a.taskAction("assistant:ask", ["wsId": .string(ws), "question": "What’s due?", "threadId": .null]) }

        await a.stop()
        await b.stop()
    }
}
