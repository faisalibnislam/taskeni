import Foundation

/// Signing in from the apps without a web view: email and password (and creating an account and
/// resetting a password), Google and Apple through the system sign-in sheet, and the two-step
/// code. It talks to Convex Auth directly (`auth:signIn`), then links this device to a workspace
/// (`devices:link`), which gives the app its device token; everything after that runs on the token
/// (`ConvexClient`).
public actor NativeAuth {
    public enum Failure: Error, LocalizedError, Equatable {
        case message(String)
        case cancelled
        public var errorDescription: String? {
            switch self {
            case .message(let m): return m
            case .cancelled: return "Sign-in was cancelled."
            }
        }
    }

    /// A signed-in session, before the device is linked.
    public struct Session: Sendable {
        public let token: String
        public let refreshToken: String?
    }

    /// Where the person is after signing in.
    public enum Stage: Sendable, Equatable {
        /// Needs the 6-digit code (or a backup code).
        case secondStep(email: String)
        /// Signed in, with workspaces to choose from (the saved one first), or none yet.
        case ready(workspaces: [WorkspaceChoice], current: String?, onboarding: Bool, name: String)
    }

    public struct WorkspaceChoice: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String

        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// A pending invitation to someone else's workspace, read with the workspaces after signing in.
    public struct InvitationChoice: Sendable, Equatable, Identifiable {
        public let id: String
        public let workspaceId: String
        public let workspaceName: String
        public let invitedBy: String?
        public let role: String

        public init(id: String, workspaceId: String, workspaceName: String, invitedBy: String?, role: String) {
            self.id = id
            self.workspaceId = workspaceId
            self.workspaceName = workspaceName
            self.invitedBy = invitedBy
            self.role = role
        }
    }

    /// Invitations waiting for the signed-in person (filled in with each `Stage.ready`).
    public private(set) var invitations: [InvitationChoice] = []

    public nonisolated let cloudURL: URL
    private let server: ServerConfig
    private let urlSession: URLSession
    private var session: Session?

    public init(server: ServerConfig, urlSession: URLSession = ConvexClient.defaultSession) {
        self.server = server
        cloudURL = ConvexClient.cloudURL(for: server.apiURL)
        self.urlSession = urlSession
    }

    // MARK: email and password

    public func signIn(email: String, password: String) async throws -> Stage {
        try await start("password", ["email": .string(email), "password": .string(password), "flow": "signIn"])
    }

    public func signUp(name: String, email: String, password: String) async throws -> Stage {
        try await start("password", ["email": .string(email), "password": .string(password), "name": .string(name), "flow": "signUp"])
    }

    /// Emails an 8-digit reset code.
    public func requestReset(email: String) async throws {
        _ = try await call("action", "auth:signIn", ["provider": "password", "params": ["email": .string(email), "flow": "reset"]], auth: nil)
    }

    /// Sets the new password with the emailed code, and signs in.
    public func reset(email: String, code: String, newPassword: String) async throws -> Stage {
        try await start("password", ["email": .string(email), "code": .string(code), "newPassword": .string(newPassword), "flow": "reset-verification"])
    }

    // MARK: Google and Apple (system sign-in sheet)

    /// Step one: the page to open in the system sign-in sheet, and the verifier to finish with.
    /// `/oauth/done?app=ios` sends the sheet straight back to `taskeni://auth-callback?code=…`.
    public func oauthStart(_ provider: String) async throws -> (url: URL, verifier: String) {
        let r = try await call("action", "auth:signIn", ["provider": .string(provider), "params": ["redirectTo": "/oauth/done?app=ios&path=%2Fsignin"]], auth: nil)
        guard let redirect = r["redirect"].string.flatMap(URL.init(string:)), let verifier = r["verifier"].string else {
            throw Failure.message("Couldn't start signing in. Try again.")
        }
        return (OAuthHandoff.startURL(for: redirect, appURL: server.appURL), verifier)
    }

    /// Step two: the code from `taskeni://auth-callback?code=…` and the verifier from step one.
    public func oauthFinish(callback: URL, verifier: String) async throws -> Stage {
        guard OAuthHandoff.isCallback(callback),
              let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else { throw Failure.message("Sign-in didn't finish. Try again.") }
        let r = try await call("action", "auth:signIn", ["params": ["code": .string(code)], "verifier": .string(verifier)], auth: nil)
        return try await opened(r)
    }

    /// Sign in with Apple's own sheet (iPhone/iPad): the identity token Apple gave the app.
    public func appleNative(identityToken: String, rawNonce: String, name: String?) async throws -> Stage {
        var params: [String: JSONValue] = ["identityToken": .string(identityToken), "nonce": .string(rawNonce)]
        if let name, !name.isEmpty { params["name"] = .string(name) }
        return try await start("apple-native", params)
    }

    // MARK: after signing in

    /// The second sign-in step: an authenticator code or a backup code.
    /// How many backup codes are left, when the last second step used one.
    public private(set) var backupCodesLeft: Int?

    public func verifySecondStep(_ code: String) async throws -> Stage {
        guard let token = session?.token else { throw Failure.message("Sign in again.") }
        let r = try await call("mutation", "account:verifySecondStep", ["code": .string(code)], auth: token)
        backupCodesLeft = r["usedBackup"].bool == true ? r["backupLeft"].double.map { Int($0) } : nil
        return try await stage()
    }

    /// Makes a workspace (for someone new) and returns its id.
    public func createWorkspace(id: String, name: String, timezone: String) async throws {
        guard let token = session?.token else { throw Failure.message("Sign in again.") }
        _ = try await call("mutation", "sync:apply", ["ops": [[
            "c": "workspaces", "id": .string(id), "op": "put",
            "f": ["name": .string(name), "icon": .string(String(name.prefix(1)).uppercased()), "timezone": .string(timezone), "defaultVisibility": "workspace"],
        ]]], auth: token)
    }

    /// Joins the workspace an invitation is for and returns that workspace's id.
    public func acceptInvitation(_ id: String) async throws -> String {
        guard let token = session?.token else { throw Failure.message("Sign in again.") }
        let r = try await call("mutation", "account:acceptInvitation", ["invitationId": .string(id)], auth: token)
        let ws = r["wsId"].string ?? invitations.first { $0.id == id }?.workspaceId ?? ""
        invitations.removeAll { $0.id == id }
        return ws
    }

    /// Turns an invitation down.
    public func declineInvitation(_ id: String) async throws {
        guard let token = session?.token else { throw Failure.message("Sign in again.") }
        _ = try await call("mutation", "account:declineInvitation", ["invitationId": .string(id)], auth: token)
        invitations.removeAll { $0.id == id }
    }

    /// Links this device to a workspace and returns its device token (and the workspace's name).
    /// The sign-in session ends: the app runs on the device token from here on.
    public func link(workspace: String, deviceId: String, deviceName: String, platform: String) async throws -> (token: String, workspaceName: String) {
        guard let token = session?.token else { throw Failure.message("Sign in again.") }
        let r = try await call("mutation", "devices:link", [
            "wsId": .string(workspace), "deviceId": .string(deviceId), "deviceName": .string(deviceName), "platform": .string(platform),
        ], auth: token)
        guard let device = r["token"].string else { throw Failure.message("Couldn't finish signing in. Try again.") }
        _ = try? await call("action", "auth:signOut", [:], auth: token)
        session = nil
        return (device, r["workspaceName"].string ?? "")
    }

    /// Runs one server function during sign-in, as the signed-in person when there is one: the first
    /// steps of a new account, and invite links, before this device is linked to a workspace.
    @discardableResult
    public func run(_ kind: String, _ path: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await call(kind, path, .object(args), auth: session?.token)
    }

    // MARK: internals

    private func start(_ provider: String, _ params: [String: JSONValue]) async throws -> Stage {
        let r = try await call("action", "auth:signIn", ["provider": .string(provider), "params": .object(params)], auth: nil)
        return try await opened(r)
    }

    private func opened(_ result: JSONValue) async throws -> Stage {
        guard let token = result["tokens"]["token"].string else {
            throw Failure.message("That email and password don't match. Check them and try again.")
        }
        session = Session(token: token, refreshToken: result["tokens"]["refreshToken"].string)
        return try await stage()
    }

    private func stage() async throws -> Stage {
        guard let token = session?.token else { throw Failure.message("Sign in again.") }
        let b = try await call("query", "app:bootstrap", [:], auth: token)
        if b["mfaRequired"].bool == true { return .secondStep(email: b["email"].string ?? "") }
        let me = b["userId"].string.map { b["users"][$0] } ?? .null
        let workspaces = b["workspaces"].object
            .filter { $0.value["invitedOnly"].bool != true }
            .map { WorkspaceChoice(id: $0.key, name: $0.value["name"].string ?? "Workspace") }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        invitations = b["myInvitations"].array.compactMap { inv in
            guard let id = inv["id"].string, let ws = inv["wsId"].string, inv["status"].string ?? "pending" == "pending" else { return nil }
            let by = inv["invitedBy"].string.flatMap { b["users"][$0]["name"].string }
            return InvitationChoice(id: id, workspaceId: ws, workspaceName: b["workspaces"][ws]["name"].string ?? "Workspace",
                                    invitedBy: by, role: inv["role"].string ?? "member")
        }
        return .ready(workspaces: workspaces, current: b["currentWorkspaceId"].string,
                      onboarding: !b["onboarding"].isNull, name: me["name"].string ?? "")
    }

    private func call(_ kind: String, _ path: String, _ args: JSONValue, auth: String?) async throws -> JSONValue {
        var req = URLRequest(url: cloudURL.appendingPathComponent("api").appendingPathComponent(kind))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let auth { req.setValue("Bearer \(auth)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONEncoder().encode(JSONValue.object(["path": .string(path), "args": args, "format": "json"]))
        let data: Data
        do {
            (data, _) = try await urlSession.data(for: req)
        } catch {
            throw Failure.message("You're offline, or Taskeni can't be reached. Check your connection.")
        }
        let body = (try? JSONDecoder().decode(JSONValue.self, from: data)) ?? .null
        if body["status"].string == "success" { return body["value"] }
        if let message = body["errorData"].string { throw Failure.message(message) }
        let raw = body["errorMessage"].string ?? ""
        // Convex Auth's own refusals for a wrong password or unknown account.
        if raw.contains("InvalidSecret") || raw.contains("InvalidAccountId") || raw.contains("Invalid credentials") {
            throw Failure.message("That email and password don't match. Check them and try again.")
        }
        if raw.contains("TooManyFailedAttempts") { throw Failure.message("Too many tries. Wait a few minutes, then try again.") }
        if raw.contains("Invalid code") || raw.contains("Could not verify code") { throw Failure.message("That code didn't work. Check it and try again.") }
        throw Failure.message("Couldn't sign in. Try again.")
    }
}
