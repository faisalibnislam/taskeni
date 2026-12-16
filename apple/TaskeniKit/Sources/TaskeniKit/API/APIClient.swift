import Foundation

/// Errors from the Taskeni REST API, with messages meant to be shown to people as-is.
public enum APIError: Error, Equatable, Sendable, LocalizedError {
    case missingToken
    case unauthorized
    case forbidden(String)
    case notFound(String)
    case badRequest(String)
    case rateLimited(retryAfter: Int?)
    case offline
    case timedOut
    case server(status: Int, message: String)
    case invalidResponse
    case invalidURL

    public var errorDescription: String? {
        switch self {
        case .missingToken:
            return "Add a personal access token in Settings (create one in Taskeni → Settings → API and agents)."
        case .unauthorized:
            return "This token is invalid or was revoked. Paste a new one in Settings."
        case .forbidden(let m):
            return m.isEmpty ? "This token can't do that. Use a token with write access." : m
        case .notFound(let m):
            return m.isEmpty ? "Not found." : m
        case .badRequest(let m):
            return m.isEmpty ? "Taskeni couldn't accept that request." : m
        case .rateLimited(let after):
            if let after { return "Too many requests. Try again in \(after) second\(after == 1 ? "" : "s")." }
            return "Too many requests. Try again in a moment."
        case .offline:
            return "You're offline, or Taskeni can't be reached. Check your connection and the server in Settings."
        case .timedOut:
            return "Taskeni took too long to answer. Try again."
        case .server(let status, let m):
            return m.isEmpty ? "Taskeni had a problem (HTTP \(status)). Try again." : m
        case .invalidResponse:
            return "Taskeni sent a response this app doesn't understand. Is the API site URL right?"
        case .invalidURL:
            return "The server URL in Settings isn't valid."
        }
    }

    /// True for 400s that mean a person or label in the quick-add text didn't resolve.
    public var isUnresolvedReference: Bool {
        guard case .badRequest(let m) = self else { return false }
        return m.contains("has no label") || m.contains("No one called") || m.contains("matches more than one person") || m.contains("can't see the")
    }
}

/// One REST call: method, path under /api/v1, query, JSON body.
public struct Endpoint: Sendable, Equatable {
    public var method: String
    public var path: [String]
    public var query: [URLQueryItem]
    public var body: Data?

    public static let me = Endpoint(method: "GET", path: ["me"], query: [], body: nil)
    public static let boards = Endpoint(method: "GET", path: ["boards"], query: [], body: nil)

    public static func boardSummary(_ board: String) -> Endpoint {
        Endpoint(method: "GET", path: ["boards", board, "summary"], query: [], body: nil)
    }

    public static func tasks(mine: Bool = true, due: DueFilter? = nil, board: String? = nil, includeDone: Bool = false) -> Endpoint {
        var q: [URLQueryItem] = []
        if mine { q.append(URLQueryItem(name: "mine", value: "1")) }
        if let due { q.append(URLQueryItem(name: "due", value: due.rawValue)) }
        if let board { q.append(URLQueryItem(name: "board", value: board)) }
        if includeDone { q.append(URLQueryItem(name: "include_done", value: "1")) }
        return Endpoint(method: "GET", path: ["tasks"], query: q, body: nil)
    }

    public static func search(_ text: String, limit: Int? = nil) -> Endpoint {
        var q = [URLQueryItem(name: "q", value: text)]
        if let limit { q.append(URLQueryItem(name: "limit", value: String(limit))) }
        return Endpoint(method: "GET", path: ["tasks"], query: q, body: nil)
    }

    public static func task(_ keyOrId: String) -> Endpoint {
        Endpoint(method: "GET", path: ["tasks", keyOrId], query: [], body: nil)
    }

    public static func createTask(_ task: NewTask) throws -> Endpoint {
        Endpoint(method: "POST", path: ["tasks"], query: [], body: try JSONCoding.encoder.encode(task))
    }

    public static func updateTask(_ keyOrId: String, _ patch: TaskPatch) throws -> Endpoint {
        Endpoint(method: "PATCH", path: ["tasks", keyOrId], query: [], body: try JSONCoding.encoder.encode(patch))
    }

    public static func addComment(_ keyOrId: String, body: String) throws -> Endpoint {
        Endpoint(method: "POST", path: ["tasks", keyOrId, "comments"], query: [], body: try JSONCoding.encoder.encode(["body": body]))
    }

    /// POST devices/push — register an APNs device token (idempotent).
    public static func registerPush(_ registration: PushRegistration) throws -> Endpoint {
        Endpoint(method: "POST", path: ["devices", "push"], query: [], body: try JSONCoding.encoder.encode(registration))
    }

    /// POST devices/push/remove — forget an APNs device token.
    public static func removePush(token: String) throws -> Endpoint {
        Endpoint(method: "POST", path: ["devices", "push", "remove"], query: [], body: try JSONCoding.encoder.encode(["token": token]))
    }

    /// POST token/revoke — revoke the calling token ("Unlink" in Settings).
    public static let revokeToken = Endpoint(method: "POST", path: ["token", "revoke"], query: [], body: Data("{}".utf8))
}

enum JSONCoding {
    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }
    static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }
}

/// Sends requests to `<apiURL>/api/v1/…` with `Authorization: Bearer tk_…`.
///
/// The token is never logged: this type's descriptions redact it, and nothing here prints.
public struct TaskeniAPI: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public let baseURL: URL
    private let token: String
    private let transport: Transport

    public init(baseURL: URL, token: String, transport: @escaping Transport) {
        self.baseURL = baseURL
        self.token = token
        self.transport = transport
    }

    public init(baseURL: URL, token: String, session: URLSession = TaskeniAPI.defaultSession) {
        self.init(baseURL: baseURL, token: token) { request in try await session.data(for: request) }
    }

    public static let defaultSession: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.timeoutIntervalForResource = 40
        c.waitsForConnectivity = false
        c.httpCookieStorage = nil
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    public var description: String { "TaskeniAPI(\(baseURL.absoluteString), token: \(TokenFormat.redacted(token)))" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["baseURL": baseURL, "token": TokenFormat.redacted(token)]) }

    // MARK: request building

    public func url(for endpoint: Endpoint) throws -> URL {
        guard var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false),
              let scheme = comps.scheme?.lowercased(), scheme == "https" || scheme == "http", comps.host?.isEmpty == false
        else { throw APIError.invalidURL }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        let base = comps.percentEncodedPath.hasSuffix("/") ? String(comps.percentEncodedPath.dropLast()) : comps.percentEncodedPath
        let segments = ["api", "v1"] + endpoint.path
        comps.percentEncodedPath = base + "/" + segments.map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }.joined(separator: "/")
        comps.queryItems = endpoint.query.isEmpty ? nil : endpoint.query
        comps.fragment = nil
        guard let url = comps.url else { throw APIError.invalidURL }
        return url
    }

    public func request(for endpoint: Endpoint) throws -> URLRequest {
        guard TokenFormat.isValid(token) else { throw APIError.missingToken }
        var r = URLRequest(url: try url(for: endpoint))
        r.httpMethod = endpoint.method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue(TaskeniAPI.userAgent, forHTTPHeaderField: "User-Agent")
        if let body = endpoint.body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        r.cachePolicy = .reloadIgnoringLocalCacheData
        r.httpShouldHandleCookies = false
        return r
    }

    public static var userAgent: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        #if os(iOS)
        return "Taskeni-iOS/\(v)"
        #else
        return "Taskeni-macOS/\(v)"
        #endif
    }

    // MARK: sending

    public func send<T: Decodable>(_ endpoint: Endpoint, as: T.Type = T.self) async throws -> T {
        let data = try await sendRaw(endpoint)
        do {
            return try JSONCoding.decoder.decode(T.self, from: data)
        } catch {
            throw APIError.invalidResponse
        }
    }

    public func sendRaw(_ endpoint: Endpoint) async throws -> Data {
        let req = try request(for: endpoint)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(req)
        } catch let e as URLError {
            throw TaskeniAPI.map(e)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw APIError.offline
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        if (200..<300).contains(http.statusCode) { return data }
        throw TaskeniAPI.map(status: http.statusCode, data: data, retryAfter: http.value(forHTTPHeaderField: "Retry-After"))
    }

    public static func map(_ e: URLError) -> APIError {
        switch e.code {
        case .timedOut: return .timedOut
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost,
             .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff, .secureConnectionFailed,
             .serverCertificateUntrusted, .serverCertificateHasBadDate, .appTransportSecurityRequiresSecureConnection:
            return .offline
        case .badURL, .unsupportedURL: return .invalidURL
        default: return .offline
        }
    }

    public static func map(status: Int, data: Data, retryAfter: String?) -> APIError {
        struct Body: Decodable { struct E: Decodable { var message: String? }; var error: E? }
        let message = (try? JSONDecoder().decode(Body.self, from: data))?.error?.message ?? ""
        switch status {
        case 401: return .unauthorized
        case 403: return .forbidden(message)
        case 404: return .notFound(message)
        case 429: return .rateLimited(retryAfter: retryAfter.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) })
        case 400, 409, 422: return .badRequest(message)
        default: return .server(status: status, message: message)
        }
    }

    // MARK: endpoints

    public func me() async throws -> Me { try await send(.me) }
    public func boards() async throws -> BoardsResponse { try await send(.boards) }
    public func boardSummary(_ board: String) async throws -> BoardSummary { try await send(.boardSummary(board)) }
    public func myTasks(due: DueFilter? = nil, board: String? = nil) async throws -> TasksResponse {
        try await send(.tasks(mine: true, due: due, board: board))
    }
    public func search(_ text: String, limit: Int? = nil) async throws -> [TaskSummary] {
        try await send(.search(text, limit: limit), as: SearchResponse.self).results
    }
    public func task(_ keyOrId: String) async throws -> TaskSummary { try await send(.task(keyOrId)) }
    public func createTask(_ task: NewTask) async throws -> TaskSummary { try await send(try .createTask(task)) }
    public func updateTask(_ keyOrId: String, _ patch: TaskPatch) async throws -> TaskSummary {
        try await send(try .updateTask(keyOrId, patch))
    }
    public func setDone(_ keyOrId: String, _ done: Bool) async throws -> TaskSummary {
        try await updateTask(keyOrId, TaskPatch(done: done))
    }
    public func addComment(_ keyOrId: String, body: String) async throws -> CommentResponse {
        try await send(try .addComment(keyOrId, body: body))
    }
    @discardableResult
    public func registerPush(_ registration: PushRegistration) async throws -> OKResponse {
        try await send(try .registerPush(registration))
    }
    @discardableResult
    public func removePush(token: String) async throws -> OKResponse {
        try await send(try .removePush(token: token))
    }
    @discardableResult
    public func revokeToken() async throws -> OKResponse {
        try await send(.revokeToken)
    }
}

/// Personal access tokens look like `tk_` + URL-safe base64.
public enum TokenFormat {
    /// Trims whitespace and a pasted "Bearer " prefix.
    public static func normalize(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.lowercased().hasPrefix("bearer ") { t = String(t.dropFirst(7)).trimmingCharacters(in: .whitespaces) }
        return t
    }

    public static func isValid(_ token: String) -> Bool {
        token.count > 3 && token.count < 512 && token.hasPrefix("tk_")
            && token.dropFirst(3).allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    /// "tk_ab…" — safe to show; never more than the prefix the web app also shows.
    public static func redacted(_ token: String) -> String {
        token.isEmpty ? "none" : String(token.prefix(5)) + "…"
    }
}
