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
                .onReceive(NotificationCenter.default.publisher(for: .taskeniOpenURL)) { note in
                    if let url = note.object as? URL { state.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniShowQuickAdd)) { _ in
                    if state.isLinked { state.showQuickAdd = true }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    state.trimMemory()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    // Home's refresh sends the offline queue too; when the refresh is skipped
                    // (it ran moments ago), the queue is still sent.
                    await state.refreshAll(automatic: true)
                    await state.flushQueue()
                }
            }
        }
        .commands { TaskeniCommands(state: state) }

        // iPad: a task in its own window ("Open in New Window").
        WindowGroup("Task", for: String.self) { $key in
            if let key {
                NavigationStack {
                    TaskDetailView(key: key, state: state)
                        .environment(state.router)
                        .navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
                }
                .tint(Theme.ink)
                .font(TK.Font.body)
                .overlay(alignment: .top) { ToastHost(state: state) }
                .onAppear { AccountStore.shared.applyAppearance() }
            }
        }
    }
}

/// Menu bar and keyboard shortcuts (iPad with a keyboard).
struct TaskeniCommands: Commands {
    let state: AppState
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New task") { state.showQuickAdd = true }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!state.isLinked)
        }
        CommandMenu("Go") {
            // The tabs, in the tab bar's order, then Search.
            Button("Home") { state.router.go(.home) }.keyboardShortcut("1", modifiers: .command)
            Button("My tasks") { state.router.go(.myTasks) }.keyboardShortcut("2", modifiers: .command)
            Button("Boards") { state.router.go(.boards) }.keyboardShortcut("3", modifiers: .command)
            Button("Inbox") { state.router.go(.inbox) }.keyboardShortcut("4", modifiers: .command)
            Button("Search") { state.router.openWebPath("/search") }.keyboardShortcut("f", modifiers: .command)
            Button { state.showAssistant = true } label: { KeniLabel(title: "Ask Keni AI") }.keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(!state.isLinked)
            Divider()
            Button("Refresh") { Task { await state.refreshAll() } }.keyboardShortcut("r", modifiers: .command)
        }
    }
}

struct RootView: View {
    @Bindable var state: AppState

    var body: some View {
        Group {
            if state.isLinked {
                MainShell(state: state)
                    .transition(.opacity)
            } else {
                WelcomeView(state: state)
                    .transition(.opacity)
            }
        }
        .tkAnimation(TK.Motion.crossfade, value: state.isLinked)
        // Taskeni ink is the app's accent: toggles, selection, links, the selected tab.
        .tint(TK.accent)
        .font(TK.Font.body)
        // Every form draws as the web's settings: white groups with its 8pt corner, on the page
        // (iOS 26's grouped forms have their own, much rounder sections). Links draw a chevron.
        .formStyle(WebFormStyle())
        // Light, dark or automatic, as chosen in Settings (shared with the web app). Set on the
        // window, so sheets and alerts follow it too.
        .onAppear { AccountStore.shared.applyAppearance() }
    }
}

/// The app's shell: one system TabView (a bottom tab bar on iPhone and iPad), with Quick add,
/// toasts and drop-to-capture over it.
struct MainShell: View {
    @Bindable var state: AppState
    @Environment(\.horizontalSizeClass) private var hSize
    /// Quick add and Keni AI grow out of the toolbar buttons that opened them.
    @Namespace private var sheetZoom

    /// Pages take their wider layouts in regular width. Navigation is the same everywhere: a board
    /// opens inside Boards and a workspace page is pushed onto Home, also when a link or launch
    /// argument selected one as a section.
    private func adapt(to size: UserInterfaceSizeClass?) {
        state.wide = size == .regular
        if case .board(let id) = state.section { state.section = .boards; state.boardsPath = [.board(id)] }
        if Router.isWorkspacePage(state.section) {
            let page = state.section
            state.section = .home
            state.homePath = [.section(page)]
        }
    }

    /// Set when Quick add was opened from a toolbar button.
    private var quickAddSource: String? {
        state.router.sheetSource.flatMap { $0.hasPrefix("quickAdd.") ? $0 : nil }
    }

    var body: some View {
        AppShell(state: state)
            .environment(\.tkSheetZoom, sheetZoom)
            .onAppear { adapt(to: hSize) }
            .onChange(of: hSize) { _, size in adapt(to: size) }
            // Quick add: a bottom sheet on iPhone, a centred dialog on iPad (the web's New task).
            .tkPanel(isPresented: $state.showQuickAdd, centered: hSize == .regular,
                     zoom: quickAddSource.map { ($0, sheetZoom) },
                     onDismiss: { if quickAddSource != nil { state.router.sheetSource = nil } }) {
                QuickAddView(state: state)
            }
            .overlay(alignment: .top) { ToastHost(state: state) }
            .dropDestination(for: String.self) { items, _ in
                guard let text = items.first?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
                state.quickAddDraft = String(text.prefix(300))
                state.showQuickAdd = true
            }
    }
}

// MARK: - push

/// Push registration, notification actions, APNs token upload.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        KeyboardDismiss.install()
        // Foundation sets up its Markdown and attributed-text support on first use (~40ms on the
        // main thread, measured opening the first task). Do it now, off the main thread.
        Task.detached(priority: .utility) {
            if let a = try? AttributedString(markdown: "**b** *i* `c` [l](https://taskeni.app)") { _ = NSAttributedString(a) }
        }
        let done = UNNotificationAction(identifier: PushPayload.doneAction, title: "Mark done", options: [.authenticationRequired])
        center.setNotificationCategories([UNNotificationCategory(identifier: PushPayload.taskCategory, actions: [done], intentIdentifiers: [])])
        Task { @MainActor in await PushRegistrar.shared.registerIfPossible() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = PushRegistration.hex(deviceToken)
        Task { @MainActor in await PushRegistrar.shared.didRegister(hex) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected without the aps-environment entitlement (no paid account) and in some simulators.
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
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        UIApplication.shared.registerForRemoteNotifications()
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
        UIApplication.shared.unregisterForRemoteNotifications()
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
            try await api.registerPush(PushRegistration(platform: .ios, token: token, environment: env,
                                                        bundleId: Bundle.main.bundleIdentifier ?? "app.taskeni.ios"))
            session.prefs.pushToken = token
        } catch {
            // Try again next launch.
        }
    }
}


/// Tapping anywhere outside a text field puts the keyboard away, everywhere in the app. The tap
/// still reaches whatever was tapped (the recognizer doesn't cancel touches).
enum KeyboardDismiss {
    /// Dragging any list or page puts the keyboard away. (A window-wide tap that ended editing
    /// on every touch outside a text field used to sit here too: it also fired on buttons, so
    /// a composer's Add task button took the keyboard away and the next field brought it back,
    /// making the board bounce on every task added. Pages that want tap-outside handle it.)
    @MainActor static func install() {
        UIScrollView.appearance().keyboardDismissMode = .interactive
    }
}
