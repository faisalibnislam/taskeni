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
        // iPhone text runs 20% larger than the web's sizes; iPad keeps them. Set before any view
        // reads a font (TK.Font's shorthands are created on first use).
        TypeScale.factor = UIDevice.current.userInterfaceIdiom == .phone ? 1.2 : 1
    }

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
        CommandGroup(replacing: .newItem) {
            Button("New Task") { state.showQuickAdd = true }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!state.isLinked)
        }
        CommandMenu("Go") {
            Button("Home") { state.router.go(.home) }.keyboardShortcut("1", modifiers: .command)
            Button("Inbox") { state.router.go(.inbox) }.keyboardShortcut("2", modifiers: .command)
            Button("Search") { state.router.openWebPath("/search") }.keyboardShortcut("f", modifiers: .command)
            Button("Quick Find") { state.router.openWebPath("/search") }.keyboardShortcut("k", modifiers: .command)
            Button("Boards") { state.router.go(.boards) }.keyboardShortcut("3", modifiers: .command)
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
        .tkTipLayer()
        // Light, dark or automatic, as chosen in Settings (shared with the web app). Set on the
        // window, so sheets and alerts follow it too.
        .onAppear { AccountStore.shared.applyAppearance() }
    }
}

/// Picks the layout: a sidebar on iPad (regular width), tabs on iPhone and narrow iPad windows.
struct MainShell: View {
    @Bindable var state: AppState
    @Environment(\.horizontalSizeClass) private var hSize

    /// Board and Settings sections only exist in the sidebar; with tabs the board opens in Boards
    /// and Settings goes back to Home. Also at launch (a link to a board opened on iPhone stayed on
    /// All boards, as only a later size change moved it).
    private func adapt(to size: UserInterfaceSizeClass?) {
        state.usesSidebar = size == .regular
        guard size != .regular else { return }
        if case .board(let id) = state.section { state.section = .boards; state.boardsPath = [.board(id)] }
        if state.section == .settings { state.section = .home }
    }

    var body: some View {
        Group {
            if hSize == .regular { SplitShell(state: state) } else { PhoneShell(state: state) }
        }
        .onAppear { adapt(to: hSize) }
        .onChange(of: hSize) { _, size in adapt(to: size) }
        // Quick add: a bottom sheet on iPhone, a centred dialog on iPad (the web's New task).
        .tkPanel(isPresented: $state.showQuickAdd, centered: hSize == .regular) {
            QuickAddView(state: state)
        }
        // iPhone: Keni AI in a sheet (iPad shows it as a side panel, in SplitShell).
        .fullScreenCover(isPresented: Binding(get: { state.showAssistant && hSize != .regular }, set: { state.showAssistant = $0 }), onDismiss: { state.router.assistantQuestion = nil }) {
            NavigationStack { AssistantView(isSheet: true, question: state.router.assistantQuestion) }
                .overlay(alignment: .top) { ToastHost(state: state) }
        }
        // iPhone: search from the top bar, full height; swipe down or Close puts it away.
        .sheet(isPresented: Binding(get: { state.router.showSearch && hSize != .regular }, set: { state.router.showSearch = $0 })) {
            SearchSheet(state: state)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .environment(state.router)
        }
        // iPhone: Settings as its own full page over everything (iPad has a Settings section).
        .fullScreenCover(isPresented: Binding(get: { state.showSettings && hSize != .regular }, set: { state.showSettings = $0 })) {
            NavigationStack { SettingsView(state: state, isSheet: true) }
                .formStyle(WebFormStyle())
                .overlay(alignment: .top) { ToastHost(state: state) }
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
    @State private var showMore = false
    @State private var keyboardUp = false
    /// Tasks grow out of the card or row that opened them.
    @Namespace private var zoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The screen's own bottom inset (home indicator), to place the bar from the screen's edge.
    /// Read from the window, never from the layout: that changes while the keyboard moves.
    private var bottomInset: CGFloat {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.safeAreaInsets.bottom ?? 34
    }

    /// The bar sits as far from the bottom edge as from the sides.
    private static let barMargin: CGFloat = 24
    private static let barHeight: CGFloat = 56

    /// How many pages deep each tab is; a change means a page opened or closed.
    private var pageDepth: [Int] {
        let r = state.router
        return [r.homePath.count, r.boardsPath.count, r.inboxPath.count, r.teamPath.count, r.activityPath.count]
    }

    var body: some View {
        page
            // Room for the floating bar (54pt) plus a margin, so the last card clears it. Each page
            // reserves it itself (`barRoom`): an inset added out here doesn't reach the pages inside
            // the navigation stacks, so their last card ended under the bar.
            .environment(\.tkBarRoom, showsNav ? max(0, Self.barMargin * 2 + Self.barHeight - bottomInset) : 0)
            .overlay(alignment: .bottom) {
                // Only the bar animates; the page's inset changes at once, so a push isn't animated twice.
                ZStack(alignment: .bottom) {
                    // The page fades out before the bar, so cards don't run into it.
                    if showsNav {
                        LinearGradient(colors: [TK.page.opacity(0), TK.page.opacity(0.9), TK.page], startPoint: .top, endPoint: .bottom)
                            .frame(height: 110)
                            .ignoresSafeArea(edges: .bottom)
                            .allowsHitTesting(false)
                    }
                    if showsNav {
                        TKMobileNav(items: items, active: navActive, select: select) {
                            state.showAssistant = true
                        }
                        .padding(.horizontal, Self.barMargin)
                        .padding(.bottom, Self.barMargin - bottomInset)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .tkAnimation(TK.Motion.normal, value: showsNav)
            }
            // While typing: a round button just above the keyboard puts it away, on every page
            // (a bottom composer has its own, beside its field).
            .overlay(alignment: .bottomTrailing) {
                if keyboardUp && !TKComposerFocus.shared.on {
                    Button {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    } label: {
                        TKIcon("keyboard-hide", size: 24)
                        .foregroundStyle(TK.ink)
                        .frame(width: 46, height: 46)
                        .overlay(Circle().strokeBorder(TK.border))
                        .tkShadow(.sm, fill: TK.surface, radius: 23)
                    }
                    .buttonStyle(TKPressStyle())
                    .padding(.trailing, Self.barMargin)
                    .padding(.bottom, 12)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .accessibilityLabel("Hide keyboard")
                }
            }
            .tkAnimation(TK.Motion.normal, value: keyboardUp)
            // A swiped-open row closes when you move to another tab or page.
            .onChange(of: state.section) { TKSwipeState.shared.closeAll() }
            .onChange(of: pageDepth) { TKSwipeState.shared.closeAll() }
            .background(TK.page.ignoresSafeArea())
            // The bar steps aside while the keyboard takes the bottom of the screen. Read from the
            // keyboard's real room in the layout, not from show/hide notifications: a hide that never
            // arrived (a field removed while focused) left the bar gone until the app restarted.
            .background {
                GeometryReader { g in
                    Color.clear.onChange(of: g.safeAreaInsets.bottom, initial: true) { _, inset in
                        let up = inset > 120
                        if up != keyboardUp { keyboardUp = up }
                    }
                }
            }
            // More grows out of the bar (from its corner) instead of sliding up as a sheet.
            .overlay {
                if showMore {
                    Color.black.opacity(0.18).ignoresSafeArea()
                        .onTapGesture { closeMore() }
                        .transition(.opacity)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel("Close menu")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if showMore {
                    TKMoreMenu { state.router.go($0) }
                        .environment(\.tkDismiss, TKDismissAction { closeMore() })
                        .frame(maxWidth: 300)
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(TK.border))
                        .shadow(color: .black.opacity(0.14), radius: 24, y: 10)
                        .padding(.trailing, Self.barMargin)
                        .padding(.bottom, Self.barMargin - bottomInset + Self.barHeight + 10)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.4, anchor: .bottomTrailing).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.34, dampingFraction: 0.82), value: showMore)
    }

    /// The web's mobile nav: Home, My tasks, Boards, Inbox, More.
    private var items: [TKNavItem] {
        [TKNavItem(id: .home, label: "Home", icon: "house"),
         TKNavItem(id: .myTasks, label: "My tasks", icon: "circle-check"),
         TKNavItem(id: .boards, label: "Boards", icon: "columns-3"),
         TKNavItem(id: .inbox, label: "Inbox", icon: "inbox", badge: state.unread > 0),
         TKNavItem(id: .settings, label: "More", icon: "ellipsis")]
    }

    /// Sections reached from More light up More.
    private var navActive: AppSection {
        switch state.section {
        case .home, .myTasks, .boards, .inbox: return state.section
        case .board: return .boards
        default: return .settings
        }
    }

    private func closeMore() { showMore = false }

    private func select(_ s: AppSection) {
        TKBarCompact.shared.on = false
        if showMore { showMore = false; if s == .settings { return } }
        if s == .settings { showMore = true; return }
        // Tapping the current item again goes back to its first page, as on the web. Pages stay
        // alive between tabs, so that reset happens without the pop animation.
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { state.router.go(s) }
    }

    /// The bar's four pages stay alive once visited, so switching between them is instant and each
    /// keeps its scroll position, instead of the whole page being rebuilt on every tap.
    private static let kept: [AppSection] = [.home, .myTasks, .boards, .inbox]
    @State private var visited: Set<AppSection> = []

    private var keptKey: AppSection? {
        switch state.section {
        case .home, .settings: return .home
        case .myTasks: return .myTasks
        case .boards, .board: return .boards
        case .inbox: return .inbox
        default: return nil
        }
    }

    private var page: some View {
        let key = keptKey
        return ZStack {
            ForEach(Self.kept, id: \.self) { s in
                if visited.contains(s) || key == s {
                    keptPage(s, active: key == s)
                        .opacity(key == s ? 1 : 0)
                        .allowsHitTesting(key == s)
                        .accessibilityHidden(key != s)
                }
            }
            if key == nil { otherPage }
        }
        // Measured in Instruments: a page's first build costs 60–100ms (a visible hitch on the
        // first tap). Build the others quietly, one at a time, once launch has settled.
        .task {
            for s in [AppSection.inbox, .myTasks, .boards] {
                try? await Task.sleep(for: .milliseconds(700))
                visited.insert(s)
            }
        }
        .onChange(of: key, initial: true) { _, k in
            guard let k else { return }
            // A kept page doesn't appear again, so the Inbox refreshes when it's opened again.
            if !visited.insert(k).inserted, k == .inbox { Task { await state.refreshInbox() } }
        }
    }

    /// Home and My tasks share one path; the hidden one gets an empty path so a push lands only once.
    @ViewBuilder private func keptPage(_ s: AppSection, active: Bool) -> some View {
        switch s {
        case .home: stack(active ? $state.homePath : .constant([])) { WebHomeView(state: state) }
        case .myTasks: stack(active ? $state.homePath : .constant([])) { MyTasksView(state: state) }
        case .boards: stack($state.boardsPath) { BoardsView(state: state) }
        default: stack($state.inboxPath) { InboxView(state: state) }
        }
    }

    @ViewBuilder private var otherPage: some View {
        switch state.section {
        case .search: stack($state.searchPath) { SearchView(state: state) }
        case .team: stack($state.teamPath) { TeamView() }
        case .activity: stack($state.router.activityPath) { ActivityView(state: state) }
        case .reports: NavigationStack { ReportsView().barRoom() }
        case .analytics: NavigationStack { TeamAnalyticsView().barRoom() }
        case .members: NavigationStack { MembersView().environment(\.tkSettingsSection, true).barRoom() }
        default: EmptyView()
        }
    }

    /// The nav steps aside on task screens (their comment box owns the bottom edge) and while typing.
    private var showsNav: Bool {
        if keyboardUp { return false }
        let path: [Route]
        switch state.section {
        case .home, .myTasks, .settings: path = state.homePath
        case .boards, .board: path = state.boardsPath
        case .inbox: path = state.inboxPath
        case .search: path = state.searchPath
        case .team: path = state.teamPath
        case .activity: path = state.router.activityPath
        default: path = []
        }
        if case .task = path.last { return false }
        return true
    }

    private func stack<V: View>(_ path: Binding<[Route]>, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: path) {
            root()
                .barRoom()
                .navigationDestination(for: Route.self) { route in RouteView(route: route, state: state).barRoom() }
        }
        .environment(\.tkZoom, zoom)
    }
}

private struct TKBarRoomKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }

extension EnvironmentValues {
    /// How much of the bottom the iPhone's floating bar covers (0 when it's hidden).
    var tkBarRoom: CGFloat {
        get { self[TKBarRoomKey.self] }
        set { self[TKBarRoomKey.self] = newValue }
    }
}

/// Keeps a page's content clear of the floating bar: scrolling pages can still scroll under it,
/// but their end stops above it.
private struct BarRoom: ViewModifier {
    @Environment(\.tkBarRoom) private var room
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: room) }
    }
}

private extension View {
    func barRoom() -> some View { modifier(BarRoom()) }
}

// MARK: - push

/// Push registration, notification actions, APNs token upload.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        Appearance.apply()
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
    @MainActor static func install() {
        // Dragging any list or page also puts the keyboard away.
        UIScrollView.appearance().keyboardDismissMode = .interactive
        NotificationCenter.default.addObserver(forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? UIWindow else { return }
            MainActor.assumeIsolated { attach(to: window) }
        }
    }

    @MainActor private static func attach(to window: UIWindow) {
        guard !(window.gestureRecognizers ?? []).contains(where: { $0.name == name }) else { return }
        let tap = UITapGestureRecognizer(target: Target.shared, action: #selector(Target.tapped(_:)))
        tap.name = name
        tap.cancelsTouchesInView = false
        tap.delegate = Target.shared
        window.addGestureRecognizer(tap)
    }

    private static let name = "taskeni.keyboardDismiss"

    private final class Target: NSObject, UIGestureRecognizerDelegate {
        static let shared = Target()
        @objc func tapped(_ g: UITapGestureRecognizer) { g.view?.endEditing(true) }
        // Not when the tap is on a text field or text view itself (that would fight the cursor),
        // and never blocking other gestures.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var v = touch.view
            while let cur = v {
                if cur is UITextField || cur is UITextView { return false }
                v = cur.superview
            }
            return true
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
