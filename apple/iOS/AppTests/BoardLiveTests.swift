import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// What the board's dialogs ask the server, against the local Convex backend
/// (see LiveBackendTests; TEST_RUNNER_TASKENI_LIVE=1). Automations and share links need Pro: see
/// TeamLiveTests for TEST_RUNNER_TASKENI_LIVE_WS.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TASKENI_LIVE"] == "1"))
@MainActor
struct BoardLiveTests {
    private func wait(_ what: Comment, tries: Int = 150, _ until: () async -> Bool) async throws {
        for _ in 0..<(tries) { if await until() { return }; try await Task.sleep(for: .milliseconds(100)) }
        Issue.record("Timed out: \(what)")
        throw CancellationError()
    }

    @Test func boardChangesAndServerDialogs() async throws {
        let server = ServerConfig.localDev, auth = NativeAuth(server: server), ws = UID.make("ws")
        _ = try await auth.signUp(name: "Dana Test", email: "board-\(UUID().uuidString.prefix(8).lowercased())@taskeni.test", password: "Local-" + UUID().uuidString.prefix(12) + "7a")
        try await auth.createWorkspace(id: ws, name: "Board test", timezone: "Asia/Dhaka")
        let link = try await auth.link(workspace: ws, deviceId: AppModel.deviceId, deviceName: "Test iPhone", platform: "ios")
        let start = { () async throws -> Engine in
            let e = Engine(http: KitClient(server: server, deviceToken: link.token), deploymentURL: KitClient.cloudURL(for: server.apiURL).absoluteString,
                           storage: FileManager.default.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString))
            await e.start()
            try await wait("the workspace") { e.phase == .ready && e.state.workspace != nil }
            return e
        }
        let e = try await start(), toasts = Toasts()

        // A new board, lists, tasks, a move into the completion list, a limit, votes, labels, lanes, a guide.
        let template = try #require(BoardTemplate.all.first { !$0.lists.isEmpty })
        let id = e.buildBoard(name: "Launch", template: template, icon: "rocket", color: Engine.autoBoardLook(e.state).color, visibility: "workspace")
        let lists = try #require(e.state.boards[id]?.strings("listOrder"))
        let a = e.addTask(board: id, list: lists[0], title: "First"), b = e.addTask(board: id, list: lists[0], title: "Second")
        e.moveTask(b, to: lists[0], index: 0)
        let done = try #require(e.state.boards[id]?.str("completionListId"))
        e.moveTask(a, to: done, index: 0, toasts: toasts)
        e.patchList(lists[0], ["wipLimit": 3, "staleDays": 5])
        e.setBoardVotes(id, true, toasts: toasts)
        e.toggleVote(b)
        e.patchBoard(id, ["guide": "## Rules", "labels": [["id": "lb1", "name": "Bug", "tone": "danger"]]])
        e.workToggleLabel([b], "lb1", on: true, toasts: toasts)
        e.dropList(lists[1], before: lists[0])
        try await wait("the edits to go out") { e.pendingCount == 0 }
        #expect(e.rejected == nil)

        // A second device sees all of it.
        let other = try await start()
        try await wait("the other device") { other.state.tasks[b]?.strings("labelIds") == ["lb1"] && other.state.votes[b] != nil }
        let there = try #require(other.state.boards[id])
        #expect(there.strings("listOrder").prefix(2) == [lists[1], lists[0]] && there.string("guide") == "## Rules" && there.bool("votes") && there.string("icon") == "rocket")
        #expect(other.state.tasks[a]?.bool("done") == true && other.state.tasks[a]?.string("listId") == done)
        #expect(other.state.lists[lists[0]]?.int("wipLimit") == 3 && other.state.lists[lists[0]]?.int("staleDays") == 5)
        #expect(BoardSort.voteCount(other.state.votes[b]) == 1)

        // Automations: refused on Free, without a word about upgrading.
        let boardArg: [String: JSONValue] = ["boardId": .string(id)]
        do {
            _ = try await e.mutation("automations:save", ["boardId": .string(id), "name": "Finish", "enabled": true, "trigger": ["type": "due_passed"], "actions": [["type": "notify", "who": "assignees"]]])
            Issue.record("Free saved a rule")
        } catch { #expect(boardErrorText(error) == "Automations are part of the Pro plan. This workspace is on Free.") }

        // The request form and its link.
        #expect(try await e.query("forms:forBoard", boardArg).isNull)
        _ = try await e.mutation("forms:save", ["boardId": .string(id), "enabled": true, "title": "Ask us", "intro": "", "listId": .string(lists[0]), "fieldIds": []])
        let form = try await e.query("forms:forBoard", boardArg)
        #expect(form["title"].string == "Ask us" && form["listId"].string == lists[0])
        let token = try #require(form["token"].string)
        _ = try await e.mutation("forms:rotate", boardArg)
        #expect(try await e.query("forms:forBoard", boardArg)["token"].string != token)

        // Email into the board.
        _ = try await e.query("inbound:address", boardArg)
        _ = try await e.mutation("inbound:setAddress", ["boardId": .string(id), "enabled": true])
        // The local backend usually has no inbound email domain, so there's no address to show.
        let inbound = try await e.query("inbound:address", boardArg)
        #expect(inbound["available"].bool == true ? inbound["address"].string?.contains("@") == true : inbound["address"].isNull)

        // Export, older tasks and who's here.
        let file = try await e.action("dataExport:exportBoard", boardArg)
        let json = try JSONDecoder().decode(JSONValue.self, from: Data(try #require(file["json"].string).utf8))
        #expect(BoardTaskeniFile.isFile(json))
        let back = try BoardTaskeniFile.map(json, ws: ws, me: e.state.userId, members: Array(e.state.users.values), today: T.todayISO(), keepFiles: true, pro: true)
        #expect(Set(back.tasks.map { $0.string("title") }) == ["First", "Second"])
        _ = try await e.query("app:coldCounts", ["wsId": .string(ws), "cutoff": .number(Clock.nowMs - 60 * BoardStale.day)])
        e.showOlder(id, true)
        try await wait("the older tasks") { !e.olderLoading }
        e.showOlder(id, false)
        #expect(e.olderBoards.isEmpty && e.state.tasks[b] != nil)
        let beat = try await e.mutation("presence:heartbeat", ["roomId": .string("board:" + id), "userId": .string(e.state.userId), "sessionId": .string(UUID().uuidString), "interval": 10000])
        #expect(try await e.query("presence:list", ["roomToken": .string(try #require(beat["roomToken"].string))]).array.isEmpty == false)

        guard let file = ProcessInfo.processInfo.environment["TASKENI_LIVE_WS"] else { return }
        try ws.write(toFile: file, atomically: true, encoding: .utf8)
        try await wait("the plan to change", tries: 900) { e.state.workspace?.string("plan") == "pro" }
        _ = try await e.mutation("automations:save", ["boardId": .string(id), "name": "Finish", "enabled": true, "trigger": ["type": "moved_to_list", "listId": .string(done)],
                                                      "actions": [["type": "set_priority", "priority": "high"], ["type": "notify", "who": "assignees"]]])
        var rules = try await e.query("automations:list", boardArg).array
        let rule = try #require(rules.first?["id"].string)
        #expect(rules.first?["name"].string == "Finish" && rules.first?["actions"].array.count == 2)
        _ = try await e.mutation("automations:setEnabled", ["id": .string(rule), "enabled": false])
        rules = try await e.query("automations:list", boardArg).array
        #expect(rules.first?["enabled"].bool == false)
        _ = try await e.mutation("automations:remove", ["id": .string(rule)])
        #expect(try await e.query("automations:list", boardArg).array.isEmpty)

        // Share links.
        let r = try await e.mutation("share:create", ["boardId": .string(id), "expiresInDays": 7, "showPeople": false, "showGuide": true])
        let made = try #require(r["id"].string)
        #expect(r["token"].string?.isEmpty == false)
        _ = try await e.query("share:list", boardArg)
        _ = try await e.mutation("share:revoke", ["id": .string(made)])

        // One task on two boards.
        let second = e.buildBoard(name: "Second", template: template, icon: "code", color: Engine.autoBoardLook(e.state).color, visibility: "workspace")
        let list = try #require(e.state.boards[second]?.strings("listOrder").first)
        e.workPlace([b], second, list, toasts: toasts)
        try await wait("the placement to go out") { e.pendingCount == 0 }
        #expect(e.rejected == nil && Engine.boardColumn(e.state, list).map(\.id) == [b])
    }
}
