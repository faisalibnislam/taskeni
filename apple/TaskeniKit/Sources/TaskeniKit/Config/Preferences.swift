import Foundation

/// Non-secret settings in UserDefaults. The access token is NOT here — see `TokenStore`.
///
/// Uses the App Group suite when one is configured (so extensions and widgets see the same
/// server and default board), otherwise the app's standard defaults.
public struct Preferences: @unchecked Sendable {
    // UserDefaults is thread-safe; @unchecked because some SDKs don't mark it Sendable.
    public let defaults: UserDefaults

    public init(defaults: UserDefaults = SharedStore.defaults) {
        self.defaults = defaults
    }

    enum Key {
        static let serverMode = "serverMode"
        static let customAppURL = "customAppURL"
        static let customAPIURL = "customAPIURL"
        /// Hidden debug override: `defaults write app.taskeni.mac TaskeniAppURL http://localhost:3100`
        static let debugAppURL = "TaskeniAppURL"
        static let debugAPIURL = "TaskeniAPIURL"
        static let defaultBoardID = "defaultBoardID"
        static let defaultBoardName = "defaultBoardName"
        static let hotKeyCode = "hotKeyCode"
        static let hotKeyModifiers = "hotKeyModifiers"
        static let hotKeyEnabled = "hotKeyEnabled"
        static let summaryEnabled = "dailySummaryEnabled"
        static let summaryMinutes = "dailySummaryMinutes"
        static let summaryLastSent = "dailySummaryLastSent"
        static let notificationsEnabled = "notificationsEnabled"
        static let lastURL = "lastURL"
        static let pushToken = "pushToken"
        static func linkedAPI(_ origin: String) -> String { "linkedAPI|\(origin)" }
        static func linkInfo(_ origin: String) -> String { "linkInfo|\(origin)" }
    }

    // MARK: server

    public var serverMode: ServerConfig.Mode {
        get { ServerConfig.Mode(rawValue: defaults.string(forKey: Key.serverMode) ?? "") ?? .production }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.serverMode) }
    }

    public var customAppURL: String {
        get { defaults.string(forKey: Key.customAppURL) ?? "" }
        nonmutating set { defaults.set(newValue, forKey: Key.customAppURL) }
    }

    public var customAPIURL: String {
        get { defaults.string(forKey: Key.customAPIURL) ?? "" }
        nonmutating set { defaults.set(newValue, forKey: Key.customAPIURL) }
    }

    /// The configured web app + API. The API base the web app sent when linking wins over the
    /// preset for that web app origin.
    public var server: ServerConfig {
        var config: ServerConfig
        #if DEBUG
        // Debug builds: `--server-local` points this run at the local dev servers without saving
        // anything (the installed app shares these settings). The API base the local web app links
        // with still wins: a fresh local backend may not be on the preset port.
        if ProcessInfo.processInfo.arguments.contains("--server-local") {
            config = .localDev
            if let linked = defaults.string(forKey: Key.linkedAPI(ServerConfig.origin(of: config.appURL))).flatMap(ServerConfig.parseBaseURL) {
                config.apiURL = linked
            }
            return config
        }
        #endif
        switch serverMode {
        case .production: config = .production
        case .local: config = .localDev
        case .custom:
            config = ServerConfig(
                mode: .custom,
                appURL: ServerConfig.parseBaseURL(customAppURL) ?? ServerConfig.production.appURL,
                apiURL: ServerConfig.parseBaseURL(customAPIURL) ?? ServerConfig.production.apiURL
            )
        }
        if let app = defaults.string(forKey: Key.debugAppURL).flatMap(ServerConfig.parseBaseURL) { config.appURL = app }
        if let api = defaults.string(forKey: Key.debugAPIURL).flatMap(ServerConfig.parseBaseURL) { config.apiURL = api }
        if let linked = defaults.string(forKey: Key.linkedAPI(ServerConfig.origin(of: config.appURL))).flatMap(ServerConfig.parseBaseURL) {
            config.apiURL = linked
        }
        return config
    }

    // MARK: linked account (from the web app's "link" bridge message)

    public func linkInfo(for appURL: URL) -> LinkInfo? {
        guard let data = defaults.data(forKey: Key.linkInfo(ServerConfig.origin(of: appURL))) else { return nil }
        return try? JSONDecoder().decode(LinkInfo.self, from: data)
    }

    public func setLink(_ info: LinkInfo?, for appURL: URL) {
        let origin = ServerConfig.origin(of: appURL)
        if let info {
            defaults.set(try? JSONEncoder().encode(info), forKey: Key.linkInfo(origin))
            defaults.set(info.apiBase.absoluteString, forKey: Key.linkedAPI(origin))
        } else {
            defaults.removeObject(forKey: Key.linkInfo(origin))
        }
    }

    // MARK: default board

    public var defaultBoardID: String? {
        get { defaults.string(forKey: Key.defaultBoardID) }
        nonmutating set { defaults.set(newValue, forKey: Key.defaultBoardID) }
    }

    public var defaultBoardName: String? {
        get { defaults.string(forKey: Key.defaultBoardName) }
        nonmutating set { defaults.set(newValue, forKey: Key.defaultBoardName) }
    }

    // MARK: hotkey (macOS; Carbon key code + Carbon modifier flags). Default ⌃⌥Space.

    public static let defaultHotKeyCode: UInt32 = 49 // kVK_Space
    public static let defaultHotKeyModifiers: UInt32 = 0x1000 | 0x0800 // controlKey | optionKey

    public var hotKeyEnabled: Bool {
        get { defaults.object(forKey: Key.hotKeyEnabled) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Key.hotKeyEnabled) }
    }

    public var hotKeyCode: UInt32 {
        get { (defaults.object(forKey: Key.hotKeyCode) as? NSNumber)?.uint32Value ?? Self.defaultHotKeyCode }
        nonmutating set { defaults.set(NSNumber(value: newValue), forKey: Key.hotKeyCode) }
    }

    public var hotKeyModifiers: UInt32 {
        get { (defaults.object(forKey: Key.hotKeyModifiers) as? NSNumber)?.uint32Value ?? Self.defaultHotKeyModifiers }
        nonmutating set { defaults.set(NSNumber(value: newValue), forKey: Key.hotKeyModifiers) }
    }

    // MARK: notifications

    public var summaryEnabled: Bool {
        get { defaults.bool(forKey: Key.summaryEnabled) }
        nonmutating set { defaults.set(newValue, forKey: Key.summaryEnabled) }
    }

    /// Minutes after local midnight. Default 9:00.
    public var summaryMinutes: Int {
        get { defaults.object(forKey: Key.summaryMinutes) as? Int ?? 9 * 60 }
        nonmutating set { defaults.set(max(0, min(24 * 60 - 1, newValue)), forKey: Key.summaryMinutes) }
    }

    /// "YYYY-MM-DD" of the last summary sent.
    public var summaryLastSent: String? {
        get { defaults.string(forKey: Key.summaryLastSent) }
        nonmutating set { defaults.set(newValue, forKey: Key.summaryLastSent) }
    }

    /// Push notifications opted in (iOS Settings toggle / macOS).
    public var notificationsEnabled: Bool {
        get { defaults.object(forKey: Key.notificationsEnabled) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Key.notificationsEnabled) }
    }

    /// Last APNs device token sent to the server (hex), so it can be removed on unlink.
    public var pushToken: String? {
        get { defaults.string(forKey: Key.pushToken) }
        nonmutating set { defaults.set(newValue, forKey: Key.pushToken) }
    }

    // MARK: window

    public var lastURL: String? {
        get { defaults.string(forKey: Key.lastURL) }
        nonmutating set { defaults.set(newValue, forKey: Key.lastURL) }
    }
}

/// The account the web app linked to this device.
public struct LinkInfo: Codable, Sendable, Equatable {
    public var apiBase: URL
    public var workspaceId: String
    public var workspaceName: String?
    public var userName: String?
    public var linkedAt: Date

    public init(apiBase: URL, workspaceId: String, workspaceName: String?, userName: String?, linkedAt: Date = Date()) {
        self.apiBase = apiBase
        self.workspaceId = workspaceId
        self.workspaceName = workspaceName
        self.userName = userName
        self.linkedAt = linkedAt
    }
}

/// Values baked into Info.plist at build time (see Config/Base.xcconfig and Team.xcconfig).
public enum BuildInfo {
    /// App Group shared with extensions/widgets (`group.app.taskeni`), or nil without a paid account.
    public static var appGroup: String? {
        nonEmpty(Bundle.main.object(forInfoDictionaryKey: "TaskeniAppGroup") as? String)
    }

    /// Keychain access group with team prefix (`ABCDE12345.app.taskeni.shared`), or nil.
    public static var keychainGroup: String? {
        nonEmpty(Bundle.main.object(forInfoDictionaryKey: "TaskeniKeychainGroup") as? String)
    }

    /// The marketing version, MAJOR.UPDATE.PATCH (../VERSION, set by scripts/release.mjs); never the build number.
    public static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.00"
    }

    private static func nonEmpty(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespaces), !s.isEmpty, !s.contains("$(") else { return nil }
        return s
    }
}
