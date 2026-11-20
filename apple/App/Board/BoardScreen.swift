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
    @State private var showSettings = false
    @State private var showMore = false
    @State private var descOpen = false
    @State private var showFilters = false
    @State private var sharing = false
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
            .tkPage()
            .navigationTitle(name)
            .navigationSubtitle(store.detail?.private == true ? "Private board" : "")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { boardToolbar }
            // iPad: the name heads the board's own bar instead (see `LeadingBoardTitle`).
            .modifier(LeadingBoardTitle(on: !compact, name: name))
            // The board's bar scrolls nothing itself; the lists scroll under it and fade at its edge.
            .tkHeaderBar {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if store.filtersActive && !composing { activeFilters }
                    if !store.failedAdds.isEmpty {
                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(store.failedAdds) { draft in
                                    HStack(spacing: 12) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("Not saved · \(store.listName(draft.listId))").font(TK.Font.label).foregroundStyle(TK.danger)
                                            Text(draft.title).font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(2)
                                        }
                                        Spacer()
                                        TKButton("Retry", variant: .secondary, size: .sm) { store.retryAdd(draft) }
                                    }
                                    .padding(12).tkCard()
                                }
                            }
                        }
                        .frame(maxHeight: 120)
                        .padding(.horizontal, TK.pagePad)
                    }
                }
            }
            .tkAnimation(TK.Motion.normal, value: composing)
            .tkSheet(isPresented: $addingList, title: "New list") {
                TKNameForm(placeholder: "List name", action: "Add list", text: $listName) { store.addList(listName) }
            }
            .tkSheet(isPresented: $showMore, title: name) { moreMenu }
            .tkSheet(isPresented: $showFilters, title: "Filters") { BoardFilterSheet(store: store) }
            .sheet(isPresented: $sharing) { ShareSheet(items: [store.webURL]).presentationDetents([.medium, .large]) }
            .task { await store.load() }
            .onAppear { store.startLiveUpdates() }
            .onDisappear { store.stopLiveUpdates() }
            // Back from a task, or after quick add: show what changed.
            .onChange(of: router.showQuickAdd) { _, shown in if !shown { Task { await store.load(quietly: true) } } }
            // Only on the way back: reloading while a task is being pushed rebuilds the board mid-animation.
            .onChange(of: router.boardsPath) { old, new in if new.count < old.count { Task { await store.load(quietly: true) } } }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniSetBoardView)) { note in
                if note.object as? String == boardId, let raw = note.userInfo?["view"] as? String, let kind = BoardViewKind(rawValue: raw) { switchView(kind) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .taskeniBoardChanged)) { note in
                if note.object as? String == boardId { Task { await store.load(quietly: true) } }
            }
            .tkPageCover(isPresented: $showSettings) {
                NavigationStack { BoardSettingsView(boardId: boardId) }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let error = store.error, store.detail == nil {
            EmptyState(icon: "cloud-off", title: "Couldn't open \(name)", message: error, actionTitle: "Try again") {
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

    private var compact: Bool { !router.usesSidebar }

    /// Typing a new task into a list: the header folds to its title row, so the lists keep room
    /// above the keyboard. A fixed rule, not a measurement: measuring the room left fed back into
    /// the layout and made the board jump while the keyboard came and went.
    private var composing: Bool { store.view == .board && store.composingInList }

    /// The board's own bar under the navigation bar: the visibility chip and description, then the
    /// views, search, Filter and the quick filters.
    private var header: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            // The title, star, More and New task are in the navigation bar. While typing a new
            // task this bar folds away (see `composing`).
            if !compact {
                Text(name)
                    .font(.largeTitle)
                    .foregroundStyle(TK.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
            }
            if !composing {
                if let d = store.detail {
                    let chip = TKTag(text: d.private ? "Private" : "Workspace visible", fill: d.private ? TK.muted : TK.successSubtle,
                                     ink: d.private ? TK.ink2 : TK.success, icon: d.private ? "lock" : "users")
                    if compact {
                        // A phone: no visibility chip (a private board shows its lock by the title,
                        // and the board's settings say who sees it); the description in two lines,
                        // a tap shows all of it (links in it open). The header stacked seven rows,
                        // about 330pt, before the first card.
                        if !d.description.isEmpty {
                                Button { tkWithAnimation(TK.Motion.normal) { descOpen.toggle() } } label: {
                                    Text(.init(d.description))
                                        .font(TK.Font.bodySm)
                                        .foregroundStyle(TK.ink2)
                                        .tint(TK.ink)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(descOpen ? nil : 2)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(descOpen ? "Shows less" : "Shows the whole description")
                        }
                    } else {
                        HStack(spacing: 8) {
                            chip
                            if !d.description.isEmpty { Text(d.description).font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(1) }
                        }
                    }
                }
                // iPhone: the switcher spans the row (it fits); wider screens keep it compact.
                if compact {
                    TKSegmented(options: BoardViewKind.webOrder.map { ($0, $0.label) },
                                selection: Binding(get: { store.view }, set: { switchView($0) }), size: .sm)
                        .padding(.top, 2)
                } else {
                    ScrollView(.horizontal) {
                        TKSegmented(options: BoardViewKind.webOrder.map { ($0, $0.label) },
                                    selection: Binding(get: { store.view }, set: { switchView($0) }), size: .sm)
                            .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .padding(.top, 2)
                    .tkEdgeFade()
                }
                HStack(spacing: 8) {
                    TKSearchField(placeholder: "Search this board", text: $store.search)
                        .frame(maxWidth: compact ? .infinity : 240)
                    filterButton
                }
                // The quick filters are in Filter on a phone (the same toggles, under Quick).
                if !compact {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            quick("Mine", on: $store.mine)
                            quick("Due this week", on: $store.dueThisWeek)
                            quick("Hide done", on: $store.hideDone)
                        }
                        .padding(.vertical, 1)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .tkEdgeFade()
                }
            }
        }
        .padding(.horizontal, compact ? TK.pagePad : 32)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    /// Invite, More and New task for iPad, with the board's people when there's room.
    private func boardActions(people showsPeople: Bool, labels: Bool) -> some View {
        HStack(spacing: 12) {
            if let people = store.detail?.people, !people.isEmpty {
                if showsPeople { AvatarStack(names: people.map(\.name), people: people, size: 28) }
                if labels {
                    TKButton("Invite", icon: "users", variant: .secondary, size: .sm) { showSettings = true }
                } else {
                    TKIconButton(icon: "users", label: "Invite", variant: .secondary, size: .md) { showSettings = true }
                }
            }
            TKIconButton(icon: "ellipsis", label: "More", variant: .secondary, size: .md) { showMore = true }
            if labels {
                TKButton("New task", icon: "plus", variant: .primary, size: .sm) { newTask() }
            } else {
                TKIconButton(icon: "plus", label: "New task", variant: .primary, size: .md) { newTask() }
            }
        }
        .fixedSize()
    }

    /// Star, Invite (iPad), More and New task in the navigation bar.
    @ToolbarContentBuilder private var boardToolbar: some ToolbarContent {
        let starred = glance?.starred == true
        ToolbarItem(placement: .topBarTrailing) {
            Button(starred ? "Unstar board" : "Star board", systemImage: starred ? "star.fill" : "star") {
                Haptics.tap()
                Task { try? await BoardAdmin.shared.setStarred(boardId, !starred); await state.refreshHome() }
            }
            .tint(starred ? TK.warning : nil)
        }
        if !compact, let people = store.detail?.people, !people.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Invite", systemImage: "person.badge.plus") { showSettings = true }
            }
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("More", systemImage: "ellipsis") { showMore = true }
            Button("New task", systemImage: "plus") { newTask() }
                .accessibilityIdentifier("board.newTaskButton")
        }
    }

    private var starButton: some View {
        let starred = glance?.starred == true
        return Button {
            Haptics.tap()
            Task { try? await BoardAdmin.shared.setStarred(boardId, !starred); await state.refreshHome() }
        } label: {
            TKIcon("star", size: 19, weight: 1.75)
                .foregroundStyle(starred ? TK.warning : TK.ink3)
                .background { if starred { StarFill().foregroundStyle(TK.warning).scaleEffect(19 / 16) } }
                .frame(width: 32, height: 32)
                .tkHitArea(6)
        }
        .buttonStyle(TKRowPressStyle(radius: TK.R.md))
        .accessibilityLabel(starred ? "Unstar board" : "Star board")
    }

    private func newTask() {
        router.quickAddBoardID = boardId
        router.showQuickAdd = true
    }

    /// The board's more menu, as custom rows.
    private var moreMenu: some View {
        VStack(spacing: 0) {
            TKMenuRow(icon: "plus", title: "New list") {
                showMore = false
                listName = ""
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { addingList = true }
            }
            TKMenuRow(icon: "link", title: "Copy link") {
                showMore = false
                Clipboard.copy(store.webURL)
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            }
            TKMenuRow(icon: "share-2", title: "Share") {
                showMore = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { sharing = true }
            }
            TKMenuRow(icon: "users", title: "Invite people") {
                showMore = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showSettings = true }
            }
            TKMenuRow(icon: "sliders-horizontal", title: "Board settings") {
                showMore = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showSettings = true }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }

    /// The web's quick filter pills (Mine, Due this week, Hide done): white with a border; on, the
    /// accent tint with an ink border.
    private func quick(_ title: String, on: Binding<Bool>) -> some View {
        Button {
            on.wrappedValue.toggle()
        } label: {
            Text(title)
                .font(TK.Font.label)
                .foregroundStyle(TK.ink)
                .padding(.horizontal, 12)
                .tkControlHeight(30, fixed: true)
                .background(on.wrappedValue ? TK.accentSubtle : TK.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(on.wrappedValue ? TK.ink : TK.border))
                .contentShape(Capsule())
        }
        .buttonStyle(TKPressStyle())
        .accessibilityAddTraits(on.wrappedValue ? [.isButton, .isSelected] : .isButton)
    }

    private var filterButton: some View {
        TKButton(store.filtersActive ? "Filter · \(store.activeFilterCount)" : "Filter", icon: "funnel", variant: .secondary, size: compact ? .lg : .md) {
            showFilters = true
        }
        .accessibilityValue(store.filtersActive ? "\(store.activeFilterCount) on" : "Off")
    }

    /// The filters that are on, each removable (DS.Tag orange with a remove x), then Clear all.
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
                TKButton("Clear all", variant: .subtle, size: .sm) { store.clearFilters() }
            }
            .padding(.horizontal, compact ? TK.pagePad : 32)
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
        .tkEdgeFade()
    }

    private func chip(_ text: String, remove: @escaping () -> Void) -> some View {
        let t = Tone.of("peach")
        return Button {
            remove()
        } label: {
            HStack(spacing: 4) {
                Text(text).font(TK.Font.label)
                TKIcon("x", size: 11).opacity(0.7)
            }
            .foregroundStyle(t.fg)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(t.bg, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove filter \(text)")
    }

    private func switchView(_ kind: BoardViewKind) {
        guard kind != store.view else { return }
        // At once: animating a whole board's relayout into another view dropped frames.
        store.view = kind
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
                            bar(width: 110, height: 12).padding(.bottom, 12).padding(.leading, 8)
                            VStack(spacing: 0) {
                                ForEach(0..<(section == 0 ? 3 : 2), id: \.self) { i in
                                    row
                                    if i < (section == 0 ? 2 : 1) { Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.leading, 48) }
                                }
                            }
                            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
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
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            ForEach(0..<cards, id: \.self) { i in
                VStack(alignment: .leading, spacing: 12) {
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
                .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
            }
        }
        .padding(12)
        .frame(width: width, alignment: .top)
        .background(TK.sunken, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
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
        .padding(16)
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

/// A one-field form in a sheet (new list, rename list): the field, then the action.
struct TKNameForm: View {
    let placeholder: String
    let action: String
    @Binding var text: String
    let done: () -> Void
    @Environment(\.tkDismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(TK.placeholder))
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(submit)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border))
            HStack {
                Spacer()
                TKButton("Cancel", variant: .subtle) { dismiss() }
                TKButton(action, variant: .primary) { submit() }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true } }
    }

    private func submit() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        dismiss()
        done()
    }
}

/// The web's Filters popover as a sheet: people, labels, priority, then Clear all.
struct BoardFilterSheet: View {
    @Bindable var store: BoardStore
    @Environment(\.tkDismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                group("Quick") {
                    toggleRow("Assigned to me", icon: "user", on: store.mine) { store.mine.toggle() }
                    toggleRow("Due this week", icon: "calendar", on: store.dueThisWeek) { store.dueThisWeek.toggle() }
                    toggleRow("Hide done", icon: "circle-check", on: store.hideDone) { store.hideDone.toggle() }
                }
                if let people = store.detail?.people, !people.isEmpty {
                    group("Assignees") {
                        ForEach(people) { p in
                            toggleRow(p.name, avatar: p, on: store.peopleFilter.contains(p.id)) { flip(&store.peopleFilter, p.id) }
                        }
                    }
                }
                if let labels = store.detail?.labels, !labels.isEmpty {
                    group("Labels") {
                        ForEach(labels) { l in
                            toggleRow(l.name, dot: Tone.of(l.tone).dot, on: store.labelFilter.contains(l.id)) { flip(&store.labelFilter, l.id) }
                        }
                    }
                }
                group("Priority") {
                    ForEach(Theme.priorities.filter { $0.value != "none" }, id: \.value) { p in
                        toggleRow(p.label, dot: TK.priority(p.value).dot, on: store.priorityFilter.contains(p.value)) { flip(&store.priorityFilter, p.value) }
                    }
                }
                HStack {
                    TKButton("Clear all", icon: "x", variant: .subtle) { store.clearFilters() }
                        .disabled(!store.filtersActive)
                    Spacer()
                    TKButton("Done", variant: .primary) { dismiss() }
                }
                .padding(.horizontal, 12)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: 560)
    }

    private func flip(_ set: inout Set<String>, _ id: String) {
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(TK.Font.label).foregroundStyle(TK.ink2).padding(.horizontal, 12).padding(.bottom, 4)
            rows()
        }
    }

    private func toggleRow(_ title: String, icon: String? = nil, avatar: Person? = nil, dot: Color? = nil, on: Bool, _ flip: @escaping () -> Void) -> some View {
        Button {
            flip()
        } label: {
            HStack(spacing: 12) {
                if let icon { TKIcon(icon, size: 16).foregroundStyle(TK.ink2).frame(width: 22) }
                if let avatar { Avatar(name: avatar.name, color: avatar.color, image: avatar.avatar, size: 22) }
                if let dot { Circle().fill(dot).frame(width: 8, height: 8).frame(width: 22) }
                Text(title).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(1)
                Spacer(minLength: 8)
                TKCheckbox(on: on)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// iPad: the board's name heads the board's own bar (as a large title would), in place of the
/// navigation bar's centred title: the iPad tab bar takes the bar's centre, the leading side was too
/// narrow ("M…"), and a collapsing large title tracked a list's scroll view and drew faded.
private struct LeadingBoardTitle: ViewModifier {
    let on: Bool
    let name: String

    func body(content: Content) -> some View {
        if on { content.toolbar(removing: .title) } else { content }
    }
}
