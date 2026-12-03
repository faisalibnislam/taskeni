import SwiftUI
import TaskeniKit

/// The app's tabs: native list screens, plus (in the iPad sidebar) the starred boards.
enum AppTab: Hashable {
    case home, my, inbox, boards, search
    case board(String)

    /// The tab for a native route ("/inbox" → .inbox), nil for a web page.
    init?(nativePath path: String) {
        let first = path.split(whereSeparator: { "/?#".contains($0) }).first.map(String.init) ?? "home"
        switch first {
        case "home", "": self = .home
        case "my": self = .my
        case "inbox": self = .inbox
        case "boards": self = .boards
        case "search": self = .search
        default: return nil
        }
    }
}

/// Which tab is showing and the web pages pushed on each tab's stack.
@MainActor
@Observable
final class Navigator {
    var tab: AppTab = .home
    var paths: [AppTab: [String]] = [:]
    var keniOpen = false

    /// Opens a page of the app: a native screen for Home, My tasks, Inbox, Boards and Search,
    /// otherwise the web page on the current tab's stack.
    func open(_ path: String) {
        if let tab = AppTab(nativePath: path) {
            self.tab = tab
            paths[tab] = []
            return
        }
        // A board's own sidebar tab shows it at its root.
        if case .board(let id) = tab, path == "/b/\(id)" { paths[tab] = []; return }
        push(path, on: tab)
    }

    func push(_ path: String, on tab: AppTab? = nil) {
        let t = tab ?? self.tab
        var stack = paths[t] ?? []
        if stack.last == path { return }
        stack.append(path)
        paths[t] = stack
    }

    func binding(for tab: AppTab) -> Binding<[String]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }
}

/// Signed in: the native tab bar (a sidebar on iPad, `sidebarAdaptable`) with a navigation stack per
/// tab. The web view waits in the parking slot behind until a web page is pushed.
struct AppFrame: View {
    @Bindable var model: ShellModel
    @Bindable var nav: Navigator
    private var engine: Engine { model.engine }

    var body: some View {
        ZStack {
            WebSlot(webView: model.web.webView, parking: true)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            tabs
        }
        .sheet(isPresented: $nav.keniOpen) {
            KeniChat(engine: engine) { path in
                nav.keniOpen = false
                nav.open(path)
            }
        }
        .onAppear {
            engine.watch("boards")
            engine.watch("home")
        }
    }

    private var tabs: some View {
        TabView(selection: $nav.tab) {
            Tab(String(localized: "Home"), systemImage: "house", value: AppTab.home) {
                stack(.home) { HomeScreen(model: model, nav: nav) }
            }
            Tab(String(localized: "My Tasks"), systemImage: "checkmark.circle", value: AppTab.my) {
                stack(.my) { MyTasksScreen(model: model, nav: nav) }
            }
            Tab(String(localized: "Inbox"), systemImage: "tray", value: AppTab.inbox) {
                stack(.inbox) { InboxScreen(model: model, nav: nav) }
            }
            .badge(engine.home?.counts.unread ?? 0)
            Tab(String(localized: "Boards"), systemImage: "square.grid.2x2", value: AppTab.boards) {
                stack(.boards) { BoardsScreen(model: model, nav: nav) }
            }
            Tab(value: AppTab.search, role: .search) {
                stack(.search) { SearchScreen(model: model, nav: nav) }
            }
            // iPad sidebar only: the workspace's boards, in the web sidebar's sections (Starred,
            // categories, Boards). On iPhone they're on the Boards tab.
            ForEach(sidebarSections) { section in
                TabSection(section.title) {
                    ForEach(section.boards) { board in
                        Tab(board.name, systemImage: BoardStyle.symbol(board.icon), value: AppTab.board(board.id)) {
                            stack(.board(board.id)) { WebScreen(model: model, nav: nav, path: "/b/\(board.id)", fallbackTitle: board.name) }
                        }
                    }
                }
                .defaultVisibility(.hidden, for: .tabBar)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        // iPad opens with the sidebar, like Mail and Notes; narrow windows and iPhone get the tab bar.
        .defaultAdaptableTabBarPlacement(.sidebar)
        .tabViewSidebarHeader {
            Text(engine.workspace?.name ?? "Taskeni")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Each board once: Starred first, then the sections it isn't starred in.
    private var sidebarSections: [BoardsFeed.Section] {
        var seen = Set<String>()
        return (engine.boards?.sections ?? []).compactMap { section in
            let boards = section.boards.filter { seen.insert($0.id).inserted }
            return boards.isEmpty ? nil : BoardsFeed.Section(id: section.id, title: section.title, boards: boards)
        }
    }

    private func stack<Root: View>(_ tab: AppTab, @ViewBuilder root: () -> Root) -> some View {
        NavigationStack(path: nav.binding(for: tab)) {
            root()
                .navigationDestination(for: String.self) { path in
                    WebScreen(model: model, nav: nav, path: path, fallbackTitle: nil)
                }
        }
    }
}

/// A web page of the app under a native navigation bar: a board, a task, settings, the Team page…
/// The page's own links stay in this screen; its title is the page's.
struct WebScreen: View {
    @Bindable var model: ShellModel
    let nav: Navigator
    let path: String
    let fallbackTitle: String?
    /// Where this screen's page last was (a task opened over the board, a settings tab), so coming
    /// back to this screen shows it again.
    @State private var current: String?
    @State private var title: String?
    @State private var active = false

    var body: some View {
        WebSlot(webView: model.web.webView)
            .ignoresSafeArea(.container, edges: .bottom)
            .navigationTitle(title ?? fallbackTitle ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KeniButton { nav.keniOpen = true }
                }
            }
            .onAppear {
                active = true
                let target = current ?? path
                if model.engine.page?.path != target { model.engine.run("go", ["path": target]) }
            }
            .onDisappear { active = false }
            .onChange(of: model.engine.page) { _, page in
                guard active, let page else { return }
                current = page.path
                title = page.title
            }
    }
}

/// Keni AI's button in the navigation bar.
struct KeniButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image("KeniMark")
                .resizable()
                .frame(width: 22, height: 22)
        }
        .accessibilityLabel(Text("Ask Keni AI"))
        .accessibilityIdentifier("keniButton")
    }
}
