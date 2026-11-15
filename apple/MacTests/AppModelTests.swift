import XCTest
import TaskeniKit
@testable import Taskeni

private actor Replies {
    private var waiting: [String: [CheckedContinuation<(Data, URLResponse), Error>]] = [:]
    private(set) var calls: [String] = []

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let key = "\(request.httpMethod ?? "GET") \(request.url!.path)"
        calls.append(key)
        return try await withCheckedThrowingContinuation { waiting[key, default: []].append($0) }
    }

    func count(_ key: String) -> Int { waiting[key]?.count ?? 0 }

    func reply(_ key: String, body: String = "{}", status: Int = 200, index: Int = 0) {
        guard let pending = waiting[key], pending.indices.contains(index) else { return }
        let next = waiting[key]!.remove(at: index)
        next.resume(returning: (Data(body.utf8), HTTPURLResponse(url: URL(string: "https://test.invalid")!, statusCode: status, httpVersion: nil, headerFields: nil)!))
    }
}

@MainActor
final class AppModelTests: XCTestCase {
    private let homeRequest = "GET /api/v1/home"
    private let boardsRequest = "GET /api/v1/boards"
    private let editRequest = "PATCH /api/v1/tasks/TSK-1"
    private let task = TaskSummary(id: "t1", key: "TSK-1", title: "First", boardId: "b1", dueDate: "2026-11-15")

    private func makeModel(_ replies: Replies) -> AppModel {
        let prefs = Preferences(defaults: UserDefaults(suiteName: "taskeni-mac-tests-\(UUID())")!)
        prefs.serverMode = .custom
        prefs.customAppURL = "https://test.invalid"
        prefs.customAPIURL = "https://test.invalid"
        let api = TaskeniAPI(baseURL: URL(string: "https://test.invalid")!, token: "tk_test") { try await replies.send($0) }
        return AppModel(session: TaskeniSession(prefs: prefs), api: api)
    }

    private func waitFor(_ replies: Replies, _ key: String, count: Int = 1) async throws {
        for _ in 0..<200 {
            if await replies.count(key) >= count { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("No request for \(key)")
        throw URLError(.timedOut)
    }

    private func encoded<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return String(data: try encoder.encode(value), encoding: .utf8)!
    }

    private func home() throws -> String {
        try encoded(HomeData(today: "2026-11-15", workspace: .init(id: "w1", name: "Workspace", role: "owner", plan: "free"),
                             me: .init(id: "u1", name: "Person", color: "gray", avatar: nil, email: "p@test.invalid"),
                             counts: .init(overdue: 0, today: 1, upcoming: 0, later: 0, doneToday: 0),
                             overdue: [], dueToday: [task], upcoming: [], later: [], boards: [], unread: 0))
    }

    func testAccountChangeDiscardsLateBoardsAndErrors() async throws {
        let replies = Replies(); let model = makeModel(replies)
        let boards = Task { await model.refreshBoards() }
        let inbox = Task { await model.refreshInbox() }
        try await waitFor(replies, boardsRequest)
        try await waitFor(replies, "GET /api/v1/notifications")
        model.resetSessionData()
        await replies.reply(boardsRequest, body: #"{"workspace":{"id":"old","name":"Old"},"workspaces":[],"boards":[{"id":"b1","name":"Private old board","private":true,"lists":[]}]}"#)
        await replies.reply("GET /api/v1/notifications", status: 500)
        await boards.value; await inbox.value
        XCTAssertTrue(model.boards.isEmpty)
        XCTAssertNil(model.workspaceName)
        XCTAssertNil(model.inboxError)
        XCTAssertFalse(model.isLoadingBoards)
    }

    func testNewestBoardRequestWins() async throws {
        let replies = Replies(); let model = makeModel(replies)
        let first = Task { await model.refreshBoards() }
        try await waitFor(replies, boardsRequest)
        let second = Task { await model.refreshBoards() }
        try await waitFor(replies, boardsRequest, count: 2)
        await replies.reply(boardsRequest, body: #"{"workspace":{"id":"w1","name":"Latest"},"workspaces":[],"boards":[]}"#, index: 1)
        await second.value
        await replies.reply(boardsRequest, body: #"{"workspace":{"id":"w1","name":"Stale"},"workspaces":[],"boards":[]}"#)
        await first.value
        XCTAssertEqual(model.workspaceName, "Latest")
    }

    func testStalePollAndRepeatedClickCannotUndoCompletion() async throws {
        let replies = Replies(); let model = makeModel(replies)
        let load = Task { await model.refreshTasks() }
        try await waitFor(replies, homeRequest)
        await replies.reply(homeRequest, body: try home()); await load.value
        let poll = Task { await model.refreshTasks() }
        try await waitFor(replies, homeRequest)
        let edit = Task { await model.setDone(task, true) }
        try await waitFor(replies, editRequest)
        await model.setDone(task, true)
        XCTAssertEqual(model.doneToday, 1)
        await replies.reply(homeRequest, body: try home()); await poll.value
        XCTAssertEqual(model.today.first?.done, true)
        var done = task; done.done = true
        await replies.reply(editRequest, body: try encoded(done)); await edit.value
        await model.setDone(task, true) // an old row reference must not increment again
        XCTAssertEqual(model.doneToday, 1)
        let calls = await replies.calls
        XCTAssertEqual(calls.filter { $0 == editRequest }.count, 1)
    }

    func testLateFailedEditCannotChangeNewAccountCounts() async throws {
        let replies = Replies(); let model = makeModel(replies)
        let edit = Task { await model.setDone(task, true) }
        try await waitFor(replies, editRequest)
        model.resetSessionData()
        await replies.reply(editRequest, status: 500); await edit.value
        XCTAssertEqual(model.doneToday, 0)
        XCTAssertNil(model.dueError)
    }
}
