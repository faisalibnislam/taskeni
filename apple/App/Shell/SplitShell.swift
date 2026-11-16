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
                    // Down to the screen's edge (12pt in), like the page beside it: stopping at the
                    // home indicator left a bare strip under a list that looked cut off. The
                    // keyboard slides over it instead of squeezing it.
                    .ignoresSafeArea(.container, edges: .bottom)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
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
            stack($router.inboxPath) { InboxView(state: state) }
        case .activity:
            stack($router.activityPath) { ActivityView(state: state) }
        case .search:
            stack($router.searchPath) { SearchView(state: state).webPageChrome() }
        case .settings:
            NavigationStack { WebSettingsTabs(state: state).webPageTitle("Settings") }
        case .reports:
            NavigationStack { ReportsView().webPageChrome() }
        case .analytics:
            NavigationStack { TeamAnalyticsView().webPageTitle("Team analytics") }
        case .team:
            stack($router.teamPath) { TeamView() }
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
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Ask Keni AI and Add a task, with their labels or as icon buttons.
    @ViewBuilder
    private func actions(labels: Bool) -> some View {
        HStack(spacing: 8) {
            Button { router.showAssistant = true } label: {
                HStack(spacing: 8) {
                    KeniMark(size: 18)
                    if labels { Text("Ask Keni AI").lineLimit(1).fixedSize() }
                }
            }
            .buttonStyle(WebButtonStyle(kind: .yellow))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.inkFixed.opacity(0.12)).allowsHitTesting(false))
            .accessibilityLabel("Ask Keni AI")
            if labels {
                TKButton("Add a task", icon: "plus", variant: .primary) { router.showQuickAdd = true }
                    .fixedSize()
            } else {
                TKIconButton(icon: "plus", label: "Add a task", variant: .primary, size: .md) { router.showQuickAdd = true }
            }
        }
    }

    private func searchLabel(_ text: String, shortcut: Bool) -> some View {
        HStack(spacing: 8) {
            TKIcon("search", size: 15).foregroundStyle(TK.ink3)
            Text(text).foregroundStyle(Theme.ink3).lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            if shortcut {
                Text("⌘K").font(TK.Font.caption).foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(Theme.muted, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            if showsSidebarButton {
                TKIconButton(icon: "chevron-right", label: "Show sidebar", variant: .subtle, size: .lg, action: showSidebar)
            }
            Button { router.go(.search) } label: {
                // Beside the sidebar in portrait the field is narrow: it read "Sear…". The long
                // label goes first, then the shortcut hint, so the word stays whole.
                ViewThatFits(in: .horizontal) {
                    searchLabel("Search boards and tasks", shortcut: true)
                    searchLabel("Search", shortcut: true)
                    searchLabel("Search", shortcut: false)
                }
                .font(TK.Font.body)
                .padding(.horizontal, 12)
                .frame(maxWidth: 300, minHeight: 36)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search boards and tasks")
            Spacer(minLength: 8)
            // At accessibility text sizes the labels read "As…" and "Ad…": they give way to their
            // icons. Chosen from the text size, not by fitting: two fitting choices in one row
            // (this and the search label) kept re-deciding each other and the bar never settled.
            actions(labels: !typeSize.isAccessibilitySize)
            Button { router.go(.inbox) } label: {
                TKIcon("inbox", size: 17)
                    .frame(width: 36, height: 36)
                    .foregroundStyle(Theme.onAction)
                    .background(Theme.action, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if state.unread > 0 {
                            Text(state.unread > 99 ? "99+" : "\(state.unread)")
                                .font(TK.Font.caption)
                                // Grown with the text size it covered the inbox icon.
                                .dynamicTypeSize(...DynamicTypeSize.xLarge)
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
        .padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.borderSubtle))
        .tkShadow(.card, fill: Theme.card, radius: 8)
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
                .padding(.bottom, 12)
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
                   message: "Unsent changes stay on this device.",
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
    @State private var pickingWorkspace = false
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
                HStack(spacing: 12) {
                    BrandMark(size: 30)
                    // One line at any text size (it broke into "Task / eni").
                    Text("Taskeni").font(TK.Font.heading).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer()
                    Button(action: collapse) { TKIcon("chevron-left", size: 16).frame(width: 32, height: 32).contentShape(Rectangle()) }
                        .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                        .foregroundStyle(Web.sidebarInk2)
                        .accessibilityLabel("Hide sidebar")
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                Button { pickingWorkspace = true } label: {
                    HStack(spacing: 8) {
                        WorkspaceTile(name: wsName, avatar: AppState.shared.home?.workspace.avatar ?? AccountStore.shared.workspacePicture, size: 24)
                        Text(wsName).font(TK.Font.body).foregroundStyle(Theme.ink).lineLimit(1)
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
                .padding(.horizontal, 8)
                .padding(.top, 16)
                .accessibilityLabel("Workspace: \(wsName)")
                .accessibilityHint("Switch workspace")
                .workspacePicker(isPresented: $pickingWorkspace)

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
                            .font(TK.Font.meta).foregroundStyle(Web.sidebarInk3)
                            .padding(.horizontal, 12).padding(.vertical, 8)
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
            .padding(.horizontal, 8)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        // A long list fades out at the card's foot instead of ending on a sliced row.
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [Web.sidebar.opacity(0), Web.sidebar], startPoint: .top, endPoint: .bottom)
                .frame(height: 28)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .background(Web.sidebar, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityIdentifier("sidebar")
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
            .padding(.horizontal, -8)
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
                    .font(TK.Font.label)
                    .foregroundStyle(Web.sidebarInk3)
                    .lineLimit(1)
                if closable {
                    TKIcon("chevron-down", size: 11, weight: 2).rotationEffect(.degrees(open ? 0 : -90)).foregroundStyle(Web.sidebarInk3)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 16)
            .padding(.bottom, 8)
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
            HStack(spacing: 12) {
                TKIcon(TKIconLibrary.lucide(icon), size: 16).frame(width: 18)
                Text(title).font(TK.Font.secondaryMedium).lineLimit(1)
                Spacer(minLength: 4)
                if let count, count > 0 { countPill(count, on: on, alert: alert) }
            }
            .foregroundStyle(on ? Theme.onAction : Web.sidebarInk2)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(on ? Theme.action : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowStyle(selected: on))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func boardRow(_ b: HomeData.BoardGlance) -> some View {
        let on = router.section == .board(b.id)
        return Button { if boardMenu == nil { router.go(.board(b.id)) } } label: {
            HStack(spacing: 12) {
                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 18)
                Text(b.name).font(TK.Font.secondaryMedium).lineLimit(1)
                if b.private { TKIcon("lock", size: 12).accessibilityLabel("Private") }
                Spacer(minLength: 4)
                countPill(b.open, on: on)
            }
            .foregroundStyle(on ? Theme.onAction : Web.sidebarInk2)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(on ? Theme.action : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowStyle(selected: on))
        .onMenuGesture(minimumDuration: 0.4) { boardMenu = b }
        .accessibilityLabel("\(b.name), \(b.open) open")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// `alert`: an unread count, white on the deep terracotta red in both themes (6.4:1), as the web.
    private func countPill(_ n: Int, on: Bool, alert: Bool = false) -> some View {
        Text("\(n)")
            .font(TK.Font.caption.monospacedDigit())
            .foregroundStyle(alert ? .white : on ? Theme.onAction : Web.sidebarInk3)
            .padding(.horizontal, 8)
            .frame(minHeight: 20)
            .background(alert ? TK.unread : on ? Theme.onAction.opacity(0.16) : Theme.muted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Sidebar rows darken slightly while pressed (the web's hover).
private struct SidebarRowStyle: ButtonStyle {
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in
            configuration.label
                .background(!selected && (configuration.isPressed || hovered) ? Web.sidebarHover : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }
}

struct RouteView: View {
    let route: Route
    @Bindable var state: AppState
    var body: some View {
        switch route {
        case .task(let key): TaskDetailView(key: key, state: state).tkZoomDestination(key)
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
                    .padding(.top, 8)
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

