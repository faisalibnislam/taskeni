import Foundation
import TaskeniKit
#if os(iOS)
import UIKit
#else
import AppKit
#endif
import UserNotifications

/// Registers for APNs and sends the token to POST /api/v1/devices/push. Needs the
/// aps-environment entitlement (paid account); otherwise registration fails quietly.
@MainActor
final class PushRegistrar {
    static let shared = PushRegistrar()
    private var deviceToken: String?

    /// Registers when notifications are already allowed. Never shows the system prompt by itself:
    /// people are asked from the "Get notified" card on Home, at a moment that makes sense.
    func registerIfPossible() async {
        #if DEBUG
        // Sample data has no account to register with.
        if ProcessInfo.processInfo.arguments.contains("--demo-data") { return }
        #endif
        let session = TaskeniSession()
        guard session.prefs.notificationsEnabled, session.isLinked else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        #if os(iOS)
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        #else
        guard status == .authorized || status == .provisional else { return }
        #endif
        #if os(iOS)
        UIApplication.shared.registerForRemoteNotifications()
        #else
        NSApplication.shared.registerForRemoteNotifications()
        #endif
        if deviceToken != nil { await send() }
    }

    /// Asks for permission (the system prompt), then registers. Returns whether it was allowed.
    @discardableResult
    func enable() async -> Bool {
        TaskeniSession().prefs.notificationsEnabled = true
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted { await registerIfPossible() }
        return granted
    }

    func didRegister(_ hex: String) async {
        deviceToken = hex
        await send()
    }

    func unregister() async {
        let session = TaskeniSession()
        if let token = session.prefs.pushToken, let api = session.api() { _ = try? await api.removePush(token: token) }
        session.prefs.pushToken = nil
        #if os(iOS)
        UIApplication.shared.unregisterForRemoteNotifications()
        #else
        NSApplication.shared.unregisterForRemoteNotifications()
        #endif
    }

    private func send() async {
        let session = TaskeniSession()
        guard let token = deviceToken, let api = session.api() else { return }
        #if os(iOS)
        #if DEBUG
        let env = PushRegistration.Environment.sandbox
        #else
        let env = PushRegistration.Environment.production
        #endif
        let platform = NativeBridge.Platform.ios
        #else
        let env = Self.macEnvironment
        let platform = NativeBridge.Platform.macos
        #endif
        do {
            try await api.registerPush(PushRegistration(platform: platform, token: token, environment: env,
                                                        bundleId: Bundle.main.bundleIdentifier ?? "app.taskeni.ios"))
            session.prefs.pushToken = token
        } catch {
            // Try again next launch.
        }
    }

    #if os(macOS)
    /// The APNs environment this Mac build is signed for: "production" in the Developer ID build
    /// from taskeni.app, "development" in builds signed with Apple Development (Debug).
    private static var macEnvironment: PushRegistration.Environment {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.developer.aps-environment" as CFString, nil) as? String
        else { return .sandbox }
        return value == "production" ? .production : .sandbox
    }
    #endif
}
