import SwiftUI
import TaskeniKit

/// The Boards page: every board as a tile, grouped like the sidebar (Starred, each category, the
/// rest), with Active / Archived, a filter field, stars, a New Board sheet with templates and the
/// board menu (open in a window or tab, settings, duplicate, move to category, archive, link).
struct BoardsView: View {
    @State private var showArchived = false
    @State private var query = ""
    @State private var showNew = false
    @State private var admin = BoardAdmin.shared
    @Environment(Router.self) private var router
    private var state: AppState { .shared }
    private var canCreate: Bool { AccountStore.shared.myRole != "guest" }

    var body: some View {
        let sections = BoardSection.sections(active, query: query)
        Group {
            if showArchived {
                ArchivedBoards(query: query)
            } else if state.home == nil && state.boards.isEmpty {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Loading boards")
            } else if sections.isEmpty {
                if query.isEmpty {
                    EmptyState("No Boards Yet", icon: "layout-grid", message: "Start from a template: a sprint, a design workflow, a campaign or a blank board.") {
                        if canCreate { Button("New Board") { showNew = true }.buttonStyle(.prominent) }
                    }
                } else {
                    EmptyState("No Boards Match “\(query)”", icon: "search", message: "Try another name, or clear the filter.") {
                        Button("Clear Filter") { query = "" }
                    }
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                if let title = section.title {
                                    Text(title)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(Palette.secondary)
                                        .accessibilityAddTraits(.isHeader)
                                }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 380), spacing: 14)], spacing: 14) {
                                    ForEach(section.boards) { BoardsTile(board: $0) }
                                }
                            }
                        }
                    }
                    .padding(Metrics.pageMargin)
                }
                .refreshable { await refresh() }
            }
        }
        .groupedPage()
        .navigationTitle("Boards")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $showArchived) {
                    Text("Active").tag(false)
                    Text("Archived").tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .accessibilityIdentifier("boards.scope")
            }
            ToolbarItem(placement: .primaryAction) {
                if canCreate {
                    Button { showNew = true } label: { Label("New Board", lucide: "plus").labelStyle(.titleAndIcon) }
                        .help("New board from a template")
                        .accessibilityIdentifier("boards.new")
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                TextField("Filter Boards", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                    .accessibilityIdentifier("boards.filter")
                Spacer()
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.vertical, 8)
            .background(Palette.background)
        }
        .debugModal { if $0 == "boards.new" { showNew = true } }
        .sheet(isPresented: $showNew) {
            NewBoardSheet { id in router.openBoard(id) }
        }
        // File › New Board…
        .onChange(of: NewBoardRequest.shared.pending, initial: true) {
            if NewBoardRequest.shared.take(for: router), canCreate { showNew = true }
        }
        .task { if !admin.loaded { await admin.load() } }
    }

    /// The workspace's boards less those archived here (demo mode archives locally).
    private var active: [HomeData.BoardGlance] {
        #if DEBUG
        if state.isDemo { return BoardSection.glances(state).filter { !BoardsDemo.shared.archivedIds.contains($0.id) } }
        #endif
        return BoardSection.glances(state)
    }

    private var subtitle: String {
        let n = active.count
        return n == 1 ? String(localized: "1 board") : String(localized: "\(n) boards")
    }

    private func refresh() async {
        await state.refreshAll()
        await admin.load()
    }
}

/// A board as a tile: colour tile and icon, name, category, lock, star, description, counts and a
/// progress bar. Click opens it; the star and ⋯ show on hover and stay in the context menu.
private struct BoardsTile: View {
    let board: HomeData.BoardGlance
    @State private var hovering = false
    @Environment(Router.self) private var router

    var body: some View {
        let starred = BoardsStars.shared.isStarred(board.id, default: board.starred)
        Button { router.openBoard(board.id) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    BoardTile(id: board.id, icon: board.icon, color: board.colorHex, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(board.name).font(.body.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                            if board.private { Icon("lock", size: 12, relativeTo: .subheadline, label: String(localized: "Private")).foregroundStyle(Palette.secondary) }
                        }
                        if let c = board.category, !c.isEmpty {
                            Text(c).font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if let d = board.description, !d.isEmpty {
                    Text(d)
                        .font(.callout)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: board.progress)
                        .progressViewStyle(.linear)
                        .tint(Palette.success)
                        .accessibilityHidden(true)
                    HStack(spacing: 4) {
                        Text("\(board.open) open · \(board.done) done")
                        if board.overdue > 0 { Text("· \(board.overdue) overdue").foregroundStyle(Palette.danger) }
                    }
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Palette.secondary)
                }
            }
            .card(padding: 14)
            .overlay {
                if hovering { RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous).strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1) }
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 2) {
                if hovering || starred {
                    Button { BoardsStars.shared.set(board.id, !starred) } label: {
                        Image(lucide: "star", size: 15, filled: starred)
                            .foregroundStyle(starred ? Palette.warning : Palette.secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help(starred ? "Unstar" : "Star")
                    .accessibilityLabel(starred ? String(localized: "Unstar \(board.name)") : String(localized: "Star \(board.name)"))
                    .accessibilityAddTraits(starred ? .isSelected : [])
                }
                if hovering {
                    Menu { BoardsTileMenu(board: board) } label: { Image(lucide: "ellipsis", size: 15).frame(width: 22, height: 22).contentShape(Rectangle()) }
                        .menuStyle(.button).buttonStyle(.borderless)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .accessibilityLabel(String(localized: "\(board.name) options"))
                }
            }
            .padding(10)
        }
        .onHover { h in Motion.perform(Motion.snappy) { hovering = h } }
        .contextMenu { BoardsTileMenu(board: board) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityHint("Opens the board")
        .accessibilityAction(named: starred ? "Unstar" : "Star") { BoardsStars.shared.set(board.id, !starred) }
        .accessibilityIdentifier("board.card.\(board.id)")
    }

    private var label: String {
        var parts = [board.name]
        if board.private { parts.append(String(localized: "private")) }
        if BoardsStars.shared.isStarred(board.id, default: board.starred) { parts.append(String(localized: "starred")) }
        parts.append(String(localized: "\(board.open) open, \(board.done) done"))
        if board.overdue > 0 { parts.append(String(localized: "\(board.overdue) overdue")) }
        return parts.joined(separator: ", ")
    }
}

/// The board menu wherever a board tile shows.
struct BoardsTileMenu: View {
    let board: HomeData.BoardGlance
    @Environment(Router.self) private var router
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let state = AppState.shared
        let starred = BoardsStars.shared.isStarred(board.id, default: board.starred)
        Button { router.openBoard(board.id) } label: { Label("Open", lucide: "columns-3") }
        Button { openWindow(id: "place", value: WindowPlace(board: board.id)) } label: { Label("Open in New Window", lucide: "arrow-up-right") }
        Button {
            WindowTabs.host = NSApp.keyWindow
            openWindow(id: "place", value: WindowPlace(board: board.id, asTab: true))
        } label: { Label("Open in New Tab", lucide: "arrow-up-right") }
        Divider()
        Button { BoardsStars.shared.set(board.id, !starred) } label: { Label(starred ? "Unstar" : "Star", lucide: "star", filled: starred) }
        Button {
            router.openBoard(board.id)
            router.currentPath = [.boardSettings(board.id)]
        } label: { Label("Board Settings…", lucide: "settings") }
        Button { BoardsActions.duplicate(board) } label: { Label("Duplicate", lucide: "copy") }
        let categories = state.home?.categories ?? []
        if !categories.isEmpty {
            Menu {
                ForEach(categories) { c in
                    Toggle(c.name, isOn: Binding(get: { board.categoryId == c.id }, set: { _ in BoardsActions.move(board, to: c.id) }))
                }
                Divider()
                if board.categoryId != nil { Button("No Category") { BoardsActions.move(board, to: nil) } }
            } label: { Label("Move to Category", lucide: "folder") }
        }
        Button { BoardsActions.archive(board) } label: { Label("Archive", lucide: "archive") }
        Divider()
        Button {
            Clipboard.copy(state.server.appURL(path: "/b/\(board.id)"))
            state.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
        } label: { Label("Copy Link", lucide: "link") }
    }
}

/// Board actions shared by the tiles and the archived list.
@MainActor
enum BoardsActions {
    private static var state: AppState { .shared }

    private static func fail(_ what: String, _ error: Error) {
        state.toast = ToastMessage(text: "\(what). \(state.message(for: error))", isError: true)
    }

    static func archive(_ board: HomeData.BoardGlance) {
        #if DEBUG
        if state.isDemo {
            BoardsDemo.shared.archive(board.id, name: board.name)
            state.toast = ToastMessage(text: String(localized: "\(board.name) archived"), icon: "archive")
            return
        }
        #endif
        Task {
            do {
                try await BoardAdmin.shared.setArchived(board.id, true)
                state.toast = ToastMessage(text: String(localized: "\(board.name) archived"), icon: "archive", undoTitle: String(localized: "Undo")) {
                    restore(board.id, name: board.name)
                }
            } catch { fail(String(localized: "Couldn't archive \(board.name)"), error) }
        }
    }

    static func restore(_ id: String, name: String) {
        #if DEBUG
        if state.isDemo { BoardsDemo.shared.restore(id); state.toast = ToastMessage(text: String(localized: "\(name) restored"), icon: "archive-restore"); return }
        #endif
        Task {
            do {
                try await BoardAdmin.shared.setArchived(id, false)
                state.toast = ToastMessage(text: String(localized: "\(name) restored"), icon: "archive-restore")
            } catch { fail(String(localized: "Couldn't restore \(name)"), error) }
        }
    }

    static func move(_ board: HomeData.BoardGlance, to category: String?) {
        #if DEBUG
        if state.isDemo { state.toast = ToastMessage(text: String(localized: "Moved \(board.name)"), icon: "folder"); return }
        #endif
        Task {
            do {
                try await BoardAdmin.shared.update(board.id, ["categoryId": category.map(JSONValue.string) ?? .null])
                state.toast = ToastMessage(text: String(localized: "Moved \(board.name)"), icon: "folder")
            } catch { fail(String(localized: "Couldn't move \(board.name)"), error) }
        }
    }

    /// A copy of the board: same lists, labels, look and visibility, and its open tasks (up to 200).
    static func duplicate(_ board: HomeData.BoardGlance) {
        #if DEBUG
        if state.isDemo { state.toast = ToastMessage(text: String(localized: "\(board.name) (copy) created"), icon: "copy"); return }
        #endif
        Task {
            do {
                let admin = BoardAdmin.shared
                if !admin.loaded { await admin.load() }
                guard let detail = await state.boardDetail(board.id, refresh: true), let source = admin.board(board.id) else { throw APIError.notFound(board.name) }
                let template = BoardAdmin.Template(id: "copy", name: board.name, detail: source.description ?? "", icon: board.icon,
                                                   lists: detail.lists.map(\.name), labels: detail.labels.map { ($0.name, $0.tone) }, tasks: [])
                let id = try await admin.createBoard(name: String(localized: "\(board.name) (copy)"), template: template, color: source.color ?? "periwinkle",
                                                     icon: board.icon, visibility: source.visibility ?? "workspace")
                let newLists = admin.lists(of: id)
                if let api = state.session.api(), let full = try? await api.boardDetail(board.id, tasks: true) {
                    let order = Dictionary(detail.lists.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
                    let labels = Dictionary(detail.labels.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
                    for t in (full.tasks ?? []).filter({ !$0.done && $0.parentId == nil }).sorted(by: { (order[$0.listId] ?? 0, $0.order) < (order[$1.listId] ?? 0, $1.order) }).prefix(200) {
                        guard let i = order[t.listId], newLists.indices.contains(i) else { continue }
                        _ = try? await api.createTask(NewTask(board: id, list: newLists[i].id, title: t.title, assignees: t.assigneeIds.isEmpty ? nil : t.assigneeIds,
                                                              dueDate: t.dueDate, dueTime: t.dueTime, priority: t.priority == "none" ? nil : t.priority,
                                                              labels: t.labelIds.compactMap { labels[$0] }))
                    }
                }
                await state.refreshAll()
                state.toast = ToastMessage(text: String(localized: "\(board.name) duplicated"), icon: "copy")
                state.router.openBoard(id)
            } catch { fail(String(localized: "Couldn't duplicate \(board.name)"), error) }
        }
    }
}

/// Archived boards, each with Restore.
private struct ArchivedBoards: View {
    let query: String
    private var state: AppState { .shared }

    var body: some View {
        let boards = archived.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        if boards.isEmpty {
            EmptyState("No Archived Boards", icon: "archive", message: "Boards you archive leave the sidebar and wait here until you restore them.")
        } else {
            List(boards) { b in
                HStack(spacing: 10) {
                    BoardTile(id: b.id, icon: b.icon, color: BoardStyle.hex(nil, key: b.color, id: b.id), size: 26)
                        .opacity(0.6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(b.name).foregroundStyle(Palette.ink)
                        Text(b.visibility == "private" ? "Private" : "Everyone in the workspace").font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    Button("Restore") { BoardsActions.restore(b.id, name: b.name) }
                        .accessibilityLabel(String(localized: "Restore \(b.name)"))
                }
                .padding(.vertical, 3)
            }
            .listStyle(.inset)
            .accessibilityIdentifier("boards.archived")
        }
    }

    private var archived: [BoardAdmin.Board] {
        #if DEBUG
        if state.isDemo { return BoardsDemo.shared.archived }
        #endif
        return BoardAdmin.shared.archivedBoards.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
