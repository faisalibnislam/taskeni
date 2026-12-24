import SwiftUI
import TaskeniKit

/// The Boards tab: every board in one sortable table, and the people × boards grid.
struct TeamBoardsTab: View {
    let index: TeamIndex

    var body: some View {
        TeamBoardsTable(index: index).padding(.bottom, 16)
        TeamBoardGrid(index: index)
    }
}

struct TeamBoardsTable: View {
    let index: TeamIndex
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @State private var sort: (key: String, asc: Bool) = ("health", false)
    @State private var width: CGFloat = 0

    static func order(_ key: String) -> (TeamIndex.BoardHealth, TeamIndex.BoardHealth) -> Double {
        switch key {
        case "name": { $0.name.teamCompare($1.name) }
        case "open": { Double($1.open - $0.open) }
        case "overdue": { Double($1.overdue.count - $0.overdue.count) }
        case "done": { Double($1.doneRecent.count - $0.doneRecent.count) }
        case "blocked": { Double($1.blocked - $0.blocked) }
        case "review": { Double($1.review - $0.review) }
        case "unassigned": { Double($1.unassigned - $0.unassigned) }
        default: { Double($0.status.rank != $1.status.rank ? $0.status.rank - $1.status.rank : $1.overdue.count - $0.overdue.count) }
        }
    }

    var body: some View {
        // Like the web, a second tap turns the arrow but keeps the column's own order.
        let rows = index.health.teamSorted(Self.order(sort.key))
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("All boards")
            // The whole table scrolls sideways, to the card's edges.
            ScrollView(.horizontal) {
                TKDataTable(columns: columns, rows: rows, sort: sort, onSort: { key in sort = (key, sort.key == key ? !sort.asc : false) },
                            onOpen: { router.go(.board($0.id, view: nil)) })
                    .frame(width: max(width, columns.reduce(0) { $0 + $1.width })).padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .padding(.horizontal, -20)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
        .teamCard()
    }

    private var columns: [TKDataTable<TeamIndex.BoardHealth>.Column] {
        [
            .init("name", "Board", width: 212, sortable: true) { r in
                HStack(spacing: 8) { TKBoardIcon(board: r.board, size: .xs); Text(r.name).tkLine(.control(13)).lineLimit(1) }
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
            },
            .init("health", "Health", width: 134, sortable: true) { r in TeamPill(r.status).accessibilityLabel(Text(r.status.label + ": " + r.why.joined(separator: ", "))) },
            .init("open", "Open", width: 88, alignment: .trailing, sortable: true) { num($0.open) },
            .init("overdue", "Overdue", width: 104, alignment: .trailing, sortable: true) { num($0.overdue.count, danger: true) },
            .init("done", "Done, 14 days", width: 134, alignment: .trailing, sortable: true) { num($0.doneRecent.count) },
            .init("blocked", "Blocked", width: 104, alignment: .trailing, sortable: true) { num($0.blocked) },
            .init("review", "In review", width: 110, alignment: .trailing, sortable: true) { num($0.review) },
            .init("unassigned", "No one", width: 98, alignment: .trailing, sortable: true) { num($0.unassigned) },
            .init("pin", "", width: 60, alignment: .trailing) { r in
                TeamPinButton(on: engine.teamWatch.boards.contains(r.id), name: r.name) { engine.toggleTeamWatch(board: r.id) }
            },
        ]
    }

    private func num(_ n: Int, danger: Bool = false) -> some View {
        Text("\(n)").monospacedDigit().foregroundStyle(n == 0 ? TK.textTertiary : danger ? TK.textDanger : TK.textPrimary)
    }
}

/// Open tasks per person per board: darker cells hold more, a red corner means overdue work. The
/// names stay put while the boards scroll sideways.
struct TeamBoardGrid: View {
    let index: TeamIndex
    @Environment(Router.self) private var router
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var open: TeamTaskList?
    @State private var offset = CGPoint.zero
    @State private var size = CGSize.zero
    @ScaledMetric private var scale: CGFloat = 1

    private let cell: CGFloat = 46, names: CGFloat = 190, gap: CGFloat = 3, head: CGFloat = 117.5
    private var rowH: CGFloat { max(30, 30 * scale) }

    var body: some View {
        let g = index.grid
        let words = query.teamWords
        let rows = g.rows.filter { r in let n = r.person.name.lowercased(); return words.allSatisfy { n.contains($0) } }.teamSorted { Double($1.open - $0.open) }
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("People × boards", note: "Open tasks", info: "Red corners have overdue work.") {
                TKSearchField(placeholder: "Search \(g.rows.count) people", text: $query).teamFlex(basis: 240)
            }
            if g.boards.isEmpty {
                TeamEmpty("No open work on these boards.")
            } else {
                ScrollView([.horizontal, .vertical]) { table(g, rows) }
                    .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
                    .scrollIndicators(.hidden)
                    .frame(height: min(520, size.height == 0 ? 520 : size.height))
                    .onScrollGeometryChange(for: CGPoint.self) { CGPoint(x: max(0, $0.contentOffset.x), y: max(0, $0.contentOffset.y)) } action: { offset = $1 }
                    .overlay(alignment: .top) { if offset.y > 0.5 { Rectangle().fill(TK.borderSubtle).frame(height: 1) } }
                    .padding(.horizontal, -20)
            }
        }
        .teamCard()
        .teamTasks($open)
    }

    private func table(_ g: (boards: [Doc], rows: [TeamIndex.GridRow], max: Int), _ rows: [TeamIndex.GridRow]) -> some View {
        VStack(alignment: .leading, spacing: gap) {
            HStack(alignment: .bottom, spacing: gap) {
                TK.surfaceDefault.frame(width: names, height: head).offset(x: offset.x).zIndex(2)
                ForEach(g.boards, id: \.id) { b in
                    Button { router.go(.board(b.id, view: nil)) } label: {
                        Text(b.string("name")).tkLine(.meta).foregroundStyle(TK.textSecondary).lineLimit(1)
                            .frame(width: 104, alignment: .leading)
                            .rotationEffect(.degrees(-90)).frame(width: cell, height: 104)
                            .padding(.bottom, 13.5).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel(Text(b.string("name")))
                }
                TeamMeta("Open").padding(.horizontal, 8).padding(.bottom, 8).frame(width: 48, alignment: .leading)
            }
            .background(TK.surfaceDefault).offset(y: offset.y).zIndex(1)
            ForEach(rows) { r in
                HStack(spacing: gap) {
                    Button { router.go(.person(r.id)) } label: {
                        HStack(spacing: 8) {
                            TKAvatar(r.person, size: .xs)
                            Text(r.person.name).tkLine(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                        }
                        .padding(.trailing, 8).frame(width: names, height: rowH, alignment: .leading).background(TK.surfaceDefault).contentShape(.rect)
                    }
                    .buttonStyle(.plain).offset(x: offset.x).zIndex(1)
                    ForEach(g.boards, id: \.id) { b in box(r, b, r.cells[b.id], g.max) }
                    Text("\(r.open)").tkLine(.labelSm).monospacedDigit().foregroundStyle(TK.textPrimary).padding(.horizontal, 8).frame(width: 48, alignment: .trailing)
                }
            }
        }
        .padding(gap).padding(.horizontal, 20).padding(.bottom, 12)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }

    @ViewBuilder private func box(_ r: TeamIndex.GridRow, _ b: Doc, _ c: (tasks: [TeamTask], overdue: Int)?, _ most: Int) -> some View {
        if let c {
            let n = c.tasks.count
            let mix = Double(TeamMath.round(18 + Double(n) / Double(most) * 62))
            Button { open = TeamTaskList("\(r.person.first) on \(b.string("name"))", c.tasks) } label: {
                Text("\(n)").tkLine(.labelSm).monospacedDigit().foregroundStyle(mix > 55 ? Color(hex: 0x1B1A14) : TK.textPrimary)
                    .frame(width: cell, height: rowH)
                    .background(TeamInk.data[1].mix(with: TK.surfacePage, by: 1 - mix / 100, in: .device))
                    .overlay(alignment: .topTrailing) {
                        if c.overdue > 0 { Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 9, y: 0)); p.addLine(to: CGPoint(x: 9, y: 9)); p.closeSubpath() }.fill(TK.stateDanger).frame(width: 9, height: 9) }
                    }
                    .clipShape(.rect(cornerRadius: 6)).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(r.person.name), \(b.string("name")): \(n) open" + (c.overdue > 0 ? ", \(c.overdue) overdue" : "")))
        } else {
            RoundedRectangle(cornerRadius: 6).fill(TK.surfacePage).frame(width: cell, height: rowH).accessibilityHidden(true)
        }
    }
}
