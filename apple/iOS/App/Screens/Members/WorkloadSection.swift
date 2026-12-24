import SwiftUI
import TaskeniKit

/// Members › Workload (features/people/Workload.jsx): people as rows, weeks as columns. Tapping a cell
/// lists its tasks; a task dragged onto someone else (or moved from its menu) is reassigned.
struct WorkloadSection: View {
    struct Picked: Equatable { let person: String, column: Int, label: String }

    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var picked: Picked?
    @State private var over: String?
    @State private var available: CGFloat = 0

    var body: some View {
        let s = engine.state
        let people = (s.workspace?.strings("memberIds") ?? []).filter { s.users[$0].map { !$0.bool("deleted") } ?? false }
        let table = WorkloadTable(tasks: T.visibleTasks(s, s.userId).sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }, people: people, today: T.todayISO())
        let total = max(760, available), cell = columnWidths(headings(table), total - 180)
        VStack(alignment: .leading, spacing: 0) {
            Text("WORKLOAD").tkFont(.section).foregroundStyle(TK.textPrimary).accessibilityLabel(Text("Workload")).accessibilityAddTraits(.isHeader)
            Text("Open tasks by due week, with estimated hours. Open a cell, then drag a task onto someone else to reassign it.")
                .tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.bottom, 16)
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    header(table, cell)
                    ForEach(table.rows) { row($0, table, s, cell) }
                }
                .frame(width: total, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
            if let picked, let r = table.rows.first(where: { $0.id == picked.person }) {
                let c = cells(r)[picked.column]
                if !c.tasks.isEmpty { list(picked, c.tasks, s, people) }
            }
        }
        .padding(21).frame(maxWidth: .infinity, alignment: .leading) // 20, and the web card's border
        .tkCard(shadow: .xs)
    }

    private func cells(_ r: WorkloadTable.Row) -> [WorkloadTable.Cell] { [r.overdue] + r.weeks + [r.later, r.noDate] }

    private func labels(_ t: WorkloadTable) -> [String] {
        ["overdue"] + t.weeks.enumerated().map { $0 == 0 ? "this week" : "week of " + T.fmtShort($1) } + ["later", "no due date"]
    }

    private func header(_ t: WorkloadTable, _ w: [CGFloat]) -> some View {
        HStack(alignment: .center, spacing: 0) {
            Text("Person").padding(.horizontal, 8).frame(width: 180, alignment: .leading)
            ForEach(Array(headings(t).enumerated()), id: \.offset) { i, h in
                Text(h).fixedSize(horizontal: false, vertical: true).padding(4).frame(width: w[i], alignment: .leading)
            }
        }
        .tkFont(TKType.labelSm.with(weight: .semibold)).foregroundStyle(TK.textTertiary)
        .accessibilityHidden(true)
    }

    private func headings(_ t: WorkloadTable) -> [String] {
        ["Overdue"] + t.weeks.enumerated().map { $0 == 0 ? "This week" : "Wk of " + T.fmtShort($1) } + ["Later", "No date", "Open"]
    }

    /// The browser's table layout: each column between its longest word and its whole heading.
    private func columnWidths(_ names: [String], _ space: CGFloat) -> [CGFloat] {
        let font = UIFont(name: "Geist-SemiBold", size: 11.5) ?? .systemFont(ofSize: 11.5, weight: .semibold)
        let wide = { (t: String) in (t as NSString).size(withAttributes: [.font: font]).width + 8 }
        let most = names.map(wide), least = names.map { $0.split(separator: " ").map { wide(String($0)) }.max() ?? 8 }
        let sumMost = most.reduce(0, +), sumLeast = least.reduce(0, +)
        if space >= sumMost { return most.map { $0 * space / sumMost } }
        let f = max(0, (space - sumLeast) / max(1, sumMost - sumLeast))
        return zip(least, most).map { $0 + ($1 - $0) * f }
    }

    private func row(_ r: WorkloadTable.Row, _ t: WorkloadTable, _ s: AppState, _ w: [CGFloat]) -> some View {
        let u = s.users[r.id] ?? [:]
        let names = labels(t)
        return HStack(spacing: 0) {
            HStack(spacing: 8) {
                TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .sm)
                Text(u.string("name") + (r.id == s.userId ? " (you)" : "")).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).lineLimit(2)
            }
            .padding(.horizontal, 8).padding(.vertical, 4).frame(width: 180, alignment: .leading)
            ForEach(Array(cells(r).enumerated()), id: \.offset) { i, c in cell(c, Picked(person: r.id, column: i, label: names[i])).frame(width: w[i]).frame(maxHeight: .infinity, alignment: .top) }
            Text("\(r.open)").tkFont(TKType.control(13)).foregroundStyle(TK.textPrimary).padding(.horizontal, 8).frame(width: w[names.count], alignment: .leading)
                .accessibilityLabel(Text("\(r.open) open task\(r.open == 1 ? "" : "s")"))
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay { if over == r.id { RoundedRectangle(cornerRadius: 4).strokeBorder(TK.accent, style: StrokeStyle(lineWidth: 2, dash: [5, 4])).padding(2) } }
        .contentShape(.rect)
        .dropDestination(for: WorkloadChip.self) { items, _ in
            guard let x = items.first, x.from != r.id else { return false }
            engine.reassign(x.task, from: x.from, to: r.id, toasts: toasts)
            picked = nil
            return true
        } isTargeted: { on in if on { over = r.id } else if over == r.id { over = nil } }
    }

    private func cell(_ c: WorkloadTable.Cell, _ p: Picked) -> some View {
        let heavy = WorkloadTable.heavy(c), n = c.tasks.count
        return Button { picked = picked == p ? nil : p } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(n == 0 ? "—" : "\(n)").tkFont(n == 0 ? .meta : TKType.control(13)).foregroundStyle(n == 0 ? TK.textDisabled : TK.textPrimary)
                if c.minutes > 0 { Text(WorkloadTable.hours(c.minutes)).tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 9).padding(.vertical, 7).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(n == 0 ? .clear : heavy ? TK.surfaceWarningSubtle : TK.surfaceSubtle, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(picked == p ? TK.accent : heavy ? TK.stateWarning : TK.borderSubtle, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(n == 0).padding(4)
        .accessibilityLabel(Text("\(n) task\(n == 1 ? "" : "s"), \(p.label)" + (c.minutes > 0 ? ", " + WorkloadTable.hours(c.minutes) : "")))
    }

    private func list(_ p: Picked, _ tasks: [Doc], _ s: AppState, _ people: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text((s.users[p.person]?.string("name") ?? "") + " · " + p.label).tkFont(.label).foregroundStyle(TK.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                TKIconButton("x", label: "Close", size: .sm) { picked = nil }
            }
            FlowRow(spacing: 8) {
                ForEach(tasks, id: \.id) { t in
                    let minutes = t.num("estimate") ?? 0
                    Button { router.open(path: "/b/\(t.string("boardId"))/t/\(t.id)") } label: {
                        HStack(spacing: 8) {
                            TKIcon("grip-vertical", size: 12).foregroundStyle(TK.textTertiary)
                            Text(t.string("key") + " " + t.string("title")).foregroundStyle(TK.textPrimary).lineLimit(1)
                            if minutes > 0 { Text(WorkloadTable.hours(minutes)).foregroundStyle(TK.textTertiary).fixedSize() }
                        }
                        .tkFont(.labelSm)
                        .padding(.horizontal, 12).frame(minHeight: 32)
                        .background(TK.surfaceDefault, in: .capsule)
                        .overlay(Capsule().strokeBorder(TK.borderSubtle, lineWidth: 1))
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain).tkHitSlop()
                    .draggable(WorkloadChip(task: t.id, from: p.person))
                    .contextMenu {
                        Menu("Move to…", systemImage: "arrow.right") {
                            ForEach(people.filter { $0 != p.person }, id: \.self) { id in
                                Button(s.users[id]?.string("name") ?? "") { engine.reassign(t.id, from: p.person, to: id, toasts: toasts) }
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .padding(.top, 16)
    }
}

/// A task being dragged from one person's row.
struct WorkloadChip: Codable, Transferable {
    let task: String, from: String
    static var transferRepresentation: some TransferRepresentation { CodableRepresentation(contentType: .json) }
}
