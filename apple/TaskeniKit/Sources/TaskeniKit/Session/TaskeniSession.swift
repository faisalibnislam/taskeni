import Foundation
import Security
import CryptoKit

/// Server + token + linked account, shared by apps, extensions, widgets and App Intents.
public struct TaskeniSession: Sendable {
    public let prefs: Preferences
    public let tokens: TokenStore

    public init(prefs: Preferences = Preferences(), tokens: TokenStore = TokenStore()) {
        self.prefs = prefs
        self.tokens = tokens
    }

    public var server: ServerConfig { prefs.server }

    public var token: String? {
        guard let t = tokens.token(for: server.apiURL), TokenFormat.isValid(t) else { return nil }
        return t
    }

    public var isLinked: Bool { token != nil }

    /// An opaque cache partition. Never restore another token's private workspace snapshot.
    public var cacheKey: String? {
        guard let token else { return nil }
        return SHA256.hash(data: Data((server.apiURL.absoluteString + "\n" + token).utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    public var linkInfo: LinkInfo? { prefs.linkInfo(for: server.appURL) }

    public func api() -> TaskeniAPI? {
        token.map { TaskeniAPI(baseURL: server.apiURL, token: $0) }
    }

    public func requireAPI() throws -> TaskeniAPI {
        guard let api = api() else { throw APIError.missingToken }
        return api
    }

    public enum LinkError: Error, Equatable, LocalizedError {
        case wrongOrigin
        case keychain(OSStatus)
        public var errorDescription: String? {
            switch self {
            case .wrongOrigin: return "Ignored a link request from a page that isn't the Taskeni web app."
            case .keychain(let s): return "Couldn't save to the Keychain (error \(s))."
            }
        }
    }

    /// Stores the token the web app handed over. Only accepted from the configured web app origin.
    public func link(_ m: BridgeMessage.Link, from pageURL: URL?) throws {
        guard let pageURL, server.isAppOrigin(pageURL) else { throw LinkError.wrongOrigin }
        let appURL = server.appURL
        let status = tokens.save(m.token, for: m.apiBase)
        guard status == errSecSuccess else { throw LinkError.keychain(status) }
        prefs.setLink(LinkInfo(apiBase: m.apiBase, workspaceId: m.workspaceId, workspaceName: m.workspaceName, userName: m.userName), for: appURL)
    }

    /// Moves this device to another workspace with the token minted for it there (the app asked
    /// for it over its own signed-in session, so no web page is involved).
    public func relink(token: String, workspaceId: String, workspaceName: String?, userName: String?) throws {
        guard TokenFormat.isValid(token) else { throw APIError.invalidResponse }
        let config = server
        let status = tokens.save(token, for: config.apiURL)
        guard status == errSecSuccess else { throw LinkError.keychain(status) }
        prefs.setLink(LinkInfo(apiBase: config.apiURL, workspaceId: workspaceId, workspaceName: workspaceName, userName: userName), for: config.appURL)
    }

    /// Saves a pasted token (hidden fallback in Settings) for the current API base.
    public func saveManualToken(_ raw: String) throws {
        let token = TokenFormat.normalize(raw)
        guard TokenFormat.isValid(token) else { throw APIError.badRequest("That doesn't look like a Taskeni token. It starts with tk_.") }
        let status = tokens.save(token, for: server.apiURL)
        guard status == errSecSuccess else { throw LinkError.keychain(status) }
        // A pasted token may belong to someone else. Keep the API endpoint, but do not
        // label the new session with the previous web link's user or workspace.
        prefs.setLink(nil, for: server.appURL)
    }

    /// Forgets the token and linked account on this device (after the web app signed out).
    public func unlinkLocally() {
        let config = server
        ConvexClient.forgetSession(for: config)
        tokens.delete(for: config.apiURL)
        prefs.setLink(nil, for: config.appURL)
    }

    /// "Unlink" in Settings: remove the push token, revoke the token server-side, then forget it.
    @discardableResult
    public func revokeAndUnlink() async -> Bool {
        let originalServer = server
        let originalToken = token
        if let api = api() {
            if let push = prefs.pushToken { _ = try? await api.removePush(token: push) }
            _ = try? await api.revokeToken()
        }
        // A new link may have arrived while the old token was being revoked.
        guard server == originalServer, token == originalToken else { return false }
        unlinkLocally()
        return true
    }
}
