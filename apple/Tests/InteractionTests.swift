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

    func testLegacyDraftRecoveryRequiresMatchingUserAndWorkspace() throws {
        let verified = HomeData(today: "2026-11-15", workspace: .init(id: "w1", name: "Workspace", role: "owner", plan: "free"),
                                me: .init(id: "u1", name: "Person", color: "gray", avatar: nil, email: "p@test.invalid"),
                                counts: .init(overdue: 0, today: 0, upcoming: 0, later: 0, doneToday: 0),
                                overdue: [], dueToday: [], upcoming: [], later: [], boards: [], unread: 0)
        let draft = BoardStore.FailedAdd(title: "Keep this draft", listId: "l1", due: "2026-11-16", clientKey: "original-key")
        struct OldCache: Encodable {
            var home: HomeData
            var failedBoardAdds: [String: [BoardStore.FailedAdd]]
        }
        let api = URL(string: "https://api.taskeni.test")!
        let legacyName = "api.taskeni.test-w1.json"
        let data = try JSONEncoder().encode(OldCache(home: verified, failedBoardAdds: ["b1": [draft]]))
        let recovered = try XCTUnwrap(AppState.recoverableDrafts(in: data, fileName: legacyName, for: verified, apiBase: api)?["b1"]?.first)
        XCTAssertEqual(recovered.id, draft.id)
        XCTAssertEqual(recovered.clientKey, "original-key")
        XCTAssertEqual(recovered.due, "2026-11-16")
        var other = verified
        other.me.id = "u2"
        XCTAssertNil(AppState.recoverableDrafts(in: data, fileName: legacyName, for: other, apiBase: api))
        other = verified
        other.workspace.id = "w2"
        XCTAssertNil(AppState.recoverableDrafts(in: data, fileName: legacyName, for: other, apiBase: api))
        // An old file without a recorded server is trusted only under its own server's legacy name.
        XCTAssertNil(AppState.recoverableDrafts(in: data, fileName: "other.host-w1.json", for: verified, apiBase: api))
    }

    func testRelinkedAccountRecoversDraftsFromItsPreviousTokenSnapshot() throws {
        // "Link again" mints a new token, so the snapshot moves to a new file. Drafts saved under
        // the old token must follow the same user, workspace and server, and nobody else.
        let verified = HomeData(today: "2026-11-15", workspace: .init(id: "w1", name: "Workspace", role: "owner", plan: "free"),
                                me: .init(id: "u1", name: "Person", color: "gray", avatar: nil, email: "p@test.invalid"),
                                counts: .init(overdue: 0, today: 0, upcoming: 0, later: 0, doneToday: 0),
                                overdue: [], dueToday: [], upcoming: [], later: [], boards: [], unread: 0)
        let draft = BoardStore.FailedAdd(title: "Typed before relinking", listId: "l1", due: nil, clientKey: "k1")
        struct TokenCache: Encodable {
            var home: HomeData
            var failedBoardAdds: [String: [BoardStore.FailedAdd]]
            var apiBase: URL
        }
        let api = URL(string: "https://api.taskeni.test")!
        let data = try JSONEncoder().encode(TokenCache(home: verified, failedBoardAdds: ["b1": [draft]], apiBase: api))
        XCTAssertEqual(AppState.recoverableDrafts(in: data, fileName: "0a1b2c.json", for: verified, apiBase: api)?["b1"]?.first?.clientKey, "k1")
        XCTAssertNil(AppState.recoverableDrafts(in: data, fileName: "0a1b2c.json", for: verified, apiBase: URL(string: "https://elsewhere.test")!))
        var other = verified
        other.me.id = "u2"
        XCTAssertNil(AppState.recoverableDrafts(in: data, fileName: "0a1b2c.json", for: other, apiBase: api))
    }

    func testEveryIconNameInTheAppIsDrawn() throws {
        // A name missing from TKIcons.json draws nothing, leaving an invisible button.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let pattern = try NSRegularExpression(pattern: #"TKIcon(?:Button)?\((?:icon: )?"([a-z0-9-]+)""#)
        var checked = 0
        for folder in ["App", "iOS"] {
            let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift", let source = try? String(contentsOf: file, encoding: .utf8) else { continue }
                for match in pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                    let name = (source as NSString).substring(with: match.range(at: 1))
                    checked += 1
                    XCTAssertNotNil(TKIconLibrary.icon(name), "\(file.lastPathComponent) uses icon \"\(name)\", which isn't in TKIcons.json")
                }
            }
        }
        XCTAssertGreaterThan(checked, 50, "The source scan found the app's icons")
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

    /// Search is a tab on iPhone too (iOS 26 `Tab(role: .search)`), so a search link selects it.
    func testCompactSearchOpensTheSearchTab() {
        let router = Router(section: .boards)
        router.openWebPath("/search")
        XCTAssertFalse(router.showSearch)
        XCTAssertEqual(router.section, .search)
    }

    /// On iPhone, workspace pages are pushed inside the current tab; on iPad they're sidebar tabs.
    func testWorkspacePagesPushOnPhoneAndSelectOnPad() {
        let phone = Router(section: .inbox)
        phone.go(.settings)
        XCTAssertEqual(phone.section, .inbox)
        XCTAssertEqual(phone.inboxPath, [.section(.settings)])
        phone.go(.settings)
        XCTAssertEqual(phone.inboxPath, [.section(.settings)], "Settings shouldn't be pushed twice")
        let pad = Router(section: .inbox, sidebar: true)
        pad.go(.settings)
        XCTAssertEqual(pad.section, .settings)
        XCTAssertTrue(pad.inboxPath.isEmpty)
    }

    /// My tasks keeps its own stack: a task opened there doesn't land on Home's.
    func testMyTasksHasItsOwnPath() {
        let router = Router(section: .myTasks)
        router.openTask("TSK-1")
        XCTAssertEqual(router.myTasksPath, [.task("TSK-1")])
        XCTAssertTrue(router.homePath.isEmpty)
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
