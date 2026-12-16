import Foundation
import Testing
@testable import TaskeniKit

private let token = "tk_abcDEF123_-xyz"
private let base = URL(string: "https://intent-heron-742.convex.site")!

/// Records requests and replays canned responses.
final class MockTransport: @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    var responses: [(Int, String, [String: String])] = []
    var error: URLError?

    var requests: [URLRequest] { lock.withLock { _requests } }

    func callAsFunction(_ r: URLRequest) async throws -> (Data, URLResponse) {
        let next: (Int, String, [String: String])? = lock.withLock {
            _requests.append(r)
            return responses.isEmpty ? nil : responses.removeFirst()
        }
        if let error { throw error }
        let (status, body, headers) = next ?? (200, "{}", [:])
        let resp = HTTPURLResponse(url: r.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        return (Data(body.utf8), resp)
    }
}

private func api(_ mock: MockTransport, base: URL = base) -> TaskeniAPI {
    TaskeniAPI(baseURL: base, token: token) { try await mock($0) }
}

private func json(_ r: URLRequest) throws -> [String: Any] {
    let body = try #require(r.httpBody)
    return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
}

private let taskJSON = """
{"id":"t_1","key":"TSK-42","title":"Write brief","board":"Design","board_id":"b_1","list":"To do","list_id":"l_1",
 "assignees":["Priya Shah"],"priority":"high","labels":["Design"],"due_date":"2026-10-15","due_time":null,"done":false,
 "url":"https://app.taskeni.app/b/b_1/t/t_1"}
"""

@Suite("API client: request building")
struct RequestBuildingTests {
    let client = TaskeniAPI(baseURL: base, token: token) { _ in throw URLError(.badURL) }

    @Test func me() throws {
        let r = try client.request(for: .me)
        #expect(r.httpMethod == "GET")
        #expect(r.url?.absoluteString == "https://intent-heron-742.convex.site/api/v1/me")
        #expect(r.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)")
        #expect(r.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(r.httpBody == nil)
        #expect(r.value(forHTTPHeaderField: "Content-Type") == nil)
    }

    @Test func dueToday() throws {
        let r = try client.request(for: .tasks(mine: true, due: .today))
        #expect(r.url?.absoluteString == "https://intent-heron-742.convex.site/api/v1/tasks?mine=1&due=today")
    }

    @Test func boardFilterAndSearchAreEncoded() throws {
        let r = try client.request(for: .tasks(mine: true, due: .week, board: "Design & Ops"))
        #expect(r.url?.absoluteString == "https://intent-heron-742.convex.site/api/v1/tasks?mine=1&due=week&board=Design%20%26%20Ops")
        let s = try client.request(for: .search("launch plan", limit: 5))
        #expect(s.url?.absoluteString == "https://intent-heron-742.convex.site/api/v1/tasks?q=launch%20plan&limit=5")
    }

    @Test func taskKeyPathSegmentIsEscaped() throws {
        #expect(try client.request(for: .task("TSK-42")).url?.path == "/api/v1/tasks/TSK-42")
        let weird = try client.request(for: .task("a/b?c"))
        #expect(weird.url?.absoluteString == "https://intent-heron-742.convex.site/api/v1/tasks/a%2Fb%3Fc")
        #expect(try client.request(for: .boardSummary("b_1")).url?.path == "/api/v1/boards/b_1/summary")
    }

    @Test func baseWithPathAndTrailingSlash() throws {
        let c = TaskeniAPI(baseURL: URL(string: "http://127.0.0.1:3213/")!, token: token) { _ in throw URLError(.badURL) }
        #expect(try c.request(for: .boards).url?.absoluteString == "http://127.0.0.1:3213/api/v1/boards")
        let p = TaskeniAPI(baseURL: URL(string: "https://example.com/proxy")!, token: token) { _ in throw URLError(.badURL) }
        #expect(try p.request(for: .boards).url?.absoluteString == "https://example.com/proxy/api/v1/boards")
    }

    @Test func createTaskBody() throws {
        let r = try client.request(for: .createTask(NewTask(board: "b_1", title: "Write brief", dueDate: "2026-10-15", priority: "none", labels: [])))
        #expect(r.httpMethod == "POST")
        #expect(r.url?.path == "/api/v1/tasks")
        #expect(r.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try json(r)
        #expect(body["board"] as? String == "b_1")
        #expect(body["title"] as? String == "Write brief")
        #expect(body["due_date"] as? String == "2026-10-15")
        #expect(body["priority"] == nil) // "none" is the default; not sent
        #expect(body["labels"] == nil) // empty arrays are not sent
        #expect(body["list"] == nil)
        #expect(Set(body.keys) == ["board", "title", "due_date"])
    }

    @Test func patchDone() throws {
        let r = try client.request(for: .updateTask("TSK-42", TaskPatch(done: true)))
        #expect(r.httpMethod == "PATCH")
        #expect(r.url?.path == "/api/v1/tasks/TSK-42")
        #expect(try json(r) as NSDictionary == ["done": true] as NSDictionary)
    }

    @Test func comment() throws {
        let r = try client.request(for: .addComment("TSK-42", body: "Looks good"))
        #expect(r.httpMethod == "POST")
        #expect(r.url?.path == "/api/v1/tasks/TSK-42/comments")
        #expect(try json(r)["body"] as? String == "Looks good")
    }

    @Test func pushAndRevoke() throws {
        let reg = PushRegistration(platform: .ios, token: "abcd", environment: .sandbox, bundleId: "app.taskeni.ios")
        let r = try client.request(for: .registerPush(reg))
        #expect(r.httpMethod == "POST")
        #expect(r.url?.path == "/api/v1/devices/push")
        #expect(try json(r) as NSDictionary == ["platform": "ios", "token": "abcd", "environment": "sandbox", "bundleId": "app.taskeni.ios"] as NSDictionary)
        let rm = try client.request(for: .removePush(token: "abcd"))
        #expect(rm.url?.path == "/api/v1/devices/push/remove")
        #expect(try json(rm)["token"] as? String == "abcd")
        let rv = try client.request(for: .revokeToken)
        #expect(rv.httpMethod == "POST")
        #expect(rv.url?.path == "/api/v1/token/revoke")
        #expect(PushRegistration.hex(Data([0x00, 0xAB, 0x10])) == "00ab10")
    }

    @Test func rejectsBadTokenAndURL() {
        let noToken = TaskeniAPI(baseURL: base, token: "") { _ in throw URLError(.badURL) }
        #expect(throws: APIError.missingToken) { try noToken.request(for: .me) }
        let ftp = TaskeniAPI(baseURL: URL(string: "ftp://example.com")!, token: token) { _ in throw URLError(.badURL) }
        #expect(throws: APIError.invalidURL) { try ftp.request(for: .me) }
    }

    @Test func tokenIsNeverInDescriptions() {
        #expect(!String(describing: client).contains(token))
        #expect(!String(reflecting: client).contains(token))
        var dumped = ""
        dump(client, to: &dumped)
        #expect(!dumped.contains(token))
        #expect(TokenFormat.redacted(token) == "tk_ab…")
    }

    @Test func tokenFormat() {
        #expect(TokenFormat.normalize("  Bearer tk_abc  ") == "tk_abc")
        #expect(TokenFormat.isValid("tk_abc-_9"))
        #expect(!TokenFormat.isValid("tk_"))
        #expect(!TokenFormat.isValid("abc"))
        #expect(!TokenFormat.isValid("tk_has space"))
    }
}

@Suite("API client: responses and errors")
struct ResponseTests {
    @Test func decodesTask() async throws {
        let mock = MockTransport()
        mock.responses = [(201, taskJSON, [:])]
        let t = try await api(mock).createTask(NewTask(board: "b_1", title: "Write brief"))
        #expect(t.key == "TSK-42")
        #expect(t.boardId == "b_1")
        #expect(t.dueDate == "2026-10-15")
        #expect(t.dueTime == nil)
        #expect(mock.requests.count == 1)
    }

    @Test func decodesMeAndBoards() async throws {
        let mock = MockTransport()
        mock.responses = [
            (200, #"{"id":"u1","name":"Priya Shah","email":"p@x.com","workspace":{"id":"ws_1","name":"Airly"}}"#, [:]),
            (200, #"{"workspace":{"id":"ws_1","name":"Airly"},"workspaces":[{"id":"ws_1","name":"Airly","role":"owner"}],"boards":[{"id":"b_1","name":"Design","private":false,"lists":[{"id":"l_1","name":"To do"}]}]}"#, [:]),
        ]
        let me = try await api(mock).me()
        #expect(me.name == "Priya Shah")
        #expect(me.workspace?.name == "Airly")
        let boards = try await api(mock).boards()
        #expect(boards.boards.first?.lists.first?.name == "To do")
    }

    @Test("status codes map to friendly errors", arguments: [
        (401, #"{"error":{"message":"That token is invalid or was revoked."}}"#, [String: String](), APIError.unauthorized),
        (403, #"{"error":{"message":"This token is read-only."}}"#, [:], APIError.forbidden("This token is read-only.")),
        (404, #"{"error":{"message":"No task TSK-9."}}"#, [:], APIError.notFound("No task TSK-9.")),
        (400, #"{"error":{"message":"Give the task a title."}}"#, [:], APIError.badRequest("Give the task a title.")),
        (429, #"{"error":{"message":"Too many requests."}}"#, ["Retry-After": "7"], APIError.rateLimited(retryAfter: 7)),
        (500, "oops", [:], APIError.server(status: 500, message: "")),
    ])
    func errors(status: Int, body: String, headers: [String: String], expected: APIError) async {
        let mock = MockTransport()
        mock.responses = [(status, body, headers)]
        await #expect(throws: expected) { try await api(mock).me() }
    }

    @Test func friendlyMessages() {
        #expect(APIError.unauthorized.localizedDescription == "This token is invalid or was revoked. Paste a new one in Settings.")
        #expect(APIError.rateLimited(retryAfter: 7).localizedDescription.contains("7 seconds"))
        #expect(APIError.offline.localizedDescription.contains("offline"))
        #expect(APIError.badRequest("The Design board has no label \"x\".").isUnresolvedReference)
        #expect(!APIError.badRequest("Give the task a title.").isUnresolvedReference)
    }

    @Test func offlineMapping() async {
        let mock = MockTransport()
        mock.error = URLError(.notConnectedToInternet)
        await #expect(throws: APIError.offline) { try await api(mock).me() }
        mock.error = URLError(.timedOut)
        await #expect(throws: APIError.timedOut) { try await api(mock).me() }
    }

    @Test func garbageIsInvalidResponse() async {
        let mock = MockTransport()
        mock.responses = [(200, "<html>", [:])]
        await #expect(throws: APIError.invalidResponse) { try await api(mock).me() }
    }

    @Test func quickAddRetriesWithoutUnknownLabel() async throws {
        let mock = MockTransport()
        mock.responses = [
            (400, #"{"error":{"message":"The Design board has no label \"nope\". Its labels: Bug."}}"#, [:]),
            (201, taskJSON, [:]),
        ]
        let out = try await QuickAddService.create("Write brief #nope !high", boardID: "b_1", api: api(mock), today: "2026-10-14")
        #expect(out.task.key == "TSK-42")
        #expect(out.note?.contains("Left it in the title") == true)
        let second = try json(mock.requests[1])
        #expect(second["title"] as? String == "Write brief #nope")
        #expect(second["priority"] as? String == "high")
        #expect(second["labels"] == nil)
    }

    @Test func quickAddSendsOneClientKeyForBothAttempts() async throws {
        let mock = MockTransport()
        mock.responses = [
            (400, #"{"error":{"message":"The Design board has no label \"nope\". Its labels: Bug."}}"#, [:]),
            (201, taskJSON, [:]),
        ]
        _ = try await QuickAddService.create("Write brief #nope", boardID: "b_1", api: api(mock), today: "2026-10-14", clientKey: "key-1")
        #expect(try json(mock.requests[0])["client_key"] as? String == "key-1")
        #expect(try json(mock.requests[1])["client_key"] as? String == "key-1")
        // Without one, each create still gets its own key.
        let other = MockTransport()
        other.responses = [(201, taskJSON, [:]), (201, taskJSON, [:])]
        _ = try await QuickAddService.create("A", boardID: "b_1", api: api(other))
        _ = try await QuickAddService.create("A", boardID: "b_1", api: api(other))
        let keys = try other.requests.map { try json($0)["client_key"] as? String }
        #expect(keys[0] != nil && keys[0] != keys[1])
    }
}
