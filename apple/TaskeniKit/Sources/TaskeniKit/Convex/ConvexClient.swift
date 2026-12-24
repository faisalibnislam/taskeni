import CryptoKit
import Foundation

/// Calls the same Convex functions the web app uses (queries, mutations, actions) over Convex's
/// HTTP API, signed in as the person this device is linked to.
///
/// The app trades its device token for an ordinary Convex Auth session (the "device" provider in
/// convex/auth.ts), keeps the session's refresh token in the Keychain, and renews the short-lived
/// sign-in token as needed. Unlinking the device (revoking the token) ends the session too.
public actor ConvexClient {
    public enum Failure: Error, LocalizedError, Equatable {
        /// A ConvexError thrown by the function: its message is meant for people.
        case function(String)
        case signedOut
        case offline
        case server(String)

        public var errorDescription: String? {
            switch self {
            case .function(let m): return m
            case .signedOut: return "This device isn't signed in anymore. Sign in again."
            case .offline: return "You're offline, or Taskeni can't be reached. Check your connection."
            case .server(let m): return m.isEmpty ? "Taskeni had a problem. Try again." : m
            }
        }
    }

    public nonisolated let cloudURL: URL
    private let deviceToken: String
    private let account: String
    private let session: URLSession
    private var jwt: String?
    private var jwtExpiry = Date.distantPast
    private var signingIn: Task<String, Error>?

    static let keychainService = "app.taskeni.convex"

    /// Like the REST session, but with room for slow actions (Keni AI answers can take a minute).
    public static let defaultSession: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 120
        c.timeoutIntervalForResource = 180
        c.waitsForConnectivity = false
        c.httpCookieStorage = nil
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    public init(server: ServerConfig, deviceToken: String, session: URLSession = ConvexClient.defaultSession) {
        cloudURL = Self.cloudURL(for: server.apiURL)
        self.deviceToken = deviceToken
        account = Self.sessionAccount(server: server, token: deviceToken)
        self.session = session
    }

    /// The Keychain account a session is saved under: one per server and device token, so signing in
    /// as someone else (or reinstalling the app, which keeps Keychain items) can never pick up the
    /// session of the account that was here before.
    static func sessionAccount(server: ServerConfig, token: String) -> String {
        let hash = SHA256.hash(data: Data(token.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return TokenStore.account(for: server.apiURL) + "#" + hash
    }

    /// The deployment's function URL for its HTTP-actions URL: https://x.convex.site →
    /// https://x.convex.cloud; the local backend serves functions one port below its site.
    public static func cloudURL(for apiURL: URL) -> URL {
        guard var c = URLComponents(url: apiURL, resolvingAgainstBaseURL: false) else { return apiURL }
        if let host = c.host, host.hasSuffix(".convex.site") {
            c.host = String(host.dropLast(".convex.site".count)) + ".convex.cloud"
        } else if let port = c.port, ["127.0.0.1", "localhost"].contains(c.host ?? "") {
            c.port = port - 1
        }
        c.path = ""
        return c.url ?? apiURL
    }

    // MARK: calls

    public func query(_ path: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await call("query", path, args)
    }

    @discardableResult
    public func mutation(_ path: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await call("mutation", path, args)
    }

    @discardableResult
    public func action(_ path: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await call("action", path, args)
    }

    /// Writes through the web app's sync endpoint (`sync:apply`), one op per change:
    /// `{c: collection, id, op: "put" | "del", f: fields}`.
    public func apply(_ ops: [JSONValue]) async throws {
        try await mutation("sync:apply", ["ops": .array(ops)])
    }

    public static func op(_ collection: String, _ id: String, _ fields: [String: JSONValue]) -> JSONValue {
        ["c": .string(collection), "id": .string(id), "op": "put", "f": .object(fields)]
    }

    public static func deleteOp(_ collection: String, _ id: String) -> JSONValue {
        ["c": .string(collection), "id": .string(id), "op": "del"]
    }

    private func call(_ kind: String, _ path: String, _ args: [String: JSONValue], retried: Bool = false) async throws -> JSONValue {
        let token = try await validJWT()
        do {
            return try await send(kind, path, .object(args), auth: token)
        } catch Failure.signedOut where !retried {
            // The session ended (signed out everywhere, password changed): open a new one.
            dropSession()
            return try await call(kind, path, args, retried: true)
        }
    }

    private func send(_ kind: String, _ path: String, _ args: JSONValue, auth: String?) async throws -> JSONValue {
        var req = URLRequest(url: cloudURL.appendingPathComponent("api").appendingPathComponent(kind))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let auth { req.setValue("Bearer \(auth)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONEncoder().encode(JSONValue.object(["path": .string(path), "args": args, "format": "json"]))
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch let e as URLError where [.notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .timedOut, .dataNotAllowed].contains(e.code) {
            throw Failure.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = (try? JSONDecoder().decode(JSONValue.self, from: data)) ?? .null
        if status == 401 || status == 403 { throw Failure.signedOut }
        if body["status"].string == "success" { return body["value"] }
        if body["status"].string == "error" {
            if let message = body["errorData"].string {
                if Self.signedOutMessages.contains(message) { throw Failure.signedOut }
                throw Failure.function(message)
            }
            let raw = body["errorMessage"].string ?? ""
            if raw.contains("Unauthenticated") || raw.contains("Could not verify OIDC token") { throw Failure.signedOut }
            throw Failure.server("")
        }
        let code = body["code"].string ?? ""
        if code.contains("Unauthenticated") || code.contains("InvalidAuthHeader") || code.contains("NoAuthProvider") { throw Failure.signedOut }
        throw Failure.server(status == 0 ? "" : "Taskeni had a problem (HTTP \(status)). Try again.")
    }

    private static let signedOutMessages: Set<String> = ["Sign in to continue.", "Enter the code from your authenticator app to continue."]

    // MARK: session

    /// The session's sign-in token and when it expires, renewed when under a minute is left.
    /// The native app hands it to its live (WebSocket) connection and asks again before expiry.
    public func sessionToken() async throws -> (token: String, expires: Date) {
        let token = try await validJWT()
        return (token, jwtExpiry)
    }

    private func validJWT() async throws -> String {
        if let jwt, jwtExpiry > Date().addingTimeInterval(60) { return jwt }
        if let signingIn { return try await signingIn.value }
        let task = Task { try await self.openSession() }
        signingIn = task
        defer { signingIn = nil }
        return try await task.value
    }

    private func openSession() async throws -> String {
        // Renew the existing session when there is one; otherwise sign in with the device token.
        if let refresh = Keychain.read(service: Self.keychainService, account: account, group: nil),
           let tokens = try? await send("action", "auth:signIn", ["refreshToken": .string(refresh)], auth: nil)["tokens"],
           let token = tokens["token"].string {
            store(tokens)
            return token
        }
        let result = try await send("action", "auth:signIn", ["provider": "device", "params": ["token": .string(deviceToken)]], auth: nil)
        guard let token = result["tokens"]["token"].string else { throw Failure.signedOut }
        store(result["tokens"])
        try await send("mutation", "devices:confirmDeviceSession", ["token": .string(deviceToken)], auth: token)
        return token
    }

    private func store(_ tokens: JSONValue) {
        jwt = tokens["token"].string
        jwtExpiry = jwt.flatMap(Self.expiry) ?? Date().addingTimeInterval(15 * 60)
        if let refresh = tokens["refreshToken"].string {
            Keychain.write(refresh, service: Self.keychainService, account: account, group: nil, label: "Taskeni session")
        }
    }

    private func dropSession() {
        jwt = nil
        jwtExpiry = .distantPast
        Keychain.delete(service: Self.keychainService, account: account, group: nil)
    }

    /// Forget the session on this device (signing out, switching workspace).
    public func signOut() {
        dropSession()
    }

    /// Forgets the session older versions saved per server (now each device token has its own, which
    /// `signOut()` forgets).
    public static func forgetSession(for server: ServerConfig) {
        Keychain.delete(service: keychainService, account: TokenStore.account(for: server.apiURL), group: nil)
    }

    /// The `exp` claim of a JWT.
    static func expiry(_ jwt: String) -> Date? {
        let parts = jwt.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let exp = (try? JSONDecoder().decode(JSONValue.self, from: data))?["exp"].double else { return nil }
        return Date(timeIntervalSince1970: exp)
    }
}

public extension TaskeniSession {
    /// The client for the Convex functions, signed in as this device's account. One per server and
    /// token, so the session's refresh token is only ever renewed by one client at a time.
    func convex() -> ConvexClient? {
        guard let token else { return nil }
        return ConvexClientCache.shared.client(server: server, token: token)
    }
}

final class ConvexClientCache: @unchecked Sendable {
    static let shared = ConvexClientCache()
    private let lock = NSLock()
    private var key: String?
    private var current: ConvexClient?

    func client(server: ServerConfig, token: String) -> ConvexClient {
        lock.lock()
        defer { lock.unlock() }
        let k = server.apiURL.absoluteString + "|" + token
        if k == key, let current { return current }
        let fresh = ConvexClient(server: server, deviceToken: token)
        key = k
        current = fresh
        return fresh
    }
}
