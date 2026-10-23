import Charts
import SwiftUI

extension TeamAnalytics.Health {
    var color: Color {
        switch self {
        case .risk: return Theme.danger
        case .attention: return Theme.warning
        case .good: return Theme.success
        }
    }
}

/// A coloured status chip (dark-enough text on a soft tint of the same colour: AA in both themes).
struct ToneChip: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.geist(.caption).weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: Capsule())
    }
}

// MARK: - Every board at a glance

struct BoardsGlanceCard: View {
    let a: TeamAnalytics
    let show: (String, [AData.Task]) -> Void
    let openBoard: (String) -> Void
    @State private var showAll = false
    @State private var sort: Sort = .needsHelp

    enum Sort: String, CaseIterable, Identifiable {
        case needsHelp = "Needs help first", mostOpen = "Most open", name = "Name"
        var id: String { rawValue }
    }

    var body: some View {
        let w = a.week
        let rows = sorted(a.boardRows())
        let scale = max(1, rows.flatMap { $0.spark.map { max($0.done, $0.open) } }.max() ?? 1)
        AnalyticsCard("Every board at a glance", subtitle: "This week \(AClock.short(w.from)) – \(AClock.short(w.to)) · lines show the last 14 days") {
            if rows.count > 1 {
                Menu {
                    Picker("Sort", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue).tag($0) } }
                } label: { Label("Sort", systemImage: "arrow.up.arrow.down").labelStyle(.iconOnly) }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .accessibilityLabel("Sort boards")
            }
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                CountTile(label: "Done", value: w.done.count, tone: Theme.success) { show("Done this week", w.done) }
                CountTile(label: "Missed this week", value: w.slipped.count, tone: Theme.danger, hint: "Due this week and not done in time") { show("Missed this week", w.slipped) }
                CountTile(label: "Started", value: w.started.count, tone: Theme.info) { show("Started this week", w.started) }
                CountTile(label: "New", value: w.created.count, tone: Theme.ink3) { show("New this week", w.created) }
            }
            if rows.isEmpty {
                Text("No boards yet. Create one and its tasks show up here.")
                    .font(.geist(.subheadline)).foregroundStyle(Theme.ink2)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array((showAll ? rows : Array(rows.prefix(12))).enumerated()), id: \.element.id) { i, row in
                        if i > 0 { Divider().overlay(Theme.line) }
                        BoardGlanceRow(row: row, scale: scale) { openBoard(row.board.id) }
                    }
                }
                if rows.count > 12 {
                    Button(showAll ? "Show fewer" : "View all \(rows.count) boards") { withAnimation(.snappy) { showAll.toggle() } }
                        .font(.geist(.subheadline).weight(.medium))
                        .foregroundStyle(Theme.ink)
                }
                SparkLegend()
            }
        }
    }

    private func sorted(_ rows: [TeamAnalytics.BoardRow]) -> [TeamAnalytics.BoardRow] {
        switch sort {
        case .needsHelp: return rows.sorted { ($0.health, $0.score, $0.board.name) < ($1.health, $1.score, $1.board.name) }
        case .mostOpen: return rows.sorted { ($1.open, $0.board.name) < ($0.open, $1.board.name) }
        case .name: return rows.sorted { $0.board.name.localizedCaseInsensitiveCompare($1.board.name) == .orderedAscending }
        }
    }
}

private struct BoardGlanceRow: View {
    let row: TeamAnalytics.BoardRow
    let scale: Int
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: open) {
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                HStack(spacing: 10) {
                    BoardTile(id: row.board.id, icon: row.board.icon, colorHex: row.board.color, size: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(row.board.name).font(.geist(.subheadline).weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                            ToneChip(text: row.open == 0 && row.total > 0 ? "All done" : row.health.label, color: row.health.color)
                        }
                        Text(row.why.joined(separator: " · ")).font(.geist(.caption)).foregroundStyle(Theme.ink2).lineLimit(2)
                        HStack(spacing: 8) {
                            if row.doneWeek > 0 { Text("\(row.doneWeek) done this week").foregroundStyle(Theme.success) }
                            if row.missedWeek > 0 { Text("\(row.missedWeek) missed").foregroundStyle(Theme.danger) }
                            Text("\(row.total) · \(row.pct)% done").foregroundStyle(Theme.ink3)
                        }
                        .font(.geist(.caption).weight(.medium))
                    }
                }
                Spacer(minLength: 0)
                Sparklines(points: row.spark, scale: scale)
                    .frame(width: 120, height: 36)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.board.name), \(row.open == 0 && row.total > 0 ? "All done" : row.health.label)")
        .accessibilityValue("\(row.why.joined(separator: ", ")). \(row.total) tasks, \(row.pct) percent done. Last 14 days: \(row.spark.last?.open ?? 0) open, \(row.spark.last?.overdue ?? 0) overdue.")
        .accessibilityHint("Opens the board")
    }
}

/// Done / open / overdue over 14 days, on one scale shared by every board.
struct Sparklines: View {
    let points: [(done: Int, open: Int, overdue: Int)]
    let scale: Int

    var body: some View {
        Chart {
            ForEach(points.indices, id: \.self) { i in
                LineMark(x: .value("Day", i), y: .value("Count", points[i].done), series: .value("Series", "Done"))
                    .foregroundStyle(Theme.success)
                LineMark(x: .value("Day", i), y: .value("Count", points[i].open), series: .value("Series", "Open"))
                    .foregroundStyle(Theme.info)
                LineMark(x: .value("Day", i), y: .value("Count", points[i].overdue), series: .value("Series", "Overdue"))
                    .foregroundStyle(Theme.danger)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: 0...scale)
        .chartLegend(.hidden)
        .accessibilityHidden(true)
    }
}

private struct SparkLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            item("Done", Theme.success)
            item("Open", Theme.info)
            item("Overdue", Theme.danger)
        }
        .font(.geist(.caption))
        .foregroundStyle(Theme.ink2)
        .accessibilityHidden(true)
    }

    private func item(_ s: String, _ c: Color) -> some View {
        HStack(spacing: 5) { Capsule().fill(c).frame(width: 14, height: 3); Text(s) }
    }
}

// MARK: - Team overview

struct TeamOverviewCard: View {
    let a: TeamAnalytics
    let show: (String, [AData.Task]) -> Void

    var body: some View {
        let o = a.overview
        AnalyticsCard("Team overview", subtitle: "\(a.boards.count) \(a.boards.count == 1 ? "board" : "boards") · \(o.people) \(o.people == 1 ? "person" : "people") · as of \(AClock.short(a.today))") {
            BigNumber(value: "\(o.total)", caption: "tasks · \(o.pct)% done")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                tile("When open work is due", value: o.open, caption: "open tasks", rows: [
                    ("Overdue", o.overdue, Theme.danger), ("Due in 7 days", o.soon, Theme.warning),
                    ("Due later", o.later, Theme.info), ("No due date", o.noDate, Theme.ink3),
                ], total: o.open)
                tile("How urgent it is", value: o.urgent.count + o.high.count, caption: "urgent or high", rows: [
                    ("Urgent", o.urgent, Theme.priority("urgent")), ("High", o.high, Theme.priority("high")),
                    ("Medium", o.medium, Theme.priority("medium")), ("Low or none", o.low, Theme.priority("none")),
                ], total: o.open)
            }
        }
    }

    private func tile(_ title: String, value: Int, caption: String, rows: [(String, [AData.Task], Color)], total: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.geist(.subheadline).weight(.semibold)).foregroundStyle(Theme.ink)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(value)").font(.geist(.title).weight(.light)).foregroundStyle(Theme.ink).monospacedDigit()
                Text(caption).font(.geist(.footnote)).foregroundStyle(Theme.ink2)
            }
            .accessibilityElement(children: .combine)
            StackedBar(parts: rows.map { ($0.1.count, $0.2) })
            ForEach(rows, id: \.0) { r in
                ShareRow(label: r.0, count: r.1.count, total: total, tone: r.2) { show(r.0, r.1) }
            }
        }
        .padding(14)
        .background(Theme.muted.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
