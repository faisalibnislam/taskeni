import AppKit
import SwiftUI
import TaskeniKit

/// One board in its five views (Board, List, Table, Calendar, Timeline), picked in the toolbar
/// (⌘1–5) and remembered per board. Under the toolbar: the board's search, quick filters, saved
/// filters and the filters that are on. Selecting a task shows it in the panel; double-click or
/// Return opens its page; X / ⇧X / ⌘A select several for the bulk action bar.
struct BoardView: View {
    let boardId: String
    @State private var model: BoardModel
    @State private var showFilters = false
    @FocusState private var keyFocus: Bool
    @Environment(Router.self) private var router
    @Environment(\.openWindow) private var openWindow

    init(boardId: String) {
        self.boardId = boardId
        _model = State(initialValue: BoardModel(boardId: boardId))
    }

    private var state: AppState { .shared }
    private var store: BoardStore { model.store }
    private var isPrivate: Bool { store.detail?.private ?? model.glance?.private ?? false }

    var body: some View {
        content
            .background(Palette.page)
            .navigationTitle(model.name)
            .navigationSubtitle(subtitle)
            .toolbar { toolbar }
            .safeAreaInset(edge: .top, spacing: 0) { BoardHeaderBar(model: model) }
            .overlay(alignment: .bottom) { BoardBulkBar(model: model) }
            .focusedSceneValue(\.boardModel, model)
            .sheet(item: $model.sheet) { BoardSheetHost(model: model, sheet: $0) }
            .confirmationDialog(deleteTitle, isPresented: Binding(get: { model.confirmDelete != nil }, set: { if !$0 { model.confirmDelete = nil } }),
                                titleVisibility: .visible) {
                Button("Move to Trash", role: .destructive) {
                    if let ids = model.confirmDelete { model.delete(ids) }
                    model.confirmDelete = nil
                }
                Button("Cancel", role: .cancel) { model.confirmDelete = nil }
            } message: {
                Text("You can restore deleted tasks from Workspace Settings › Trash for 30 days.")
            }
            .task {
                await model.load()
                showGuideIfNew()
            }
            .debugModal(delay: 1.5) { name in
                let ids = Array(store.tasks.prefix(2).map(\.id)), list = model.lists.first?.id ?? ""
                switch name {
                case "board.filter": showFilters = true
                case "board.newList": model.sheet = .newList
                case "board.saveFilter": model.sheet = .saveFilter
                case "board.guide": model.sheet = .guide
                case "board.archived": model.sheet = .archived
                case "board.legend": model.sheet = .legend
                case "board.renameList": model.sheet = .renameList(list)
                case "board.limit": model.sheet = .limit(list)
                case "board.due": model.sheet = .due(ids)
                case "board.assign": model.sheet = .assign(ids)
                case "board.labels": model.sheet = .labels(ids)
                case "board.move": model.sheet = .move(ids)
                case "board.moveToBoard": model.sheet = .moveToBoard(ids)
                case "board.alsoShow": model.sheet = .alsoShow(ids)
                case "board.delete": model.confirmDelete = ids
                default: break
                }
            }
            .onAppear {
                BoardTransfer.register(model)
                store.startLiveUpdates()
                model.extras.startPresence()
            }
            .onDisappear {
                store.stopLiveUpdates()
                model.extras.stopPresence()
            }
            .onChange(of: router.showQuickAdd) { _, open in
                if !open { Task { await model.load(quietly: true) } }
            }
            .onChange(of: router.inspectedTask) { _, key in
                // The panel showing another task (from elsewhere) moves the keyboard to it if it's here.
                if let key, let t = model.derived.all.first(where: { $0.key == key }), model.focused != t.id { model.focused = t.id }
            }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniBoardChanged)) { note in
                if note.object as? String == boardId { Task { await model.load(quietly: true) } }
            }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniSetBoardView)) { note in
                guard note.object as? String == boardId || note.object == nil, let raw = note.userInfo?["view"] as? String,
                      let kind = BoardViewKind(rawValue: raw) else { return }
                switchView(kind)
            }
    }

    private var subtitle: String {
        var parts: [String] = []
        if isPrivate { parts.append(String(localized: "Private")) }
        let d = model.derived
        parts.append(String(localized: "\(d.shown.count) tasks"))
        if d.shown.count != d.all.count { parts.append(String(localized: "\(d.all.count - d.shown.count) hidden by filters")) }
        return parts.joined(separator: " · ")
    }

    private var deleteTitle: String {
        String(localized: "Move \(model.confirmDelete?.count ?? 0) Tasks to Trash?")
    }

    // MARK: content

    @ViewBuilder private var content: some View {
        if store.detail == nil, let error = store.error {
            EmptyState(String(localized: "Couldn't Open \(model.name)"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await model.load() } }
                    .buttonStyle(.prominent)
            }
        } else if store.detail == nil {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Loading the board")
        } else {
            Group {
                switch model.view {
                case .board: BoardColumnsView(model: model)
                case .list: BoardListMode(model: model)
                case .table: BoardTableMode(model: model)
                case .calendar: BoardCalendarMode(model: model)
                case .timeline: BoardTimelineMode(model: model)
                }
            }
            // A new view replaces the old at once, from the picker, the View menu or ⌘1–5 alike
            // (Finder and Mail switch views without a cross-fade).
            .id(model.view)
            .focusable(model.view == .board || model.view == .calendar || model.view == .timeline)
            .focusEffectDisabled()
            .focused($keyFocus)
            .modifier(BoardKeys(model: model, arrows: model.view == .board))
            .boardClipboard(model)
            .onChange(of: model.focused) { _, id in if id != nil, model.view == .board, model.composerList == nil { keyFocus = true } }
            .onChange(of: keyFocus) { _, on in if model.hasKeyFocus != on { model.hasKeyFocus = on } }
            .onAppear { if model.view == .board { keyFocus = true } }
        }
    }

    private func switchView(_ kind: BoardViewKind) {
        guard kind != model.view else { return }
        Haptics.select()
        model.view = kind
    }

    private func showGuideIfNew() {
        let key = "guideSeen.\(boardId)"
        if BoardGuideText.shouldShow(model.extras.guide, seen: UserDefaults.standard.string(forKey: key)), model.sheet == nil,
           !ProcessInfo.processInfo.arguments.contains("--no-guide") {
            model.sheet = .guide
        }
    }

    // MARK: toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("View", selection: Binding(get: { model.view }, set: { switchView($0) })) {
                ForEach(BoardViewKind.webOrder) { kind in
                    Label(kind.label, lucide: kind.lucide).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelStyle(.titleOnly)
            .fixedSize()
            .help("Board ⌘1, List ⌘2, Table ⌘3, Calendar ⌘4, Timeline ⌘5")
            .accessibilityIdentifier("board.view")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { showFilters.toggle() } label: {
                Label(model.filtersActive ? String(localized: "Filter (\(model.filters.count))") : String(localized: "Filter"), lucide: "list-filter")
            }
            .help("Filter this board")
            .popover(isPresented: $showFilters, arrowEdge: .bottom) { BoardFilterPopover(model: model) }
            .accessibilityValue(model.filtersActive ? String(localized: "\(model.filters.count) on") : String(localized: "Off"))
            .accessibilityIdentifier("board.filter")
            BoardMoreMenu(model: model)
        }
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

// MARK: - Keyboard

/// The web's board keys, never while a field has focus (the field takes them): J/K or ↓/↑ walk the
/// tasks, ←/→ the lists, Return or O opens, N adds to the list, X / ⇧X select, A assigns me, D due,
/// L labels, M move, ⌘↩ done, ⌘A all, Esc clears, Delete deletes.
struct BoardKeys: ViewModifier {
    let model: BoardModel
    var arrows = false

    func body(content: Content) -> some View {
        content
            .onKeyPress(phases: .down) { press in handle(press) }
            .onCommand(#selector(NSResponder.selectAll(_:))) { model.selectAll() }
            .onExitCommand {
                if !model.selection.isEmpty { model.clearSelection() } else { model.focused = nil }
            }
            .onDeleteCommand { model.requestDelete(model.targets) }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        if press.modifiers.contains(.command) {
            if press.key == .return, !model.targets.isEmpty { model.setDone(model.targets); return .handled }
            return .ignored
        }
        if arrows {
            // ⇧-arrows extend the selection from the anchor, as in Finder.
            let shift = press.modifiers.contains(.shift)
            switch press.key {
            case .downArrow: if shift { model.extend(1) } else { model.step(1) }; return .handled
            case .upArrow: if shift { model.extend(-1) } else { model.step(-1) }; return .handled
            case .leftArrow: if shift { model.extend(-1, acrossLists: true) } else { model.stepList(-1) }; return .handled
            case .rightArrow: if shift { model.extend(1, acrossLists: true) } else { model.stepList(1) }; return .handled
            default: break
            }
        }
        if press.key == .return, let f = model.focused { model.openPage(f); return .handled }
        let targets = model.targets
        switch press.characters {
        case "j": model.step(1)
        case "k": model.step(-1)
        case "o": if let f = model.focused { model.openPage(f) } else { return .ignored }
        case "x": model.toggleSelected()
        case "X": model.selectRange()
        case "n":
            let list = model.focused.flatMap { model.task($0)?.listId } ?? model.lists.first?.id
            if model.view == .board, let list { model.composerLane = nil; model.composerList = list } else {
                model.state.router.quickAddBoardID = model.boardId
                model.state.router.quickAddListID = list
                model.state.router.openQuickAdd()
            }
        case "a": guard !targets.isEmpty else { return .ignored }; model.assignToMe(targets)
        case "d": guard !targets.isEmpty else { return .ignored }; model.sheet = .due(targets)
        case "l": guard !targets.isEmpty else { return .ignored }; model.sheet = .labels(targets)
        case "m": guard !targets.isEmpty else { return .ignored }; model.sheet = .move(targets)
        case "e": if let f = model.focused { model.openPage(f) } else { return .ignored }
        default: return .ignored
        }
        return .handled
    }
}

// MARK: - Header bar

/// Under the toolbar: search, quick filters (Mine, Due this week, Hide done, Snoozed, Older), saved
/// filters, the filters that are on as removable chips, and drafts that couldn't be saved.
private struct BoardHeaderBar: View {
    @FocusState private var searchFocused: Bool
    @Bindable var model: BoardModel

    var body: some View {
        let d = model.derived
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("Search This Board", text: $model.search)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 120, idealWidth: 200, maxWidth: 220)
                    .focused($searchFocused)
                    // Edit › Find… (⌘F) puts the cursor here on a board.
                    .focusedSceneValue(\.findInPage, WindowAction { searchFocused = true })
                    .accessibilityIdentifier("board.search")
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        Toggle("Mine", isOn: $model.mine).accessibilityIdentifier("board.quick.mine")
                        Toggle("Due This Week", isOn: $model.dueThisWeek).accessibilityIdentifier("board.quick.week")
                        Toggle("Hide Done", isOn: $model.hideDone).accessibilityIdentifier("board.quick.hideDone")
                        if d.snoozedCount > 0 || model.showSnoozed {
                            Toggle(String(localized: "Snoozed (\(d.snoozedCount))"), isOn: $model.showSnoozed)
                        }
                        if d.olderCount > 0 || model.showOlder {
                            Toggle(model.showOlder ? String(localized: "Hide Older (\(d.olderCount))") : String(localized: "Show Older (\(d.olderCount))"), isOn: $model.showOlder)
                                .help("Tasks done more than 60 days ago")
                        }
                    }
                    .toggleStyle(.button)
                    .controlSize(.small)
                }
                .scrollIndicators(.never)
                Spacer(minLength: 0)
                if !model.extras.present.isEmpty {
                    let names = model.extras.present.compactMap { id in (model.people.first { $0.id == id } ?? AppState.shared.people.first { $0.id == id })?.name }
                    AvatarStack(names: names, size: 20, ring: Palette.page)
                        .help(String(localized: "Also here: \(names.joined(separator: ", "))"))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(String(localized: "Also on this board: \(names.joined(separator: ", "))"))
                }
                if model.view == .list || model.view == .table || (model.view == .board && model.extras.votesOn) {
                    Menu {
                        Picker("Sort By", selection: $model.sort) {
                            ForEach(BoardOrder.allCases.filter { $0 != .votes || model.extras.votesOn }) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Label(String(localized: "Sort: \(model.sort.label)"), lucide: "arrow-up-down")
                    }
                    .menuStyle(.button)
                    .controlSize(.small)
                    .fixedSize()
                    .accessibilityIdentifier("board.sort")
                }
                if model.view == .board {
                    Menu {
                        Picker("Rows", selection: $model.laneBy) {
                            ForEach(Lanes.choices(model.laneBoard), id: \.0) { Text($0.1).tag($0.0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Label(model.effectiveLaneBy == .none ? String(localized: "Rows") : String(localized: "Rows: \(Lanes.choices(model.laneBoard).first { $0.0 == model.effectiveLaneBy }?.1 ?? "")"), lucide: "rows-3")
                    }
                    .menuStyle(.button)
                    .controlSize(.small)
                    .fixedSize()
                    .help("Group the board into rows")
                    .accessibilityIdentifier("board.rows")
                }
                if !model.extras.savedFilters.isEmpty || model.filtersActive {
                    Menu {
                        if !model.extras.savedFilters.isEmpty {
                            Section("Apply") {
                                ForEach(model.extras.savedFilters) { f in Button(f.name) { model.apply(f) } }
                            }
                        }
                        if model.filtersActive || !model.search.isEmpty {
                            Button("Save Current Filter…") { model.sheet = .saveFilter }
                        }
                        if !model.extras.savedFilters.isEmpty {
                            Section("Remove") {
                                ForEach(model.extras.savedFilters) { f in Button(f.name, role: .destructive) { model.extras.removeFilter(f.id) } }
                            }
                        }
                    } label: {
                        Label("Saved Filters", lucide: "bookmark")
                            .labelStyle(.iconOnly)
                    }
                    .help("Saved filters")
                    .menuStyle(.button)
                    .controlSize(.small)
                    .fixedSize()
                    .accessibilityIdentifier("board.savedFilters")
                }
            }
            if model.filtersActive { chips }
            ForEach(model.store.failedAdds) { item in
                HStack(spacing: 8) {
                    Icon("circle-alert", size: 14, relativeTo: .callout).foregroundStyle(Palette.danger)
                    Text("Not saved · \(model.store.listName(item.listId))").font(.callout).foregroundStyle(Palette.danger)
                    Text(item.title).font(.callout).foregroundStyle(Palette.ink).lineLimit(1)
                    Spacer(minLength: 8)
                    Button("Retry") { model.store.retryAdd(item) }.controlSize(.small)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: "Retry") { model.store.retryAdd(item) }
            }
        }
        .padding(.horizontal, Metrics.pageMargin)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.page)
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(BoardFilterChip.all(model)) { chip in
                    Button { Motion.perform { chip.remove() } } label: {
                        HStack(spacing: 4) {
                            Text(chip.title)
                            Image(lucide: "x", size: 11, weight: 2)
                        }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .accessibilityLabel(String(localized: "Remove filter \(chip.title)"))
                }
                Button("Clear All") { Motion.perform { model.clearFilters() } }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
            }
        }
        .scrollIndicators(.never)
    }
}

/// One active filter, as a removable chip.
struct BoardFilterChip: Identifiable {
    let id: String
    let title: String
    let remove: () -> Void

    @MainActor static func all(_ model: BoardModel) -> [BoardFilterChip] {
        var out: [BoardFilterChip] = []
        let f = model.filters
        for p in model.store.people(f.assignees) {
            out.append(.init(id: "p-\(p.id)", title: p.id == model.me ? String(localized: "Mine") : p.name) { model.filters.assignees.removeAll { $0 == p.id } })
        }
        for l in model.store.labels(f.labels) {
            out.append(.init(id: "l-\(l.id)", title: l.name) { model.filters.labels.removeAll { $0 == l.id } })
        }
        for p in f.priority {
            out.append(.init(id: "pr-\(p)", title: String(localized: "Priority: \(Palette.priority(p).label)")) { model.filters.priority.removeAll { $0 == p } })
        }
        if f.due != .any { out.append(.init(id: "due", title: f.due.label) { model.filters.due = .any }) }
        if f.done != .any { out.append(.init(id: "done", title: f.done == .done ? String(localized: "Completed") : String(localized: "Open")) { model.filters.done = .any }) }
        return out
    }
}

// MARK: - More menu

/// The toolbar's ⋯: board settings, guide, legend, print, export, import, archived items, links.
private struct BoardMoreMenu: View {
    let model: BoardModel
    @Environment(Router.self) private var router
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let state = AppState.shared
        let starred = BoardsStars.shared.isStarred(model.boardId, default: model.glance?.starred ?? false)
        Menu {
            Button {
                router.quickAddBoardID = model.boardId
                router.openQuickAdd()
            } label: { Label("New Task on This Board", lucide: "plus") }
            Button { model.sheet = .newList } label: { Label("New List…", lucide: "columns-3") }
            Divider()
            Button {
                if router.currentPath.last != .boardSettings(model.boardId) { router.currentPath.append(.boardSettings(model.boardId)) }
            } label: { Label("Board Settings", lucide: "settings") }
            .accessibilityIdentifier("board.settings")
            Button { model.sheet = .guide } label: { Label("Board Guide", lucide: "book-open") }
            Button { model.sheet = .legend } label: { Label("Legend", lucide: "info") }
            Button { BoardsStars.shared.set(model.boardId, !starred) } label: { Label(starred ? "Unstar Board" : "Star Board", lucide: "star", filled: starred) }
            Divider()
            Button { BoardFiles.print(model) } label: { Label("Print…", lucide: "printer") }
            Menu {
                Button("CSV…") { BoardFiles.exportCSV(model) }
                Button("JSON…") { BoardFiles.exportJSON(model) }
            } label: { Label("Export", lucide: "download") }
            Button { BoardFiles.importCSV(model) } label: { Label("Import CSV…", lucide: "upload") }
            Button { model.sheet = .archived } label: { Label("Archived Items", lucide: "archive") }
            Divider()
            Button {
                Clipboard.copy(model.store.webURL)
                state.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
            } label: { Label("Copy Link", lucide: "link") }
            Button { openWindow(id: "place", value: WindowPlace(board: model.boardId)) } label: { Label("Open in New Window", lucide: "arrow-up-right") }
            Button { Platform.open(model.store.webURL) } label: { Label("Open in Browser", lucide: "globe") }
        } label: {
            Label("More", lucide: "ellipsis")
        }
        .help("More board actions")
        .accessibilityIdentifier("board.more")
    }
}
