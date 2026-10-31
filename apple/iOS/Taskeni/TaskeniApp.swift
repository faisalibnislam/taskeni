import SwiftUI
import TaskeniKit
import UIKit
import UserNotifications

@main
struct TaskeniApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    private let state = AppState.shared

    init() {
        // Web-sized call sites land on the native type roles. Set before any view reads a font
        // (TK.Font's shorthands are created on first use).
        TypeScale.native = true
    }

    var body: some Scene {
        WindowGroup {
            SceneRoot(state: state)
                .onOpenURL { state.open($0) }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniOpenURL)) { note in
                    if let url = note.object as? URL { state.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniShowQuickAdd)) { _ in
                    if state.isLinked { state.showQuickAdd = true }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await state.refreshAll()
                    await state.flushQueue()
                }
            }
        }
        .commands { TaskeniCommands(state: state) }

        // iPad: a task in its own window ("Open in New Window").
        WindowGroup("Task", for: String.self) { $key in
            if let key {
                TaskWindow(key: key, state: state)
                .tint(Theme.ink)
                .font(.geist(.body))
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
            Button("New Task") { state.showQuickAdd = true }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!state.isLinked)
        }
        CommandMenu("Go") {
            Button("Home") { state.router.show(.home) }.keyboardShortcut("1", modifiers: .command)
            Button("My Tasks") { state.router.show(.myTasks) }.keyboardShortcut("2", modifiers: .command)
            Button("Boards") { state.router.show(.boards) }.keyboardShortcut("3", modifiers: .command)
            Button("Inbox") { state.router.show(.inbox) }.keyboardShortcut("4", modifiers: .command)
            Button("Search") {
                if state.router.usesSidebar { state.router.show(.search) } else { state.router.push(.page(.search)) }
            }.keyboardShortcut("k", modifiers: .command)
            Button { state.showAssistant = true } label: { KeniLabel(title: "Ask Keni AI") }.keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(!state.isLinked)
            Divider()
            Button("Refresh") { Task { await state.refreshAll() } }.keyboardShortcut("r", modifiers: .command)
        }
    }
}

/// One window: its own router, which becomes the app's front router while the window is active,
/// so links, notifications and shortcuts go to the window in front.
struct SceneRoot: View {
    let state: AppState
    @State private var router: Router
    @Environment(\.scenePhase) private var phase

    init(state: AppState) {
        self.state = state
        _router = State(initialValue: state.makeSceneRouter())
    }

    var body: some View {
        RootView(state: state)
            .environment(router)
            .onChange(of: phase, initial: true) { _, p in if p == .active { state.router = router } }
    }
}

/// "Open in New Window": one task, with its own stack (links inside it push here).
struct TaskWindow: View {
    let key: String
    let state: AppState
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: Binding(get: { router.homePath }, set: { router.homePath = $0 })) {
            TaskDetailView(key: key, state: state)
                .navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
        }
        .environment(router)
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
        .animation(.easeInOut(duration: 0.3), value: state.isLinked)
        .tint(Theme.ink)
        .font(.geist(.body))
        // Dragging a list or page puts the keyboard away (the system's own behaviour, everywhere).
        .scrollDismissesKeyboard(.interactively)
        // Native grouped forms on the sage page (Settings and every edit form).
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .tkTipLayer()
        // Light, dark or automatic, as chosen in Settings (shared with the web app). Set on the
        // window, so sheets and alerts follow it too.
        .onAppear { AccountStore.shared.applyAppearance() }
    }
}

/// Picks the layout: the native sidebar on iPad (regular width), native tabs on iPhone and narrow
/// iPad windows. Crossing between them keeps the place (Router.adopt).
struct MainShell: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var sceneRouter
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        @Bindable var router = sceneRouter
        Group {
            if hSize == .regular { SplitShell(state: state) } else { PhoneTabs(state: state) }
        }
        .onChange(of: hSize, initial: true) { _, size in router.adopt(sidebar: size == .regular) }
        // Settings asked for as a sheet by older callers: it's a page now.
        .onChange(of: router.showSettings) { _, on in
            guard on else { return }
            router.showSettings = false
            router.show(.settings)
        }
        // Quick add: a system sheet; it sizes to its content and grows to full height when needed.
        .sheet(isPresented: $router.showQuickAdd) {
            QuickAddView(state: state)
                .environment(router)
                .environment(\.tkDismiss, TKDismissAction { router.showQuickAdd = false })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(TK.surface)
        }
        // iPhone: Keni AI in a sheet (iPad shows it as an inspector, in SplitShell).
        .sheet(isPresented: Binding(get: { router.showAssistant && hSize != .regular }, set: { router.showAssistant = $0 }),
               onDismiss: { router.assistantQuestion = nil }) {
            NavigationStack { AssistantView(isSheet: true, question: router.assistantQuestion) }
                .environment(router)
                .presentationDragIndicator(.visible)
                .overlay(alignment: .top) { ToastHost(state: state) }
        }
        .overlay(alignment: .top) { ToastHost(state: state) }
        .dropDestination(for: String.self) { items, _ in
            guard let text = items.first?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return false }
            router.quickAddDraft = String(text.prefix(300))
            router.showQuickAdd = true
            return true
        }
    }
}

// MARK: - push

/// Push registration, notification actions, APNs token upload.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        Appearance.apply()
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
