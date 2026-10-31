import SwiftUI
import TaskeniKit

/// iPhone (and narrow iPad windows): native labeled tabs. Each tab keeps its own stack; More is a
/// real page holding the secondary areas.
struct PhoneTabs: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: Binding(get: { router.tab }, set: { router.select($0) })) {
            Tab("Home", systemImage: "house", value: PhoneTab.home) {
                stack($router.homePath) { WebHomeView(state: state) }
            }
            Tab("My Tasks", systemImage: "checkmark.circle", value: PhoneTab.myTasks) {
                stack($router.myTasksPath) { MyTasksView(state: state) }
            }
            Tab("Boards", systemImage: "square.grid.2x2", value: PhoneTab.boards) {
                stack($router.boardsPath) { BoardsView(state: state) }
            }
            Tab("Inbox", systemImage: "tray", value: PhoneTab.inbox) {
                stack($router.inboxPath) { InboxView(state: state) }
            }
            .badge(state.unread)
            Tab("More", systemImage: "ellipsis", value: PhoneTab.more) {
                stack($router.morePath) { MoreView(state: state) }
            }
        }
        .tint(TK.ink)
        .onChange(of: router.morePath) { _, path in
            guard router.tab == .more else { return }
            if case .page(let s)? = path.first { router.section = s } else { router.section = .more }
        }
        .onChange(of: router.tab) { _, tab in
            // The Inbox is kept alive between visits, so it refreshes when it comes back.
            if tab == .inbox { Task { await state.refreshInbox() } }
        }
    }

    private func stack<V: View>(_ path: Binding<[Route]>, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: path) {
            root().navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
        }
    }
}

/// iPhone's More tab: the account, then the secondary areas as a grouped list.
struct MoreView: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router

    var body: some View {
        let me = state.home?.me
        let profile = AccountStore.shared.me
        let name = me?.name ?? profile?.name ?? state.linkInfo?.userName ?? "You"
        let ws = state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "Workspace"
        List {
            Section {
                NavigationLink(value: Route.page(.settings)) {
                    HStack(spacing: 14) {
                        Avatar(name: name, color: me?.color ?? profile?.color ?? "peach", image: me?.avatar ?? profile?.avatar, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(TK.Font.headline).foregroundStyle(TK.ink)
                            Text(ws).font(TK.Font.subheadline).foregroundStyle(TK.ink2)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .accessibilityLabel("\(name), \(ws). Settings")
            }
            Section {
                row("Search", symbol: "magnifyingglass", page: .search)
                Button { router.showAssistant = true } label: {
                    Label { Text("Ask Keni AI").foregroundStyle(TK.ink) } icon: { KeniMark(size: 24) }
                }
            }
            Section {
                if AccountStore.shared.canManage { row("Team Monitoring", symbol: "person.2", page: .team) }
                row("Activities", symbol: "text.bubble", page: .activity)
                row("Reports", symbol: "chart.bar", page: .reports)
            }
            Section {
                row("Members", symbol: "person.crop.circle", page: .members)
                row("Settings", symbol: "gearshape", page: .settings)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(TK.page.ignoresSafeArea())
        .font(TK.Font.body)
        .navigationTitle("More")
        .shellToolbar()
    }

    private func row(_ title: String, symbol: String, page: AppSection) -> some View {
        NavigationLink(value: Route.page(page)) {
            Label(title, systemImage: symbol).foregroundStyle(TK.ink)
        }
    }
}

/// The actions every top-level page carries in its toolbar: Search, Keni AI and New task.
private struct ShellToolbar: ViewModifier {
    var search = true
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        content.toolbar {
            if search {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if router.usesSidebar { router.show(.search) } else { router.push(.page(.search)) }
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.showAssistant = true } label: {
                    Image("KeniMark").renderingMode(.original).resizable().frame(width: 26, height: 26)
                }
                .accessibilityLabel("Ask Keni AI")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.showQuickAdd = true } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.glassProminent)
                .tint(TK.accent)
                .accessibilityLabel("New Task")
                .accessibilityIdentifier("shell.newTask")
            }
        }
    }
}

extension View {
    /// The line under a page title, in the second ink (the system's grey falls under AA on the
    /// sage page).
    func tkSubtitle(_ text: String) -> some View {
        navigationSubtitle(Text(text).foregroundStyle(TK.ink2))
    }

    /// Search, Keni AI and New task in the navigation bar.
    func shellToolbar(search: Bool = true) -> some View { modifier(ShellToolbar(search: search)) }

    /// A top-level page with the native navigation bar: its title (large on iPhone) when given,
    /// else no bar title (the page still draws its own), and the shell's actions.
    func tkRootPage(_ title: String? = nil, search: Bool = true) -> some View {
        modifier(RootPage(title: title, search: search))
    }
}

private struct RootPage: ViewModifier {
    let title: String?
    let search: Bool

    func body(content: Content) -> some View {
        Group {
            if let title {
                content.navigationTitle(title).toolbarTitleDisplayMode(.large)
            } else {
                content.toolbarTitleDisplayMode(.inline).toolbar(removing: .title)
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .background(TK.page.ignoresSafeArea())
        .scrollContentBackground(.hidden)
        .shellToolbar(search: search)
    }
}
