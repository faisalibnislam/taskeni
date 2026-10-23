import AppKit
import Security
import TaskeniKit

/// Registers for APNs and sends the device token to POST /api/v1/devices/push.
/// Needs the aps-environment entitlement, i.e. a paid Apple Developer account (Team.xcconfig);
/// without it registration fails quietly and the app works without push.
@MainActor
final class PushRegistrar {
    static let shared = PushRegistrar()
    private var deviceToken: String?

    func registerIfPossible() async {
        let session = TaskeniSession()
        guard session.prefs.notificationsEnabled, session.isLinked else { return }
        guard await Notifier.shared.requestAuthorization() else { return }
        NSApp.registerForRemoteNotifications()
        if deviceToken != nil { await send() }
    }

    /// Asks for permission, then registers (Settings › Notifications).
    @discardableResult
    func enable() async -> Bool {
        TaskeniSession().prefs.notificationsEnabled = true
        let granted = await Notifier.shared.requestAuthorization()
        if granted { await registerIfPossible() }
        return granted
    }

    func unregister() async {
        let session = TaskeniSession()
        if let token = session.prefs.pushToken, let api = session.api() { _ = try? await api.removePush(token: token) }
        session.prefs.pushToken = nil
        NSApp.unregisterForRemoteNotifications()
    }

    func didRegister(_ token: Data) {
        deviceToken = PushRegistration.hex(token)
        Task { await send() }
    }

    private func send() async {
        let session = TaskeniSession()
        guard let token = deviceToken, let api = session.api() else { return }
        do {
            try await api.registerPush(PushRegistration(platform: .macos, token: token, environment: Self.environment,
                                                        bundleId: Bundle.main.bundleIdentifier ?? "app.taskeni.mac"))
            session.prefs.pushToken = token
        } catch {
            // Server not ready or offline: try again next launch.
        }
    }

    /// The APNs environment this build is signed for: "production" in the Developer ID build from
    /// taskeni.app, "development" in builds signed with Apple Development (Debug, install-mac.sh).
    private static var environment: PushRegistration.Environment {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.developer.aps-environment" as CFString, nil) as? String
        else { return .sandbox }
        return value == "production" ? .production : .sandbox
    }
}
