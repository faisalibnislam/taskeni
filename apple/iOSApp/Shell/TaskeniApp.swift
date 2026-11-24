import SwiftUI
import TaskeniKit
import UIKit
import UserNotifications

@main
struct TaskeniApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    private let state = AppState.shared

    var body: some Scene {
        WindowGroup {
            RootView(state: state)
                .environment(state.router)
                .onOpenURL { state.open($0) }
                // Handoff from the Mac (or another iPhone or iPad): the task or page open there.
                .onContinueUserActivity(Handoff.taskType) { Handoff.continueTask($0, in: state) }
                .onContinueUserActivity(Handoff.pageType) { Handoff.continuePage($0, in: state) }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniOpenURL)) { note in
                    if let url = note.object as? URL { state.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniShowQuickAdd)) { _ in
                    if state.isLinked { state.router.openQuickAdd() }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    state.trimMemory()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                // Home's refresh sends the offline queue too; when it's skipped (it ran moments
                // ago), the queue is still sent.
                await state.refreshAll(automatic: true)
                await state.flushQueue()
            }
        }
        .commands { TaskeniCommands(state: state) }

        // iPad: a task in its own window ("Open in New Window").
        WindowGroup("Task", for: String.self) { $key in
            if let key {
                NavigationStack {
                    TaskView(key: key)
                        .toastHost()
                        .navigationDestination(for: Route.self) { RouteView(route: $0).toastHost() }
                }
                .environment(state.router)
                .tint(Palette.accent)
                .toastDriver(state)
                .onAppear { AccountStore.shared.applyAppearance() }
            }
        }
    }
}

/// The menu bar and keyboard shortcuts (iPad with a keyboard).
struct TaskeniCommands: Commands {
    let state: AppState
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Task") { state.router.openQuickAdd() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!state.isLinked)
        }
        CommandMenu("Go") {
            Button("Home") { state.router.go(.home) }.keyboardShortcut("1", modifiers: .command)
            Button("My Tasks") { state.router.go(.myTasks) }.keyboardShortcut("2", modifiers: .command)
            Button("Inbox") { state.router.go(.inbox) }.keyboardShortcut("3", modifiers: .command)
            Button("Boards") { state.router.go(.boards) }.keyboardShortcut("4", modifiers: .command)
            Button("Search") { state.router.go(.search) }.keyboardShortcut("f", modifiers: .command)
            Divider()
            Button("Ask Keni AI") { state.router.showAssistant = true }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(!state.isLinked)
            Button("Settings") { state.router.openSettings() }.keyboardShortcut(",", modifiers: .command)
            Divider()
            Button("Refresh") { Task { await state.refreshAll() } }.keyboardShortcut("r", modifiers: .command)
        }
    }
}

// MARK: - App delegate

/// Push registration, notification actions, the APNs token upload, and the navigation bar's Geist
/// titles.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        GeistTitlesAppearance.install()
        // The Live Activity's Stop button (StopTimerIntent) stops the running timer.
        TimerStopObserver.install()
        // Dragging a list puts the keyboard away.
        UIScrollView.appearance().keyboardDismissMode = .interactive
        // Foundation sets up Markdown on first use (~40ms); do it now, off the main thread.
        Task.detached(priority: .utility) {
            if let a = try? AttributedString(markdown: "**b** *i* `c` [l](https://taskeni.app)") { _ = NSAttributedString(a) }
        }
        let done = UNNotificationAction(identifier: PushPayload.doneAction, title: String(localized: "Mark as Done"), options: [.authenticationRequired])
        center.setNotificationCategories([UNNotificationCategory(identifier: PushPayload.taskCategory, actions: [done], intentIdentifiers: [])])
        Task { @MainActor in await PushRegistrar.shared.registerIfPossible() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = PushRegistration.hex(deviceToken)
        Task { @MainActor in await PushRegistrar.shared.didRegister(hex) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected without the aps-environment entitlement and in some simulators.
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        Task { @MainActor in await AppState.shared.refreshInbox() }
        return [.banner, .list, .sound, .badge]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let path = PushPayload.path(from: info)
        let key = PushPayload.taskKey(from: info)
        if response.actionIdentifier == PushPayload.doneAction, let key {
            _ = try? await TaskeniSession().requireAPI().setDone(key, true)
            await AppState.shared.refreshHome()
            return
        }
        await MainActor.run {
            if let key { AppState.shared.openTask(key) } else if let path { AppState.shared.open(DeepLink.openPath(path).url) }
        }
    }
}

/// Large navigation titles in Geist (the brand's display face), scaled for Dynamic Type and
/// one face heavier with Bold Text. Inline titles stay in San Francisco.
@MainActor
enum GeistTitlesAppearance {
    static func install() {
        apply()
        let center = NotificationCenter.default
        center.addObserver(forName: UIContentSizeCategory.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { apply() }
        }
        center.addObserver(forName: UIAccessibility.boldTextStatusDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { apply() }
        }
    }

    static func apply() {
        let font = Geist.uiFont(.largeTitle, weight: .semibold)
        let bar = UINavigationBar.appearance()
        var attrs = bar.largeTitleTextAttributes ?? [:]
        attrs[.font] = font
        bar.largeTitleTextAttributes = attrs
        // The appearance proxy only reaches bars made from now on: bars already on screen (every
        // tab's stack, an open sheet) take the new size here, after a text size change.
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { update(window, font: font) }
        }
    }

    private static func update(_ view: UIView, font: UIFont) {
        if let bar = view as? UINavigationBar {
            var attrs = bar.largeTitleTextAttributes ?? [:]
            attrs[.font] = font
            bar.largeTitleTextAttributes = attrs
        }
        for sub in view.subviews { update(sub, font: font) }
    }
}
