import AppKit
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

    func didRegister(_ token: Data) {
        deviceToken = PushRegistration.hex(token)
        Task { await send() }
    }

    private func send() async {
        let session = TaskeniSession()
        guard let token = deviceToken, let api = session.api() else { return }
        #if DEBUG
        let env = PushRegistration.Environment.sandbox
        #else
        let env = PushRegistration.Environment.production
        #endif
        do {
            try await api.registerPush(PushRegistration(platform: .macos, token: token, environment: env,
                                                        bundleId: Bundle.main.bundleIdentifier ?? "app.taskeni.mac"))
            session.prefs.pushToken = token
        } catch {
            // Server not ready or offline: try again next launch.
        }
    }
}
