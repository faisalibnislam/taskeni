import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// The server functions behind Home, Inbox, Search and Activities, against the local Convex backend
/// (see LiveBackendTests; TEST_RUNNER_TASKENI_LIVE=1).
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TASKENI_LIVE"] == "1"))
@MainActor
struct WorkLiveTests {
    private func wait(_ what: Comment, _ until: () async -> Bool) async throws {
        for _ in 0..<150 { if await until() { return }; try await Task.sleep(for: .milliseconds(100)) }
        Issue.record("Timed out: \(what)")
        throw CancellationError()
    }

    @Test func remindersSearchRangesAndRecord() async throws {
        let server = ServerConfig.localDev
        let auth = NativeAuth(server: server)
        _ = try await auth.signUp(name: "Dana Test", email: "work-\(UUID().uuidString.prefix(8).lowercased())@taskeni.test", password: "Local-" + UUID().uuidString.prefix(12) + "7a")
        let ws = UID.make("ws")
        try await auth.createWorkspace(id: ws, name: "Work test", timezone: "Asia/Dhaka")
        let link = try await auth.link(workspace: ws, deviceId: AppModel.deviceId, deviceName: "Test iPhone", platform: "ios")
        let e = Engine(http: KitClient(server: server, deviceToken: link.token), deploymentURL: KitClient.cloudURL(for: server.apiURL).absoluteString,
                       storage: FileManager.default.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString))
        let toasts = Toasts()
        await e.start()
        try await wait("the workspace") { e.phase == .ready && e.state.workspace != nil }

        let me = e.state.userId, board = UID.make("b"), list = UID.make("l"), task = UID.make("t"), old = UID.make("t")
        e.edit { s in
            s.boards[board] = ["id": .string(board), "wsId": .string(ws), "name": "Launch", "description": "", "visibility": "workspace", "memberIds": .strings([me]),
                               "labels": .array([]), "listOrder": .strings([list]), "fields": .array([]), "savedFilters": .array([]), "templates": .array([]), "archived": false]
            s.lists[list] = ["id": .string(list), "wsId": .string(ws), "boardId": .string(board), "name": "To do"]
        }
        e.edit { s in
            for (id, t) in [(task, "Ship it"), (old, "Ancient work")] {
                s.tasks[id] = ["id": .string(id), "wsId": .string(ws), "boardId": .string(board), "listId": .string(list), "title": .string(t), "done": false,
                               "assigneeIds": .strings([me]), "labelIds": .array([]), "checklists": .array([]), "attachments": .array([]), "followers": .array([]), "order": 0]
            }
        }
        e.addComment(task, "Remember the marmalade")
        try await wait("the edits to go out") { e.pendingCount == 0 }
        #expect(e.rejected == nil)

        // Reminders: set, listed on the card, cancelled.
        await e.inboxSetReminder(task, at: Clock.nowMs + 3_600_000, toasts: toasts)
        #expect(toasts.items.last?.title.hasPrefix("Reminder set for ") == true, "\(toasts.items.last?.title ?? "") \(toasts.items.last?.description ?? "")")
        let r = try #require(Engine.inboxReminders(try await e.query("inbox:reminders"))[task])
        await e.inboxClearReminder(r, toasts: toasts)
        #expect(toasts.items.last?.title == "Reminder cancelled")
        #expect(Engine.inboxReminders(try await e.query("inbox:reminders")).isEmpty)
        await e.inboxSetReminder(task, at: Clock.nowMs - 86_400_000, toasts: toasts)
        #expect(toasts.items.last?.tone == .error && toasts.items.last?.description == "Pick a time in the next year.")

        // Search in comments.
        try await wait("the comment in search") {
            let hits = (try? await e.query("platform:search", ["wsId": .string(ws), "q": "marmalade"])) ?? .null
            return SearchModel.deep(e.state, hits, "marmalade")?.items.first?.title == "Ship it"
        }
        _ = try await e.query("smartSearch:enabled", ["wsId": .string(ws)])

        // Activities over a year.
        let f = ActivityFilter(range: "year"), range = ActivityRange(f)
        let data = try await e.query("app:activityRange", ["wsId": .string(ws), "from": .number(range.from), "to": .number(range.to)])
        #expect(ActivityModel.entries(e.state, f, range, remote: .some(data)).contains { $0.kind == "comment" && $0.body == "Remember the marmalade" })

        // My record, and Keni AI's status.
        let record = try await e.query("team:ranking", ["wsId": .string(ws), "days": 30, "now": .number((Clock.nowMs / 3_600_000).rounded(.down) * 3_600_000), "boardIds": .null])
        let mine = try #require(record["records"].array.first { $0["userId"].string == me }?.object)
        #expect(TrackBand.reason(mine) == "Nothing due yet")
        _ = try await e.query("ai:status", ["wsId": .string(ws), "now": .number(Clock.nowMs)])

        // A board's older tasks: the call works and says when it's done even when there are none.
        await e.loadOlderTasks(board: board, until: task)
        #expect(e.state.tasks[task] != nil)
        await e.stop()
    }
}
