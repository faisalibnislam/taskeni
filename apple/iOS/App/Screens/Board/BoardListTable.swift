import SwiftUI
import TaskeniKit

/// The List view: a card of rows per list (ScrBoard.jsx `viewList`). In "List order", holding the grip
/// lifts a row to move it.
struct BoardListView: View {
    let data: BoardData
    let actions: BoardActions

    var body: some View {
        let m = actions.model
        VStack(alignment: .leading, spacing: 24) {
            ForEach(data.columns) { c in
                let rows = m.sort == .manual ? c.cards : data.sorted(c.cards, by: m.sort), zone = BoardDrops.Zone.list(c.id, lane: nil)
                let _ = m.drops.note(zone, rows.map(\.id))
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Text(c.name).tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                        Text("\(rows.count)").tkFont(.labelSm).foregroundStyle(TK.textTertiary)
                        if let s = c.sum { BoardSumLabel(total: s) }
                    }
                    VStack(spacing: 0) {
                        if rows.isEmpty {
                            Text(c.emptyText).tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(rows, id: \.id) { row($0, c, m) }
                    }
                    .clipShape(.rect(cornerRadius: 7))
                    .padding(1) // inside the card's border
                    .tkCard(radius: 7, shadow: .xs, border: m.drag?.list == c.id && m.drag?.isTask == true ? TK.accent : TK.borderSubtle)
                }
                .boardZone(zone, m.drops)
            }
        }
    }

    @ViewBuilder private func row(_ t: Doc, _ c: BoardData.Column, _ m: BoardModel) -> some View {
        let id = t.id
        if m.drag?.isTask == true, m.drag?.id == id {
            Text(t.string("title")).tkFont(.bodySm).foregroundStyle(TK.textTertiary).opacity(0.5).lineLimit(1)
                .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).background(TK.surfaceMuted)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { m.drops.slot = $0 }
                .onDisappear { m.drops.slot = nil }
        } else {
            BoardRowView(card: BoardCard(t, data), selected: m.selection.contains(id), onToggle: { actions.toggle(id) }, onVote: { actions.engine.toggleVote(id) }, onOpen: { actions.open(id) })
                .taskContextMenu(t, selects: true)
                .overlay(alignment: .leading) {
                    if m.sort == .manual { Color.clear.frame(width: 34).contentShape(.rect).boardDraggable(id, m.drops, id: id, list: c.id).accessibilityHidden(true) }
                }
        }
    }
}

/// The Table view (`tableVM`, DS.DataTable): done, key, title and the task's fields, sortable, with a
/// totals row; at least 900 wide, scrolling sideways on phones.
struct BoardTableView: View {
    let data: BoardData
    let actions: BoardActions
    @State private var available: CGFloat = 0

    private struct Column: Identifiable {
        let id: String
        let label: String
        let width: CGFloat
        var trailing = false
        var sort: BoardSort?
        var alignment: Alignment { trailing ? .trailing : .leading }
    }

    private func columns(_ fields: [Doc]) -> [Column] {
        var rest: [Column] = [.init(id: "list", label: "List", width: 130), .init(id: "assignees", label: "Assignees", width: 150),
                              .init(id: "priority", label: "Priority", width: 100, sort: .priority), .init(id: "due", label: "Due", width: 110, sort: .due),
                              .init(id: "tracked", label: "Tracked", width: 100, trailing: true)]
        if data.board.bool("votes") { rest.append(.init(id: "votes", label: "Votes", width: 84, trailing: true, sort: .votes)) }
        for f in fields { rest.append(.init(id: "cf_" + f.id, label: f.string("name"), width: 130, trailing: ["number", "formula"].contains(f.string("type")))) }
        let used = 48 + 96 + rest.reduce(0) { $0 + $1.width }
        return [.init(id: "done", label: "", width: 48), .init(id: "key", label: "Key", width: 96),
                .init(id: "title", label: "Title", width: max(166, available - used), sort: .title)] + rest
    }

    var body: some View {
        let m = actions.model, fields = data.board.docs("fields"), cols = columns(fields)
        let rows = ordered(m.sort), total = cols.reduce(0) { $0 + $1.width }
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) { ForEach(cols) { header($0, m) } }.padding(.bottom, 1) // a row's border adds to its height
                    .background(TK.surfaceSubtle).overlay(alignment: .bottom) { line }
                if rows.isEmpty {
                    Text("No tasks match. Clear the filters or add a task.").tkFont(.bodySm).foregroundStyle(TK.textTertiary)
                        .padding(.horizontal, 16).padding(.vertical, 28).frame(width: available > 0 ? min(available, total) : total)
                }
                LazyVStack(spacing: 0) {
                    ForEach(rows, id: \.id) { t in row(t, cols, fields, m).padding(.bottom, t.id == rows.last?.id ? 0 : 1).overlay(alignment: .bottom) { if t.id != rows.last?.id { line } } }
                }
                if !rows.isEmpty { footer(rows, cols, fields) }
            }
            .frame(width: total, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
        .clipShape(.rect(cornerRadius: 7))
        .padding(1) // inside the card's border
        .tkCard(radius: 7, shadow: .xs)
    }

    /// "List order": the lists in order, each in its own.
    private func ordered(_ sort: BoardSort) -> [Doc] {
        if sort != .manual { return data.sorted(data.shown, by: sort) }
        let order = Dictionary(data.board.strings("listOrder").enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return data.shown.sorted {
            let a = order[$0.string("listId")] ?? -1, b = order[$1.string("listId")] ?? -1
            return a == b ? Engine.byOrder(data.state, $0, $1) : a < b
        }
    }

    private var line: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1) }

    private func header(_ c: Column, _ m: BoardModel) -> some View {
        let on = c.sort != nil && m.sort == c.sort
        return Button { if let s = c.sort { m.sort = s } } label: {
            HStack(spacing: 4) {
                Text(c.label).lineLimit(1)
                if c.sort != nil { TKIcon(on ? "chevron-up" : "chevron-down", size: 13).foregroundStyle(on ? TK.textPrimary : Color(light: 0x98A19B, dark: 0x5E6662)) }
            }
            .tkFont(.label).foregroundStyle(TK.textTertiary)
            .padding(.horizontal, 16).padding(.vertical, 12).frame(width: c.width, alignment: c.alignment).contentShape(.rect)
        }
        .buttonStyle(.plain).allowsHitTesting(c.sort != nil)
        .accessibilityHidden(c.label.isEmpty).accessibilityValue(Text(on ? "Sorted" : ""))
    }

    private func row(_ t: Doc, _ cols: [Column], _ fields: [Doc], _ m: BoardModel) -> some View {
        let id = t.id, formulas = BoardFormula.compute(t.doc("custom"), fields)
        return HStack(spacing: 0) {
            ForEach(cols) { c in
                cell(c.id, t, fields, formulas)
                    .tkFont(.bodySm)
                    .padding(.horizontal, 16).padding(.vertical, 12).frame(width: c.width, alignment: c.alignment)
            }
        }
        .foregroundStyle(TK.textPrimary)
        .background(m.selection.contains(id) ? TK.surfaceAccentSubtle : .clear)
        .contentShape(.rect)
        .onTapGesture { actions.open(id) }
        .taskContextMenu(t, selects: true)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open " + t.string("title"))) { actions.open(id) }
    }

    @ViewBuilder private func cell(_ column: String, _ t: Doc, _ fields: [Doc], _ formulas: [String: Double]) -> some View {
        let s = data.state, done = t.bool("done"), due = t.string("dueDate"), priority = TKPriority(t.str("priority"))
        switch column {
        case "done": TKCheckbox(checked: done, size: 16, label: (done ? "Reopen " : "Mark complete ") + t.string("title")) { actions.toggle(t.id) }
        case "key": Text(t.string("key")).tkFont(.control(12, .regular)).foregroundStyle(TK.textTertiary).lineLimit(1).minimumScaleFactor(0.6)
        case "title": Text(t.string("title")).strikethrough(done).foregroundStyle(done ? TK.textTertiary : TK.textPrimary).fixedSize(horizontal: false, vertical: true)
        case "list": Text(s.lists[t.string("listId")]?.string("name") ?? "")
        case "assignees":
            let people = t.strings("assigneeIds").compactMap { s.users[$0]?.string("name").split(separator: " ").first.map(String.init) }
            Text(people.isEmpty ? "—" : people.joined(separator: ", "))
        case "priority": Text(priority == .none ? "—" : priority.label)
        case "due": Text(due.isEmpty ? "—" : T.fmtShort(due)).foregroundStyle(!due.isEmpty && due < data.today && !done ? TK.textDanger : TK.textPrimary)
        case "tracked":
            let estimate = t.num("estimate") ?? 0
            Text(Self.minutes(BoardNumbers.logged(t)) + (estimate > 0 ? " / " + Self.minutes(estimate) : "")).monospacedDigit()
        case "votes": if let v = BoardCard(t, data).vote { BoardVoteButton(vote: v) { actions.engine.toggleVote(t.id) } }
        default: if let f = fields.first(where: { "cf_" + $0.id == column }) { Text(Self.value(f, t, formulas)) }
        }
    }

    static func minutes(_ m: Double) -> String { m > 0 ? BoardNumbers.minutes(m) : "—" }

    static func value(_ f: Doc, _ t: Doc, _ formulas: [String: Double]) -> String {
        if f.str("type") == "formula" { return formulas[f.id].map { BoardNumbers.number($0) } ?? "—" }
        guard let v = t.doc("custom")[f.id], v != .null, v != .string("") else { return "—" }
        if f.str("type") == "checkbox" { return v.bool == true ? "Yes" : "No" }
        return v.double.map { BoardNumbers.number($0) } ?? BoardNumbers.plain(v)
    }

    /// Totals of the rows shown: time, and every number or formula column (`tableFooter`).
    private func footer(_ rows: [Doc], _ cols: [Column], _ fields: [Doc]) -> some View {
        let op = data.board.doc("listTotals").string("op", "sum")
        let val = { (source: String) in BoardNumbers.format(BoardNumbers.aggregate(rows, source, op, fields).value, source) }
        let text = { (c: Column) -> String in
            switch c.id {
            case "title": op == "avg" ? "Average" : "Total"
            case "tracked": val("logged") + (rows.contains { ($0.num("estimate") ?? 0) > 0 } ? " / " + val("estimate") : "")
            case let id where id.hasPrefix("cf_") && c.trailing: val("field:" + id.dropFirst(3))
            default: ""
            }
        }
        return HStack(spacing: 0) {
            ForEach(cols) { c in
                Text(text(c)).tkFont(.label).foregroundStyle(TK.textSecondary).monospacedDigit().lineLimit(1)
                    .padding(.horizontal, 16).padding(.vertical, 12).frame(width: c.width, alignment: c.alignment)
            }
        }
        .background(TK.surfaceSubtle).overlay(alignment: .top) { line }
        .accessibilityElement(children: .combine)
    }
}
