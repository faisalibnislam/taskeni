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
                WebSidebar(state: state, collapse: { tkWithAnimation(TK.Motion.normal) { collapsed = true } })
                    .frame(width: 248)
                    .padding([.leading, .top, .bottom], 12)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            VStack(spacing: 0) {
                TopBar(state: state, showsSidebarButton: collapsed) { tkWithAnimation(TK.Motion.normal) { collapsed = false } }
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
                        tkWithAnimation(TK.Motion.normal) { router.showAssistant = false }
                        router.assistantQuestion = nil
                    }, question: router.assistantQuestion)
                }
                .frame(width: 440)
                .frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.borderSubtle))
                .tkShadow(.popover)
                .padding(12)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .tkAnimation(TK.Motion.slowOut, value: router.showAssistant)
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
            stack($router.inboxPath) { InboxView(state: state).webPageTitle("Inbox") }
        case .activity:
            stack($router.activityPath) { ActivityView(state: state).webPageTitle("Activities") }
        case .search:
            stack($router.searchPath) { SearchView(state: state).webPageTitle("Search") }
        case .settings:
            NavigationStack { WebSettingsTabs(state: state).webPageTitle("Settings") }
        case .reports:
            NavigationStack { ReportsView().webPageTitle("Reports") }
        case .analytics:
            NavigationStack { TeamAnalyticsView().webPageTitle("Team analytics") }
        case .team:
            stack($router.teamPath) { TeamView().webPageTitle("Team monitoring") }
        case .members:
            NavigationStack { MembersView().webPageTitle("Members") }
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
                TKIconButton(icon: "chevron-right", label: "Show sidebar", variant: .subtle, size: .lg, action: showSidebar)
            }
            Button { router.go(.search) } label: {
                HStack(spacing: 8) {
                    TKIcon("search", size: 15).foregroundStyle(TK.ink3)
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
            TKButton("Add a task", icon: "plus", variant: .primary) { router.showQuickAdd = true }
            Button { router.go(.inbox) } label: {
                TKIcon("inbox", size: 17)
                    .frame(width: 36, height: 36)
                    .foregroundStyle(Theme.onAction)
                    .background(Theme.action, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if state.unread > 0 {
                            Text(state.unread > 99 ? "99+" : "\(state.unread)")
                                .font(.geist(size: 10, weight: .semibold, relativeTo: .caption2))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .frame(minWidth: 16, minHeight: 16)
                                .background(TK.unread, in: Capsule())
                                .offset(x: 5, y: -5)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.unread > 0 ? "Inbox, \(state.unread) unread" : "Inbox")
            AccountMenu(state: state)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.borderSubtle))
        .tkShadow(.card)
    }
}

/// The account button (photo on a 36pt tile) and its menu, as the web's account dropdown.
struct AccountMenu: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @State private var open = false
    @State private var confirmSignOut = false

    var body: some View {
        let me = state.home?.me
        let profile = AccountStore.shared.me
        let name = me?.name ?? profile?.name ?? state.linkInfo?.userName ?? "You"
        let email = me?.email ?? profile?.email ?? ""
        Button { open = true } label: {
            Avatar(name: name, color: me?.color ?? profile?.color ?? "peach", image: me?.avatar ?? profile?.avatar, size: 26)
                .frame(width: 36, height: 36)
                .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border))
        }
        .buttonStyle(TKPressStyle())
        .accessibilityLabel("Account and settings")
        .tkPanel(isPresented: $open, centered: true) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Avatar(name: name, color: me?.color ?? profile?.color ?? "peach", image: me?.avatar ?? profile?.avatar, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(TK.Font.h4).foregroundStyle(TK.ink)
                        if !email.isEmpty { Text(email).font(TK.Font.meta).foregroundStyle(TK.ink3) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)
                Rectangle().fill(TK.borderSubtle).frame(height: 1)
                VStack(spacing: 0) {
                    TKMenuRow(icon: "settings", title: "Settings") { open = false; router.section = .settings }
                    TKMenuRow(icon: "users", title: "Members") { open = false; router.section = .members }
                    TKMenuRow(icon: "arrow-left", title: "Sign out", danger: true) {
                        open = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { confirmSignOut = true }
                    }
                }
                .padding(8)
            }
            .frame(maxWidth: 360)
        }
        .tkConfirm(isPresented: $confirmSignOut, title: "Sign out of Taskeni on this device?",
                   message: "Widgets, Siri and notifications stop until you sign in again. Tasks waiting to send stay on this device.",
                   confirmTitle: "Sign out", destructive: true) {
            Task { await state.signOut() }
        }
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
                    Button(action: collapse) { TKIcon("chevron-left", size: 16).frame(width: 32, height: 32).contentShape(Rectangle()) }
                        .buttonStyle(TKRowPressStyle(radius: TK.R.md))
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
                        TKIcon("chevron-down", size: 14).foregroundStyle(Web.sidebarInk2)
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
                    row("My tasks", icon: "circle-check", section: .myTasks, count: state.home.map { $0.counts.overdue + $0.counts.today + $0.counts.upcoming + $0.counts.later })
                    row("Inbox", icon: "inbox", section: .inbox, count: state.unread, alert: true)
                    row("Reports", icon: "chart-column", section: .reports)
                    if AccountStore.shared.canManage { row("Team monitoring", icon: "users", section: .team) }
                    row("Activities", icon: "message-square", section: .activity)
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
                    row("All boards", icon: "layout-grid", section: .boards)
                }
                divider
                group("Workspace", closable: false) {
                    row("Members", icon: "users", section: .members, count: AccountStore.shared.members.count)
                    row("Settings", icon: "settings", section: .settings)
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
            tkWithAnimation(TK.Motion.normal) { closedGroups = open ? closedGroups + key : closedGroups.replacingOccurrences(of: key, with: "") }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.geist(size: 11, weight: .medium, relativeTo: .caption2))
                    .textCase(.uppercase)
                    .tracking(0.33)
                    .foregroundStyle(Web.sidebarInk3)
                    .lineLimit(1)
                if closable {
                    TKIcon("chevron-down", size: 11, weight: 2).rotationEffect(.degrees(open ? 0 : -90)).foregroundStyle(Web.sidebarInk3)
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

    private func row(_ title: String, icon: String, section: AppSection, count: Int? = nil, alert: Bool = false) -> some View {
        let on = router.section == section
        return Button { router.go(section) } label: {
            HStack(spacing: 10) {
                TKIcon(TKIconLibrary.lucide(icon), size: 16).frame(width: 18)
                Text(title).font(.geist(size: 13, weight: .medium, relativeTo: .subheadline)).lineLimit(1)
                Spacer(minLength: 4)
                if let count, count > 0 { countPill(count, on: on, alert: alert) }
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
                if b.private { TKIcon("lock", size: 12).accessibilityLabel("Private") }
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

    /// `alert`: an unread count, white on the deep terracotta red in both themes (6.4:1), as the web.
    private func countPill(_ n: Int, on: Bool, alert: Bool = false) -> some View {
        Text("\(n)")
            .font(.geist(size: 11, weight: .medium, relativeTo: .caption2).monospacedDigit())
            .foregroundStyle(alert ? .white : on ? Theme.onAction : Web.sidebarInk3)
            .padding(.horizontal, 6)
            .frame(minHeight: 20)
            .background(alert ? TK.unread : on ? Theme.onAction.opacity(0.16) : Theme.muted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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

