import Charts
import SwiftUI
import TaskeniKit

/// Team analytics: every board at a glance, the team overview, insights (velocity, aging, on
/// time), the productivity deep dive, team signals and per-person load with scorecards.
struct AnalyticsView: View {
    private var model: AnalyticsModel { .shared }

    var body: some View {
        TeamPage {
            AnalyticsCards()
        }
        .navigationTitle("Analytics")
        .refreshable { await model.load(force: true) }
        .workspaceRootToolbar(.analytics)
    }
}

/// The cards, with loading and error states. Also shown under Team › Insights.
struct AnalyticsCards: View {
    /// Team › Insights already has its own board filter (the same scope).
    var showsScope = true
    @State private var taskSet: AnalyticsTaskSet?
    @State private var scorecard: TeamAnalytics.Load?
    private var model: AnalyticsModel { .shared }

    var body: some View {
        // One container, so the sheets below are attached once. On a Group inside the page's
        // LazyVStack every card got its own copy, and a recycled card closed an open sheet.
        VStack(alignment: .leading, spacing: 16) {
            if let d = model.derived {
                if showsScope { AnalyticsScopeBar() }
                AnalyticsBoardsCard(d: d, show: show)
                AnalyticsOverviewCard(d: d, show: show)
                AnalyticsInsightsCard(d: d, show: show)
                AnalyticsProductivityCard(d: d, show: show)
                AnalyticsSignalsCard(d: d, show: show)
                AnalyticsPeopleCard(d: d, show: show) { scorecard = $0 }
            } else if let error = model.store.error {
                EmptyState(String(localized: "Couldn't Load Team Analytics"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await model.load(force: true) } }.buttonStyle(.bordered)
                }
                .frame(minHeight: 300)
            } else {
                ProgressView("Working out the numbers…").frame(maxWidth: .infinity, minHeight: 300)
            }
        }
        .task(id: AccountStore.shared.wsId) { await model.load() }
        .sheet(item: $taskSet) { AnalyticsTaskListSheet(set: $0, today: model.derived?.a.today ?? AppState.shared.today) }
        .sheet(item: Binding(get: { scorecard.map(AnalyticsScorecardItem.init) }, set: { scorecard = $0?.load })) { item in
            if let d = model.derived { AnalyticsScorecardSheet(d: d, load: item.load) }
        }
    }

    private func show(_ title: String, _ tasks: [AData.Task]) {
        taskSet = AnalyticsTaskSet(title: title, tasks: tasks)
    }
}

private struct AnalyticsScorecardItem: Identifiable {
    let load: TeamAnalytics.Load
    var id: String { load.id }
}

/// "Team analytics for All boards" with the boards button.
struct AnalyticsScopeBar: View {
    @State private var open = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { parts; Spacer() }
            VStack(alignment: .leading, spacing: 8) { parts }
        }
        .sheet(isPresented: $open) { Self.sheet }
    }

    @ViewBuilder private var parts: some View {
        Text("Covering").font(.subheadline).foregroundStyle(Palette.secondary)
        Button { open = true } label: {
            Label(Self.label, lucide: "layout-grid").font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("Boards: \(Self.label)")
        .accessibilityHint("Choose which boards the analytics cover")
        .accessibilityIdentifier("analytics.boards")
    }

    @MainActor static var label: String {
        let names = Dictionary(AnalyticsModel.shared.store.visibleBoards.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return TeamBoardsSheet.label(AnalyticsModel.shared.scope, names: names)
    }

    @MainActor static var sheet: some View {
        let model = AnalyticsModel.shared
        let items = model.store.visibleBoards.map { TeamBoardsSheet.Item(id: $0.id, name: $0.name, icon: $0.icon, color: $0.color) }
        return TeamBoardsSheet(boards: items, selected: model.scope) { model.scope = $0 }
    }
}

// MARK: - Building blocks

/// A card with a title and a subtitle.
struct AnalyticsCard<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content

    init(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title, note: subtitle)
            content
        }
        .card()
    }
}

/// A sub-panel in a card, on the raised well.
struct AnalyticsPanel<Content: View>: View {
    let title: String
    var help: String? = nil
    @ViewBuilder var content: Content

    init(_ title: String, help: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.help = help
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            content
            if let help { Text(help).font(.footnote).foregroundStyle(Palette.secondary) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Palette.raised, in: ConcentricRectangle())
    }
}

/// Panels in a card: side by side when there's room.
struct AnalyticsPanels<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 600 : 280), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
            content
        }
    }
}

struct AnalyticsBigNumber: View {
    let value: String
    let caption: String
    var tone: Color = Palette.ink
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.bigNumber(.largeTitle)).foregroundStyle(tone).monospacedDigit()
            Text(caption).font(.footnote).foregroundStyle(Palette.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A row that opens the tasks behind a number: label, count, chevron.
struct AnalyticsCountRow: View {
    let label: String
    let count: Int
    var tone: Color = Palette.ink
    var dot: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Text(label).font(.subheadline).foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                Text("\(count)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(tone)
                Image(lucide: "chevron-right", size: 12).foregroundStyle(Palette.tertiary)
            }
        }
        .buttonStyle(.teamRow)
        .disabled(count == 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(count)")
        .accessibilityAddTraits(.isButton)
    }
}

/// Week labels for 8 rolling weeks: each week's end date, "Now" for the last.
@MainActor func analyticsWeekLabels(_ a: TeamAnalytics) -> [String] {
    a.weekWindows.enumerated().map { i, w in i == 7 ? String(localized: "Now") : AClock.short(a.clock.dayOf(w.hi)) }
}

func analyticsRateColor(_ r: Int) -> Color { r >= 80 ? Palette.success : (r >= 60 ? Palette.warning : Palette.danger) }

// MARK: - Every board at a glance

private struct AnalyticsBoardsCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void
    @AppStorage("analytics.boardSort") private var sort = "health"
    @State private var all = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let rows = d.boardRows.sorted { a, b in
            switch sort {
            case "open": return a.open > b.open
            case "name": return a.board.name.localizedCaseInsensitiveCompare(b.board.name) == .orderedAscending
            default: return (a.health.rawValue, a.score, a.board.name) < (b.health.rawValue, b.score, b.board.name)
            }
        }
        let w = d.week
        AnalyticsCard(String(localized: "Every Board at a Glance"), subtitle: String(localized: "This week \(AClock.short(w.from)) – \(AClock.short(w.to)) · lines show the last 14 days")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 320 : 140), spacing: 10)], spacing: 10) {
                tile(String(localized: "Done"), w.done, String(localized: "Done this week"))
                tile(String(localized: "Missed"), w.slipped, String(localized: "Missed this week"), tone: w.slipped.isEmpty ? Palette.ink : Palette.danger)
                tile(String(localized: "Started"), w.started, String(localized: "Started this week"))
                tile(String(localized: "New"), w.created, String(localized: "New this week"))
            }
            if rows.count > 1 {
                CardMenuPicker("Sort", selection: $sort.motion(), choices: [
                    ("health", String(localized: "Needs Help First")), ("open", String(localized: "Most Open")), ("name", String(localized: "Name")),
                ])
            }
            if rows.isEmpty { TeamEmptyLine("No boards yet. Create one and its tasks show up here.") }
            VStack(spacing: 0) {
                ForEach(all ? rows : Array(rows.prefix(12))) { r in
                    TeamDivider()
                    AnalyticsBoardRow(row: r)
                }
            }
            if rows.count > 12 {
                TeamMoreButton(all ? String(localized: "Show Fewer") : String(localized: "View All \(rows.count) Boards")) { all.toggle() }
            }
            AnalyticsSparkLegend()
        }
    }

    private func tile(_ label: String, _ tasks: [AData.Task], _ title: String, tone: Color = Palette.ink) -> some View {
        Button { show(title, tasks) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(tasks.count)").font(.bigNumber(.title)).monospacedDigit().foregroundStyle(tone)
                Text(label).font(.footnote).foregroundStyle(Palette.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Palette.raised, in: ConcentricRectangle())
            .contentShape(ConcentricRectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(tasks.count)")
        .accessibilityAddTraits(.isButton)
    }
}

private struct AnalyticsBoardRow: View {
    let row: TeamAnalytics.BoardRow
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        let stacked = type.isAccessibilitySize || hSize == .compact
        let status = row.open == 0 && row.total > 0 ? "done" : (row.health == .risk ? "risk" : row.health == .attention ? "attention" : "good")
        Button { AppState.shared.router.openBoard(row.board.id) } label: {
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            layout {
                HStack(alignment: .top, spacing: 12) {
                    BoardTile(id: row.board.id, icon: row.board.icon, color: row.board.color, size: 32)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(row.board.name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                            TeamHealthTag(status: status)
                        }
                        Text(MetaLine.join(row.why)).font(.footnote).foregroundStyle(Palette.secondary)
                        Text(MetaLine.join([String(localized: "\(row.doneWeek) done this week"), String(localized: "\(row.missedWeek) missed"),
                                            String(localized: "\(row.total) tasks, \(row.pct)% done")]))
                            .font(.footnote).foregroundStyle(Palette.secondary).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
                AnalyticsSparklines(spark: row.spark).frame(width: stacked ? nil : 140, height: stacked ? 32 : 40)
                    .padding(.leading, stacked ? 44 : 0)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.teamRow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.board.name), \(TeamHealth.look(status).label)")
        .accessibilityValue(row.why.joined(separator: ", "))
        .accessibilityHint("Opens the board")
        .accessibilityAddTraits(.isButton)
    }
}

/// 14 days of done, open and overdue on one scale.
struct AnalyticsSparklines: View {
    let spark: [(done: Int, open: Int, overdue: Int)]
    var body: some View {
        Chart {
            ForEach(Array(spark.enumerated()), id: \.offset) { i, s in
                LineMark(x: .value("Day", i), y: .value("Count", s.done), series: .value("Series", "Done"))
                    .foregroundStyle(Palette.success)
                LineMark(x: .value("Day", i), y: .value("Count", s.open), series: .value("Series", "Open"))
                    .foregroundStyle(Palette.info)
                LineMark(x: .value("Day", i), y: .value("Count", s.overdue), series: .value("Series", "Overdue"))
                    .foregroundStyle(Palette.danger)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .accessibilityHidden(true)
    }
}

private struct AnalyticsSparkLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            item("Done", Palette.success)
            item("Open", Palette.info)
            item("Overdue", Palette.danger)
        }
        .font(.caption)
        .foregroundStyle(Palette.secondary)
        .accessibilityHidden(true)
    }
    private func item(_ t: LocalizedStringKey, _ c: Color) -> some View {
        HStack(spacing: 4) { Capsule().fill(c).frame(width: 12, height: 3); Text(t) }
    }
}

// MARK: - Team overview

private struct AnalyticsOverviewCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void

    var body: some View {
        let o = d.overview
        AnalyticsCard(String(localized: "Team Overview"), subtitle: String(localized: "\(d.a.boards.count) boards · \(o.people) people · as of \(AClock.short(d.a.today))")) {
            AnalyticsBigNumber(value: "\(o.total)", caption: String(localized: "tasks · \(o.pct)% done"))
            AnalyticsPanels {
                AnalyticsPanel(String(localized: "When Open Work Is Due")) {
                    AnalyticsStackedBar(parts: [(o.overdue.count, Palette.danger), (o.soon.count, Palette.series[3]), (o.later.count, Palette.series[1]), (o.noDate.count, Palette.tertiary.opacity(0.4))])
                    AnalyticsCountRow(label: String(localized: "Overdue"), count: o.overdue.count, tone: Palette.danger, dot: Palette.danger) { show(String(localized: "Overdue"), o.overdue) }
                    AnalyticsCountRow(label: String(localized: "Due in 7 days"), count: o.soon.count, dot: Palette.series[3]) { show(String(localized: "Due in 7 Days"), o.soon) }
                    AnalyticsCountRow(label: String(localized: "Due later"), count: o.later.count, dot: Palette.series[1]) { show(String(localized: "Due Later"), o.later) }
                    AnalyticsCountRow(label: String(localized: "No due date"), count: o.noDate.count, dot: Palette.tertiary.opacity(0.4)) { show(String(localized: "No Due Date"), o.noDate) }
                }
                AnalyticsPanel(String(localized: "How Urgent It Is"), help: String(localized: "\(o.urgent.count + o.high.count) urgent or high")) {
                    AnalyticsStackedBar(parts: [(o.urgent.count, Palette.priority("urgent").dot), (o.high.count, Palette.priority("high").dot), (o.medium.count, Palette.priority("medium").dot), (o.low.count, Palette.tertiary.opacity(0.4))])
                    AnalyticsCountRow(label: String(localized: "Urgent"), count: o.urgent.count, dot: Palette.priority("urgent").dot) { show(String(localized: "Urgent"), o.urgent) }
                    AnalyticsCountRow(label: String(localized: "High"), count: o.high.count, dot: Palette.priority("high").dot) { show(String(localized: "High Priority"), o.high) }
                    AnalyticsCountRow(label: String(localized: "Medium"), count: o.medium.count, dot: Palette.priority("medium").dot) { show(String(localized: "Medium Priority"), o.medium) }
                    AnalyticsCountRow(label: String(localized: "Low or none"), count: o.low.count, dot: Palette.tertiary.opacity(0.4)) { show(String(localized: "Low or No Priority"), o.low) }
                }
            }
        }
    }
}

/// Shares of a whole as one bar.
struct AnalyticsStackedBar: View {
    let parts: [(Int, Color)]
    var body: some View {
        let total = max(1, parts.reduce(0) { $0 + $1.0 })
        GeometryReader { g in
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    if p.0 > 0 { p.1.frame(width: max(4, (g.size.width - CGFloat(parts.count) * 2) * CGFloat(p.0) / CGFloat(total))) }
                }
                Spacer(minLength: 0)
            }
            .clipShape(Capsule())
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

// MARK: - Team insights

private struct AnalyticsInsightsCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void
    @State private var byPeople = false

    var body: some View {
        AnalyticsCard(String(localized: "Team Insights"), subtitle: String(localized: "Pace, stalled work and reliability · as of \(AClock.short(d.a.today))")) {
            AnalyticsPanels {
                velocity
                aging
                onTime
            }
        }
    }

    private var velocity: some View {
        let v = d.velocity
        let labels = analyticsWeekLabels(d.a)
        let diff = Double(v.thisWeek) - v.average
        let compare = abs(diff) < 0.5 ? String(localized: "level with") : String(localized: "\(Self.fmt(abs(diff))) \(diff > 0 ? String(localized: "above") : String(localized: "below"))")
        return AnalyticsPanel(String(localized: "Velocity")) {
            AnalyticsBigNumber(value: "\(v.thisWeek)", caption: String(localized: "this week · \(compare) the 8-week average"))
            AnalyticsWeekBars(values: v.weeks, labels: labels, name: String(localized: "done"))
            VStack(alignment: .leading, spacing: 4) {
                Text("Median \(TeamAnalytics.daysText(v.medianDays)) from created to done")
                Text("Backlog \(v.backlog > 0 ? "+" : "")\(v.backlog) in 14 days (\(v.created14) created, \(v.done14) done)")
            }
            .font(.footnote).foregroundStyle(Palette.secondary)
        }
    }

    private var aging: some View {
        let g = d.aging
        return AnalyticsPanel(String(localized: "Aging and Stuck")) {
            AnalyticsBigNumber(value: TeamAnalytics.daysText(g.medianAge), caption: String(localized: "median age of open work"))
            Button { show(String(localized: "Stuck 7+ Days"), d.stuck) } label: {
                Label(g.stuckCount > 0 ? String(localized: "\(g.stuckCount) Stuck 7+ Days") : String(localized: "Nothing Stuck"), lucide: "clock")
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.bordered)
            .tint(g.stuckCount > 0 ? Palette.warning : Palette.secondary)
            .disabled(g.stuckCount == 0)
            VStack(spacing: 0) {
                ForEach(g.rows, id: \.task.id) { r in
                    Button { show(r.task.title, [r.task]) } label: {
                        HStack {
                            Text(r.task.title).font(.footnote).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Text(r.idle >= 7 ? String(localized: "idle \(TeamAnalytics.daysText(r.idle))") : TeamAnalytics.daysText(r.age))
                                .font(.footnote).monospacedDigit().foregroundStyle(r.idle >= 7 ? Palette.warning : Palette.secondary)
                        }
                    }
                    .buttonStyle(.teamRow)
                }
            }
        }
    }

    private var onTime: some View {
        let o = d.onTime
        let groups = Array((byPeople ? o.byPerson : o.byBoard).prefix(6))
        return AnalyticsPanel(String(localized: "On-Time Rate"), help: String(localized: "Tasks with a due date finished in the last 30 days.")) {
            if let r = o.rate {
                let delta = o.previous.map { r - $0 }
                AnalyticsBigNumber(value: "\(r)%", caption: delta.map { $0 == 0 ? String(localized: "same as the 30 days before") : String(localized: "\($0 > 0 ? "+" : "")\($0) points vs the 30 days before") } ?? String(localized: "\(o.count) finished with a due date"), tone: analyticsRateColor(r))
                CardSegmentedPicker("Group by", selection: $byPeople.motion()) {
                    Text("Boards").tag(false)
                    Text("People").tag(true)
                }
                ForEach(groups, id: \.id) { g in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(g.name).font(.footnote).foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(g.rate)%").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(analyticsRateColor(g.rate))
                        }
                        TeamBar(fraction: Double(g.rate) / 100, color: analyticsRateColor(g.rate), height: 6)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("Shows up once tasks with due dates get done.").font(.subheadline).foregroundStyle(Palette.secondary)
            }
        }
    }

    static func fmt(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(format: "%.1f", x) }
}

/// One segment of a hand-stacked bar chart: series `series`, week `week`, from `start` to `end`.
struct AnalyticsSegment: Identifiable {
    let series: Int
    let week: Int
    let start: Int
    let end: Int
    var id: String { "\(series)-\(week)" }
}

/// Stacks each week's values in series order, skipping zeros.
func analyticsStack(_ values: [[Int]]) -> [AnalyticsSegment] {
    var out: [AnalyticsSegment] = []
    var tops: [Int: Int] = [:]
    for (s, weeks) in values.enumerated() {
        for (w, v) in weeks.enumerated() where v > 0 {
            let start = tops[w, default: 0]
            out.append(AnalyticsSegment(series: s, week: w, start: start, end: start + v))
            tops[w] = start + v
        }
    }
    return out
}

/// 8 weekly bars, "Now" highlighted.
struct AnalyticsWeekBars: View {
    let values: [Int]
    let labels: [String]
    let name: String

    var body: some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                BarMark(x: .value("Week", labels.indices.contains(i) ? labels[i] : "\(i)"), y: .value("Count", v))
                    .foregroundStyle(i == values.count - 1 ? Palette.highlight : Palette.data[1])
                    .cornerRadius(3)
                    .accessibilityLabel(i == values.count - 1 ? String(localized: "This week") : String(localized: "Week to \(labels.indices.contains(i) ? labels[i] : "")"))
                    .accessibilityValue("\(v) \(name)")
            }
        }
        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption2) } }
        .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.caption2) } }
        .frame(height: 130)
    }
}

// MARK: - Productivity

private struct AnalyticsProductivityCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void

    var body: some View {
        AnalyticsCard(String(localized: "Productivity Deep Dive"), subtitle: String(localized: "Who finishes, where work waits, and how it slips")) {
            AnalyticsPanels {
                throughput
                stages
                quality
            }
        }
    }

    private var throughput: some View {
        let series = d.throughput.series
        let labels = analyticsWeekLabels(d.a)
        // The stronger series colours, stacked by hand so each segment above the first gets a
        // 1.5pt line of the panel's colour under it: neighbouring people stay apart without
        // relying on their colours alone.
        let colors = Palette.series
        let names = series.map { $0.id == "_rest" ? String(localized: "Everyone else") : TeamFormat.first($0.name) }
        let segments = analyticsStack(series.map(\.weeks))
        return AnalyticsPanel(String(localized: "Throughput by Person"), help: String(localized: "Tasks completed per week, last 8 weeks.")) {
            if series.isEmpty {
                Text("Nothing completed by assigned people in 8 weeks.").font(.subheadline).foregroundStyle(Palette.secondary)
            } else {
                Chart {
                    ForEach(segments) { seg in
                        let s = series[seg.series]
                        BarMark(x: .value("Week", labels[seg.week]), yStart: .value("Done", seg.start), yEnd: .value("Done", seg.end), width: .ratio(0.7))
                            .foregroundStyle(by: .value("Person", names[seg.series]))
                            .accessibilityLabel(String(localized: "\(s.id == "_rest" ? String(localized: "Everyone else") : s.name), week to \(labels[seg.week])"))
                            .accessibilityValue(String(localized: "\(seg.end - seg.start) done"))
                        if seg.start > 0 {
                            RectangleMark(x: .value("Week", labels[seg.week]), y: .value("Done", seg.start), width: .ratio(0.7), height: .fixed(1.5))
                                .foregroundStyle(Palette.raised)
                                .accessibilityHidden(true)
                        }
                    }
                }
                // In the legend's order, so each person keeps the colour beside their name.
                .chartForegroundStyleScale(domain: names, range: colors)
                .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption2) } }
                .chartLegend(.hidden)
                .frame(height: 140)
                ForEach(Array(series.enumerated()), id: \.element.id) { i, s in
                    HStack(spacing: 8) {
                        Circle().fill(colors[i % colors.count]).frame(width: 8, height: 8)
                        Text(s.id == "_rest" ? String(localized: "Everyone else") : s.name).font(.footnote).foregroundStyle(Palette.ink)
                        Spacer()
                        Text("\(s.total)").font(.footnote.weight(.semibold)).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var stages: some View {
        let st = Array(d.stages.prefix(5))
        let slow = st.filter { !$0.backlog }.max { $0.avg < $1.avg }
        let peak = max(1, st.map(\.avg).max() ?? 1)
        return AnalyticsPanel(String(localized: "Where Work Waits"), help: String(localized: "Average days since entering the current list.")) {
            if let slow, slow.avg >= 5 {
                Text("Slowest: \(slow.name), \(TeamAnalytics.daysText(slow.avg)) on average").font(.subheadline.weight(.medium)).foregroundStyle(Palette.warning)
            } else {
                Text("Flowing").font(.subheadline.weight(.medium)).foregroundStyle(Palette.success)
            }
            ForEach(st) { s in
                Button { show(s.name, s.tasks) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(s.backlog ? String(localized: "\(s.name) (not started)") : s.name).font(.footnote).foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(TeamAnalytics.daysText(s.avg)) · \(s.count)").font(.footnote).monospacedDigit().foregroundStyle(Palette.secondary)
                        }
                        TeamBar(fraction: s.avg / peak, color: s.avg >= 5 && !s.backlog ? Palette.data[3] : Palette.data[1], height: 6)
                    }
                }
                .buttonStyle(.teamRow)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var quality: some View {
        let q = d.quality
        return AnalyticsPanel(String(localized: "Quality and Slippage"), help: String(localized: "Last 30 days.")) {
            AnalyticsCountRow(label: String(localized: "Reopened"), count: q.reopened.count) { show(String(localized: "Reopened"), q.reopened) }
            AnalyticsCountRow(label: String(localized: "Due date changed"), count: q.dueChanged.count) { show(String(localized: "Due Date Changed"), q.dueChanged) }
            AnalyticsCountRow(label: String(localized: "Urgent and high, open 7+ days"), count: q.urgentStale.count, tone: q.urgentStale.isEmpty ? Palette.ink : Palette.warning) { show(String(localized: "Urgent and High, Open 7+ Days"), q.urgentStale) }
            TeamDivider()
            HStack {
                Text("Priority respected?").font(.subheadline)
                Spacer()
                Text(q.respected).font(.subheadline.weight(.semibold))
                    .foregroundStyle(q.respected.hasPrefix("Yes") ? Palette.success : q.respected.hasPrefix("No") ? Palette.danger : Palette.secondary)
            }
            .accessibilityElement(children: .combine)
            Text("Urgent and high: \(TeamAnalytics.daysText(q.fastMedian)) · others: \(TeamAnalytics.daysText(q.otherMedian)) (median to done)")
                .font(.footnote).foregroundStyle(Palette.secondary)
        }
    }
}

// MARK: - Team signals

private struct AnalyticsSignalsCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void

    var body: some View {
        AnalyticsCard(String(localized: "Team Signals"), subtitle: String(localized: "Load, waiting, growth and rhythm")) {
            AnalyticsPanels {
                wip
                mentions
                growth
                weekday
            }
        }
    }

    private var wip: some View {
        let rows = Array(d.wip.prefix(5))
        let med = TeamAnalytics.median(d.wip.map { Double($0.tasks.count) })
        return AnalyticsPanel(String(localized: "Work in Progress"), help: String(localized: "Open tasks past the first list.")) {
            AnalyticsBigNumber(value: med.map { AnalyticsFormat.number($0) } ?? "—", caption: String(localized: "median per person"))
            if rows.isEmpty { Text("No one has work in progress.").font(.subheadline).foregroundStyle(Palette.secondary) }
            ForEach(rows, id: \.id) { r in
                Button { show(String(localized: "\(r.name): In Progress"), r.tasks) } label: {
                    HStack(spacing: 8) {
                        Avatar(name: r.name, size: 24)
                        Text(r.name).font(.footnote).foregroundStyle(Palette.ink)
                        if r.tasks.count >= 6 { TeamTag(text: String(localized: "Juggling"), ink: Palette.warning, fill: Palette.warningFill) }
                        Spacer()
                        Text("\(r.tasks.count)").font(.footnote.weight(.semibold)).monospacedDigit()
                    }
                }
                .buttonStyle(.teamRow)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var mentions: some View {
        let rows = Array(d.mentions.prefix(5))
        return AnalyticsPanel(String(localized: "Unanswered Mentions"), help: String(localized: "@mentions over 48 hours old with no reply from that person.")) {
            if rows.isEmpty { Text("Everyone has answered their mentions.").font(.subheadline).foregroundStyle(Palette.secondary) }
            ForEach(rows, id: \.id) { r in
                let oldest = r.mentions.first.map { (Date().timeIntervalSince1970 * 1000 - $0.at) / AClock.day } ?? 0
                Button { show(String(localized: "Waiting on \(r.name)"), r.mentions.map(\.task).uniquedByID()) } label: {
                    HStack(spacing: 8) {
                        Avatar(name: r.name, size: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(r.name).font(.footnote).foregroundStyle(Palette.ink)
                            Text("oldest \(Int(oldest.rounded())) days").font(.caption).foregroundStyle(Palette.secondary)
                        }
                        Spacer()
                        Text("\(r.mentions.count)").font(.footnote.weight(.semibold)).monospacedDigit()
                    }
                }
                .buttonStyle(.teamRow)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var growth: some View {
        let rows = Array(d.growth.prefix(5))
        return AnalyticsPanel(String(localized: "Scope Growth"), help: String(localized: "Created and done per board, last 14 days.")) {
            if rows.isEmpty { Text("Nothing created or done in 14 days.").font(.subheadline).foregroundStyle(Palette.secondary) }
            ForEach(rows) { g in
                HStack(spacing: 8) {
                    BoardTile(id: g.board.id, icon: g.board.icon, color: g.board.color, size: 22)
                    Text(g.board.name).font(.footnote).foregroundStyle(Palette.ink)
                    if g.net >= 5 { TeamTag(text: String(localized: "Growing"), ink: Palette.warning, fill: Palette.warningFill) }
                    Spacer()
                    Text("+\(g.created) / −\(g.done)").font(.footnote.weight(.semibold)).monospacedDigit()
                }
                .frame(minHeight: 32)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var weekday: some View {
        let days = d.weekday
        let names = [String(localized: "Mon"), String(localized: "Tue"), String(localized: "Wed"), String(localized: "Thu"), String(localized: "Fri"), String(localized: "Sat"), String(localized: "Sun")]
        let total = max(1, days.reduce(0, +))
        let busiest = days.indices.max { days[$0] < days[$1] } ?? 0
        let weekend = Int((Double(days[5] + days[6]) / Double(total) * 100).rounded())
        return AnalyticsPanel(String(localized: "When Work Gets Done"), help: String(localized: "Completions by weekday, last 8 weeks.")) {
            Text(days.reduce(0, +) == 0 ? String(localized: "Nothing finished yet") : String(localized: "Busiest on \(names[busiest]) · \(weekend)% at weekends"))
                .font(.subheadline.weight(.medium))
            Chart {
                ForEach(days.indices, id: \.self) { i in
                    BarMark(x: .value("Day", names[i]), y: .value("Done", days[i]))
                        .foregroundStyle(i == busiest ? Palette.highlight : Palette.data[1])
                        .cornerRadius(3)
                        .accessibilityLabel(names[i])
                        .accessibilityValue(String(localized: "\(days[i]) done"))
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 110)
        }
    }
}

enum AnalyticsFormat {
    static func number(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(format: "%.1f", x) }
}

// MARK: - By person

private struct AnalyticsPeopleCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void
    let scorecard: (TeamAnalytics.Load) -> Void
    @AppStorage("analytics.peopleSort") private var sort = "overdue"
    @State private var query = ""
    @State private var all = false

    var body: some View {
        let load = d.load
        let rows = load.rows
            .filter { TeamFormat.matches(query, $0.person.name) }
            .sorted { a, b in
                switch sort {
                case "open": return (a.open.count, b.person.name) > (b.open.count, a.person.name)
                case "done": return (a.done.count, b.person.name) > (b.done.count, a.person.name)
                case "name": return a.person.name.localizedCaseInsensitiveCompare(b.person.name) == .orderedAscending
                default: return (a.overdue.count, a.open.count) > (b.overdue.count, b.open.count)
                }
            }
        let peak = max(1, load.rows.map { $0.open.count + $0.done.count }.max() ?? 1)
        let shown = all || !query.isEmpty ? rows : Array(rows.prefix(5))
        AnalyticsCard(String(localized: "By Person"), subtitle: String(localized: "Who has the most overdue and open work")) {
            CardMenuPicker("Sort", selection: $sort.motion(), choices: [
                ("overdue", String(localized: "Most Overdue")), ("open", String(localized: "Most Open")),
                ("done", String(localized: "Most Done")), ("name", String(localized: "Name")),
            ])
            if load.rows.count > 5 {
                TextField("Find a person", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(minHeight: Metrics.touch)
            }
            if !load.unassigned.isEmpty {
                Button { show(String(localized: "No One Assigned"), load.unassigned) } label: {
                    Label(String(localized: "\(load.unassigned.count) open tasks have no one assigned"), lucide: "user-plus").font(.subheadline)
                }
                .buttonStyle(.bordered)
            }
            VStack(spacing: 0) {
                if rows.isEmpty { TeamEmptyLine("No one matches.") }
                ForEach(shown) { r in
                    TeamDivider()
                    row(r, peak: peak)
                }
            }
            if rows.count > 5 && query.isEmpty {
                TeamMoreButton(all ? String(localized: "Show Fewer") : String(localized: "View All \(rows.count) People")) { all.toggle() }
            }
        }
    }

    private func row(_ r: TeamAnalytics.Load, peak: Int) -> some View {
        let allowed = AnalyticsModel.shared.canSeeScorecard(r.id)
        return Button {
            if allowed { scorecard(r) } else { show(String(localized: "\(r.person.name): Open"), r.open) }
        } label: {
            HStack(spacing: 12) {
                Avatar(name: r.person.name, color: r.person.color, image: r.person.avatar, size: 32)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(r.person.name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                        if let tag = r.tag {
                            TeamTag(text: tag == "High load" ? String(localized: "High load") : String(localized: "Has room"),
                                    ink: tag == "High load" ? Palette.danger : Palette.success, fill: tag == "High load" ? Palette.dangerFill : Palette.successFill)
                        }
                    }
                    AnalyticsStackedBar(parts: [(r.overdue.count, Palette.danger), (r.open.count - r.overdue.count, Palette.series[1]), (r.done.count, Palette.success.opacity(0.5)), (peak - r.open.count - r.done.count, .clear)])
                    Text(MetaLine.join([String(localized: "\(r.open.count) open"), String(localized: "\(r.overdue.count) overdue"), String(localized: "\(r.done.count) done")])).font(.footnote).monospacedDigit().foregroundStyle(Palette.secondary)
                }
                if allowed { Image(lucide: "chevron-right", size: 14).foregroundStyle(Palette.tertiary) }
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.teamRow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(r.person.name)
        .accessibilityValue(String(localized: "\(r.open.count) open, \(r.overdue.count) overdue, \(r.done.count) done") + (r.tag.map { ", \($0)" } ?? ""))
        .accessibilityHint(allowed ? String(localized: "Opens their scorecard") : String(localized: "Shows their open tasks"))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Sheets

/// The tasks behind a number: grouped by board when they span several, searchable when long.
struct AnalyticsTaskListSheet: View {
    let set: AnalyticsTaskSet
    let today: String
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let tasks = TeamAnalytics.sorted(set.tasks).filter { TeamFormat.matches(query, $0.title + " " + $0.key) }
        let model = AnalyticsModel.shared
        let groups = Dictionary(grouping: tasks, by: \.boardId)
            .map { (id: $0.key, name: model.derived?.boardName($0.key) ?? "", tasks: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        NavigationStack {
            List {
                if groups.count > 1 {
                    ForEach(groups, id: \.id) { g in
                        Section(g.name) { ForEach(g.tasks) { row($0) } }
                    }
                } else {
                    ForEach(tasks) { row($0) }
                }
            }
            .groupedSheet()
            .overlay {
                if tasks.isEmpty { EmptyState(String(localized: "Nothing Here"), icon: "circle-check", message: String(localized: "No tasks match this number right now.")) }
            }
            .modifier(AnalyticsSearchable(on: set.tasks.count > 6, query: $query))
            .navigationTitle(set.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(role: .close) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ t: AData.Task) -> some View {
        Button {
            dismiss()
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                AppState.shared.router.openTask(t.key)
            }
        } label: {
            HStack(spacing: 10) {
                Image(lucide: t.done ? "circle-check" : "circle", size: 18).foregroundStyle(t.done ? Palette.success : Palette.tertiary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.title).font(.taskNameSmall).foregroundStyle(Palette.ink).strikethrough(t.done)
                    HStack(spacing: 8) {
                        Text("\(t.key) · \(AnalyticsModel.shared.derived?.boardName(t.boardId) ?? "")").font(.footnote).foregroundStyle(Palette.secondary)
                        DueBadge(status: DueStatus(due: t.dueDate, done: t.done, today: today))
                        PriorityFlag(priority: t.priority)
                    }
                }
                Spacer(minLength: 4)
                AvatarStack(names: t.assigneeIds.map { AccountStore.shared.users[$0]?.name ?? "" }.filter { !$0.isEmpty }, size: 22)
            }
        }
        .cellBackground()
        .accessibilityLabel(t.done ? String(localized: "\(t.title), done") : t.title)
    }
}

private struct AnalyticsSearchable: ViewModifier {
    let on: Bool
    @Binding var query: String
    func body(content: Content) -> some View {
        if on { content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search these tasks")) } else { content }
    }
}

/// A person's numbers against the team's, their weekly completions and recent updates.
struct AnalyticsScorecardSheet: View {
    let d: AnalyticsDerived
    let load: TeamAnalytics.Load
    @State private var card: TeamAnalytics.Scorecard?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let p = load.person
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Avatar(name: p.name, color: p.color, image: p.avatar, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.title3.weight(.semibold))
                            Text("\(p.title ?? String(localized: "Member")) · last 30 days unless noted").font(.footnote).foregroundStyle(Palette.secondary)
                        }
                    }
                    if let card {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 320 : 150), spacing: 10)], spacing: 10) {
                            ForEach(card.stats) { s in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(s.label).font(.subheadline).foregroundStyle(Palette.secondary)
                                    Text(s.format(s.value)).font(.bigNumber(.title)).monospacedDigit()
                                        .foregroundStyle(s.tone < 0 ? Palette.danger : s.tone > 0 ? Palette.success : Palette.ink)
                                    Text("Team average \(s.format(s.team))").font(.footnote).foregroundStyle(Palette.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .accessibilityElement(children: .combine)
                                .accessibilityValue(s.tone < 0 ? String(localized: "Worse than the team average") : s.tone > 0 ? String(localized: "Better than the team average") : "")
                            }
                        }
                        AnalyticsCard(String(localized: "Completed per Week")) {
                            AnalyticsWeekBars(values: card.weeks, labels: analyticsWeekLabels(d.a), name: String(localized: "done"))
                        }
                        AnalyticsCard(String(localized: "Recent Updates")) {
                            if card.updates.isEmpty { TeamEmptyLine("No updates on their tasks yet.") }
                            ForEach(card.updates, id: \.id) { u in
                                Button {
                                    dismiss()
                                    Task {
                                        try? await Task.sleep(for: .milliseconds(300))
                                        AppState.shared.router.openTask(u.task.key)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(u.task.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                                        Text("\(u.text) · \(RelTime.text(u.at))").font(.footnote).foregroundStyle(Palette.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.teamRow)
                            }
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(Metrics.pageMargin)
            }
            .background(Palette.background)
            .navigationTitle("Scorecard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(role: .close) { dismiss() } } }
            .task { card = d.a.scorecard(load.id) }
        }
        .presentationDetents([.large])
    }
}
