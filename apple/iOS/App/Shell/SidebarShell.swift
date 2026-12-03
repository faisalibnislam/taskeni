import SwiftUI
import TaskeniKit

/// The web's sidebar layout (600 pt and wider; iPad): the sidebar (248, collapsing to a 64 rail
/// under 1024 like the web), the floating top bar over the page, and Keni AI docked on the right
/// from 1100 pt (an overlay below that).
struct SidebarShell: View {
    let model: AppModel
    let engine: Engine
    @Bindable var router: Router
    let width: CGFloat
    @State private var collapsed: Bool?

    var body: some View {
        let isCollapsed = collapsed ?? (width < TKSize.expandedMin)
        let docked = router.keniOpen && width >= 1100
        let sideW = isCollapsed ? TKSize.sidebarCollapsed : TKSize.sidebar
        let keniW: CGFloat = docked ? min(420, max(340, width * 0.3)) : 0
        let pageW = width - sideW - keniW - (docked ? 12 : 0)
        HStack(spacing: 0) {
            Sidebar(engine: engine, router: router, collapsed: isCollapsed) { collapsed = !isCollapsed }
                .frame(width: sideW)
                .padding(.vertical, 12).padding(.leading, 12)
            NavigationStack(path: $router.stack) {
                ScreenView(route: router.root)
                    .navigationDestination(for: Route.self) { ScreenView(route: $0) }
            }
            .environment(\.pageWidth, pageW)
            .overlay(alignment: .top) {
                TopBar(engine: engine, router: router, compact: false, narrow: pageW < 600)
                    .padding(.horizontal, TKSpace.pagePadX(width: pageW))
                    .padding(.top, 12)
            }
            .frame(width: pageW)
            if docked {
                KeniChat()
                    .frame(width: keniW)
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
                    .tkShadow(.card)
                    .padding(.vertical, 12).padding(.trailing, 12)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(TKMotion.normal, value: docked)
        .animation(TKMotion.normal, value: isCollapsed)
    }
}

/// `DS.SideNav` (src/ds/navigation/SideNav.jsx + controller.jsx `vals.app`).
struct Sidebar: View {
    let engine: Engine
    @Bindable var router: Router
    let collapsed: Bool
    let toggle: () -> Void
    @State private var openStarred = true
    @State private var openBoards = true

    var body: some View {
        let s = engine.state
        let role = T.roleOf(s, s.userId)
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let counts = Engine.boardCounts(s)
        let myCount = T.visibleTasks(s, s.userId).filter { $0.strings("assigneeIds").contains(s.userId) && !$0.bool("done") }.count
        let unread = InboxModel.groups(InboxModel.mine(s).filter { !$0.bool("archived") && !$0.bool("read") }, in: s).count
        let starred = boards.filter { s.stars[$0.id] != nil }.sorted { (s.stars[$0.id] ?? 0) < (s.stars[$1.id] ?? 0) }
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image("TaskeniMark").resizable().frame(width: 28, height: 28)
                if !collapsed {
                    Image("TaskeniWordmark").resizable().renderingMode(.template).scaledToFit().frame(width: 70, height: 16).foregroundStyle(TK.textPrimary)
                    Spacer()
                }
                Button(action: toggle) { TKIcon(collapsed ? "chevron-right" : "chevron-left", size: 15).foregroundStyle(TK.sidebarTextTertiary) }
                    .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text(collapsed ? "Expand sidebar" : "Collapse sidebar"))
            }
            .padding(.bottom, 10)
            WorkspaceMenu(engine: engine, collapsed: collapsed).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if !collapsed { header(s.workspace?.string("name") ?? "") }
                    item(.home, "Home", "house")
                    item(.my, "My tasks", "circle-check", count: myCount)
                    item(.inbox, "Inbox", "inbox", count: unread, alert: unread > 0)
                    item(.reports, "Reports", "chart-column")
                    if role == "owner" || role == "admin" { item(.team(nil), "Team monitoring", "users") }
                    item(.activity, "Activities", "message-square")
                    Divider().padding(.vertical, 8)
                    if !collapsed { section("Starred", open: $openStarred) }
                    if openStarred || collapsed {
                        if starred.isEmpty && !collapsed { Text("Star boards to keep them here").tkFont(.bodySm).foregroundStyle(TK.sidebarTextTertiary).padding(.horizontal, 12).padding(.vertical, 6) }
                        ForEach(starred, id: \.id) { boardItem($0, counts[$0.id]?.n ?? 0) }
                    }
                    Divider().padding(.vertical, 8)
                    if !collapsed {
                        HStack {
                            section("Boards", open: $openBoards)
                            Button { router.go(.boards) } label: { TKIcon("plus", size: 14).foregroundStyle(TK.sidebarTextTertiary) }
                                .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("All boards"))
                        }
                    }
                    if openBoards || collapsed {
                        ForEach(boards, id: \.id) { boardItem($0, counts[$0.id]?.n ?? 0) }
                    }
                }
            }
            .scrollIndicators(.hidden)
            Divider().padding(.vertical, 8)
            if !collapsed { header("Workspace") }
            item(.members, "Members", "users", count: s.workspace?.strings("memberIds").count)
            item(.settings("profile"), "Settings", "settings")
        }
        .padding(.vertical, 14).padding(.horizontal, collapsed ? 10 : 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(TK.sidebar, in: .rect(cornerRadius: 8))
    }

    private func header(_ text: String) -> some View {
        Text(text.uppercased()).tkFont(.eyebrow).foregroundStyle(TK.sidebarTextTertiary).padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 4)
    }

    private func section(_ title: String, open: Binding<Bool>) -> some View {
        Button { open.wrappedValue.toggle() } label: {
            HStack(spacing: 4) { Text(title.uppercased()); TKIcon(open.wrappedValue ? "chevron-down" : "chevron-right", size: 12) }
                .tkFont(.eyebrow).foregroundStyle(TK.sidebarTextTertiary)
        }
        .buttonStyle(.plain).padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 4)
    }

    private func isActive(_ r: Route) -> Bool {
        let cur = router.current
        switch (r, cur) {
        case (.team, .team), (.team, .person): return true
        case (.settings, .settings): return true
        default: return r == cur || (router.stack.isEmpty && r == router.root)
        }
    }

    private func item(_ r: Route, _ label: String, _ icon: String, count: Int? = nil, alert: Bool = false) -> some View {
        let on = isActive(r)
        return Button { router.go(r); if !r.isRoot { router.stack = [r] } } label: {
            HStack(spacing: 12) {
                TKIcon(icon, size: 17)
                if !collapsed {
                    Text(label).tkFont(.control(13)).lineLimit(1)
                    Spacer(minLength: 0)
                    if let count, count > 0 {
                        Text("\(count)").font(.custom("Geist-Medium", size: 11, relativeTo: .caption2))
                            .padding(.horizontal, 8).frame(minHeight: 18)
                            .background(alert ? TK.unread : (on ? TK.surfaceDefault.opacity(0.2) : TK.surfaceMuted), in: .capsule)
                            .foregroundStyle(alert ? .white : (on ? TK.textInverse : TK.sidebarTextSecondary))
                    }
                }
            }
            .foregroundStyle(on ? TK.textInverse : TK.sidebarTextSecondary)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
            .background(on ? TK.surfaceInverse : .clear, in: .rect(cornerRadius: 5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label + (count.map { $0 > 0 ? ", \($0)" : "" } ?? "")))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func boardItem(_ b: Doc, _ n: Int) -> some View {
        let on: Bool = { if case .board(let id, _) = router.current { return id == b.id }; return false }()
        return Button { router.root = .boards; router.stack = [.board(b.id, view: nil)] } label: {
            HStack(spacing: 10) {
                TKBoardIcon(board: b, size: .sm)
                if !collapsed {
                    Text(b.string("name")).tkFont(.control(13)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(n)").font(.custom("Geist-Medium", size: 11, relativeTo: .caption2)).foregroundStyle(on ? TK.textInverse : TK.sidebarTextTertiary)
                }
            }
            .foregroundStyle(on ? TK.textInverse : TK.sidebarTextSecondary)
            .padding(.horizontal, 10).frame(height: 36)
            .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
            .background(on ? TK.surfaceInverse : .clear, in: .rect(cornerRadius: 5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(engine.state.stars[b.id] == nil ? "Add to Starred" : "Remove from Starred", systemImage: "star") { engine.toggleStar(b.id) }
        }
        .accessibilityLabel(Text(b.string("name")))
    }
}

/// The workspace switcher: the workspace tile and name, a menu of my workspaces.
struct WorkspaceMenu: View {
    let engine: Engine
    var collapsed = false

    var body: some View {
        let s = engine.state
        let all = s.workspaces.values.filter { !$0.bool("invitedOnly") }.sorted { $0.string("name") < $1.string("name") }
        Menu {
            ForEach(all, id: \.id) { w in
                Button { engine.switchWorkspace(w.id) } label: {
                    if w.id == s.currentWorkspaceId { Label(w.string("name"), systemImage: "checkmark") } else { Text(w.string("name")) }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(String((s.workspace?.str("icon") ?? String((s.workspace?.string("name") ?? "T").prefix(1))).prefix(1)).uppercased())
                    .font(.custom("Geist-Medium", size: 14, relativeTo: .body)).foregroundStyle(TK.textInverse)
                    .frame(width: 26, height: 26).background(TK.accent, in: .rect(cornerRadius: 4))
                if !collapsed {
                    Text(s.workspace?.string("name") ?? "").tkFont(.control(14)).foregroundStyle(TK.textPrimary).lineLimit(1)
                    Spacer(minLength: 0)
                    TKIcon("chevron-down", size: 14).foregroundStyle(TK.textTertiary)
                }
            }
            .padding(collapsed ? 4 : 8)
            .frame(maxWidth: .infinity)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
        }
        .accessibilityLabel(Text("Workspace: \(s.workspace?.string("name") ?? "")"))
    }
}
