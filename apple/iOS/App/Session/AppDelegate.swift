import SwiftUI
import TaskeniKit
import UIKit
import UserNotifications

/// The app icon's quick actions (Info.plist `UIApplicationShortcutItems`).
@MainActor
enum QuickAction {
    static func perform(_ item: UIApplicationShortcutItem) {
        let model = AppModel.shared
        switch item.type {
        case "app.taskeni.newTask": model.pending = .newTask
        case "app.taskeni.inbox": model.pending = .path("/inbox")
        case "app.taskeni.myTasks": model.pending = .path("/my")
        case "app.taskeni.search": model.pending = .path("/search")
        default: break
        }
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// A quick action that launched the app; performed once the window is up.
    @MainActor static var launchShortcut: UIApplicationShortcutItem?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let item = options.shortcutItem { Self.launchShortcut = item }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
        QuickAction.perform(shortcutItem)
        return true
    }
}

/// Push registration and notification taps, plus the scene delegate for quick actions.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        TaskTimerStop.install()
        let done = UNNotificationAction(identifier: PushPayload.doneAction, title: String(localized: "Mark as Done"), options: [.authenticationRequired])
        center.setNotificationCategories([UNNotificationCategory(identifier: PushPayload.taskCategory, actions: [done], intentIdentifiers: [])])
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = PushRegistration.hex(deviceToken)
        Task { @MainActor in await PushRegistrar.shared.didRegister(hex) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected without the aps-environment entitlement and in some simulators.
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound, .badge]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let path = PushPayload.path(from: info)
        let key = PushPayload.taskKey(from: info)
        if response.actionIdentifier == PushPayload.doneAction, let key {
            _ = try? await TaskeniSession().requireAPI().setDone(key, true)
            await AppModel.shared.refreshWidgets(force: true)
            return
        }
        await MainActor.run {
            if let path { AppModel.shared.pending = .path(path) } else if let key { AppModel.shared.pending = .task(key) }
        }
    }
}
