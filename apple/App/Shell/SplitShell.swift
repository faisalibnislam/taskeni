import SwiftUI
import TaskeniKit

/// The sidebar layout: iPad (regular width) and every Mac window. Sections and boards on the
/// left, the chosen one on the right with its own stack of pages.
struct SplitShell: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @State private var columns: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(state: state)
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 340)
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder
    private var detail: some View {
        @Bindable var router = router
        switch router.section {
        case .home:
            stack($router.homePath) { HomeView(state: state, showsAccountButton: false) }
        case .boards:
            stack($router.boardsPath) { BoardsView(state: state) }
        case .board(let id):
            stack($router.boardsPath) { BoardScreen(boardId: id, state: state) }
                .id(id)
        case .inbox:
            stack($router.inboxPath) { InboxView(state: state) }
        case .search:
            stack($router.searchPath) { SearchView(state: state) }
        case .settings:
            NavigationStack { SettingsView(state: state) }
        case .reports:
            NavigationStack { ReportsView() }
        case .analytics:
            NavigationStack { TeamAnalyticsView() }
        }
    }

    private func stack<V: View>(_ path: Binding<[Route]>, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: path) {
            root().navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
        }
    }
}

struct Sidebar: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @State private var boardSettings: BoardSheetRef?

    private var boards: [HomeData.BoardGlance] {
        if let b = state.home?.boards, !b.isEmpty { return b }
        return state.boards.map { HomeData.BoardGlance(id: $0.id, name: $0.name, icon: $0.icon ?? "columns-3", private: $0.private, colorHex: $0.colorHex) }
    }

    var body: some View {
        List(selection: Binding(get: { Optional(router.section) }, set: { if let s = $0 { router.section = s } })) {
            Section {
                Label("Home", systemImage: "house").tag(AppSection.home)
                Label("Inbox", systemImage: "bell")
                    .badge(state.unread)
                    .tag(AppSection.inbox)
                Label("Search", systemImage: "magnifyingglass").tag(AppSection.search)
                Label("All boards", systemImage: "square.grid.2x2").tag(AppSection.boards)
                Label("Team", systemImage: "chart.pie").tag(AppSection.analytics)
                Label("Reports", systemImage: "chart.bar.xaxis").tag(AppSection.reports)
                Button { router.showAssistant = true } label: { KeniLabel(size: 18).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.ink)
            }
            Section("Boards") {
                ForEach(boards) { b in
                    HStack(spacing: 10) {
                        BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 22)
                        Text(b.name).lineLimit(1)
                        if b.private { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Theme.ink3).accessibilityLabel("Private") }
                        Spacer()
                        if b.overdue > 0 {
                            Text("\(b.overdue)").font(.caption.weight(.semibold)).foregroundStyle(Theme.danger)
                        }
                    }
                    .tag(AppSection.board(b.id))
                    .contextMenu { BoardMenu(boardId: b.id, starred: b.starred, state: state) { boardSettings = BoardSheetRef(id: b.id) } }
                }
            }
            Section {
                Label("Settings", systemImage: "gearshape").tag(AppSection.settings)
            }
        }
        .listStyle(.sidebar)
        .navigationTitle(state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "Taskeni")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { router.showQuickAdd = true } label: { Label("New task", systemImage: "plus") }
                    .help("New task (⌘N)")
            }
        }
        .refreshable { await state.refreshAll() }
        .sheet(item: $boardSettings) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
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
        }
    }
}

struct ToastHost: View {
    @Bindable var state: AppState
    var body: some View {
        ZStack {
            if let toast = state.toast {
                ToastView(toast: toast) { withAnimation(.snappy) { state.toast = nil } }
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.undo == nil ? 2.6 : 4.5))
                        if state.toast?.id == toast.id { withAnimation(.snappy) { state.toast = nil } }
                    }
                    .onTapGesture { withAnimation(.snappy) { state.toast = nil } }
            }
        }
        .animation(.snappy, value: state.toast)
    }
}

