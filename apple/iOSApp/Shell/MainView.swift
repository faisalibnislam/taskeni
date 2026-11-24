import SwiftUI
import TaskeniKit

/// Signed out: Welcome. Signed in: the app. Sets the tint, the appearance and the window's toasts.
struct RootView: View {
    @Bindable var state: AppState

    var body: some View {
        Group {
            if state.isLinked {
                MainView(state: state)
                    .transition(.opacity)
            } else {
                WelcomeView(state: state)
                    .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: state.isLinked)
        // Taskeni ink is the tint: toggles, selection, links, the selected tab.
        .tint(Palette.accent)
        // Toasts show under the bar of the page in front (each page is a `toastHost()`).
        .toastDriver(state)
        // Light, dark or automatic, as chosen in Settings on this device, on the window so sheets
        // and alerts follow it.
        .onAppear { AccountStore.shared.applyAppearance() }
    }
}

/// The signed-in app: a `TabView` that is a tab bar on iPhone and a sidebar on iPad.
///
/// - Tabs: Home, My tasks, Inbox, Boards, then Search (the search role, last, as iOS requires).
/// - iPad sidebar sections: every board (each a tab) and the workspace pages (Team, Reports,
///   Activity, Analytics, then the workspace admin pages). They're hidden from the iPhone tab bar,
///   where boards open inside Boards and workspace pages from Home.
/// - Sheets: Quick add, Settings (your own settings), and Keni AI (an inspector beside the page
///   on iPad).
struct MainView: View {
    @Bindable var state: AppState
    @Environment(\.horizontalSizeClass) private var hSize
    @Namespace private var sheetZoom

    private var regular: Bool { hSize == .regular }

    /// The window's width, read by a sibling of the TabView (a geometry read inside the TabView
    /// breaks the search tab, see HANDOFF Gotchas).
    @State private var windowWidth: CGFloat = 0
    /// The sidebar sits beside the page only from about 1100pt (iPad landscape, large windows);
    /// narrower windows get the top tab bar with the sidebar a tap away, not a sidebar laid over
    /// a dimmed page.
    private var opensWithSidebar: Bool { windowWidth >= 1100 }

    private var selection: Binding<AppSection> {
        Binding(get: { state.router.section }, set: { new in
            guard new != state.router.section else {
                // Tapping the selected tab again returns it to its first page.
                state.router.setPath([], for: new)
                return
            }
            state.router.section = new
            if new == .inbox { Task { await state.refreshInbox() } }
        })
    }

    var body: some View {
        ZStack {
            Color.clear
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { windowWidth = $0 }
            tabs
        }
    }

    private var tabs: some View {
        @Bindable var router = state.router
        return TabView(selection: selection) {
            Tab(value: AppSection.home) {
                stack(.home) { HomeView() }
            } label: { Label("Home", lucide: "house") }
            .accessibilityIdentifier("tab.home")

            Tab(value: AppSection.myTasks) {
                stack(.myTasks) { MyTasksView() }
            } label: { Label("My Tasks", lucide: "circle-check") }
            .accessibilityIdentifier("tab.myTasks")

            Tab(value: AppSection.inbox) {
                stack(.inbox) { InboxView() }
            } label: { Label("Inbox", lucide: "inbox") }
            .badge(state.unread)
            .accessibilityIdentifier("tab.inbox")

            Tab(value: AppSection.boards) {
                stack(.boards) { BoardsView() }
            } label: { Label("Boards", lucide: "columns-3") }
            .accessibilityIdentifier("tab.boards")

            TabSection {
                ForEach(state.boards) { board in
                    Tab(value: AppSection.board(board.id)) {
                        stack(.board(board.id)) { BoardView(boardId: board.id).id(board.id) }
                    } label: {
                        Label(board.name, lucide: Lucide.icon(board.icon ?? "") != nil ? (board.icon ?? "columns-3") : "columns-3")
                    }
                    // Sidebar only: on iPhone (and narrow iPad windows) boards open inside Boards.
                    .hidden(!regular)
                }
            } header: {
                Text("Boards")
            }

            TabSection {
                workspaceTab(.team, String(localized: "Team"), icon: "users")
                workspaceTab(.reports, String(localized: "Reports"), icon: "chart-column")
                workspaceTab(.activity, String(localized: "Activity"), icon: "activity")
                workspaceTab(.analytics, String(localized: "Analytics"), icon: "gauge")
                // The workspace's admin pages (owner, 2026-11-24: out of Settings, which keeps
                // your own settings).
                ForEach(SettingsPage.workspaceEntries, id: \.self) { page in
                    workspaceTab(.admin(page), page.workspaceTitle, icon: page.workspaceIcon)
                }
            } header: {
                Text("Workspace")
            }

            Tab(value: AppSection.search, role: .search) {
                stack(.search) { SearchView() }
            } label: { Label("Search", lucide: "search") }
        }
        .tabViewStyle(.sidebarAdaptable)
        // iPad opens with the sidebar beside the page when the window is wide enough for both
        // (landscape, large windows); narrower windows open with the tab bar at the top and the
        // sidebar a tap away, rather than a sidebar laid over a dimmed page.
        .defaultAdaptableTabBarPlacement(opensWithSidebar ? .sidebar : .automatic)
        .tabViewSidebarHeader { SidebarHeader() }
        // Owner, 2026-11-23: the tab bar always stays full width with every tab's label; it never
        // shrinks to the selected tab and Search while scrolling.
        .tabBarMinimizeBehavior(.never)
        // Keni AI: an inspector beside the page on iPad, a sheet on iPhone. Only the app opens the
        // inspector (iPadOS has presented one by itself when the sidebar appears).
        .inspector(isPresented: Binding(get: { regular && router.showAssistant }, set: { if !$0 { router.showAssistant = false } })) {
            keni.inspectorColumnWidth(min: 340, ideal: 400, max: 520)
        }
        .sheet(isPresented: Binding(get: { !regular && router.showAssistant }, set: { router.showAssistant = $0 })) {
            KeniView(question: state.router.assistantQuestion, hostsToasts: true)
        }
        .onChange(of: router.showAssistant) { _, on in if !on { router.assistantQuestion = nil } }
        .sheet(isPresented: $router.showQuickAdd, onDismiss: {
            router.quickAddListID = nil
            router.sheetSource = nil
        }) {
            // Zooms out of the toolbar item that opened it; a plain sheet from anywhere else.
            QuickAddView()
                .modifier(SheetZoom(source: router.sheetSource, namespace: sheetZoom))
        }
        .sheet(isPresented: $router.showSettings, onDismiss: { router.settingsPage = .root }) {
            SettingsView(start: router.settingsPage)
                .presentationSizing(.page)
        }
        .environment(\.sheetZoom, sheetZoom)
        .onAppear { router.adapt(wide: regular) }
        .onChange(of: regular) { _, wide in router.adapt(wide: wide) }
        // Text dropped on the window becomes a new task.
        .dropDestination(for: String.self) { items, _ in
            guard let text = items.first?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
                  !BoardDrag.isCard(text) else { return }
            router.quickAddDraft = String(text.prefix(300))
            router.openQuickAdd()
        }
    }

    private func workspaceTab(_ section: AppSection, _ title: String, icon: String) -> some TabContent<AppSection> {
        Tab(value: section) {
            stack(section) {
                // An admin page is the tab's first page here, so it gets the root toolbar.
                WorkspacePage(section: section)
                    .workspaceRootToolbar(section, enabled: section.isAdminPage)
            }
        } label: { Label(title, lucide: icon) }
        // Sidebar only: on iPhone these open from Home's Workspace section.
        .hidden(!regular)
    }

    /// A tab's stack. Its first page and each pushed page show the toast under the bar.
    private func stack<V: View>(_ section: AppSection, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: state.router.binding(for: section)) {
            root()
                .toastHost()
                .navigationDestination(for: Route.self) { RouteView(route: $0).toastHost() }
        }
    }

    private var keni: some View {
        KeniView(question: state.router.assistantQuestion)
    }
}

/// The sidebar's header: the workspace, as the web's sidebar shows it, and your account (opens
/// Settings). On iPad the account lives here rather than in the toolbar, so a narrow window's top
/// tab bar leaves Keni and New Task in view. (The sidebar's bottom bar isn't exposed to VoiceOver,
/// so it isn't used.)
private struct SidebarHeader: View {
    var body: some View {
        let account = AccountStore.shared
        let name = AppState.shared.home?.workspace.name ?? account.workspace?.name ?? "Taskeni"
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                WorkspaceTile(name: name, picture: account.workspacePicture, size: 30)
                Text(name).font(.headline).foregroundStyle(Palette.ink).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            AccountButton()
        }
    }
}

/// The page for a route pushed onto a tab's stack.
struct RouteView: View {
    let route: Route
    var body: some View {
        switch route {
        case .task(let key): TaskView(key: key)
        // Keyed by board, so another board gets its own store.
        case .board(let id): BoardView(boardId: id).id(id)
        case .boardSettings(let id): BoardSettingsView(boardId: id)
        case .myTasks: MyTasksView()
        case .person(let id): PersonView(userId: id)
        case .section(let page): WorkspacePage(section: page)
        }
    }
}

/// A workspace page (a sidebar tab on iPad, pushed on iPhone): Team, Reports, Activity, Analytics
/// and the admin pages.
struct WorkspacePage: View {
    let section: AppSection
    var body: some View {
        switch section {
        case .team: TeamView()
        case .reports: ReportsView()
        case .activity: ActivityView()
        case .analytics: AnalyticsView()
        case .admin(let page): SettingsDestination(page: page)
        default: EmptyView()
        }
    }
}

extension EnvironmentValues {
    /// The namespace sheets zoom out of (a toolbar button's `matchedTransitionSource`).
    @Entry var sheetZoom: Namespace.ID? = nil
}
