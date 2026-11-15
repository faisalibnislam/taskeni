import XCTest
import TaskeniKit
@testable import Taskeni

/// Controlled replies reproduce stale polls and overlapping writes without a live account.
private actor Replies {
    private var waiting: [String: [CheckedContinuation<(Data, URLResponse), Error>]] = [:]
    private(set) var calls: [String] = []

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let key = "\(request.httpMethod ?? "GET") \(request.url!.path)"
        calls.append(key)
        return try await withCheckedThrowingContinuation { waiting[key, default: []].append($0) }
    }

    func count(_ key: String) -> Int { waiting[key]?.count ?? 0 }

    func reply(_ key: String, body: String = "{}", status: Int = 200) {
        guard waiting[key]?.isEmpty == false else { return }
        let next = waiting[key]!.removeFirst()
        next.resume(returning: (Data(body.utf8), HTTPURLResponse(url: URL(string: "https://test.invalid")!, statusCode: status, httpVersion: nil, headerFields: nil)!))
    }

    func finish() {
        let pending = waiting.values.flatMap { $0 }
        waiting = [:]
        for continuation in pending { continuation.resume(throwing: URLError(.cancelled)) }
    }
}

@MainActor
final class InteractionTests: XCTestCase {
    private let boardRequest = "GET /api/v1/boards/b1"
    private func board(_ done1: Bool = false, _ done2: Bool = false) -> String {
        let tasks = [BoardTask(id: "t1", key: "TSK-1", title: "First", listId: "l1", order: 0, done: done1),
                     BoardTask(id: "t2", key: "TSK-2", title: "Second", listId: "l1", order: 1, done: done2),
                     BoardTask(id: "sub", key: "TSK-3", title: "Child", listId: "l1", order: 2, parentId: "t1")]
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let encoded = String(data: try! encoder.encode(tasks), encoding: .utf8)!
        return """
        {"id":"b1","name":"Board","description":"","icon":"columns-3","private":false,"lists":[{"id":"l1","name":"To do","open":2,"total":2},{"id":"l2","name":"Doing","open":0,"total":0}],"labels":[],"people":[],"open":2,"done":0,"overdue":0,"tasks":\(encoded)}
        """
    }

    private func waitFor(_ replies: Replies, _ key: String, count: Int = 1) async throws {
        for _ in 0..<200 {
            if await replies.count(key) >= count { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("No request for \(key)")
        throw URLError(.timedOut)
    }

    private func makeStore(_ replies: Replies) async throws -> BoardStore {
        let api = TaskeniAPI(baseURL: URL(string: "https://test.invalid")!, token: "tk_test") { try await replies.send($0) }
        AppState.shared.failedBoardAdds = [:]
        let store = BoardStore(boardId: "b1", state: .shared, api: api)
        let loading = Task { await store.load() }
        try await waitFor(replies, boardRequest)
        await replies.reply(boardRequest, body: board())
        await loading.value
        return store
    }

    func testOpeningAnotherSidebarBoardClearsOldTask() {
        let router = Router(section: .board("old"), sidebar: true)
        router.boardsPath = [.task("TSK-1")]
        router.openBoard("new")
        XCTAssertEqual(router.section, .board("new"))
        XCTAssertTrue(router.boardsPath.isEmpty)
    }

    func testClearingDefaultBoardForgetsItsName() {
        // A workspace switch clears the default board; its name must not label the next workspace.
        let state = AppState.shared
        state.prefs.defaultBoardName = "Old workspace board"
        state.defaultBoardID = "b_old"
        state.defaultBoardID = nil
        XCTAssertNil(state.prefs.defaultBoardID)
        XCTAssertNil(state.prefs.defaultBoardName)
    }

    func testCompactSearchUsesSheetAndKeepsCurrentPage() {
        let router = Router(section: .boards)
        router.openWebPath("/search")
        XCTAssertTrue(router.showSearch)
        XCTAssertEqual(router.section, .boards)
    }

    func testBoardExcludesSubtasks() async throws {
        let replies = Replies()
        let store = try await makeStore(replies)
        XCTAssertEqual(store.tasks.map(\.id), ["t1", "t2"])
        await replies.finish()
    }

    func testFilteredMoveUsesPositionInFullList() async throws {
        let replies = Replies()
        let store = try await makeStore(replies)
        store.search = "Second"
        store.move("t2", to: "l1", index: 0)
        try await waitFor(replies, "POST /api/v1/tasks/TSK-2/move")
        XCTAssertEqual(store.tasks.sorted { $0.order < $1.order }.map(\.id), ["t2", "t1"])
        await replies.reply("POST /api/v1/tasks/TSK-2/move", status: 500)
        try await waitFor(replies, boardRequest)
        await replies.reply(boardRequest, body: board())
        await replies.finish()
    }

    func testPollCannotReplacePendingEditAndFailureKeepsOtherEdit() async throws {
        let replies = Replies()
        let store = try await makeStore(replies)
        let polling = Task { await store.load(quietly: true) }
        try await waitFor(replies, boardRequest)
        store.setDone("t1", true)
        store.setDone("t2", true)
        try await waitFor(replies, "PATCH /api/v1/tasks/TSK-1")
        try await waitFor(replies, "PATCH /api/v1/tasks/TSK-2")
        await replies.reply(boardRequest, body: board())
        await polling.value
        XCTAssertTrue(store.tasks.allSatisfy(\.done), "A stale poll must not erase either edit")
        await replies.reply("PATCH /api/v1/tasks/TSK-1", status: 500)
        for _ in 0..<100 where store.pendingEdits.contains("t1") { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(store.tasks.first { $0.id == "t1" }?.done, false)
        XCTAssertEqual(store.tasks.first { $0.id == "t2" }?.done, true, "Rollback must not erase another pending write")
        await replies.reply("PATCH /api/v1/tasks/TSK-2", status: 500)
        try await waitFor(replies, boardRequest)
        await replies.reply(boardRequest, body: board())
        await replies.finish()
    }

    func testFailedCreationRetainsTitleListAndDateForRetry() async throws {
        let replies = Replies()
        let store = try await makeStore(replies)
        store.addTask("Keep this draft !high", list: "l2", due: "2026-12-01")
        try await waitFor(replies, "POST /api/v1/tasks")
        await replies.reply("POST /api/v1/tasks", status: 500)
        try await waitFor(replies, boardRequest)
        await replies.reply(boardRequest, body: board())
        let draft = try XCTUnwrap(store.failedAdds.first)
        XCTAssertEqual(draft.title, "Keep this draft !high")
        XCTAssertEqual(draft.listId, "l2")
        XCTAssertEqual(draft.due, "2026-12-01")
        XCTAssertFalse(store.tasks.contains { $0.id.hasPrefix("pending-") })
        await replies.finish()
    }
}
