import SwiftUI
import TaskeniKit

/// iPad (regular width): a native sidebar and a detail stack per section. The sidebar lists the
/// pages, Starred, the shared board categories, Boards and the workspace pages; Keni AI opens as
/// an inspector beside the page.
struct SplitShell: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @State private var columns: NavigationSplitViewVisibility = .all

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(state: state)
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 340)
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        // Keni AI as a panel over the right of the page. (A system inspector crashed SwiftUI when a
        // task was pushed in the detail column, and on the split view it wouldn't close; iOS 27.)
        .overlay(alignment: .trailing) {
            if router.showAssistant {
                NavigationStack {
                    AssistantView(isSheet: true, close: closeKeni, question: router.assistantQuestion)
                }
                .frame(width: 420)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(TK.borderSubtle))
                .tkShadow(.popover)
                .padding(12)
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .onKeyPress(.escape) { closeKeni(); return .handled }
            }
        }
        .tkAnimation(TK.Motion.slowOut, value: router.showAssistant)
        .tint(TK.ink)
    }

    private func closeKeni() {
        router.showAssistant = false
        router.assistantQuestion = nil
    }

    @ViewBuilder
    private var detail: some View {
        @Bindable var router = router
        switch router.section {
        case .home, .more:
            stack($router.homePath) { WebHomeView(state: state) }
        case .myTasks:
            stack($router.myTasksPath) { MyTasksView(state: state) }
        case .boards:
            stack($router.boardsPath) { BoardsView(state: state) }
        case .board(let id):
            stack($router.boardsPath) { BoardScreen(boardId: id, state: state) }
                .id(id)
        case .inbox:
            stack($router.inboxPath) { InboxView(state: state) }
        case .activity:
            stack($router.activityPath) { ActivityView(state: state) }
        case .search:
            stack($router.searchPath) { SearchView(state: state) }
        case .settings:
            NavigationStack { SettingsView(state: state) }
        case .reports:
            NavigationStack { ReportsView() }
        case .analytics:
            NavigationStack { TeamAnalyticsView().tkRootPage("Team analytics") }
        case .team:
            stack($router.teamPath) { TeamView() }
        case .members:
            NavigationStack { MembersView().tkRootPage("Members") }
        }
    }

    private func stack<V: View>(_ path: Binding<[Route]>, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: path) {
            root().navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
        }
    }
}

/// The sidebar: the workspace, its pages, Starred, the board categories, Boards, and Workspace.
private struct Sidebar: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @State private var boardSettings: BoardSheetRef?
    @AppStorage("sidebarClosedGroups") private var closedGroups = ""

    private var boards: [HomeData.BoardGlance] {
        if let b = state.home?.boards, !b.isEmpty { return b }
        return state.boards.map { HomeData.BoardGlance(id: $0.id, name: $0.name, icon: $0.icon ?? "columns-3", private: $0.private, colorHex: $0.colorHex) }
    }

    /// Boards in their sidebar order: placed ones by their shared order, then the rest by name.
    private func sorted(_ list: [HomeData.BoardGlance]) -> [HomeData.BoardGlance] {
        list.sorted { a, b in
            switch (a.sidebarOrder, b.sidebarOrder) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        }
    }

    var body: some View {
        let cats = state.home?.categories ?? []
        let known = Set(cats.map(\.id))
        let starred = boards.filter(\.starred).sorted { ($0.starOrder ?? 0) < ($1.starOrder ?? 0) }
        let rest = sorted(boards.filter { $0.categoryId == nil || !known.contains($0.categoryId!) })
        let wsName = state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "Workspace"
        let selection = Binding<AppSection?>(get: { router.section }, set: { if let s = $0 { router.show(s) } })

        List(selection: selection) {
            Section {
                page("Home", symbol: "house", .home)
                page("My Tasks", symbol: "checkmark.circle", .myTasks, count: state.home.map { $0.counts.overdue + $0.counts.today + $0.counts.upcoming + $0.counts.later })
                page("Inbox", symbol: "tray", .inbox, count: state.unread)
                page("Search", symbol: "magnifyingglass", .search)
                page("Reports", symbol: "chart.bar", .reports)
                if AccountStore.shared.canManage { page("Team Monitoring", symbol: "person.2", .team) }
                page("Activities", symbol: "text.bubble", .activity)
            }
            if !starred.isEmpty {
                group("Starred") { ForEach(starred) { boardRow($0) } }
            }
            ForEach(cats) { c in
                let inCat = sorted(boards.filter { $0.categoryId == c.id })
                if !inCat.isEmpty { group(c.name) { ForEach(inCat) { boardRow($0) } } }
            }
            group("Boards") {
                ForEach(rest) { boardRow($0) }
                page("All Boards", symbol: "square.grid.2x2", .boards)
            }
            Section {
                page("Members", symbol: "person.crop.circle", .members, count: AccountStore.shared.members.count, quiet: true)
                page("Settings", symbol: "gearshape", .settings)
            } header: {
                SettingsHeader("Workspace")
            }
        }
        .listStyle(.sidebar)
        .font(TK.Font.body)
        .navigationTitle(wsName)
        .refreshable { await state.refreshAll() }
        .tkPageCover(item: $boardSettings) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
    }

    /// A collapsible section, remembered across launches.
    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let key = "|\(title)|"
        let open = Binding(get: { !closedGroups.contains(key) },
                           set: { closedGroups = $0 ? closedGroups.replacingOccurrences(of: key, with: "") : closedGroups + key })
        return Section(isExpanded: open, content: content) { SettingsHeader(title) }
    }

    private func page(_ title: String, symbol: String, _ section: AppSection, count: Int? = nil, quiet: Bool = false) -> some View {
        let n = quiet ? 0 : (count ?? 0)
        return Label { Text(title).foregroundStyle(router.section == section ? TK.onAccent : TK.ink) } icon: { Image(systemName: symbol) }
            .badge(n > 0 ? Text("\(n)").foregroundStyle(router.section == section ? TK.onAccent : TK.ink2) : nil)
            .tag(section)
            .accessibilityIdentifier("sidebar.\(title)")
    }

    private func boardRow(_ b: HomeData.BoardGlance) -> some View {
        Label {
            HStack(spacing: 6) {
                Text(b.name).lineLimit(1)
                if b.private { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(TK.ink3).accessibilityLabel("Private") }
            }
        } icon: {
            BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 22)
        }
        .badge(Text("\(b.open)").foregroundStyle(router.section == .board(b.id) ? TK.onAccent : TK.ink2))
        .tag(AppSection.board(b.id))
        .contextMenu {
            Button { router.openBoard(b.id) } label: { Label("Open", systemImage: "square.grid.2x2") }
            Button {
                Task { try? await BoardAdmin.shared.setStarred(b.id, !b.starred); await state.refreshHome() }
            } label: { Label(b.starred ? "Unstar" : "Star", systemImage: b.starred ? "star.slash" : "star") }
            Button { boardSettings = BoardSheetRef(id: b.id) } label: { Label("Board Settings", systemImage: "slider.horizontal.3") }
            Button {
                Clipboard.copy(state.server.appURL(path: "/b/\(b.id)"))
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            } label: { Label("Copy Link", systemImage: "link") }
        }
    }
}

struct RouteView: View {
    let route: Route
    @Bindable var state: AppState
    var body: some View {
        switch route {
        case .task(let key): TaskDetailView(key: key, state: state)
        case .board(let id): BoardScreen(boardId: id, state: state)
        case .myTasks: MyTasksView(state: state)
        case .person(let id): TeamPersonView(userId: id)
        case .page(let s): MorePage(section: s, state: state)
        }
    }
}

struct ToastHost: View {
    @Bindable var state: AppState
    var body: some View {
        ZStack {
            if let toast = state.toast {
                ToastView(toast: toast) { tkWithAnimation(TK.Motion.fadeOut) { state.toast = nil } }
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.undo == nil ? 2.6 : 4.5))
                        if state.toast?.id == toast.id { tkWithAnimation(TK.Motion.fadeOut) { state.toast = nil } }
                    }
            }
        }
        .tkAnimation(TK.Motion.slowOut, value: state.toast)
    }
}


/// A secondary area pushed in iPhone's More tab (or from a toolbar's Search button).
struct MorePage: View {
    let section: AppSection
    @Bindable var state: AppState

    var body: some View {
        switch section {
        case .search: SearchView(state: state)
        case .team: TeamView()
        case .activity: ActivityView(state: state)
        case .reports: ReportsView()
        case .analytics: TeamAnalyticsView().tkRootPage("Team analytics")
        case .members: MembersView().environment(\.tkSettingsSection, true)
        case .settings: SettingsView(state: state)
        default: EmptyView()
        }
    }
}
