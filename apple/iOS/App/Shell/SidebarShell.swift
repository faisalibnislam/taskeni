import SwiftUI
import TaskeniKit

/// The web's sidebar layout (600 pt and wider; iPad): the sidebar (248, a 64 rail under 1024 until
/// you choose), the floating top bar over the page, Keni AI (beside the page from 1100 pt, floating
/// over it below that, or filling it), and a task in a centred panel over the dimmed page, or beside
/// the list on Inbox, My tasks and Activities from 1180 pt.
struct SidebarShell: View {
    let model: AppModel
    let engine: Engine
    @Bindable var router: Router
    let width: CGFloat
    /// Remembered on this device, so the panel comes back as it was left.
    @AppStorage("keni.expanded") private var keniExpanded = false
    @AppStorage("keni.width") private var keniWidth = 400.0
    @State private var dragStart: Double?

    private static let keniMin = 340.0, keniMax = 640.0

    private var keniMode: KeniPanel.Mode { keniExpanded ? .full : width < 1100 ? .overlay : .docked }

    /// Inbox, My tasks and Activities open a task beside the list on a wide window (`taskDocks`).
    private var taskDocks: Bool {
        let page = router.stack.last { !$0.isTask } ?? router.root
        return width >= 1180 && [.inbox, .my, .activity].contains(page)
    }

    var body: some View {
        let prefs = engine.state.prefs
        let collapsed = prefs.bool("sidebarTouched") ? prefs.bool("sidebarCollapsed") : width < TKSize.expandedMin
        let mode = keniMode
        let docked = router.keniOpen && mode == .docked
        let sideW = (collapsed ? TKSize.sidebarCollapsed : TKSize.sidebar) + 12
        let keniW: CGFloat = max(Self.keniMin, min(keniWidth, mode == .docked ? width - 700 : width - 24))
        let pageW = width - sideW - (docked ? keniW + 12 : 0)
        ZStack {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Sidebar(engine: engine, router: router, collapsed: collapsed) {
                        engine.edit { $0.prefs["sidebarCollapsed"] = .bool(!collapsed); $0.prefs["sidebarTouched"] = true }
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: sideW - 12)
                .padding(.vertical, 12).padding(.leading, 12)
                .ignoresSafeArea(.keyboard) // typing on the page leaves the sidebar as it is
                ZStack {
                    page(pageW)
                    // Filling the main area; the sidebar stays.
                    if router.keniOpen && mode == .full { keni(.full).padding(.vertical, 12).padding(.horizontal, 12).background(TK.surfacePage.ignoresSafeArea()) }
                }
                .frame(width: pageW)
                if docked { keni(.docked).frame(width: keniW).overlay(alignment: .leading) { resizer }.padding(.vertical, 12).padding(.trailing, 12) }
            }
            if router.keniOpen && mode == .overlay {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    keni(.overlay).frame(width: keniW).tkShadow(.dialog).overlay(alignment: .leading) { resizer }
                }
                .padding(12)
                .zIndex(2)
            }
            if case .task = router.current { if taskDocks { dockedTask(pageW, trailing: docked ? keniW + 12 : 0) } else { taskPanel } }
        }
        .animation(TKMotion.normal, value: router.keniOpen)
        .animation(TKMotion.normal, value: keniExpanded)
        .animation(TKMotion.normal, value: collapsed)
        .animation(TKMotion.normal, value: router.current.isTask)
    }

    private func page(_ pageW: CGFloat) -> some View {
        NavigationStack(path: pages) {
            ScreenView(route: router.root)
                .navigationDestination(for: Route.self) { ScreenView(route: $0) }
        }
        .environment(\.pageWidth, pageW)
        .overlay(alignment: .top) {
            LinearGradient(colors: [TK.surfacePage, TK.surfacePage.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 40).ignoresSafeArea(edges: .top).allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            TopBar(engine: engine, router: router, compact: false, narrow: pageW < 600)
                .padding(.horizontal, TKSpace.pagePadX(width: pageW))
                .padding(.top, 12)
        }
    }

    private func keni(_ mode: KeniPanel.Mode) -> some View {
        KeniChat(mode: mode, setExpanded: { keniExpanded = $0 })
            .clipShape(.rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1).allowsHitTesting(false))
            .compositingGroup()
            .tkShadow(.card)
            .transition(mode == .full ? .opacity : .move(edge: .trailing).combined(with: .opacity))
    }

    /// Dragging the panel's left edge changes its width (340 to 640).
    private var resizer: some View {
        Color.clear.frame(width: 20).contentShape(.rect).offset(x: -10)
            .hoverEffect(.highlight)
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { g in
                let from = dragStart ?? keniWidth
                dragStart = from
                keniWidth = min(Self.keniMax, max(Self.keniMin, from - g.translation.width))
            }.onEnded { _ in dragStart = nil })
            .accessibilityElement().accessibilityLabel(Text("Keni AI panel width")).accessibilityValue(Text("\(Int(keniWidth)) points"))
            .accessibilityAdjustableAction { d in keniWidth = min(Self.keniMax, max(Self.keniMin, keniWidth + (d == .increment ? 40 : -40))) }
    }

    /// The pages under an open task: tasks aren't pushed here, they show in the panel.
    private var pages: Binding<[Route]> {
        Binding(get: { router.stack.filter { !$0.isTask } }, set: { router.stack = $0 })
    }

    /// Beside the list, under the top bar: no scrim, the list stays usable.
    private func dockedTask(_ pageW: CGFloat, trailing: CGFloat) -> some View {
        // Never over the sidebar, even with Keni AI open beside the page.
        let w = min(640, width * 0.46, pageW - 2 * TKSpace.pagePadX(width: pageW))
        return HStack(spacing: 0) {
            Spacer(minLength: 0).allowsHitTesting(false)
            ScreenView(route: router.current)
                .id(router.current)
                .environment(\.pageWidth, w)
                .frame(width: w)
                .background(TK.surfaceDefault)
                .clipShape(.rect(cornerRadius: 8))
                .tkShadow(.lg)
        }
        .padding(.top, 84).padding(.bottom, 16)
        .padding(.trailing, TKSpace.pagePadX(width: pageW) + trailing)
        .transition(.move(edge: .trailing).combined(with: .opacity))
        .zIndex(1)
    }

    private var taskPanel: some View {
        ZStack {
            TK.scrim.ignoresSafeArea().onTapGesture { closeTask() }.accessibilityLabel(Text("Close task")).accessibilityAddTraits(.isButton)
            ScreenView(route: router.current)
                .id(router.current)
                .environment(\.pageWidth, min(860, width - 56))
                .frame(maxWidth: 860, maxHeight: 920)
                .background(TK.surfaceDefault)
                .clipShape(.rect(cornerRadius: 8))
                .tkShadow(.dialog)
                .padding(28)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { closeTask() }
        }
        .transition(.opacity)
        .zIndex(3)
    }

    /// Every task on top of the page closes (one opened from another goes back with its own Back).
    private func closeTask() { while router.current.isTask, !router.stack.isEmpty { router.back() } }
}

/// `DS.SideNav` with the controller's sections: my pages on top, Starred, categories and Boards
/// scrolling in the middle, Workspace at the bottom.
struct Sidebar: View {
    let engine: Engine
    @Bindable var router: Router
    let collapsed: Bool
    let toggle: () -> Void
    @State private var naming: CategoryName?
    @State private var confirm: TKConfirm?
    @State private var dropBefore: String?
    @State private var scrollHeight: CGFloat = 0
    @Environment(Toasts.self) private var toasts

    struct CategoryName: Identifiable { let id = UUID(); var category: Doc?; var board: Doc? }

    var body: some View {
        let s = engine.state
        let role = T.roleOf(s, s.userId)
        let side = SidebarModel(s)
        let open = openCounts(s)
        let my = s.tasks.values.count { !$0.bool("archived") && !$0.bool("done") && $0.strings("assigneeIds").contains(s.userId) && T.canSeeBoard(s, s.boards[$0.string("boardId")], s.userId) }
        let unread = InboxModel.groups(InboxModel.mine(s).filter { !$0.bool("archived") && !$0.bool("read") }, in: s).count
        let pad: CGFloat = collapsed ? 10 : 12
        VStack(alignment: .leading, spacing: 4) {
            brand.padding(.horizontal, collapsed ? 0 : 6).padding(.top, 2).padding(.bottom, 14)
            VStack(alignment: .leading, spacing: 2) {
                if !collapsed { eyebrow(s.workspace?.string("name") ?? "") }
                item(.home, "Home", "house")
                item(.my, "My tasks", "circle-check", count: my)
                item(.inbox, "Inbox", "inbox", count: unread > 0 ? unread : nil, alert: true)
                item(.reports, "Reports", "chart-column")
                if role == "owner" || role == "admin" { item(.team(nil), "Team monitoring", "users") }
                item(.activity, "Activities", "message-square")
            }
            .padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    section("starred", "Starred", side.starred, open, first: true, hint: "Star boards to keep them here")
                    ForEach(side.categories, id: \.category.id) { c in
                        section("cat:" + c.category.id, c.category.string("name"), c.boards, open, category: c.category,
                                hint: engine.canOrganise ? "Drag boards here" : "No boards you can see")
                    }
                    section("boards", "Boards", side.boards, open, allBoards: true, last: true)
                }
                .padding(.vertical, 8).padding(.horizontal, pad)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scrollHeight = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: scrollHeight == 0 ? nil : scrollHeight)
            .background(TK.sidebarScroll)
            .overlay(alignment: .top) { hairline }
            .overlay(alignment: .bottom) { hairline }
            .padding(.horizontal, -pad)
            VStack(alignment: .leading, spacing: 2) {
                if !collapsed { eyebrow("Workspace") }
                item(.members, "Members", "users", count: s.workspace?.strings("memberIds").count)
            }
            .padding(.top, 6)
        }
        .padding(.vertical, 14).padding(.horizontal, pad)
        .background(TK.sidebar)
        .clipShape(.rect(cornerRadius: 8))
        .tkShadow(.card)
        .sheet(item: $naming) { CategoryNameDialog(engine: engine, target: $0) }
        .tkConfirm($confirm)
    }

    private var hairline: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1) }

    @ViewBuilder private var brand: some View {
        if collapsed {
            VStack(spacing: 12) {
                Image("TaskeniMark").resizable().frame(width: 28, height: 28).accessibilityLabel(Text(verbatim: "Taskeni"))
                WorkspaceMenu(engine: engine, router: router, collapsed: true)
                TKIconButton("chevron-right", label: "Expand sidebar", size: .sm, action: toggle)
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image("TaskeniMark").resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                    Text(verbatim: "Taskeni").tkFont(TKType(size: 19, weight: .medium, lineHeight: 1, tracking: -0.03, relativeTo: .title3)).foregroundStyle(TK.textPrimary)
                    Spacer(minLength: 0)
                    TKIconButton("chevron-left", label: "Collapse sidebar", size: .sm, action: toggle)
                }
                .padding(.top, 2).padding(.leading, 4)
                WorkspaceMenu(engine: engine, router: router)
            }
        }
    }

    /// Open tasks per board: not archived, not done, not subtasks.
    private func openCounts(_ s: AppState) -> [String: Int] {
        var out: [String: Int] = [:]
        for t in s.tasks.values where !t.bool("archived") && !t.bool("done") && (t.str("parentId") ?? "").isEmpty { out[t.string("boardId"), default: 0] += 1 }
        return out
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text.uppercased()).tkFont(.eyebrow).foregroundStyle(TK.sidebarTextTertiary).lineLimit(1)
            .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
    }

    // MARK: rows

    private func isActive(_ r: Route) -> Bool {
        let cur = router.stack.last { !$0.isTask } ?? router.root
        switch (r, cur) {
        case (.team, .team), (.team, .person): return true
        default: return r == cur
        }
    }

    private func item(_ r: Route, _ label: String, _ icon: String, count: Int? = nil, alert: Bool = false) -> some View {
        row(label, on: isActive(r), count: count, alert: alert) { TKIcon(icon, size: 17) } action: {
            if r.isRoot { router.go(r) } else { router.stack = [r] }
        }
    }

    private func row<I: View>(_ label: String, on: Bool, count: Int?, alert: Bool = false, @ViewBuilder icon: () -> I, action: @escaping () -> Void) -> some View {
        let glyph = icon()
        return Button(action: action) {
            HStack(spacing: 12) {
                glyph.frame(minWidth: 17)
                if !collapsed {
                    Text(label).tkFont(.control(13)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    if let count {
                        Text("\(count)").font(.custom("Geist-Medium", size: 11, relativeTo: .caption2)).monospacedDigit()
                            .padding(.horizontal, 8).padding(.vertical, 1).frame(minWidth: 20, minHeight: 20)
                            .background(alert ? TK.unread : on ? TK.textInverse.opacity(0.16) : TK.surfaceMuted, in: .rect(cornerRadius: 8))
                            .foregroundStyle(alert ? .white : on ? TK.textInverse : TK.sidebarTextTertiary)
                    }
                }
            }
            .foregroundStyle(on ? TK.textInverse : TK.sidebarTextSecondary)
            .padding(.horizontal, collapsed ? 0 : 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: collapsed ? .center : .leading)
            .background(on ? TK.surfaceInverse : .clear, in: .rect(cornerRadius: 5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(Text(label + (count.map { ", \($0)" } ?? "")))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: board sections

    @ViewBuilder
    private func section(_ id: String, _ title: String, _ boards: [Doc], _ open: [String: Int], category: Doc? = nil, first: Bool = false,
                         hint: String? = nil, allBoards: Bool = false, last: Bool = false) -> some View {
        let shut = engine.state.prefs.doc("navCollapsed").bool(id) && !collapsed
        VStack(alignment: .leading, spacing: 2) {
            if !first { hairline.padding(.horizontal, collapsed ? -10 : -12).padding(.bottom, 6) }
            if !collapsed {
                HStack(spacing: 2) {
                    Button { engine.setNavCollapsed(id, !shut) } label: {
                        HStack(spacing: 4) {
                            Text(title.uppercased()).lineLimit(1)
                            TKIcon(shut ? "chevron-right" : "chevron-down", size: 12, strokeWidth: 2)
                            Spacer(minLength: 0)
                        }
                        .tkFont(.eyebrow).foregroundStyle(TK.sidebarTextTertiary)
                        .padding(.leading, 12).frame(minHeight: 36).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text((shut ? "Expand " : "Collapse ") + title))
                    if let category, engine.canOrganise {
                        Menu { categoryMenu(category, shut: shut) } label: { TKIcon("ellipsis", size: 14).foregroundStyle(TK.sidebarTextTertiary).frame(width: 24, height: 24) }
                            .tkHitSlop(36).accessibilityLabel(Text("Options for \(title)"))
                    }
                    if engine.canOrganise && !first {
                        Button { naming = CategoryName() } label: { TKIcon("plus", size: 14).foregroundStyle(TK.sidebarTextTertiary).frame(width: 24, height: 24) }
                            .buttonStyle(.plain).tkHitSlop(36).accessibilityLabel(Text("New category"))
                    }
                }
                .contextMenu { if let category { categoryMenu(category, shut: shut) } }
            }
            if !shut {
                ForEach(boards, id: \.id) { b in boardRow(b, open[b.id] ?? 0, section: id) }
                if boards.isEmpty, let hint, !collapsed {
                    Text(hint).tkFont(.meta).foregroundStyle(TK.sidebarTextTertiary).padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 4)
                }
                if allBoards { row("All boards", on: isActive(.boards), count: nil) { TKIcon("layout-grid", size: 17) } action: { router.go(.boards) } }
            }
        }
        // An empty section still has room to drop a board on.
        .frame(minHeight: collapsed && boards.isEmpty ? 44 : nil, alignment: .top)
        .padding(.bottom, last ? 0 : 10)
        .dropDestination(for: String.self) { ids, _ in drop(ids, in: id, before: nil) }
    }

    private func boardRow(_ b: Doc, _ n: Int, section: String) -> some View {
        let on: Bool = { if case .board(let id, _) = router.stack.last(where: { !$0.isTask }) { id == b.id } else { false } }()
        return row(b.string("name"), on: on, count: n) { TKBoardIcon(board: b, size: .sm) } action: {
            router.root = .boards
            router.stack = [.board(b.id, view: nil)]
        }
        .overlay(alignment: .top) { if dropBefore == section + b.id { Capsule().fill(TK.focusRing).frame(height: 2).padding(.horizontal, 6) } }
        .draggable("board:" + b.id) { Text(b.string("name")).tkFont(.control(13)).padding(12).background(TK.surfaceDefault, in: .rect(cornerRadius: 5)) }
        .dropDestination(for: String.self) { ids, _ in drop(ids, in: section, before: b.id) } isTargeted: { over in
            dropBefore = over ? section + b.id : (dropBefore == section + b.id ? nil : dropBefore)
        }
        .contextMenu { boardMenu(b, section: section) }
    }

    private func drop(_ ids: [String], in section: String, before: String?) -> Bool {
        dropBefore = nil
        guard let raw = ids.first, raw.hasPrefix("board:") else { return false }
        let id = String(raw.dropFirst(6))
        guard engine.state.boards[id] != nil, id != before else { return false }
        if section == "starred" {
            let was = engine.state.stars[id] != nil
            engine.star(id, before: before)
            if !was { toasts.push(Toast(tone: .success, title: "Added to Starred")) }
        } else if engine.canOrganise {
            engine.placeBoard(id, category: section == "boards" ? nil : String(section.dropFirst(4)), before: before)
        } else {
            toasts.push(Toast(title: "Guests can’t organise boards"))
        }
        return true
    }

    @ViewBuilder private func boardMenu(_ b: Doc, section: String) -> some View {
        let s = engine.state
        Button(s.stars[b.id] == nil ? "Add to Starred" : "Remove from Starred", systemImage: "star") { engine.toggleStar(b.id) }
        if engine.canOrganise {
            Menu("Move to category", systemImage: "folder") {
                ForEach(SidebarModel.categories(s), id: \.id) { c in
                    Button(c.string("name"), systemImage: b.str("categoryId") == c.id ? "checkmark" : "folder") { move(b, to: c.id, c.string("name")) }
                        .disabled(b.str("categoryId") == c.id)
                }
                Divider()
                Button("Boards (no category)", systemImage: "square.split.2x1") { move(b, to: nil, "Boards") }.disabled((b.str("categoryId") ?? "").isEmpty)
                Button("New category…", systemImage: "plus") { naming = CategoryName(board: b) }
            }
        }
        let list = SidebarModel(s).section(section)
        if let i = list.firstIndex(where: { $0.id == b.id }), list.count > 1, section == "starred" || engine.canOrganise {
            Button("Move up", systemImage: "chevron.up") { engine.moveBoard(b.id, in: section, by: -1) }.disabled(i == 0)
            Button("Move down", systemImage: "chevron.down") { engine.moveBoard(b.id, in: section, by: 1) }.disabled(i == list.count - 1)
        }
    }

    private func move(_ b: Doc, to category: String?, _ name: String) {
        engine.placeBoard(b.id, category: category, before: nil)
        toasts.push(Toast(tone: .success, title: "\(b.string("name")) moved to \(name)"))
    }

    @ViewBuilder private func categoryMenu(_ c: Doc, shut: Bool) -> some View {
        let list = SidebarModel.categories(engine.state)
        let i = list.firstIndex { $0.id == c.id } ?? 0
        if engine.canOrganise { Button("Rename category", systemImage: "pencil") { naming = CategoryName(category: c) } }
        Button(shut ? "Expand" : "Collapse", systemImage: shut ? "chevron.down" : "chevron.up") { engine.setNavCollapsed("cat:" + c.id, !shut) }
        if engine.canOrganise {
            Button("Move up", systemImage: "chevron.up") { engine.moveCategory(c.id, by: -1) }.disabled(i == 0)
            Button("Move down", systemImage: "chevron.down") { engine.moveCategory(c.id, by: 1) }.disabled(i >= list.count - 1)
            Divider()
            Button("New category", systemImage: "plus") { naming = CategoryName() }
            Divider()
            Button("Delete category", systemImage: "trash", role: .destructive) {
                let n = engine.state.boards.values.count { $0.str("categoryId") == c.id && !$0.bool("archived") }
                confirm = TKConfirm(title: "Delete \(c.string("name"))?",
                                    message: (n == 0 ? "" : n == 1 ? "Its board moves back to Boards. " : "Its \(n) boards move back to Boards. ") + "Nothing is deleted.",
                                    action: "Delete category") {
                    let undo = engine.deleteCategory(c.id)
                    toasts.push(Toast(title: "\(c.string("name")) deleted", actionLabel: "Undo", action: undo))
                }
            }
        }
    }
}

/// New category / Rename category.
private struct CategoryNameDialog: View {
    let engine: Engine
    let target: Sidebar.CategoryName
    @State private var name = ""
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(Toasts.self) private var toasts

    var body: some View {
        TKDialog(target.category == nil ? "New category" : "Rename category",
                 description: target.category != nil ? nil : target.board.map { "\($0.string("name")) moves into it. Everyone in the workspace sees the category." }
                    ?? "Group boards in the sidebar. Everyone in the workspace sees it; drag boards in.") {
            TKInput("Name", placeholder: "Marketing", text: $name, error: error, onSubmit: save)
        } footer: {
            TKButton("Cancel", fullWidth: true) { dismiss() }
            TKButton(target.category == nil ? "Create category" : "Save", variant: .primary, fullWidth: true, action: save)
        }
        .onAppear { name = target.category?.string("name") ?? "" }
    }

    private func save() {
        let v = String(name.trimmingCharacters(in: .whitespaces).prefix(100))
        guard !v.isEmpty else { error = "Name the category"; return }
        if let c = target.category { engine.renameCategory(c.id, v) } else {
            engine.createCategory(v, with: target.board?.id)
            toasts.push(Toast(tone: .success, title: "\(v) created"))
        }
        dismiss()
    }
}

/// A workspace's tile: its picture, else its owner's photo, else its initial (`wsTile`).
struct WorkspaceTile: View {
    let workspace: Doc?
    let state: AppState
    var size: CGFloat = 28

    var body: some View {
        let w = workspace ?? [:]
        let photo = w.str("avatar").flatMap { $0.isEmpty ? nil : $0 } ?? state.users[w.string("ownerId")]?.str("avatar")
        TKRemoteImage(src: photo) {
            Text(String((w.str("icon") ?? w.str("name") ?? "T").prefix(1)).uppercased())
                .font(.custom("Geist-Medium", size: size / 2.1, relativeTo: .body)).foregroundStyle(TK.textInverse)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(TK.accent)
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: min(5, (size / 4).rounded())))
        .accessibilityHidden(true)
    }
}

/// The workspace switcher and its menu.
struct WorkspaceMenu: View {
    let engine: Engine
    let router: Router
    var collapsed = false
    @State private var open = false
    @State private var creating = false
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state
        Button { open = true } label: {
            if collapsed { WorkspaceTile(workspace: s.workspace, state: s, size: 28) } else {
                HStack(spacing: 8) {
                    WorkspaceTile(workspace: s.workspace, state: s, size: 24)
                    Text(s.workspace?.string("name") ?? "").tkFont(.control(14)).foregroundStyle(TK.textPrimary).lineLimit(1)
                    Spacer(minLength: 0)
                    TKIcon("chevron-down", size: 14).foregroundStyle(TK.textTertiary)
                }
                .padding(8)
                .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text("Workspace: \(s.workspace?.string("name") ?? "")"))
        .tkPopover(isPresented: $open, width: 260, padding: 4) { menu }
        .sheet(isPresented: $creating) { NewWorkspaceDialog(engine: engine, router: router) }
    }

    private var menu: some View {
        let s = engine.state
        let mine = s.workspaces.values.filter { $0.strings("memberIds").contains(s.userId) }.sorted { $0.string("name").localizedCompare($1.string("name")) == .orderedAscending }
        return VStack(alignment: .leading, spacing: 1) {
            Text("SWITCH WORKSPACE").tkFont(.eyebrow).foregroundStyle(TK.textTertiary).padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 3)
            ForEach(mine, id: \.id) { w in
                let role = w.doc("roles").str(s.userId) ?? "member"
                Button {
                    open = false
                    guard w.id != s.currentWorkspaceId else { return }
                    engine.switchWorkspace(w.id)
                    router.go(.home)
                    toasts.push(Toast(title: "Now in \(w.string("name"))"))
                } label: {
                    HStack(spacing: 12) {
                        WorkspaceTile(workspace: w, state: s, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.string("name")).tkFont(.control(13)).foregroundStyle(TK.textPrimary).lineLimit(1)
                            Text(role == "owner" ? "Owner" : role == "admin" ? "Admin" : "Member").tkFont(.meta).foregroundStyle(TK.textTertiary)
                        }
                        Spacer(minLength: 0)
                        if w.id == s.currentWorkspaceId { TKIcon("check", size: 15).foregroundStyle(TK.textPrimary) }
                    }
                    .padding(8).frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(w.id == s.currentWorkspaceId ? .isSelected : [])
            }
            Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
            row("New workspace", "plus") { creating = true }
            row("Manage workspaces", "folder") { router.open(path: "/settings/my-account") }
            row("Workspace settings", "settings") { router.open(path: "/settings/general") }
        }
    }

    private func row(_ label: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button { open = false; run() } label: {
            HStack(spacing: 8) { TKIcon(icon, size: 15).foregroundStyle(TK.textTertiary); Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary); Spacer(minLength: 0) }
                .padding(.horizontal, 8).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct NewWorkspaceDialog: View {
    let engine: Engine
    let router: Router
    @State private var name = ""
    @State private var zone = TimeZone.current.identifier
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TKDialog("New workspace") {
            VStack(alignment: .leading, spacing: 16) {
                TKInput("Workspace name", placeholder: "Northlight Studio", text: $name, error: error, onSubmit: create)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Time zone").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TKSelect(options: TimeZone.knownTimeZoneIdentifiers.map { ($0, $0.replacingOccurrences(of: "_", with: " ")) }, selection: $zone)
                }
            }
        } footer: {
            TKButton("Cancel", fullWidth: true) { dismiss() }
            TKButton("Create workspace", variant: .primary, fullWidth: true, action: create)
        }
    }

    private func create() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { error = "Give the workspace a name"; return }
        engine.createWorkspace(named: n, timezone: zone)
        router.go(.boards)
        dismiss()
    }
}
