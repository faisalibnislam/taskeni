import Charts
import SwiftUI

/// Week labels for 8 rolling weeks: the end date of each, "Now" for the last.
@MainActor private func weekLabels(_ a: TeamAnalytics) -> [String] {
    a.weekWindows.enumerated().map { i, w in i == 7 ? "Now" : AClock.short(a.clock.dayOf(w.hi)) }
}

private func rateColor(_ r: Int) -> Color { r >= 80 ? Theme.success : (r >= 60 ? Theme.warning : Theme.danger) }

/// A sub-panel inside a card.
private struct Panel<Content: View>: View {
    let title: String
    var help: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.geist(.subheadline).weight(.semibold)).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            content()
            if let help { Text(help).font(.geist(.caption)).foregroundStyle(Theme.ink3) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.muted.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private let panelColumns = [GridItem(.adaptive(minimum: 280), spacing: 12, alignment: .top)]

// MARK: - Team insights

struct TeamInsightsCard: View {
    let a: TeamAnalytics
    let show: (String, [AData.Task]) -> Void
    @State private var byPeople = false

    var body: some View {
        AnalyticsCard("Team insights", subtitle: "Pace, stalled work and reliability · as of \(AClock.short(a.today))") {
            LazyVGrid(columns: panelColumns, spacing: 12) {
                velocity
                aging
                onTime
            }
        }
    }

    private var velocity: some View {
        let v = a.velocity
        let labels = weekLabels(a)
        let diff = Double(v.thisWeek) - v.average
        let compare = abs(diff) < 0.5 ? "level with" : "\(Self.fmt(abs(diff))) \(diff > 0 ? "above" : "below")"
        return Panel(title: "Velocity") {
            BigNumber(value: "\(v.thisWeek)", caption: "this week · \(compare) the 8-week average")
            Chart {
                ForEach(v.weeks.indices, id: \.self) { i in
                    BarMark(x: .value("Week", labels[i]), y: .value("Done", v.weeks[i]))
                        .foregroundStyle(i == 7 ? Theme.yellow : Theme.info)
                        .cornerRadius(3)
                        .accessibilityLabel(i == 7 ? "This week" : "Week to \(labels[i])")
                        .accessibilityValue("\(v.weeks[i]) done")
                }
            }
            .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.geist(.caption2)) } }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.geist(.caption2)) } }
            .frame(height: 130)
            .accessibilityLabel("Tasks done per week, last 8 weeks")
            VStack(alignment: .leading, spacing: 4) {
                Text("Median \(TeamAnalytics.daysText(v.medianDays)) from created to done")
                Text("Backlog \(v.backlog > 0 ? "+" : "")\(v.backlog) in 14 days (\(v.created14) created, \(v.done14) done)")
            }
            .font(.geist(.footnote)).foregroundStyle(Theme.ink2)
        }
    }

    private var aging: some View {
        let g = a.aging
        return Panel(title: "Aging & stuck") {
            BigNumber(value: TeamAnalytics.daysText(g.medianAge), caption: "median age of open work")
            Button { show("Stuck 7+ days", a.stuckTasks) } label: {
                Text(g.stuckCount > 0 ? "\(g.stuckCount) stuck 7+ days" : "Nothing stuck")
                    .font(.geist(.footnote).weight(.semibold))
                    .foregroundStyle(g.stuckCount > 0 ? Theme.warning : Theme.success)
            }
            .buttonStyle(.plain)
            .disabled(g.stuckCount == 0)
            ForEach(g.rows, id: \.task.id) { r in
                Button { show(r.task.title, [r.task]) } label: {
                    HStack {
                        Text(r.task.title).font(.geist(.footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        Text(g.stuckCount > 0 ? "idle \(TeamAnalytics.daysText(r.idle))" : TeamAnalytics.daysText(r.age))
                            .font(.geist(.caption)).foregroundStyle(Theme.ink2).monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var onTime: some View {
        let o = a.onTimeRate
        let groups = byPeople ? o.byPerson : o.byBoard
        return Panel(title: "On-time rate") {
            if let r = o.rate {
                let change = o.previous.map { r - $0 }
                BigNumber(value: "\(r)%", caption: change.map { $0 == 0 ? "same as the 30 days before" : "\($0 > 0 ? "up" : "down") \(abs($0)) pts on the 30 days before" } ?? "of \(o.count) finished in 30 days",
                          tone: rateColor(r))
                Picker("Group by", selection: $byPeople) {
                    Text("Boards").tag(false)
                    Text("People").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                ForEach(groups.prefix(6), id: \.id) { g in
                    HStack {
                        Text(g.name).font(.geist(.footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        Text("\(g.rate)%").font(.geist(.footnote).weight(.semibold)).foregroundStyle(rateColor(g.rate)).monospacedDigit()
                        Text("of \(g.count)").font(.geist(.caption)).foregroundStyle(Theme.ink3)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("Shows up once tasks with due dates get done.").font(.geist(.footnote)).foregroundStyle(Theme.ink2)
            }
        }
    }

    static func fmt(_ d: Double) -> String {
        var s = String(format: "%.1f", d)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return s
    }
}

// MARK: - Productivity deep dive

struct ProductivityCard: View {
    let a: TeamAnalytics
    let show: (String, [AData.Task]) -> Void

    private static let palette: [Color] = [Theme.info, Theme.success, Theme.yellow, Theme.warning, Color(platform: PlatformColor(hex: 0x8A7BB8)), Theme.ink3]

    var body: some View {
        AnalyticsCard("Productivity deep dive", subtitle: "Who is delivering, where work waits, and how clean it ships · open anyone in By person for their scorecard") {
            LazyVGrid(columns: panelColumns, spacing: 12) {
                throughput
                stages
                quality
            }
        }
    }

    private var throughput: some View {
        let t = a.throughputByPerson
        let labels = weekLabels(a)
        let names = t.series.map(\.name)
        return Panel(title: "Throughput by person") {
            if t.series.isEmpty {
                Text("Nothing completed by assigned people in 8 weeks.").font(.geist(.footnote)).foregroundStyle(Theme.ink2)
            } else {
                Chart {
                    ForEach(t.series, id: \.id) { s in
                        ForEach(0..<8, id: \.self) { i in
                            BarMark(x: .value("Week", labels[i]), y: .value("Done", s.weeks[i]))
                                .foregroundStyle(by: .value("Person", s.name))
                                .accessibilityLabel("\(s.name), \(i == 7 ? "this week" : "week to \(labels[i])")")
                                .accessibilityValue("\(s.weeks[i]) done")
                        }
                    }
                }
                .chartForegroundStyleScale(domain: names, range: names.indices.map { Self.palette[min($0, Self.palette.count - 1)] })
                .chartLegend(.hidden)
                .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.geist(.caption2)) } }
                .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.geist(.caption2)) } }
                .frame(height: 140)
                ForEach(Array(t.series.enumerated()), id: \.element.id) { i, s in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(Self.palette[min(i, Self.palette.count - 1)]).frame(width: 10, height: 10)
                        Text(s.name).font(.geist(.footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        Text("\(s.total)").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var stages: some View {
        let all = a.stages
        let worst = all.first { !$0.backlog }
        let top = Array(all.prefix(5))
        let maxAvg = max(1, top.map(\.avg).max() ?? 1)
        return Panel(title: "Where work waits", help: "Time since each open task entered its current list, grouped by list name across boards.") {
            if let worst {
                Text(worst.avg >= 5 ? "Slowest: \(worst.name), \(TeamAnalytics.daysText(worst.avg)) on average" : "Flowing")
                    .font(.geist(.footnote).weight(.semibold))
                    .foregroundStyle(worst.avg >= 5 ? Theme.warning : Theme.success)
            } else {
                Text("Flowing").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.success)
            }
            ForEach(top) { s in
                Button { show(s.name, s.tasks) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(s.backlog ? "\(s.name) (not started)" : s.name).font(.geist(.footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer()
                            Text("\(TeamAnalytics.daysText(s.avg)) · \(s.count)").font(.geist(.caption)).foregroundStyle(Theme.ink2).monospacedDigit()
                        }
                        GeometryReader { geo in
                            Capsule().fill(s.backlog ? Theme.ink3 : (s.avg >= 5 ? Theme.warning : Theme.info))
                                .frame(width: max(4, geo.size.width * s.avg / maxAvg))
                        }
                        .frame(height: 6)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(s.backlog ? "\(s.name), not started" : s.name)
                .accessibilityValue("\(TeamAnalytics.daysText(s.avg)) on average, \(s.count) open")
            }
        }
    }

    private var quality: some View {
        let q = a.quality
        return Panel(title: "Quality & slippage", help: "Last 30 days.") {
            ShareRow(label: "Reopened", count: q.reopened.count, total: a.tasks.count, tone: Theme.danger) { show("Reopened", q.reopened) }
            ShareRow(label: "Due date changed", count: q.dueChanged.count, total: a.tasks.count, tone: Theme.warning) { show("Due date changed", q.dueChanged) }
            ShareRow(label: "Urgent & high, open 7+ days", count: q.urgentStale.count, total: a.tasks.count, tone: Theme.priority("urgent")) { show("Urgent & high, open 7+ days", q.urgentStale) }
            Divider().overlay(Theme.line)
            HStack {
                Text("Priority respected?").font(.geist(.subheadline)).foregroundStyle(Theme.ink)
                Spacer()
                Text(q.respected).font(.geist(.subheadline).weight(.semibold))
                    .foregroundStyle(q.respected == "Yes, faster" ? Theme.success : (q.respected == "No, slower" ? Theme.danger : Theme.ink2))
            }
            .accessibilityElement(children: .combine)
            if q.fastMedian != nil || q.otherMedian != nil {
                Text("Urgent & high: \(TeamAnalytics.daysText(q.fastMedian)) · others: \(TeamAnalytics.daysText(q.otherMedian))")
                    .font(.geist(.caption)).foregroundStyle(Theme.ink2)
            }
        }
    }
}

// MARK: - Team signals

struct TeamSignalsCard: View {
    let a: TeamAnalytics
    let show: (String, [AData.Task]) -> Void
    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    var body: some View {
        AnalyticsCard("Team signals", subtitle: "Juggling, waiting replies, growing boards and when work lands") {
            LazyVGrid(columns: panelColumns, spacing: 12) {
                wip
                mentions
                growth
                weekday
            }
        }
    }

    private var wip: some View {
        let rows = a.wip
        let median = TeamAnalytics.median(rows.map { Double($0.tasks.count) })
        return Panel(title: "Work in progress", help: "Open tasks past each board's first list. 6 or more is a lot to juggle.") {
            BigNumber(value: median.map { TeamProductivityFormat.count($0) } ?? "0", caption: "median per person")
            ForEach(rows.prefix(5), id: \.id) { r in
                Button { show("\(r.name): in progress", r.tasks) } label: {
                    HStack {
                        Text(r.name).font(.geist(.footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                        if r.tasks.count >= 6 { ToneChip(text: "Juggling", color: Theme.warning) }
                        Spacer()
                        Text("\(r.tasks.count)").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink).monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var mentions: some View {
        let rows = a.unansweredMentions
        return Panel(title: "Unanswered mentions", help: "@mentions in comments older than 2 days with no reply from that person on the task.") {
            if rows.isEmpty {
                Text("Everyone has answered their mentions.").font(.geist(.footnote)).foregroundStyle(Theme.success)
            }
            ForEach(rows.prefix(5), id: \.id) { r in
                Button { show("Waiting on \(r.name)", r.mentions.map(\.task)) } label: {
                    HStack {
                        Text(r.name).font(.geist(.footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        if let oldest = r.mentions.first {
                            Text("oldest \(TeamAnalytics.daysText((Date().timeIntervalSince1970 * 1000 - oldest.at) / TeamAnalytics.day))")
                                .font(.geist(.caption)).foregroundStyle(Theme.ink2)
                        }
                        Text("\(r.mentions.count)").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.warning).monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var growth: some View {
        let rows = a.scopeGrowth
        return Panel(title: "Scope growth", help: "Tasks created and done on each board in the last 14 days.") {
            if rows.isEmpty { Text("Nothing created or done in 14 days.").font(.geist(.footnote)).foregroundStyle(Theme.ink2) }
            ForEach(rows.prefix(5)) { g in
                HStack(spacing: 8) {
                    BoardTile(id: g.board.id, icon: g.board.icon, colorHex: g.board.color, size: 20)
                    Text(g.board.name).font(.geist(.footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                    if g.net >= 5 { ToneChip(text: "Growing", color: Theme.warning) }
                    Spacer()
                    Text("+\(g.created) / −\(g.done)").font(.geist(.caption)).foregroundStyle(Theme.ink2).monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(g.board.name): \(g.created) created, \(g.done) done\(g.net >= 5 ? ", growing" : "")")
            }
        }
    }

    private var weekday: some View {
        let days = a.byWeekday
        let total = days.reduce(0, +)
        let busiest = days.indices.max { days[$0] < days[$1] }
        let weekend = total == 0 ? 0 : Int((Double(days[5] + days[6]) / Double(total) * 100).rounded())
        return Panel(title: "When work gets done", help: "Completions by weekday over the last 8 weeks.") {
            if total == 0 {
                Text("Nothing completed in 8 weeks.").font(.geist(.footnote)).foregroundStyle(Theme.ink2)
            } else {
                if let b = busiest { Text("Busiest on \(Self.full(b)) · \(weekend)% at weekends").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink) }
                Chart {
                    ForEach(0..<7, id: \.self) { i in
                        BarMark(x: .value("Day", Self.weekdays[i]), y: .value("Done", days[i]))
                            .foregroundStyle(i == busiest ? Theme.yellow : Theme.info)
                            .cornerRadius(3)
                            .accessibilityLabel(Self.full(i))
                            .accessibilityValue("\(days[i]) done")
                    }
                }
                .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.geist(.caption2)) } }
                .chartYAxis(.hidden)
                .frame(height: 110)
            }
        }
    }

    private static func full(_ i: Int) -> String { ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][i] }
}

enum TeamProductivityFormat {
    static func count(_ d: Double) -> String { TeamInsightsCard.fmt(d) }
}

// MARK: - By person

struct PeopleLoadCard: View {
    let a: TeamAnalytics
    let show: (String, [AData.Task]) -> Void
    let openScorecard: (AccountStore.Profile) -> Void
    @State private var sort: Sort = .overdue
    @State private var query = ""
    @State private var showAll = false

    enum Sort: String, CaseIterable, Identifiable {
        case overdue = "Most overdue", open = "Most open", done = "Most done", name = "Name"
        var id: String { rawValue }
    }

    var body: some View {
        let l = a.load
        let rows = sorted(l.rows).filter { query.isEmpty || $0.person.name.localizedCaseInsensitiveContains(query) }
        let maxBar = max(1, l.rows.map { $0.open.count + $0.done.count }.max() ?? 1)
        AnalyticsCard("By person", subtitle: "Who has the most overdue and open work") {
            Menu {
                Picker("Sort", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue).tag($0) } }
            } label: { Label("Sort", systemImage: "arrow.up.arrow.down").labelStyle(.iconOnly) }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .accessibilityLabel("Sort people")
        } content: {
            if l.rows.count > 5 {
                TextField("Find a person", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Find a person")
            }
            if !l.unassigned.isEmpty {
                Button { show("No one assigned", l.unassigned) } label: {
                    Label("\(l.unassigned.count) open \(l.unassigned.count == 1 ? "task has" : "tasks have") no one assigned", systemImage: "person.crop.circle.badge.questionmark")
                        .font(.geist(.footnote).weight(.medium))
                        .foregroundStyle(Theme.warning)
                }
                .buttonStyle(.plain)
            }
            VStack(spacing: 0) {
                ForEach(Array((showAll || !query.isEmpty ? rows : Array(rows.prefix(5))).enumerated()), id: \.element.id) { i, r in
                    if i > 0 { Divider().overlay(Theme.line) }
                    row(r, maxBar: maxBar)
                }
            }
            if rows.count > 5 && query.isEmpty {
                Button(showAll ? "Show fewer" : "View all \(rows.count) people") { withAnimation(.snappy) { showAll.toggle() } }
                    .font(.geist(.subheadline).weight(.medium)).foregroundStyle(Theme.ink)
            }
            HStack(spacing: 14) {
                legend("Overdue", Theme.danger); legend("On track", Theme.info); legend("Done", Theme.success)
            }
            .font(.geist(.caption)).foregroundStyle(Theme.ink2).accessibilityHidden(true)
        }
    }

    private func legend(_ s: String, _ c: Color) -> some View {
        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 10, height: 10); Text(s) }
    }

    private func row(_ r: TeamAnalytics.Load, maxBar: Int) -> some View {
        let can = TeamAnalyticsView.canSeeScorecard(r.person.id)
        return Button {
            if can { openScorecard(r.person) } else { show(r.person.name, r.open) }
        } label: {
            HStack(spacing: 10) {
                Avatar(name: r.person.name, color: r.person.color ?? "gray", image: r.person.avatar, size: 30)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(r.person.name).font(.geist(.subheadline).weight(.medium)).foregroundStyle(Theme.ink).lineLimit(1)
                        if let tag = r.tag { ToneChip(text: tag, color: tag == "High load" ? Theme.danger : Theme.success) }
                    }
                    GeometryReader { geo in
                        let w = geo.size.width * CGFloat(r.open.count + r.done.count) / CGFloat(maxBar)
                        StackedBar(parts: [(r.overdue.count, Theme.danger), (r.open.count - r.overdue.count, Theme.info), (r.done.count, Theme.success)])
                            .frame(width: max(10, w))
                    }
                    .frame(height: 10)
                    Text("\(r.open.count) open · \(r.overdue.count) overdue · \(r.done.count) done")
                        .font(.geist(.caption)).foregroundStyle(Theme.ink2).monospacedDigit()
                }
                if can { Image(systemName: "chevron.right").font(.geist(.caption).weight(.semibold)).foregroundStyle(Theme.ink3) }
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(r.person.name + (r.tag.map { ", \($0)" } ?? ""))
        .accessibilityValue("\(r.open.count) open, \(r.overdue.count) overdue, \(r.done.count) done")
        .accessibilityHint(can ? "Opens their scorecard" : "Shows their open tasks")
    }

    private func sorted(_ rows: [TeamAnalytics.Load]) -> [TeamAnalytics.Load] {
        switch sort {
        case .overdue: return rows.sorted { ($1.overdue.count, $1.open.count, $0.person.name) < ($0.overdue.count, $0.open.count, $1.person.name) }
        case .open: return rows.sorted { ($1.open.count, $0.person.name) < ($0.open.count, $1.person.name) }
        case .done: return rows.sorted { ($1.done.count, $0.person.name) < ($0.done.count, $1.person.name) }
        case .name: return rows.sorted { $0.person.name.localizedCaseInsensitiveCompare($1.person.name) == .orderedAscending }
        }
    }
}
