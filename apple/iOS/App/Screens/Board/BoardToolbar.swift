import SwiftUI
import TaskeniKit

/// Views, search, quick filters, Filter, saved filters, Sort and Rows (ScrBoard.jsx `.tk-btools`): one
/// row when wide, two when medium, stacked when narrow.
struct BoardToolbar: View {
    let data: BoardData
    @Bindable var model: BoardModel
    /// The toolbar's own width.
    let width: CGFloat
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var filtering = false
    @State private var pickingPeople = false

    @ScaledMetric(relativeTo: .body) private var searchWidth: CGFloat = 110

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if width > 1120 {
                HStack(spacing: 12) { views; search.frame(minWidth: 200); chips.fixedSize(); tools }
            } else if width > 640 {
                HStack(spacing: 12) { views; search; tools }
                ScrollView(.horizontal) { chips }.scrollIndicators(.hidden).scrollClipDisabled()
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) { views.id("views") }.scrollIndicators(.hidden)
                        .onAppear { if ["timeline", "guide"].contains(model.view) { proxy.scrollTo("views", anchor: .trailing) } }
                }
                // One line, until larger text needs the tools below the search.
                FlexWrap(spacing: 12) { search.flex(1, basis: searchWidth); tools }
                ScrollView(.horizontal) { chips }.scrollIndicators(.hidden).scrollClipDisabled()
            }
            if !model.filters.isEmpty { active }
        }
    }

    private var views: some View {
        TKSegmented(options: BoardModel.views.map { ($0.id, $0.label, nil) }, selection: Binding(get: { model.view }, set: {
            model.view = $0
            model.stopComposing()
            // Board columns only sort by votes; another choice stays with List and Table.
            if !BoardSort.options(view: $0, votes: data.board.bool("votes")).contains(model.sort) { model.sort = .manual }
        }))
    }

    private var search: some View { TKSearchField(placeholder: "Search this board", text: $model.filters.q) }

    // MARK: quick filters

    private var chips: some View {
        let me = data.state.userId, f = model.filters, mine = f.assignees == [me]
        return HStack(spacing: 8) {
            chip("Mine", mine) { model.filters.assignees = mine ? [] : [me] }
            chip("Due this week", f.due == "week") { model.filters.due = f.due == "week" ? "any" : "week" }
            chip("Hide done", f.done == "open") { model.filters.done = f.done == "open" ? "any" : "open" }
            if data.snoozed > 0 || model.showSnoozed { chip("Snoozed (\(data.snoozed))", model.showSnoozed) { model.showSnoozed.toggle() } }
            if let n = engine.olderCounts[data.board.id], n > 0 {
                let on = engine.olderBoards.contains(data.board.id)
                chip(on ? (engine.olderLoading ? "Loading older…" : "Hide older (\(n))") : "Show older (\(n))", on) { engine.showOlder(data.board.id, !on) }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(Text("Quick filters"))
    }

    private func chip(_ label: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).tkFont(.label).foregroundStyle(TK.textPrimary).lineLimit(1).padding(.horizontal, 12).frame(minHeight: 30)
                .background(on ? TK.surfaceAccentSubtle : TK.surfaceDefault, in: .capsule)
                .overlay(Capsule().strokeBorder(on ? TK.accent : TK.borderDefault, lineWidth: 1)).contentShape(.capsule)
        }
        .buttonStyle(.plain).tkHitSlop().accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Filter, Saved filters, Sort, Rows

    private var tools: some View {
        let on = model.filters.active(board: data.board, users: data.state.users).count, saved = data.board.docs("savedFilters"), votes = data.board.bool("votes")
        return HStack(spacing: 8) {
            Button { filtering = true } label: { BoardButtonLabel(title: on > 0 ? "Filters · \(on)" : "Filter", icon: "funnel", primary: on > 0) }
                .buttonStyle(.plain).boardMenuSlop(icon: false)
                .tkPopover(isPresented: $filtering, width: 300, align: .trailing, padding: 0) { filterPanel }
            if !saved.isEmpty { savedMenu(saved) }
            if model.view == "list" || model.view == "table" || votes && model.view == "board" { sortMenu(votes) }
            if model.view == "board" { rowsMenu }
        }
        .fixedSize()
    }

    private func savedMenu(_ saved: [Doc]) -> some View {
        Menu {
            Section("Apply") { ForEach(saved, id: \.id) { f in BoardMenuButton(f.string("name"), "funnel") { model.filters = BoardFilters(saved: f) } } }
            Section("Remove") {
                ForEach(saved, id: \.id) { f in
                    BoardMenuButton(f.string("name"), "trash", role: .destructive) {
                        engine.patchBoard(data.board.id, ["savedFilters": .docs(saved.filter { $0.id != f.id })])
                        toasts.push(Toast(title: f.string("name") + " removed"))
                    }
                }
            }
        } label: {
            // The word gives way to the star where the toolbar is narrow and Sort or Rows sit beside it.
            if width > 640 { BoardButtonLabel(title: "Saved filters", icon: "star", iconRight: "chevron-down") } else { BoardIconLabel(icon: "star", secondary: true) }
        }
        .boardMenuSlop(icon: width <= 640)
        .accessibilityLabel(Text("Saved filters"))
    }

    private func sortMenu(_ votes: Bool) -> some View {
        Menu {
            Section("Sort by") {
                ForEach(BoardSort.options(view: model.view, votes: votes), id: \.self) { s in BoardMenuButton(s.label, s == model.sort ? "check" : nil) { model.sort = s } }
            }
        } label: { BoardButtonLabel(title: "Sort: " + model.sort.label, icon: "sliders-horizontal") }
        .boardMenuSlop(icon: false)
    }

    private var rowsMenu: some View {
        let choices = BoardLanes.choices(data.board), by = data.laneBy
        return Menu {
            Section("Group rows by") {
                ForEach(choices, id: \.value) { c in
                    BoardMenuButton(c.label, c.value == by ? "check" : nil) {
                        model.stopComposing()
                        engine.setLanes(board: data.board.id, ["by": .string(c.value), "collapsed": .array([])])
                    }
                }
            }
        } label: { BoardButtonLabel(title: by == "none" ? "Rows" : "Rows: " + (choices.first { $0.value == by }?.label ?? ""), icon: "rows-3", primary: by != "none") }
        .boardMenuSlop(icon: false)
    }

    // MARK: the filter panel

    private var filterPanel: some View {
        let s = data.state, people = (s.workspaces[data.board.string("wsId")]?.strings("memberIds") ?? []).compactMap { s.users[$0] }
        return VStack(alignment: .leading, spacing: 0) {
            Text("Filters").tkFont(.label).foregroundStyle(TK.textSecondary).padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            VStack(alignment: .leading, spacing: 16) {
                BoardField("Assignees") {
                    Button { pickingPeople = true } label: { peopleLabel(model.filters.assignees.compactMap { s.users[$0] }) }
                        .buttonStyle(.plain).tkHitSlop()
                        .tkPopover(isPresented: $pickingPeople, width: 244, padding: 0) { TKMemberList(people: people, selected: $model.filters.assignees) }
                }
                BoardField("Labels") { TKMultiSelect(placeholder: "Any label", options: data.board.docs("labels").map { ($0.id, $0.string("name")) }, selection: $model.filters.labels) }
                BoardField("Priority") {
                    TKMultiSelect(placeholder: "Any priority", options: [TKPriority.none, .low, .medium, .high, .urgent].map { ($0.rawValue, $0.label) }, selection: $model.filters.priority)
                }
                BoardField("Due date") { TKSelect(options: BoardFilters.dueOptions, selection: $model.filters.due) }
                BoardField("Completion") { TKSelect(options: BoardFilters.doneOptions, selection: $model.filters.done) }
                HStack(spacing: 8) {
                    TKButton("Save filter", icon: "star", size: .sm) {
                        if model.filters.isEmpty && model.filters.q.trimmingCharacters(in: .whitespaces).isEmpty { toasts.push(Toast(title: "Pick at least one filter first")); return }
                        filtering = false
                        let d = BoardDialog.saveFilter(data.board.id, model.filters)
                        // The panel has to be gone before a sheet can open.
                        Task { try? await Task.sleep(for: .milliseconds(450)); model.dialog = d }
                    }
                    TKButton("Clear all", icon: "x", variant: .subtle, size: .sm) { model.filters = BoardFilters(q: model.filters.q) }
                }
            }
            .padding(12)
        }
    }

    private func peopleLabel(_ on: [Doc]) -> some View {
        HStack(spacing: 8) {
            if on.isEmpty { TKIcon("user", size: 14).foregroundStyle(TK.textTertiary); Text("Anyone") } else {
                TKAvatarGroup(people: on.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 3, size: .sm)
                Text(on.count == 1 ? on[0].string("name").split(separator: " ").first.map(String.init) ?? "" : "\(on.count) assignees")
            }
        }
        .tkFont(.label).foregroundStyle(TK.textSecondary).padding(.leading, on.isEmpty ? 10 : 4).padding(.trailing, 10).frame(minHeight: 32)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on.isEmpty ? TK.borderDefault : TK.borderSubtle, style: StrokeStyle(lineWidth: 1, dash: on.isEmpty ? [3, 3] : [])))
        .contentShape(.rect)
    }

    /// The filters that are on, each with its ×.
    private var active: some View {
        FlowRow(spacing: 8) {
            ForEach(model.filters.active(board: data.board, users: data.state.users), id: \.label) { f in
                Button { model.filters = f.without } label: {
                    HStack(spacing: 4) { Text(f.label).lineLimit(1); TKIcon("x", size: 12) }
                        .tkFont(.control(12)).foregroundStyle(TKTint.peach.fg).padding(.horizontal, 8).frame(minHeight: 22)
                        .background(TKTint.peach.bg, in: .rect(cornerRadius: 4)).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop(36).accessibilityLabel(Text("Remove filter " + f.label))
            }
            TKButton("Clear all", variant: .subtle, size: .sm) { model.filters = BoardFilters(q: model.filters.q) }
        }
    }
}
