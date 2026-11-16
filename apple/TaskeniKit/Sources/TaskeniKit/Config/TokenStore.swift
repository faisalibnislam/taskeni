import Foundation
import Security

/// Generic-password Keychain helpers. Values are never logged.
enum Keychain {
    static func query(service: String, account: String, group: String?) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let group {
            q[kSecAttrAccessGroup as String] = group
            #if os(macOS)
            q[kSecUseDataProtectionKeychain as String] = true
            #endif
        } else {
            #if os(macOS)
            // The Mac's older file-based keychain ties each item to the app build that made it, and
            // asks for the login password when another build (a Debug run, an older release) reads
            // it. Never show that prompt: an item this build can't open is treated as missing.
            q[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
            #endif
        }
        return q
    }

    static func read(service: String, account: String, group: String?) -> String? {
        var q = query(service: service, account: account, group: group)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        let value = String(decoding: data, as: UTF8.self)
        return value.isEmpty ? nil : value
    }

    @discardableResult
    static func write(_ value: String, service: String, account: String, group: String?, label: String) -> OSStatus {
        let data = Data(value.utf8)
        let q = query(service: service, account: account, group: group)
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrLabel as String] = label
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(add as CFDictionary, nil)
    }

    @discardableResult
    static func delete(service: String, account: String, group: String?) -> OSStatus {
        SecItemDelete(query(service: service, account: account, group: group) as CFDictionary)
    }
}

/// The access token lives in the Keychain only — never in UserDefaults, files or logs.
///
/// One item per API host (service `app.taskeni.token`, account = API host[:port]), so switching
/// between Production and Local dev keeps both. When a shared access group is configured
/// (`TaskeniKeychainGroup` in Info.plist — needs a paid Apple Developer account), the token is also
/// written there so the share extension and widgets can read it.
public struct TokenStore: Sendable {
    public static let service = "app.taskeni.token"

    public let accessGroup: String?
    /// False for a store that never touches the Keychain: it holds no token and keeps none. Debug
    /// sample data (`--demo-data`) uses it so it can't reach, or sign out, the device's real account.
    public let usesKeychain: Bool

    public init(accessGroup: String? = BuildInfo.keychainGroup) {
        self.accessGroup = accessGroup
        self.usesKeychain = true
    }

    private init(detached: Void) {
        accessGroup = nil
        usesKeychain = false
    }

    /// A store with no token that ignores writes and deletes.
    public static let detached = TokenStore(detached: ())

    public static func account(for apiURL: URL) -> String {
        let host = apiURL.host?.lowercased() ?? "default"
        if let port = apiURL.port { return "\(host):\(port)" }
        return host
    }

    public func token(for apiURL: URL) -> String? {
        guard usesKeychain else { return nil }
        let account = Self.account(for: apiURL)
        if let group = accessGroup, let t = Keychain.read(service: Self.service, account: account, group: group) { return t }
        return Keychain.read(service: Self.service, account: account, group: nil)
    }

    @discardableResult
    public func save(_ token: String, for apiURL: URL) -> OSStatus {
        guard usesKeychain else { return errSecSuccess }
        let account = Self.account(for: apiURL)
        #if os(macOS)
        // With the shared group, the Mac keeps the token only there (no keychain prompts).
        if let group = accessGroup {
            Keychain.delete(service: Self.service, account: account, group: nil)
            return Keychain.write(token, service: Self.service, account: account, group: group, label: "Taskeni API token")
        }
        #endif
        let status = Keychain.write(token, service: Self.service, account: account, group: nil, label: "Taskeni API token")
        if let group = accessGroup {
            let shared = Keychain.write(token, service: Self.service, account: account, group: group, label: "Taskeni API token")
            if status != errSecSuccess { return shared }
        }
        return status
    }

    @discardableResult
    public func delete(for apiURL: URL) -> OSStatus {
        guard usesKeychain else { return errSecSuccess }
        let account = Self.account(for: apiURL)
        if let group = accessGroup { Keychain.delete(service: Self.service, account: account, group: group) }
        return Keychain.delete(service: Self.service, account: account, group: nil)
    }
}

/// A stable per-install device id (UUID) kept in the Keychain, sent to the web app as
/// `window.TaskeniNative.deviceId`.
public enum DeviceIdentity {
    static let service = "app.taskeni.device"

    /// Kept in the shared access group when there is one (on the Mac that's the keychain that never
    /// prompts); an id from the older per-app item is moved there when this build may read it.
    public static func id() -> String {
        let group = BuildInfo.keychainGroup
        if let group, let existing = Keychain.read(service: service, account: "device-id", group: group) { return existing }
        let value = Keychain.read(service: service, account: "device-id", group: nil) ?? UUID().uuidString
        Keychain.write(value, service: service, account: "device-id", group: group, label: "Taskeni device id")
        return value
    }
}
