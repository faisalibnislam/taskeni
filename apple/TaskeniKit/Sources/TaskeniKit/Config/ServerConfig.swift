import Foundation

/// Where the web app and the REST API live.
public struct ServerConfig: Sendable, Equatable {
    public enum Mode: String, Sendable, CaseIterable, Identifiable {
        case production, local, custom
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .production: return "Production"
            case .local: return "Local dev"
            case .custom: return "Custom"
            }
        }
    }

    public var mode: Mode
    public var appURL: URL
    public var apiURL: URL

    public static let production = ServerConfig(
        mode: .production,
        appURL: URL(string: "https://app.taskeni.app")!,
        apiURL: URL(string: "https://intent-heron-742.convex.site")!
    )

    public static let localDev = ServerConfig(
        mode: .local,
        appURL: URL(string: "http://localhost:3100")!,
        apiURL: URL(string: "http://127.0.0.1:3213")!
    )

    public init(mode: Mode, appURL: URL, apiURL: URL) {
        self.mode = mode
        self.appURL = appURL
        self.apiURL = apiURL
    }

    /// Hosts the main window keeps in-app; everything else opens in the default browser.
    public var internalHosts: Set<String> {
        var hosts = Set([appURL.host, apiURL.host].compactMap { $0?.lowercased() })
        // localhost and 127.0.0.1 are the same machine in local dev.
        if hosts.contains("localhost") || hosts.contains("127.0.0.1") { hosts.formUnion(["localhost", "127.0.0.1"]) }
        return hosts
    }

    public func isInternal(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if ["about", "blob", "data", "javascript"].contains(scheme) { return true }
        guard scheme == "http" || scheme == "https", let host = url.host?.lowercased() else { return false }
        return internalHosts.contains(host)
    }

    /// The web app's route for a task: /b/<boardId>/t/<taskId> (see src/app-view/controller.jsx `parseHash`).
    public func taskURL(boardId: String, taskId: String) -> URL {
        appURL(path: "/b/\(boardId)/t/\(taskId)")
    }

    public func appURL(path: String) -> URL {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "?#")
        let encoded = path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path
        let base = appURL.absoluteString.hasSuffix("/") ? String(appURL.absoluteString.dropLast()) : appURL.absoluteString
        return URL(string: base + (encoded.hasPrefix("/") ? encoded : "/" + encoded)) ?? appURL
    }

    /// "https://app.taskeni.app" / "http://localhost:3100" — scheme, host and port only.
    public static func origin(of url: URL) -> String {
        let scheme = url.scheme?.lowercased() ?? "https"
        let host = url.host?.lowercased() ?? ""
        let defaultPort = scheme == "https" ? 443 : 80
        if let port = url.port, port != defaultPort { return "\(scheme)://\(host):\(port)" }
        return "\(scheme)://\(host)"
    }

    /// True when `url` is on the web app's origin (where bridge messages may come from).
    public func isAppOrigin(_ url: URL) -> Bool {
        Self.origin(of: url) == Self.origin(of: appURL)
    }

    /// API bases the web app may hand us when linking: https anywhere, http only for this machine.
    public static func isAcceptableAPIBase(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased(), !host.isEmpty else { return false }
        if scheme == "https" { return true }
        return scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host)
    }

    /// Parses a user-typed base URL ("app.example.com" → https://app.example.com). Rejects paths with queries.
    public static func parseBaseURL(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if !s.contains("://") { s = "https://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let url = URL(string: s), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty, url.query == nil, url.fragment == nil
        else { return nil }
        return url
    }
}
