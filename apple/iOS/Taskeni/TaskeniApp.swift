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
                NavigationStack {
                    TaskDetailView(key: key, state: state)
                        .environment(state.router)
                        .navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
                }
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
        CommandGroup(after: .newItem) {
            Button("New Task") { state.showQuickAdd = true }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!state.isLinked)
        }
        CommandMenu("Go") {
            Button("Home") { state.section = .home }.keyboardShortcut("1", modifiers: .command)
            Button("Inbox") { state.section = .inbox }.keyboardShortcut("2", modifiers: .command)
            Button("Search") { state.section = .search }.keyboardShortcut("f", modifiers: .command)
            Button("Boards") { state.section = .boards }.keyboardShortcut("3", modifiers: .command)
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
        .animation(.easeInOut(duration: 0.3), value: state.isLinked)
        .tint(Theme.ink)
        .font(.geist(.body))
        .formStyle(WebFormStyle())
        // Light, dark or automatic, as chosen in Settings (shared with the web app). Set on the
        // window, so sheets and alerts follow it too.
        .onAppear { AccountStore.shared.applyAppearance() }
    }
}

/// Picks the layout: a sidebar on iPad (regular width), tabs on iPhone and narrow iPad windows.
struct MainShell: View {
    @Bindable var state: AppState
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        Group {
            if hSize == .regular { SplitShell(state: state) } else { PhoneShell(state: state) }
        }
        .onAppear { state.usesSidebar = hSize == .regular }
        .onChange(of: hSize) { _, size in
            state.usesSidebar = size == .regular
            // Board sections only exist in the sidebar; tabs show the board in Boards.
            if size != .regular, case .board(let id) = state.section { state.section = .boards; state.boardsPath = [.board(id)] }
            if size != .regular, state.section == .settings { state.section = .home }
        }
        .sheet(isPresented: $state.showQuickAdd) {
            QuickAddView(state: state)
                .presentationDetents([.medium, .large])
                // iPad: a dialog sized to its content, like the web's New task.
                .presentationSizing(.form.fitted(horizontal: false, vertical: true))
                .presentationCornerRadius(12)
        }
        // iPhone: Keni AI in a sheet (iPad shows it as a side panel, in SplitShell).
        .sheet(isPresented: Binding(get: { state.showAssistant && hSize != .regular }, set: { state.showAssistant = $0 }), onDismiss: { state.router.assistantQuestion = nil }) {
            NavigationStack { AssistantView(isSheet: true, question: state.router.assistantQuestion) }
                // A full page on iPad, not a small form sheet: answers and changes need room.
                .presentationSizing(.page)
        }
        .overlay(alignment: .top) { ToastHost(state: state) }
        .dropDestination(for: String.self) { items, _ in
            guard let text = items.first?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return false }
            state.quickAddDraft = String(text.prefix(300))
            state.showQuickAdd = true
            return true
        }
    }
}

// MARK: - iPhone

struct PhoneShell: View {
    @Bindable var state: AppState

    var body: some View {
        TabView(selection: Binding(get: { phoneSection }, set: { state.section = $0 })) {
            Tab("Home", systemImage: "house", value: AppSection.home) {
                stack($state.homePath) { WebHomeView(state: state) }
            }
            Tab("Boards", systemImage: "square.grid.2x2", value: AppSection.boards) {
                stack($state.boardsPath) { BoardsView(state: state) }
            }
            Tab("Inbox", systemImage: "bell", value: AppSection.inbox) {
                stack($state.inboxPath) { InboxView(state: state) }
            }
            .badge(state.unread)
            Tab("Search", systemImage: "magnifyingglass", value: AppSection.search, role: .search) {
                stack($state.searchPath) { SearchView(state: state) }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory(isEnabled: showsQuickAddBar) {
            QuickAddBar(state: state)
        }
    }

    /// The "Add a task" bar steps aside on task screens (their comment box owns the bottom edge).
    private var showsQuickAddBar: Bool {
        let path: [Route]
        switch phoneSection {
        case .home: path = state.homePath
        case .boards: path = state.boardsPath
        case .inbox: path = state.inboxPath
        case .search: path = state.searchPath
        default: path = []
        }
        if case .task = path.last { return false }
        return true
    }

    private var phoneSection: AppSection {
        switch state.section {
        case .board: return .boards
        case .settings: return .home
        default: return state.section
        }
    }

    private func stack<V: View>(_ path: Binding<[Route]>, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: path) {
            root().navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
        }
    }
}

/// The "Add a task" pill above the tab bar.
struct QuickAddBar: View {
    @Bindable var state: AppState
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        Button {
            Haptics.tap()
            state.showQuickAdd = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.geist(.title3))
                    .foregroundStyle(Theme.ink)
                Text(placement == .inline ? "Add" : "Add a task…")
                    .font(.geist(.body))
                    .foregroundStyle(Theme.ink2)
                Spacer(minLength: 0)
                if !state.pending.isEmpty {
                    Label("\(state.pending.count)", systemImage: "clock.arrow.circlepath")
                        .font(.geist(.caption).weight(.semibold))
                        .foregroundStyle(Theme.ink3)
                }
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add a task")
    }
}

// MARK: - push

/// Push registration, notification actions, APNs token upload.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        Appearance.apply()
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
