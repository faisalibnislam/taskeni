import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// Reports and Team monitoring against a real Convex backend on this Mac (see LiveBackendTests).
/// Reports need a paid plan: with TEST_RUNNER_TASKENI_LIVE_WS=<file> the workspace's id is written
/// there, and the test waits for `npx convex run plans:setPlan` to move it to Pro.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TASKENI_LIVE"] == "1"))
@MainActor
struct TeamLiveTests {
    private func wait(_ what: Comment, seconds: Double = 15, _ until: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !until() {
            if Date() > end { Issue.record("Timed out: \(what)"); throw CancellationError() }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    @Test func realAnswersFillTheScreens() async throws {
        let server = ServerConfig.localDev
        let auth = NativeAuth(server: server)
        let stage = try await auth.signUp(name: "Rita Test", email: "rita-\(UUID().uuidString.prefix(8).lowercased())@taskeni.test", password: "Local-" + UUID().uuidString.prefix(12) + "7a")
        guard case .ready = stage else { Issue.record("Sign-up stopped at \(stage)"); return }
        let ws = UID.make("ws")
        try await auth.createWorkspace(id: ws, name: "Reports test", timezone: "Asia/Dhaka")
        let link = try await auth.link(workspace: ws, deviceId: "ios-" + UUID().uuidString.lowercased(), deviceName: "Test", platform: "ios")
        let e = Engine(http: KitClient(server: server, deviceToken: link.token), deploymentURL: KitClient.cloudURL(for: server.apiURL).absoluteString,
                       storage: FileManager.default.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString))
        await e.start()
        try await wait("the data") { e.phase == .ready && e.state.workspace != nil }

        let me = e.state.userId, board = UID.make("b"), lists = [UID.make("l"), UID.make("l")]
        let day = 86_400_000.0, now = Clock.nowMs, today = TimesheetData.today(in: "Asia/Dhaka")
        e.edit { s in
            s.boards[board] = ["id": .string(board), "wsId": .string(ws), "name": "Launch", "description": "", "visibility": "workspace", "memberIds": .strings([me]), "labels": .array([]),
                               "listOrder": .strings(lists), "fields": .array([]), "savedFilters": .array([]), "templates": .array([]), "archived": false]
            for (id, name) in zip(lists, ["To do", "Done"]) { s.lists[id] = ["id": .string(id), "wsId": .string(ws), "boardId": .string(board), "name": .string(name)] }
        }
        e.edit { s in
            // Six due yesterday and finished today (late), one open and overdue.
            for i in 0..<7 {
                let id = UID.make("t"), done = i < 6
                s.tasks[id] = ["id": .string(id), "wsId": .string(ws), "boardId": .string(board), "listId": .string(lists[done ? 1 : 0]), "title": .string("Task \(i)"), "done": .bool(done),
                               "completedAt": done ? .number(now) : .null, "dueDate": .string(T.addDays(today, -1)), "assigneeIds": .strings([me]), "labelIds": .array([]), "checklists": .array([]),
                               "attachments": .array([]), "followers": .array([]), "order": .num(i), "estimate": 60,
                               "timeLogs": .array([["id": .string("l\(i)"), "userId": .string(me), "minutes": 30, "at": .number(now), "billable": .bool(i % 2 == 0)]])]
            }
        }
        try await wait("the edits to be saved") { e.pendingCount == 0 }
        #expect(e.rejected == nil, "\(e.rejected ?? "")")

        // The ranking, live.
        let ui = TeamUI()
        let ranking = Task { await ui.ranking.follow("team:ranking", ui.rankingArgs(e.state), on: e) }
        try await wait("the ranking") { ui.ranking.value != nil || ui.ranking.failure != nil }
        #expect(ui.ranking.failure == nil, "\(ui.ranking.failure ?? "")")
        let mine = try #require(ui.records.first { $0.userId == me })
        #expect([mine.due, mine.onTime, mine.late, mine.missed, mine.overdueNow, mine.open, mine.done] == [7, 0, 6, 1, 1, 1, 6] as [Int])
        #expect(mine.band == .support && mine.estimated == 360 && mine.logged == 180)

        // Keni AI's status, and what a missing plan says.
        let status = try await e.query("ai:status", ["wsId": .string(ws), "now": .number(TeamUI.hour)])
        #expect(status["configured"].bool != nil && status["enabled"].bool != nil)
        let reportArgs: [String: JSONValue] = ["wsId": .string(ws), "weeks": 4, "now": .number(Clock.nowMs.rounded()), "boardId": .null, "assigneeId": .null, "label": .null]
        let refused = ServerQuery()
        let asking = Task { await refused.follow("reports:data", reportArgs, on: e) }
        try await wait("the refusal") { refused.failure != nil || refused.value != nil }
        #expect(refused.failure?.contains("Reports are part of the Pro plan") == true)
        asking.cancel()

        // Notes: add, edit, delete, each arriving live.
        let notes = ServerQuery()
        let subject: [String: JSONValue] = ["wsId": .string(ws), "subjectId": .string(me)]
        let watching = Task { await notes.follow("team:notes", subject, on: e) }
        try await wait("no notes") { notes.value?.array.isEmpty == true }
        try await e.mutation("team:addNote", subject.merging(["body": "First note"]) { $1 })
        try await wait("the note") { notes.value?.array.count == 1 }
        let note = try #require(notes.value?.array.compactMap(TeamNote.init).first)
        #expect(note.body == "First note" && !note.edited)
        try await e.mutation("team:updateNote", ["id": .string(note.id), "body": "Changed"])
        try await wait("the change") { notes.value?.array.compactMap(TeamNote.init).first?.body == "Changed" }
        try await e.mutation("team:removeNote", ["id": .string(note.id)])
        try await wait("the note to go") { notes.value?.array.isEmpty == true }

        if let file = ProcessInfo.processInfo.environment["TASKENI_LIVE_WS"] {
            try ws.write(toFile: file, atomically: true, encoding: .utf8)
            try await wait("the plan to change", seconds: 90) { e.state.workspace?.string("plan") == "pro" }
            let report = try #require(ReportData(try await e.query("reports:data", reportArgs)))
            #expect(report.weeks.count == 4 && report.completed == 6 && report.tasks == 7)
            #expect(report.weeks.last?.end == today)
            #expect(report.overdue.last == 1)
            let start = TimesheetData.monday(today)
            let sheet = try #require(TimesheetData(try await e.query("reports:timesheet", ["wsId": .string(ws), "start": .string(start), "boardId": .string(board)])))
            #expect(sheet.total == 210 && sheet.billable == 120 && sheet.tasks.count == 7 && sheet.days.first == start)
            #expect(sheet.people.first?.userId == me)
        }
        ranking.cancel(); watching.cancel()
        await e.stop()
    }
}
