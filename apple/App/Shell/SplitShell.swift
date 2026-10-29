import SwiftUI
import TaskeniKit

/// The sidebar layout on iPad (regular width), laid out like the web app: a floating sidebar card
/// on the left (src/app-view sidebar, 248pt), and on the right a floating top bar (search, Ask Keni
/// AI, Add a task, notifications, account) over the page.
struct SplitShell: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @AppStorage("sidebarCollapsed") private var collapsed = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if !collapsed {
                WebSidebar(state: state, collapse: { withAnimation(.snappy) { collapsed = true } })
                    .frame(width: 248)
                    .padding([.leading, .top, .bottom], 12)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            VStack(spacing: 0) {
                TopBar(state: state, showsSidebarButton: collapsed) { withAnimation(.snappy) { collapsed = false } }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .zIndex(1)
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        // Keni AI as the web's side panel: floating over the page on the right.
        .overlay(alignment: .trailing) {
            if router.showAssistant {
                NavigationStack {
                    AssistantView(isSheet: true, close: {
                        withAnimation(.snappy) { router.showAssistant = false }
                        router.assistantQuestion = nil
                    }, question: router.assistantQuestion)
                }
                .frame(width: 440)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.borderSubtle))
                .shadow(color: .black.opacity(0.12), radius: 24, y: 12)
                .padding(12)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: router.showAssistant)
    }

    @ViewBuilder
    private var detail: some View {
        @Bindable var router = router
        switch router.section {
        case .home:
            stack($router.homePath) { WebHomeView(state: state) }
        case .myTasks:
            stack($router.homePath) { MyTasksView(state: state).webPageTitle("My tasks") }
        case .boards:
            stack($router.boardsPath) { BoardsView(state: state) }
        case .board(let id):
            stack($router.boardsPath) { BoardScreen(boardId: id, state: state) }
                .id(id)
        case .inbox:
            stack($router.inboxPath) { InboxView(state: state).webPageTitle("Notifications") }
        case .search:
            stack($router.searchPath) { SearchView(state: state).webPageTitle("Search") }
        case .settings:
            NavigationStack { WebSettingsTabs(state: state).webPageTitle("Settings") }
        case .reports:
            NavigationStack { ReportsView().webPageTitle("Reports") }
        case .analytics:
            NavigationStack { TeamAnalyticsView().webPageTitle("Team analytics") }
        case .team:
            stack($router.teamPath) { TeamView() }
        case .members:
            NavigationStack { MembersView().webPageTitle("Members", keepsBar: true) }
        }
    }

    private func stack<V: View>(_ path: Binding<[Route]>, @ViewBuilder root: () -> V) -> some View {
        NavigationStack(path: path) {
            root().navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
        }
    }
}

/// The web app's top bar: a white floating card with search, Ask Keni AI, Add a task, the
/// notifications button and the account menu.
struct TopBar: View {
    @Bindable var state: AppState
    var showsSidebarButton = false
    var showSidebar: () -> Void = {}
    @Environment(Router.self) private var router

    var body: some View {
        HStack(spacing: 6) {
            if showsSidebarButton {
                Button(action: showSidebar) { Image(systemName: "sidebar.left").frame(width: 36, height: 36) }
                    .buttonStyle(WebButtonStyle(kind: .subtle))
                    .accessibilityLabel("Show sidebar")
            }
            Button { router.go(.search) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(Theme.ink3)
                    Text("Search boards and tasks").foregroundStyle(Theme.ink3).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("⌘K").font(.geist(size: 11, weight: .medium, relativeTo: .caption2)).foregroundStyle(Theme.ink2)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Theme.muted, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .font(.geist(size: 14, relativeTo: .subheadline))
                .padding(.horizontal, 12)
                .frame(maxWidth: 300, minHeight: 36)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search boards and tasks")
            Spacer(minLength: 8)
            Button { router.showAssistant = true } label: {
                HStack(spacing: 7) {
                    KeniMark(size: 18)
                    Text("Ask Keni AI")
                }
            }
            .buttonStyle(WebButtonStyle(kind: .yellow))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.inkFixed.opacity(0.12)).allowsHitTesting(false))
            Button { router.showQuickAdd = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus").font(.system(size: 13, weight: .medium))
                    Text("Add a task")
                }
            }
            .buttonStyle(WebButtonStyle(kind: .ink))
            Button { router.go(.inbox) } label: {
                Image(systemName: "bell").font(.system(size: 15))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(Theme.onAction)
                    .background(Theme.action, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if state.unread > 0 {
                            Text(state.unread > 99 ? "99+" : "\(state.unread)")
                                .font(.geist(size: 10, weight: .semibold, relativeTo: .caption2))
                                .foregroundStyle(Theme.inkFixed)
                                .padding(.horizontal, 4)
                                .frame(minWidth: 16, minHeight: 16)
                                .background(Theme.yellow, in: Capsule())
                                .offset(x: 5, y: -5)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.unread > 0 ? "Notifications, \(state.unread) unread" : "Notifications")
            AccountMenu(state: state)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.borderSubtle))
        .shadow(color: Color.black.opacity(0.07), radius: 15, y: 10)
    }
}

/// The account button (initials or photo on a 36pt tile) and its menu.
struct AccountMenu: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router

    var body: some View {
        let me = state.home?.me
        let profile = AccountStore.shared.me
        let name = me?.name ?? profile?.name ?? state.linkInfo?.userName ?? "You"
        let email = me?.email ?? profile?.email ?? ""
        Menu {
            Section(email.isEmpty ? name : "\(name) · \(email)") {}
            Button { router.section = .settings } label: { Label("Settings", systemImage: "gearshape") }
            Button { router.section = .members } label: { Label("Members", systemImage: "person.2") }
            Divider()
            Button(role: .destructive) { Task { await state.signOut() } } label: { Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right") }
        } label: {
            Avatar(name: name, color: me?.color ?? profile?.color ?? "peach", image: me?.avatar ?? profile?.avatar, size: 26)
                .frame(width: 36, height: 36)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border))
        }
        .menuIndicator(.hidden)
        .accessibilityLabel("Account and settings")
    }
}

/// The web app's sidebar card: the logo, the workspace, its pages, Starred, the board
/// categories, Boards, and Workspace › Members.
struct WebSidebar: View {
    @Bindable var state: AppState
    var collapse: () -> Void
    @Environment(Router.self) private var router
    @State private var boardSettings: BoardSheetRef?
    @State private var boardMenu: HomeData.BoardGlance?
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

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    BrandMark(size: 30)
                    Text("Taskeni").font(.geist(size: 19, weight: .medium, relativeTo: .title3)).tracking(-0.57)
                    Spacer()
                    Button(action: collapse) { Image(systemName: "chevron.left").font(.system(size: 13, weight: .medium)).frame(width: 30, height: 30) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Web.sidebarInk2)
                        .accessibilityLabel("Hide sidebar")
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                Button { router.section = .settings } label: {
                    HStack(spacing: 8) {
                        WorkspaceTile(name: wsName, size: 24)
                        Text(wsName).font(.geist(size: 14, relativeTo: .subheadline)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .medium)).foregroundStyle(Web.sidebarInk2)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 38)
                    .background(Color(platform: .dynamic(light: PlatformColor(hex: 0xF6F7F6), dark: PlatformColor(hex: 0x161A18))), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border.opacity(0.8)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 6)
                .padding(.top, 14)
                .accessibilityLabel("Workspace: \(wsName)")

                group(wsName, closable: false) {
                    row("Home", icon: "house", section: .home)
                    row("My tasks", icon: "checkmark.circle", section: .myTasks, count: state.home.map { $0.counts.overdue + $0.counts.today + $0.counts.upcoming + $0.counts.later })
                    row("Notifications", icon: "bell", section: .inbox, count: state.unread)
                    if AccountStore.shared.canManage { row("Team", icon: "person.3", section: .team) }
                    row("Reports", icon: "chart.bar", section: .reports)
                }
                divider
                group("Starred") {
                    if starred.isEmpty {
                        Text("Star boards to keep them here")
                            .font(.geist(size: 12, relativeTo: .caption)).foregroundStyle(Web.sidebarInk3)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                    } else {
                        ForEach(starred) { boardRow($0) }
                    }
                }
                ForEach(cats) { c in
                    let inCat = sorted(boards.filter { $0.categoryId == c.id })
                    divider
                    group(c.name) { ForEach(inCat) { boardRow($0) } }
                }
                divider
                group("Boards") {
                    ForEach(rest) { boardRow($0) }
                    row("All boards", icon: "square.grid.2x2", section: .boards)
                }
                divider
                group("Workspace", closable: false) {
                    row("Members", icon: "person.2", section: .members, count: AccountStore.shared.members.count)
                    row("Settings", icon: "gearshape", section: .settings)
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .background(Web.sidebar, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .refreshable { await state.refreshAll() }
        .tkSheet(item: $boardMenu, title: { $0.name }) { b in
            BoardMenu(boardId: b.id, starred: b.starred, state: state) { boardSettings = BoardSheetRef(id: b.id) }
        }
        .tkPageCover(item: $boardSettings) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
    }

    private var divider: some View {
        Rectangle().fill(Color(platform: .dynamic(light: PlatformColor(hex: 0x1E2120, alpha: 0.14), dark: PlatformColor(white: 0.94, alpha: 0.08))))
            .frame(height: 1)
            .padding(.horizontal, -6)
            .padding(.vertical, 8)
    }

    /// A section with its caps title; most can be folded, as on the web.
    @ViewBuilder
    private func group<Content: View>(_ title: String, closable: Bool = true, @ViewBuilder content: () -> Content) -> some View {
        let key = "|\(title)|"
        let open = !closable || !closedGroups.contains(key)
        Button {
            guard closable else { return }
            withAnimation(.snappy) { closedGroups = open ? closedGroups + key : closedGroups.replacingOccurrences(of: key, with: "") }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.geist(size: 11, weight: .medium, relativeTo: .caption2))
                    .textCase(.uppercase)
                    .tracking(0.33)
                    .foregroundStyle(Web.sidebarInk3)
                    .lineLimit(1)
                if closable {
                    Image(systemName: open ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Web.sidebarInk3)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 14)
            .padding(.bottom, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        if open {
            VStack(alignment: .leading, spacing: 0) { content() }
        }
    }

    private func row(_ title: String, icon: String, section: AppSection, count: Int? = nil) -> some View {
        let on = router.section == section
        return Button { router.go(section) } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 14)).frame(width: 18)
                Text(title).font(.geist(size: 13, weight: .medium, relativeTo: .subheadline)).lineLimit(1)
                Spacer(minLength: 4)
                if let count, count > 0 { countPill(count, on: on) }
            }
            .foregroundStyle(on ? Theme.onAction : Web.sidebarInk2)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(on ? Theme.action : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowStyle(selected: on))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func boardRow(_ b: HomeData.BoardGlance) -> some View {
        let on = router.section == .board(b.id)
        return Button { router.go(.board(b.id)) } label: {
            HStack(spacing: 10) {
                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 18)
                Text(b.name).font(.geist(size: 13, weight: .medium, relativeTo: .subheadline)).lineLimit(1)
                if b.private { Image(systemName: "lock").font(.system(size: 10)).accessibilityLabel("Private") }
                Spacer(minLength: 4)
                countPill(b.open, on: on)
            }
            .foregroundStyle(on ? Theme.onAction : Web.sidebarInk2)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(on ? Theme.action : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowStyle(selected: on))
        .onLongPressGesture(minimumDuration: 0.4) { Haptics.tap(); boardMenu = b }
        .accessibilityLabel("\(b.name), \(b.open) open")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func countPill(_ n: Int, on: Bool) -> some View {
        Text("\(n)")
            .font(.geist(size: 11, weight: .medium, relativeTo: .caption2).monospacedDigit())
            .foregroundStyle(on ? Theme.onAction : Web.sidebarInk3)
            .padding(.horizontal, 6)
            .frame(minHeight: 20)
            .background(on ? Theme.onAction.opacity(0.16) : Theme.muted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Sidebar rows darken slightly while pressed (the web's hover).
private struct SidebarRowStyle: ButtonStyle {
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(!selected && configuration.isPressed ? Web.sidebarHover : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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

