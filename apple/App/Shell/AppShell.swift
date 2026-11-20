import SwiftUI
import TaskeniKit

/// The app's one shell on iPhone and iPad (iOS 26): a system `TabView` with a navigation stack per
/// tab, so the tab bar, sidebar and navigation bars are the system's and draw in Liquid Glass.
///
/// - iPhone: a tab bar with Home, My tasks, Boards, Inbox and Search. Workspace pages (Settings,
///   Team, Activity, Reports, Members) are pushed inside the current tab from the account menu.
/// - iPad: the same tabs as a sidebar (`sidebarAdaptable`), with a tab per board and a Workspace
///   section. Keni AI is an inspector beside the page (a sheet on iPhone).
struct AppShell: View {
    @Bindable var state: AppState
    @Environment(\.horizontalSizeClass) private var hSize
    /// Tasks grow out of the card or row that opened them.
    @Namespace private var zoom
    /// Board settings opened from a sidebar board's menu.
    @State private var boardSettings: BoardSheetRef?

    private var regular: Bool { hSize == .regular }

    private var selection: Binding<AppSection> {
        Binding(get: { state.router.section }, set: { new in
            guard new != state.router.section else { return }
            TKSwipeState.shared.closeAll()
            state.router.go(new)
            // A tab stays alive once opened, so the Inbox refreshes when it's opened again.
            if new == .inbox { Task { await state.refreshInbox() } }
        })
    }

    var body: some View {
        @Bindable var router = state.router
        TabView(selection: selection) {
            Tab("Home", systemImage: "house", value: AppSection.home) {
                stack($router.homePath) { WebHomeView(state: state) }
            }
            .accessibilityIdentifier("tab.home")
            Tab("My tasks", systemImage: "checkmark.circle", value: AppSection.myTasks) {
                stack($router.myTasksPath) { MyTasksView(state: state) }
            }
            .accessibilityIdentifier("tab.myTasks")
            Tab("Boards", systemImage: "rectangle.split.3x1", value: AppSection.boards) {
                // Board tabs (iPad) share the boards path: only the showing one is bound to it.
                stack(router.section == .boards ? $router.boardsPath : .constant([])) { BoardsView(state: state) }
            }
            .accessibilityIdentifier("tab.boards")
            Tab("Inbox", systemImage: "tray", value: AppSection.inbox) {
                stack($router.inboxPath) { InboxView(state: state) }
            }
            .badge(state.unread)
            .accessibilityIdentifier("tab.inbox")

            // iPad's sidebar: boards by group, then the workspace's pages. Hidden from the tab bar.
            ForEach(regular ? boardGroups : []) { group in
                TabSection(group.title) {
                    ForEach(group.boards) { b in
                        Tab(b.name, systemImage: b.private ? "lock" : "rectangle.split.3x1", value: AppSection.board(b.id)) {
                            stack(router.section == .board(b.id) ? $router.boardsPath : .constant([])) {
                                BoardScreen(boardId: b.id, state: state)
                            }
                        }
                        .contextMenu {
                            BoardMenu(boardId: b.id, starred: b.starred, state: state) { boardSettings = BoardSheetRef(id: b.id) }
                        }
                    }
                }
                .defaultVisibility(.hidden, for: .tabBar)
            }
            TabSection("Workspace") {
                // Managers see it in the sidebar; for others it exists only while a link shows it.
                ForEach(regular && (AccountStore.shared.canManage || router.section == .team) ? [AppSection.team] : [], id: \.self) { _ in
                    Tab("Team monitoring", systemImage: "person.2", value: AppSection.team) {
                        stack($router.teamPath) { TeamView() }
                    }
                }
                ForEach(regular ? [AppSection.activity] : [], id: \.self) { _ in
                    Tab("Activities", systemImage: "bubble.left.and.bubble.right", value: AppSection.activity) {
                        stack($router.activityPath) { ActivityView(state: state) }
                    }
                    Tab("Reports", systemImage: "chart.bar", value: AppSection.reports) {
                        stack(nil) { ReportsView() }
                    }
                    Tab("Members", systemImage: "person.3", value: AppSection.members) {
                        stack(nil) { MembersView().navigationTitle("Members").tkRootToolbar() }
                    }
                    Tab("Settings", systemImage: "gearshape", value: AppSection.settings) {
                        stack(nil) { WebSettingsTabs(state: state).navigationTitle("Settings").tkRootToolbar() }
                    }
                }
            }
            .defaultVisibility(.hidden, for: .tabBar)
            // Search goes last: iOS sets a search-role tab apart (and turns it into the search field)
            // only when it's the TabView's last tab.
            Tab(value: AppSection.search, role: .search) {
                stack($router.searchPath) { SearchView(state: state) }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        // iPad: the sidebar beside the page when there's room (landscape), the tab bar on top in
        // portrait, where an open sidebar covers the page. Its button switches either way.
        .defaultAdaptableTabBarPlacement(Self.wideAtLaunch ? .sidebar : .tabBar)
        .tabBarMinimizeBehavior(.onScrollDown)
        // Keni AI: an inspector beside the page on iPad, a sheet on iPhone. Only the app opens the
        // inspector: with the sidebar showing, iPadOS presented it by itself at launch and wrote
        // `true` back. (Inside each tab's NavigationStack it crashed every push on iPhone.)
        .inspector(isPresented: Binding(get: { regular && router.showAssistant }, set: { if !$0 { router.showAssistant = false } })) {
            keni.inspectorColumnWidth(min: 340, ideal: 400, max: 480)
        }
        .sheet(isPresented: Binding(get: { !regular && router.showAssistant }, set: { router.showAssistant = $0 })) {
            keni
        }
        .onChange(of: router.showAssistant) { _, on in if !on { router.assistantQuestion = nil } }
        // Settings and Search used to be sheets; asking for them now opens the page or the tab.
        .onChange(of: router.showSettings, initial: true) { _, on in if on { router.go(.settings) } }
        .onChange(of: router.showSearch, initial: true) { _, on in if on { router.go(.search) } }
        .tkPageCover(item: $boardSettings) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
        // A swiped-open row closes when a page opens or closes.
        .onChange(of: router.currentPath.count) { TKSwipeState.shared.closeAll() }
    }

    /// Whether the window is landscape-wide when the shell first appears (the tab bar's placement
    /// is only a default, read once).
    private static var wideAtLaunch: Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let width = scene?.windows.first?.bounds.width ?? scene?.screen.bounds.width ?? 0
        return width >= 1000
    }

    private func stack<V: View>(_ path: Binding<[Route]>?, @ViewBuilder root: () -> V) -> some View {
        Group {
            if let path {
                NavigationStack(path: path) { destinations(root()) }
            } else {
                NavigationStack { destinations(root()) }
            }
        }
        .environment(\.tkZoom, zoom)
    }

    private func destinations<V: View>(_ root: V) -> some View {
        root.navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
    }

    private var keni: some View {
        NavigationStack {
            AssistantView(isSheet: true, close: { state.router.showAssistant = false }, question: state.router.assistantQuestion)
        }
    }

    // MARK: iPad sidebar boards

    struct BoardGroup: Identifiable {
        let id: String
        let title: String
        let boards: [HomeData.BoardGlance]
    }

    private var allBoards: [HomeData.BoardGlance] {
        if let b = state.home?.boards, !b.isEmpty { return b }
        return state.boards.map { HomeData.BoardGlance(id: $0.id, name: $0.name, icon: $0.icon ?? "columns-3", private: $0.private, colorHex: $0.colorHex) }
    }

    /// Starred boards, then each category's, then the rest, in the web sidebar's order. A board
    /// appears once (a tab's value must be unique), so starred ones aren't repeated below.
    private var boardGroups: [BoardGroup] {
        let boards = allBoards
        let starred = boards.filter(\.starred).sorted { ($0.starOrder ?? 0) < ($1.starOrder ?? 0) }
        let others = boards.filter { !$0.starred }
        let cats = state.home?.categories ?? []
        let known = Set(cats.map(\.id))
        var groups: [BoardGroup] = []
        if !starred.isEmpty { groups.append(BoardGroup(id: "starred", title: "Starred", boards: starred)) }
        for c in cats {
            let inCat = Self.sorted(others.filter { $0.categoryId == c.id })
            if !inCat.isEmpty { groups.append(BoardGroup(id: "cat-\(c.id)", title: c.name, boards: inCat)) }
        }
        let rest = Self.sorted(others.filter { $0.categoryId == nil || !known.contains($0.categoryId!) })
        if !rest.isEmpty { groups.append(BoardGroup(id: "boards", title: "Boards", boards: rest)) }
        return groups
    }

    /// Placed boards by their shared order, then the rest by name.
    private static func sorted(_ list: [HomeData.BoardGlance]) -> [HomeData.BoardGlance] {
        list.sorted { a, b in
            switch (a.sidebarOrder, b.sidebarOrder) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        }
    }
}
