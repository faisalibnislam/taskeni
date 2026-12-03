import SwiftUI
import TaskeniKit
import UIKit
import UserNotifications

/// Taskeni for iPhone, iPad and iPhone Duo: native navigation and lists around the web app's
/// pages, with one data layer in the page (docs/IOS_HYBRID_PLAN.md). One window; it resizes freely
/// (Split View, Stage Manager, the Duo's two displays): tabs when narrow, a sidebar when wide.
@main
struct TaskeniShellApp: App {
    @UIApplicationDelegateAdaptor(ShellAppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    private let model: ShellModel

    init() {
        // Crash reporting first, so a crash during launch is caught (only when the build has a DSN).
        CrashReporter.start()
        model = ShellModel.shared
        CrashReporter.setWorkspace(model.linkInfo?.workspaceId)
    }

    var body: some Scene {
        WindowGroup {
            ShellView(web: model.web, model: model)
                .onOpenURL { model.open($0) }
                // Universal links (taskeni.app pages opened from Mail, Messages, Safari).
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { model.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniOpenURL)) { note in
                    if let url = note.object as? URL { model.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniShowQuickAdd)) { _ in
                    model.newTask()
                }
                // onChange(of: scenePhase) doesn't fire for the first activation after launch.
                .task { await model.refreshWidgets() }
                .onAppear {
                    model.web.start()
                    if let item = ShellSceneDelegate.launchShortcut {
                        ShellSceneDelegate.launchShortcut = nil
                        QuickAction.perform(item)
                    }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await model.refreshWidgets()
                await PushRegistrar.shared.registerIfPossible()
            }
        }
    }
}

// MARK: - home-screen quick actions

/// The app icon's quick actions (Info.plist `UIApplicationShortcutItems`).
@MainActor
enum QuickAction {
    static func perform(_ item: UIApplicationShortcutItem) {
        let model = ShellModel.shared
        switch item.type {
        case "app.taskeni.newTask": model.newTask()
        case "app.taskeni.inbox": model.show(path: "/inbox")
        case "app.taskeni.myTasks": model.show(path: "/my")
        case "app.taskeni.search": model.show(path: "/search")
        default: break
        }
    }
}

final class ShellSceneDelegate: NSObject, UIWindowSceneDelegate {
    /// A quick action that launched the app; performed once the window is up.
    @MainActor static var launchShortcut: UIApplicationShortcutItem?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let item = options.shortcutItem { MainActor.assumeIsolated { Self.launchShortcut = item } }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
        await MainActor.run { QuickAction.perform(shortcutItem) }
        return true
    }
}

// MARK: - app delegate

/// Push registration and notification taps, plus the scene delegate for quick actions.
final class ShellAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let done = UNNotificationAction(identifier: PushPayload.doneAction, title: String(localized: "Mark as Done"), options: [.authenticationRequired])
        center.setNotificationCategories([UNNotificationCategory(identifier: PushPayload.taskCategory, actions: [done], intentIdentifiers: [])])
        Task { @MainActor in await PushRegistrar.shared.registerIfPossible() }
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = ShellSceneDelegate.self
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
        // The page shows the notification in its own Inbox live; the banner still appears.
        [.banner, .list, .sound, .badge]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let path = PushPayload.path(from: info)
        let key = PushPayload.taskKey(from: info)
        if response.actionIdentifier == PushPayload.doneAction, let key {
            _ = try? await TaskeniSession().requireAPI().setDone(key, true)
            await ShellModel.shared.refreshWidgets()
            return
        }
        await MainActor.run {
            let model = ShellModel.shared
            if let path, path.hasPrefix("/") { model.show(path: path) } else if let key { Task { await model.openTask(key) } }
        }
    }
}
