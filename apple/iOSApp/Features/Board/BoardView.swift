import SwiftUI
import TaskeniKit

/// One board in its five views (Board, List, Table, Calendar, Timeline), chosen from the toolbar
/// and remembered per board. Search and filters apply to every view; + adds a task here.
///
/// iPhone: pushed from Boards. iPad: the board's own sidebar tab (the root of its stack).
struct BoardView: View {
    let boardId: String
    @State private var store: BoardStore
    @State private var showFilters = false
    @State private var newList = false
    @State private var newListName = ""
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.sheetZoom) private var zoom

    init(boardId: String) {
        self.boardId = boardId
        _store = State(initialValue: BoardStore(boardId: boardId, state: .shared, api: BoardDemoAPI.make()))
    }

    private var state: AppState { .shared }
    private var regular: Bool { hSize == .regular }

    private var glance: HomeData.BoardGlance? { state.home?.boards.first { $0.id == boardId } }
    private var title: String {
        store.detail?.name ?? glance?.name ?? state.boards.first { $0.id == boardId }?.name ?? String(localized: "Board")
    }
    private var isPrivate: Bool { store.detail?.private ?? glance?.private ?? false }

    var body: some View {
        content
            .background(Palette.page)
            .navigationTitle(title)
            .navigationSubtitle(isPrivate ? String(localized: "Private board") : "")
            // Handoff: continue this board on the Mac or another iPhone or iPad.
            .userActivity(Handoff.pageType) { Handoff.describePage($0, title: title, url: store.webURL) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarRole(regular ? .editor : .automatic)
            .toolbar { toolbar }
            .searchable(text: $store.search, prompt: Text("Search This Board"))
            // A bar, so the scroll edge effect sits under it (no fill of its own).
            .safeAreaBar(edge: .top, spacing: 0) { BoardStatusStrip(store: store) }
            // iPad: the view switcher in the scope bar under the navigation bar, so it never
            // crowds the top tab bar or hides the board's name and Back. iPhone: the View menu.
            .pageScopeBar(shown: regular) {
                ScopePicker("View", selection: viewBinding) {
                    ForEach(BoardViewKind.webOrder) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .accessibilityIdentifier("board.view")
            }
            .sheet(isPresented: $showFilters) { BoardFilterSheet(store: store) }
            .alert("New List", isPresented: $newList) {
                TextField("List name", text: $newListName)
                Button("Cancel", role: .cancel) {}
                Button("Add List") { store.addList(newListName) }
            }
            // One haptic per completion the person makes (a menu, swipe or drop) in any view;
            // live updates, rollbacks and Undo don't buzz. The completion button plays its own.
            .sensoryFeedback(trigger: store.completionFeedback) { _, new in new.done ? .success : .selection }
            .task { await store.load() }
            .onAppear { store.startLiveUpdates() }
            .onDisappear { store.stopLiveUpdates() }
            .onChange(of: state.router.showQuickAdd) { _, open in
                if !open { Task { await store.load(quietly: true) } }
            }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniBoardChanged)) { note in
                if note.object as? String == boardId { Task { await store.load(quietly: true) } }
            }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniSetBoardView)) { note in
                guard note.object as? String == boardId, let raw = note.userInfo?["view"] as? String,
                      let kind = BoardViewKind(rawValue: raw) else { return }
                switchView(kind)
            }
    }

    // MARK: content

    @ViewBuilder private var content: some View {
        if store.detail == nil, let error = store.error {
            EmptyState(String(localized: "Couldn't open \(title)"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await store.load() } }
                    .buttonStyle(.prominent)
            }
        } else if store.detail == nil {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Loading the board")
        } else {
            Group {
                switch store.view {
                case .board: BoardColumnsView(store: store)
                case .list: BoardListView(store: store)
                case .table: BoardTableView(store: store)
                case .calendar: BoardCalendarView(store: store)
                case .timeline: BoardTimelineView(store: store)
                }
            }
            .id(store.view)
            .transition(.opacity)
        }
    }

    private func switchView(_ kind: BoardViewKind) {
        guard kind != store.view else { return }
        Haptics.select()
        Motion.perform(Motion.standard) { store.view = kind }
    }

    private var viewBinding: Binding<BoardViewKind> {
        Binding(get: { store.view }, set: { switchView($0) })
    }

    // MARK: toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !regular {
                Menu {
                    Picker("View", selection: viewBinding) {
                        ForEach(BoardViewKind.webOrder) { kind in
                            Label(kind.label, lucide: kind.lucide).tag(kind)
                        }
                    }
                } label: {
                    Label(String(localized: "View: \(store.view.label)"), lucide: store.view.lucide)
                }
                .accessibilityIdentifier("board.view")
            }
            Button { showFilters = true } label: {
                Label("Filter", lucide: "list-filter")
                    .overlay(alignment: .topTrailing) {
                        if store.filtersActive {
                            Text("\(store.activeFilterCount)")
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(Palette.inkFixed)
                                .padding(.horizontal, 4)
                                .frame(minWidth: 16, minHeight: 16)
                                .background(Palette.highlight, in: Capsule())
                                .offset(x: 8, y: -6)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .accessibilityValue(store.filtersActive ? String(localized: "\(store.activeFilterCount) on") : String(localized: "Off"))
            .accessibilityIdentifier("board.filter")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        // New Task and More share one glass group; New Task is its own item so Quick add zooms
        // out of it alone.
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                state.router.quickAddBoardID = boardId
                state.router.openQuickAdd(from: QuickAddSource.board(boardId))
            } label: {
                Label("New Task", lucide: "plus")
            }
            .accessibilityIdentifier("board.newTaskButton")
        }
        .zoomSource(QuickAddSource.board(boardId), in: zoom)
        ToolbarItem(placement: .topBarTrailing) {
            moreMenu
        }
    }

    private var moreMenu: some View {
        let starred = BoardsStars.shared.isStarred(boardId, default: glance?.starred ?? false)
        return Menu {
            Button {
                BoardsStars.shared.set(boardId, !starred)
            } label: {
                Label(starred ? String(localized: "Unstar Board") : String(localized: "Star Board"), lucide: "star")
            }
            Button {
                newListName = ""
                newList = true
            } label: { Label("New List", lucide: "plus") }
            Divider()
            Button {
                Clipboard.copy(store.webURL)
                state.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
            } label: { Label("Copy Link", lucide: "link") }
            ShareLink(item: store.webURL, subject: Text(title)) { Label("Share…", lucide: "share-2") }
            Divider()
            Button { openSettings() } label: { Label("Invite People", lucide: "user-plus") }
            Button { openSettings() } label: { Label("Board Settings", lucide: "settings") }
                .accessibilityIdentifier("board.settings")
        } label: {
            Label("More", lucide: "ellipsis")
        }
        .accessibilityIdentifier("board.more")
    }

    private func openSettings() {
        let router = state.router
        if router.currentPath.last != .boardSettings(boardId) { router.currentPath.append(.boardSettings(boardId)) }
    }
}

extension BoardViewKind {
    /// The view's Lucide icon (the engine's `icon` is an SF Symbol name).
    var lucide: String {
        switch self {
        case .board: "columns-3"
        case .list: "list"
        case .table: "table-2"
        case .calendar: "calendar-days"
        case .timeline: "chart-column"
        }
    }
}

// MARK: - Status strip

/// Under the toolbar: the filters that are on (tap one to remove it) and drafts that couldn't be
/// saved, with Retry. Nothing when neither applies, or while a column's composer has the keyboard.
private struct BoardStatusStrip: View {
    let store: BoardStore

    var body: some View {
        let failed = store.failedAdds
        if !store.composingInList, store.filtersActive || !failed.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if store.filtersActive { chips }
                ForEach(failed) { item in
                    HStack(spacing: 10) {
                        Icon("circle-alert", size: 18, relativeTo: .subheadline).foregroundStyle(Palette.danger)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Not saved · \(store.listName(item.listId))").font(.caption).foregroundStyle(Palette.danger)
                            Text(item.title).font(.subheadline).foregroundStyle(Palette.ink).lineLimit(2)
                        }
                        Spacer(minLength: 8)
                        Button("Retry") { store.retryAdd(item) }
                            .buttonStyle(.bordered)
                            .frame(minHeight: Metrics.touch)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAction(named: "Retry") { store.retryAdd(item) }
                }
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(BoardFilterChip.all(store)) { chip in
                    Button { chip.remove() } label: {
                        HStack(spacing: 4) {
                            Text(chip.title)
                            Image(lucide: "x", size: 14, weight: 2)
                        }
                        .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .accessibilityLabel(String(localized: "Remove filter \(chip.title)"))
                }
                Button("Clear All") { Motion.perform { store.clearFilters() } }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
                    .frame(minHeight: Metrics.touch)
            }
        }
        .scrollClipDisabled()
    }
}

/// One active filter, as a removable chip.
struct BoardFilterChip: Identifiable {
    let id: String
    let title: String
    let remove: () -> Void

    @MainActor static func all(_ store: BoardStore) -> [BoardFilterChip] {
        var out: [BoardFilterChip] = []
        if store.mine { out.append(.init(id: "mine", title: String(localized: "Assigned to Me")) { store.mine = false }) }
        if store.dueThisWeek { out.append(.init(id: "week", title: String(localized: "Due This Week")) { store.dueThisWeek = false }) }
        if store.hideDone { out.append(.init(id: "done", title: String(localized: "Hiding Done")) { store.hideDone = false }) }
        for l in store.labels(Array(store.labelFilter).sorted()) {
            out.append(.init(id: "l-\(l.id)", title: l.name) { store.labelFilter.remove(l.id) })
        }
        for p in store.people(Array(store.peopleFilter).sorted()) {
            out.append(.init(id: "p-\(p.id)", title: p.name) { store.peopleFilter.remove(p.id) })
        }
        for p in Palette.priorities where store.priorityFilter.contains(p) {
            out.append(.init(id: "pr-\(p)", title: Palette.priority(p).label) { store.priorityFilter.remove(p) })
        }
        return out
    }
}
