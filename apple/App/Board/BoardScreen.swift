import SwiftUI
import TaskeniKit

/// One board, natively: Board, List, Calendar, Timeline or Table (chosen from the title menu or
/// the toolbar, remembered per board), with search, filters, and a + that adds a task here.
struct BoardScreen: View {
    @Environment(Router.self) private var router
    let boardId: String
    @Bindable var state: AppState
    @State private var store: BoardStore
    @State private var addingList = false
    @State private var listName = ""
    @State private var searching = false
    @State private var showSettings = false
    @FocusState private var searchFocused: Bool

    init(boardId: String, state: AppState) {
        self.boardId = boardId
        self.state = state
        _store = State(initialValue: BoardStore(boardId: boardId, state: state))
    }

    private var glance: HomeData.BoardGlance? { state.home?.boards.first { $0.id == boardId } }
    private var name: String { store.detail?.name ?? glance?.name ?? state.boards.first { $0.id == boardId }?.name ?? "Board" }

    var body: some View {
        content
            // Every state (loading, error, the views) fills the screen from the top.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(name)
            .inlineTitle()
            .navigationSubtitle(store.view.label)
            .toolbarTitleMenu {
                ForEach(BoardViewKind.allCases) { kind in
                    Button { switchView(kind) } label: { Label(kind.label, systemImage: kind.icon) }
                }
            }
            .toolbar { toolbar }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    if searching { searchField } else { controlBar }
                    if store.filtersActive { activeFilters }
                }
                .background(Theme.background)
            }
            .alert("New list", isPresented: $addingList) {
                TextField("List name", text: $listName)
                Button("Cancel", role: .cancel) {}
                Button("Add") { store.addList(listName) }
            }
            .task { await store.load() }
            .onAppear { store.startLiveUpdates() }
            .onDisappear { store.stopLiveUpdates() }
            // Back from a task, or after quick add: show what changed.
            .onChange(of: router.showQuickAdd) { _, shown in if !shown { Task { await store.load(quietly: true) } } }
            .onChange(of: router.boardsPath) { _, _ in Task { await store.load(quietly: true) } }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniSetBoardView)) { note in
                if note.object as? String == boardId, let raw = note.userInfo?["view"] as? String, let kind = BoardViewKind(rawValue: raw) { switchView(kind) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniBoardChanged)) { note in
                if note.object as? String == boardId { Task { await store.load(quietly: true) } }
            }
            .sheet(isPresented: $showSettings) {
                NavigationStack { BoardSettingsView(boardId: boardId) }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let error = store.error, store.detail == nil {
            EmptyState(icon: "wifi.exclamationmark", title: "Couldn't open \(name)", message: error, actionTitle: "Try again") {
                Task { await store.load() }
            }
        } else if store.detail == nil {
            BoardSkeleton(view: store.view)
        } else {
            Group {
                switch store.view {
                // No pull-to-refresh on the sideways board: on a horizontal scroll view it shifts the
                // lists down. The board refreshes itself while it's open.
                case .board: BoardColumnsView(store: store)
                case .list: BoardListView(store: store).refreshable { await store.load(quietly: true) }
                case .calendar: BoardCalendarView(store: store).refreshable { await store.load(quietly: true) }
                case .timeline: BoardTimelineView(store: store).refreshable { await store.load(quietly: true) }
                case .table: BoardTableView(store: store).refreshable { await store.load(quietly: true) }
                }
            }
            .transition(.opacity)
            .id(store.view)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .trailingBar) {
            Button {
                router.quickAddBoardID = boardId
                router.showQuickAdd = true
            } label: { Label("New task", systemImage: "plus") }
        }
        ToolbarItem(placement: .trailingBar) {
            Menu {
                Button {
                    listName = ""
                    addingList = true
                } label: { Label("New list", systemImage: "rectangle.badge.plus") }
                Divider()
                Button {
                    Clipboard.copy(store.webURL)
                    state.toast = ToastMessage(text: "Link copied", icon: "link")
                } label: { Label("Copy link", systemImage: "link") }
                ShareLink(item: store.webURL) { Label("Share", systemImage: "square.and.arrow.up") }
                Divider()
                Button { showSettings = true } label: { Label("Board settings", systemImage: "slider.horizontal.3") }
            } label: {
                Label("More", systemImage: "ellipsis")
            }
            .menuIndicator(.hidden)
        }
    }

    /// Under the title: the view, the filters and search, always in reach.
    private var controlBar: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("View", selection: Binding(get: { store.view }, set: { switchView($0) })) {
                    ForEach(BoardViewKind.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                }
            } label: {
                pill(icon: store.view.icon, text: store.view.label, chevron: true, on: false)
            }
            .plainMenu()
            .accessibilityLabel("View: \(store.view.label)")
            filterMenu
            Spacer(minLength: 0)
            Button {
                withAnimation(.snappy) { searching = true }
                searchFocused = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.geist(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 36, height: 34)
                    .background(Theme.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.line))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search this board")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func pill(icon: String, text: String, chevron: Bool, on: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.geist(.footnote).weight(.semibold))
            Text(text).font(.geist(.subheadline).weight(.medium))
            if chevron { Image(systemName: "chevron.down").font(.geist(.caption2).weight(.bold)).opacity(0.6) }
        }
        .foregroundStyle(on ? Theme.onAction : Theme.ink)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(on ? Theme.action : Theme.card, in: Capsule())
        .overlay(Capsule().strokeBorder(on ? .clear : Theme.line))
    }

    private var filterMenu: some View {
        Menu {
            Toggle(isOn: $store.mine) { Label("Assigned to me", systemImage: "person") }
            Toggle(isOn: $store.dueThisWeek) { Label("Due this week", systemImage: "calendar") }
            Toggle(isOn: $store.hideDone) { Label("Hide done", systemImage: "checkmark.circle") }
            if let labels = store.detail?.labels, !labels.isEmpty {
                Menu {
                    ForEach(labels) { label in
                        Toggle(label.name, isOn: Binding(get: { store.labelFilter.contains(label.id) }, set: { on in
                            if on { store.labelFilter.insert(label.id) } else { store.labelFilter.remove(label.id) }
                        }))
                    }
                } label: { Label("Labels", systemImage: "tag") }
            }
            if let people = store.detail?.people, !people.isEmpty {
                Menu {
                    ForEach(people) { p in
                        Toggle(p.name, isOn: Binding(get: { store.peopleFilter.contains(p.id) }, set: { on in
                            if on { store.peopleFilter.insert(p.id) } else { store.peopleFilter.remove(p.id) }
                        }))
                    }
                } label: { Label("People", systemImage: "person.2") }
            }
            Menu {
                ForEach(Theme.priorities, id: \.value) { p in
                    Toggle(p.label, isOn: Binding(get: { store.priorityFilter.contains(p.value) }, set: { on in
                        if on { store.priorityFilter.insert(p.value) } else { store.priorityFilter.remove(p.value) }
                    }))
                }
            } label: { Label("Priority", systemImage: "flag") }
            if store.filtersActive {
                Divider()
                Button(role: .destructive) { withAnimation(.snappy) { store.clearFilters() } } label: { Label("Clear filters", systemImage: "xmark.circle") }
            }
        } label: {
            pill(icon: "line.3.horizontal.decrease", text: store.filtersActive ? "Filter · \(store.activeFilterCount)" : "Filter", chevron: false, on: store.filtersActive)
        }
        .plainMenu()
        .accessibilityValue(store.filtersActive ? "\(store.activeFilterCount) on" : "Off")
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.ink3)
            TextField("Search \(name)", text: $store.search)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !store.search.isEmpty {
                Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.ink3) }
                    .accessibilityLabel("Clear search")
            }
            Button("Cancel") {
                withAnimation(.snappy) { searching = false }
                store.search = ""
            }
            .font(.geist(.subheadline))
            .foregroundStyle(Theme.ink2)
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.line))
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    /// The filters that are on, each removable, so it's clear why tasks are missing.
    private var activeFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if store.mine { chip("Assigned to me") { store.mine = false } }
                if store.dueThisWeek { chip("Due this week") { store.dueThisWeek = false } }
                if store.hideDone { chip("Hiding done") { store.hideDone = false } }
                ForEach(store.labels(Array(store.labelFilter))) { l in chip(l.name) { store.labelFilter.remove(l.id) } }
                ForEach(store.people(Array(store.peopleFilter))) { p in chip(p.name) { store.peopleFilter.remove(p.id) } }
                ForEach(Array(store.priorityFilter).sorted(), id: \.self) { p in
                    chip(Theme.priorities.first { $0.value == p }?.label ?? p) { store.priorityFilter.remove(p) }
                }
                Button("Clear") { withAnimation(.snappy) { store.clearFilters() } }
                    .font(.geist(.subheadline).weight(.medium))
                    .foregroundStyle(Theme.ink2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
    }

    private func chip(_ text: String, remove: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { remove() }
        } label: {
            HStack(spacing: 5) {
                Text(text).font(.geist(.subheadline).weight(.medium))
                Image(systemName: "xmark").font(.geist(.caption2).weight(.bold))
            }
            .foregroundStyle(Theme.onAction)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(Theme.action))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove filter \(text)")
    }

    private func switchView(_ kind: BoardViewKind) {
        guard kind != store.view else { return }
        Haptics.select()
        withAnimation(.easeInOut(duration: 0.2)) { store.view = kind }
    }
}

/// While a board loads: the shape of the chosen view with a soft shimmer, not a spinner.
private struct BoardSkeleton: View {
    let view: BoardViewKind

    var body: some View {
        Group {
            if view == .board {
                // Two lists, the second peeking in, like the real board.
                GeometryReader { geo in
                    let width = min(max(geo.size.width - 56, 260), 340)
                    HStack(alignment: .top, spacing: 12) {
                        column(width: width, cards: 3)
                        column(width: width, cards: 2)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
            } else {
                VStack(spacing: 12) {
                    ForEach(0..<2, id: \.self) { section in
                        VStack(alignment: .leading, spacing: 0) {
                            bar(width: 110, height: 12).padding(.bottom, 10).padding(.leading, 6)
                            VStack(spacing: 0) {
                                ForEach(0..<(section == 0 ? 3 : 2), id: \.self) { i in
                                    row
                                    if i < (section == 0 ? 2 : 1) { Divider().overlay(Theme.line).padding(.leading, 48) }
                                }
                            }
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(Shimmer())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading the board")
    }

    private func column(width: CGFloat, cards: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                bar(width: 90, height: 12)
                bar(width: 22, height: 12)
                Spacer()
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            ForEach(0..<cards, id: \.self) { i in
                VStack(alignment: .leading, spacing: 10) {
                    bar(width: i == 1 ? 150 : 200, height: 12)
                    bar(width: 120, height: 12)
                    HStack {
                        bar(width: 56, height: 10)
                        Spacer()
                        Circle().fill(Theme.muted).frame(width: 22, height: 22)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(10)
        .frame(width: width, alignment: .top)
        .background(Theme.column, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var row: some View {
        HStack(spacing: 12) {
            Circle().strokeBorder(Theme.muted, lineWidth: 2).frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 8) {
                bar(width: 190, height: 12)
                bar(width: 90, height: 10)
            }
            Spacer()
        }
        .padding(14)
    }

    private func bar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(Theme.muted).frame(width: width, height: height)
    }
}

/// A soft light that sweeps across placeholders (still when Reduce Motion is on).
struct Shimmer: ViewModifier {
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, Color.white.opacity(0.12), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.6)
                            .offset(x: phase * geo.size.width * 1.6)
                            .blendMode(.plusLighter)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
            }
    }
}
