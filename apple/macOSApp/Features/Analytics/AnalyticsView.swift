import Charts
import SwiftUI
import TaskeniKit

/// Team analytics: every board at a glance, the team overview, insights (velocity, aging, on
/// time), the productivity deep dive, team signals and per-person load with scorecards. The
/// boards covered are in the toolbar (shared with Team).
struct AnalyticsView: View {
    @State private var showScope = false
    private var model: AnalyticsModel { .shared }

    var body: some View {
        WorkspacePageScaffold(maxWidth: 1360) {
            AnalyticsCards()
        }
        .navigationTitle("Analytics")
        .workspaceActions(WorkspaceActions(refresh: { Task { await AnalyticsModel.shared.load(force: true) } }, boards: { showScope = true }))
        .navigationSubtitle(AnalyticsView.subtitle)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                BoardScopeButton(boards: BoardScopeButton.workspaceBoards, selected: model.scope, open: $showScope) { TeamActions.setBoards($0) }
                Button { Task { await model.load(force: true) } } label: { Label("Refresh", lucide: "rotate-ccw") }
                    .disabled(model.store.loading)
                    .help("Refresh (⌘R)")
                    .accessibilityIdentifier("analytics.refresh")
            }
        }
    }

    @MainActor static var subtitle: String {
        let names = Dictionary(AnalyticsModel.shared.store.visibleBoards.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return String(localized: "Covering \(BoardScopeButton.label(AnalyticsModel.shared.scope, names: names))")
    }
}

/// The cards, with loading and error states. Also shown under Team › Insights.
struct AnalyticsCards: View {
    /// Team › Insights has the scope in its own toolbar.
    var showsScope = true
    @State private var taskSet: AnalyticsTaskSet?
    @State private var scorecard: TeamAnalytics.Load?
    @State private var allPeople = false
    private var model: AnalyticsModel { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let d = model.derived {
                AnalyticsBoardsCard(d: d, show: show)
                CardGrid(minimum: 520) {
                    AnalyticsOverviewCard(d: d, show: show)
                    AnalyticsPeopleCard(d: d, show: show, scorecard: { scorecard = $0 }, all: { allPeople = true })
                }
                AnalyticsInsightsCard(d: d, show: show)
                AnalyticsProductivityCard(d: d, show: show)
                AnalyticsSignalsCard(d: d, show: show)
            } else if let error = model.store.error {
                EmptyState(String(localized: "Couldn't Load Team Analytics"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await model.load(force: true) } }
                }
                .frame(minHeight: 300)
            } else {
                ProgressView("Working out the numbers…").frame(maxWidth: .infinity, minHeight: 300)
            }
        }
        .task(id: AccountStore.shared.wsId) { await model.load() }
        .debugModal(delay: 2.5) { name in
            guard let d = model.derived, let first = d.load.rows.first else { return }
            switch name {
            case "analytics.taskSet": show(first.person.name, first.open)
            case "analytics.scorecard": scorecard = first
            case "analytics.people": allPeople = true
            default: break
            }
        }
        .sheet(item: $taskSet) { AnalyticsTaskListSheet(set: $0, today: model.derived?.a.today ?? AppState.shared.today) }
        .sheet(item: Binding(get: { scorecard.map(AnalyticsScorecardItem.init) }, set: { scorecard = $0?.load })) { item in
            if let d = model.derived { AnalyticsScorecardSheet(d: d, load: item.load) }
        }
        .sheet(isPresented: $allPeople) {
            if let d = model.derived {
                AnalyticsPeopleSheet(d: d) { load in
                    allPeople = false
                    Task {
                        try? await Task.sleep(for: .milliseconds(250))
                        if AnalyticsModel.shared.canSeeScorecard(load.id) { scorecard = load } else { show(String(localized: "\(load.person.name): Open"), load.open) }
                    }
                }
            }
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

// MARK: - Building blocks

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
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.callout.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            content
            if let help { Text(help).font(.subheadline).foregroundStyle(Palette.secondary) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Palette.raised, in: ConcentricRectangle())
    }
}

/// Panels in a card: side by side when there's room.
struct AnalyticsPanels<Content: View>: View {
    var minimum: CGFloat = 280
    @ViewBuilder var content: Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
            content
        }
    }
}

struct AnalyticsBigNumber: View {
    let value: String
    let caption: String
    var tone: Color = Palette.ink
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.bigNumber(.largeTitle)).foregroundStyle(tone).monospacedDigit()
            Text(caption).font(.subheadline).foregroundStyle(Palette.secondary)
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
                Text(label).foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                Text("\(count)").fontWeight(.semibold).monospacedDigit().foregroundStyle(tone)
                Image(lucide: "chevron-right", size: 11).foregroundStyle(Palette.tertiary)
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

    var body: some View {
        let rows = d.boardRows.sorted { a, b in
            switch sort {
            case "open": return a.open > b.open
            case "name": return a.board.name.localizedCaseInsensitiveCompare(b.board.name) == .orderedAscending
            default: return (a.health.rawValue, a.score, a.board.name) < (b.health.rawValue, b.score, b.board.name)
            }
        }
        let w = d.week
        WorkspaceCard(String(localized: "Every Board at a Glance"), caption: String(localized: "This week \(AClock.short(w.from)) – \(AClock.short(w.to)) · lines show the last 14 days")) {
            if rows.count > 1 {
                Picker("Sort", selection: $sort) {
                    Text("Needs Help First").tag("health")
                    Text("Most Open").tag("open")
                    Text("Name").tag("name")
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .help("Sort boards")
            }
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                tile(String(localized: "Done"), w.done, String(localized: "Done this week"))
                tile(String(localized: "Missed"), w.slipped, String(localized: "Missed this week"), tone: w.slipped.isEmpty ? Palette.ink : Palette.danger)
                tile(String(localized: "Started"), w.started, String(localized: "Started this week"))
                tile(String(localized: "New"), w.created, String(localized: "New this week"))
            }
            if rows.isEmpty { TeamEmptyLine(String(localized: "No boards yet. Create one and its tasks show up here.")) }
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
            VStack(alignment: .leading, spacing: 1) {
                Text("\(tasks.count)").font(.bigNumber(.title)).monospacedDigit().foregroundStyle(tone)
                Text(label).font(.subheadline).foregroundStyle(Palette.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Palette.raised, in: ConcentricRectangle())
            .contentShape(ConcentricRectangle())
        }
        .buttonStyle(.plain)
        .help(String(localized: "Show the tasks: \(title.lowercased())"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(tasks.count)")
        .accessibilityAddTraits(.isButton)
    }
}

private struct AnalyticsBoardRow: View {
    let row: TeamAnalytics.BoardRow
    @Environment(Router.self) private var router

    var body: some View {
        let status = row.open == 0 && row.total > 0 ? "done" : (row.health == .risk ? "risk" : row.health == .attention ? "attention" : "good")
        Button { router.openBoard(row.board.id) } label: {
            HStack(alignment: .center, spacing: 12) {
                BoardTile(id: row.board.id, icon: row.board.icon, color: row.board.color, size: 28)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(row.board.name).font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
                        TeamHealthTag(status: status)
                    }
                    if !row.why.isEmpty {
                        Text(row.why.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                }
                .frame(minWidth: 180, alignment: .leading)
                Spacer(minLength: 8)
                Text("\(row.doneWeek) done · \(row.missedWeek) missed · \(row.total) tasks, \(row.pct)% done")
                    .font(.subheadline).foregroundStyle(Palette.secondary).monospacedDigit()
                    .multilineTextAlignment(.trailing)
                AnalyticsSparklines(spark: row.spark).frame(width: 150, height: 34)
            }
            .padding(.vertical, 7)
        }
        .buttonStyle(.teamRow)
        .help(String(localized: "Open \(row.board.name)"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.board.name), \(TeamHealth.look(status).label)")
        .accessibilityValue(row.why.joined(separator: ", ") + ". " + String(localized: "\(row.doneWeek) done this week, \(row.missedWeek) missed, \(row.total) tasks, \(row.pct)% done"))
        .accessibilityHint("Opens the board")
        .accessibilityAddTraits(.isButton)
    }
}

/// 14 days of done, open and overdue on one scale. Each line has its own stroke (solid, dashed,
/// dotted) as well as its colour, so they read apart without colour.
enum AnalyticsSparkSeries: CaseIterable {
    case done, open, overdue

    var title: LocalizedStringKey {
        switch self {
        case .done: "Done"
        case .open: "Open"
        case .overdue: "Overdue"
        }
    }

    var color: Color {
        switch self {
        case .done: Palette.success
        case .open: Palette.info
        case .overdue: Palette.danger
        }
    }

    var stroke: StrokeStyle {
        switch self {
        case .done: StrokeStyle(lineWidth: 2, lineCap: .round)
        case .open: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 3])
        case .overdue: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.5, 3.5])
        }
    }
}

struct AnalyticsSparklines: View {
    let spark: [(done: Int, open: Int, overdue: Int)]
    var body: some View {
        Chart {
            ForEach(Array(spark.enumerated()), id: \.offset) { i, s in
                LineMark(x: .value("Day", i), y: .value("Count", s.done), series: .value("Series", "Done"))
                    .foregroundStyle(AnalyticsSparkSeries.done.color)
                    .lineStyle(AnalyticsSparkSeries.done.stroke)
                LineMark(x: .value("Day", i), y: .value("Count", s.open), series: .value("Series", "Open"))
                    .foregroundStyle(AnalyticsSparkSeries.open.color)
                    .lineStyle(AnalyticsSparkSeries.open.stroke)
                LineMark(x: .value("Day", i), y: .value("Count", s.overdue), series: .value("Series", "Overdue"))
                    .foregroundStyle(AnalyticsSparkSeries.overdue.color)
                    .lineStyle(AnalyticsSparkSeries.overdue.stroke)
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
            ForEach(AnalyticsSparkSeries.allCases, id: \.self) { item($0) }
        }
        .font(.subheadline)
        .foregroundStyle(Palette.secondary)
        .accessibilityHidden(true)
    }
    private func item(_ series: AnalyticsSparkSeries) -> some View {
        HStack(spacing: 4) {
            Path { p in p.move(to: CGPoint(x: 1, y: 2)); p.addLine(to: CGPoint(x: 15, y: 2)) }
                .stroke(series.color, style: series.stroke)
                .frame(width: 16, height: 4)
            Text(series.title)
        }
    }
}

// MARK: - Team overview

private struct AnalyticsOverviewCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void

    var body: some View {
        let o = d.overview
        WorkspaceCard(String(localized: "Team Overview"), caption: String(localized: "\(d.a.boards.count) boards · \(o.people) people · as of \(AClock.short(d.a.today))")) {
            AnalyticsBigNumber(value: "\(o.total)", caption: String(localized: "tasks · \(o.pct)% done"))
            AnalyticsPanels(minimum: 220) {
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
        .frame(height: 9)
        .accessibilityHidden(true)
    }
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

// MARK: - Team insights

private struct AnalyticsInsightsCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void
    @State private var byPeople = false

    var body: some View {
        WorkspaceCard(String(localized: "Team Insights"), caption: String(localized: "Pace, stalled work and reliability · as of \(AClock.short(d.a.today))")) {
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
        let compare = abs(diff) < 0.5 ? String(localized: "level with") : String(localized: "\(AnalyticsFormat.number(abs(diff))) \(diff > 0 ? String(localized: "above") : String(localized: "below"))")
        return AnalyticsPanel(String(localized: "Velocity")) {
            AnalyticsBigNumber(value: "\(v.thisWeek)", caption: String(localized: "this week · \(compare) the 8-week average"))
            AnalyticsWeekBars(values: v.weeks, labels: labels, name: String(localized: "done"), title: String(localized: "Tasks done per week, last 8 weeks"))
            VStack(alignment: .leading, spacing: 3) {
                Text("Median \(TeamAnalytics.daysText(v.medianDays)) from created to done")
                Text("Backlog \(v.backlog > 0 ? "+" : "")\(v.backlog) in 14 days (\(v.created14) created, \(v.done14) done)")
            }
            .font(.subheadline).foregroundStyle(Palette.secondary)
        }
    }

    private var aging: some View {
        let g = d.aging
        return AnalyticsPanel(String(localized: "Aging and Stuck")) {
            AnalyticsBigNumber(value: TeamAnalytics.daysText(g.medianAge), caption: String(localized: "median age of open work"))
            Button { show(String(localized: "Stuck 7+ Days"), d.stuck) } label: {
                Label(g.stuckCount > 0 ? String(localized: "\(g.stuckCount) stuck 7+ days") : String(localized: "Nothing stuck"), lucide: "clock")
            }
            .foregroundStyle(g.stuckCount > 0 ? Palette.warning : Palette.secondary)
            .disabled(g.stuckCount == 0)
            VStack(spacing: 0) {
                ForEach(g.rows, id: \.task.id) { r in
                    Button { show(r.task.title, [r.task]) } label: {
                        HStack {
                            Text(r.task.title).font(.subheadline).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Text(r.idle >= 7 ? String(localized: "idle \(TeamAnalytics.daysText(r.idle))") : TeamAnalytics.daysText(r.age))
                                .font(.subheadline).monospacedDigit().foregroundStyle(r.idle >= 7 ? Palette.warning : Palette.secondary)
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
                Picker("Group by", selection: $byPeople) {
                    Text("Boards").tag(false)
                    Text("People").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                ForEach(groups, id: \.id) { g in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(g.name).font(.subheadline).foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(g.rate)%").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(analyticsRateColor(g.rate))
                        }
                        TeamBar(fraction: Double(g.rate) / 100, color: analyticsRateColor(g.rate), height: 5)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("Shows up once tasks with due dates get done.").foregroundStyle(Palette.secondary)
            }
        }
    }
}

/// 8 weekly bars, "Now" highlighted.
struct AnalyticsWeekBars: View {
    let values: [Int]
    let labels: [String]
    let name: String
    var title: String = ""

    var body: some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                BarMark(x: .value("Week", labels.indices.contains(i) ? labels[i] : "\(i)"), y: .value("Count", v))
                    .foregroundStyle(i == values.count - 1 ? Palette.highlight : Palette.series[1])
                    .cornerRadius(3)
                    .accessibilityLabel(i == values.count - 1 ? String(localized: "This week") : String(localized: "Week to \(labels.indices.contains(i) ? labels[i] : "")"))
                    .accessibilityValue("\(v) \(name)")
            }
        }
        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption2) } }
        .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.caption2) } }
        .frame(height: 130)
        .accessibilityChartDescriptor(WorkspaceBarChart(title: title, x: String(localized: "Week"), y: name,
                                                       bars: values.enumerated().map { (labels.indices.contains($0.offset) ? labels[$0.offset] : "\($0.offset)", Double($0.element)) }))
    }
}

// MARK: - Productivity

private struct AnalyticsProductivityCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void

    var body: some View {
        WorkspaceCard(String(localized: "Productivity Deep Dive"), caption: String(localized: "Who finishes, where work waits, and how it slips")) {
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
        let colors = Palette.series
        let names = series.map { $0.id == "_rest" ? String(localized: "Everyone else") : TeamFormat.first($0.name) }
        // Stacked by hand so each segment above the first gets a 1.5 pt line of the panel's colour
        // under it: neighbouring people stay apart without relying on their colours alone.
        let segments = analyticsStack(series.map(\.weeks))
        return AnalyticsPanel(String(localized: "Throughput by Person"), help: String(localized: "Tasks completed per week, last 8 weeks.")) {
            if series.isEmpty {
                Text("Nothing completed by assigned people in 8 weeks.").foregroundStyle(Palette.secondary)
            } else {
                Chart {
                    ForEach(segments) { seg in
                        let s = series[seg.series]
                        BarMark(x: .value("Week", labels[seg.week]), yStart: .value("Done", seg.start), yEnd: .value("Done", seg.end), width: .ratio(0.7))
                            .foregroundStyle(by: .value("Person", names[seg.series]))
                            .accessibilityLabel("\(s.id == "_rest" ? String(localized: "Everyone else") : s.name), \(labels[seg.week])")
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
                .accessibilityChartDescriptor(WorkspaceBarChart(title: String(localized: "Completed per person, last 8 weeks"), x: String(localized: "Person"), y: String(localized: "Tasks done"),
                                                               bars: series.map { ($0.id == "_rest" ? String(localized: "Everyone else") : $0.name, Double($0.total)) }))
                ForEach(Array(series.enumerated()), id: \.element.id) { i, s in
                    HStack(spacing: 8) {
                        Circle().fill(colors[i % colors.count]).frame(width: 8, height: 8)
                        Text(s.id == "_rest" ? String(localized: "Everyone else") : s.name).font(.subheadline).foregroundStyle(Palette.ink)
                        Spacer()
                        Text("\(s.total)").font(.subheadline.weight(.semibold)).monospacedDigit()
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
                Text("Slowest: \(slow.name), \(TeamAnalytics.daysText(slow.avg)) on average").fontWeight(.medium).foregroundStyle(Palette.warning)
            } else {
                Text("Flowing").fontWeight(.medium).foregroundStyle(Palette.success)
            }
            ForEach(st) { s in
                Button { show(s.name, s.tasks) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(s.backlog ? String(localized: "\(s.name) (not started)") : s.name).font(.subheadline).foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(TeamAnalytics.daysText(s.avg)) · \(s.count)").font(.subheadline).monospacedDigit().foregroundStyle(Palette.secondary)
                        }
                        TeamBar(fraction: s.avg / peak, color: s.avg >= 5 && !s.backlog ? Palette.series[3] : Palette.series[1], height: 5)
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
                Text("Priority respected?")
                Spacer()
                Text(q.respected).fontWeight(.semibold)
                    .foregroundStyle(q.respected.hasPrefix("Yes") ? Palette.success : q.respected.hasPrefix("No") ? Palette.danger : Palette.secondary)
            }
            .accessibilityElement(children: .combine)
            Text("Urgent and high: \(TeamAnalytics.daysText(q.fastMedian)) · others: \(TeamAnalytics.daysText(q.otherMedian)) (median to done)")
                .font(.subheadline).foregroundStyle(Palette.secondary)
        }
    }
}

// MARK: - Team signals

private struct AnalyticsSignalsCard: View {
    let d: AnalyticsDerived
    let show: (String, [AData.Task]) -> Void

    var body: some View {
        WorkspaceCard(String(localized: "Team Signals"), caption: String(localized: "Load, waiting, growth and rhythm")) {
            AnalyticsPanels(minimum: 240) {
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
            if rows.isEmpty { Text("No one has work in progress.").foregroundStyle(Palette.secondary) }
            ForEach(rows, id: \.id) { r in
                Button { show(String(localized: "\(r.name): In Progress"), r.tasks) } label: {
                    HStack(spacing: 8) {
                        Avatar(name: r.name, size: 20)
                        Text(r.name).font(.subheadline).foregroundStyle(Palette.ink)
                        if r.tasks.count >= 6 { TeamTag(text: String(localized: "Juggling"), ink: Palette.warning, fill: Palette.warningFill) }
                        Spacer()
                        Text("\(r.tasks.count)").font(.subheadline.weight(.semibold)).monospacedDigit()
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
            if rows.isEmpty { Text("Everyone has answered their mentions.").foregroundStyle(Palette.secondary) }
            ForEach(rows, id: \.id) { r in
                let oldest = r.mentions.first.map { (Date().timeIntervalSince1970 * 1000 - $0.at) / AClock.day } ?? 0
                Button { show(String(localized: "Waiting on \(r.name)"), Self.unique(r.mentions.map(\.task))) } label: {
                    HStack(spacing: 8) {
                        Avatar(name: r.name, size: 20)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(r.name).font(.subheadline).foregroundStyle(Palette.ink)
                            Text("oldest \(Int(oldest.rounded())) days").font(.subheadline).foregroundStyle(Palette.secondary)
                        }
                        Spacer()
                        Text("\(r.mentions.count)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                }
                .buttonStyle(.teamRow)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private static func unique(_ ts: [AData.Task]) -> [AData.Task] {
        var seen = Set<String>()
        return ts.filter { seen.insert($0.id).inserted }
    }

    private var growth: some View {
        let rows = Array(d.growth.prefix(5))
        return AnalyticsPanel(String(localized: "Scope Growth"), help: String(localized: "Created and done per board, last 14 days.")) {
            if rows.isEmpty { Text("Nothing created or done in 14 days.").foregroundStyle(Palette.secondary) }
            ForEach(rows) { g in
                HStack(spacing: 8) {
                    BoardTile(id: g.board.id, icon: g.board.icon, color: g.board.color, size: 20)
                    Text(g.board.name).font(.subheadline).foregroundStyle(Palette.ink)
                    if g.net >= 5 { TeamTag(text: String(localized: "Growing"), ink: Palette.warning, fill: Palette.warningFill) }
                    Spacer()
                    Text("+\(g.created) / −\(g.done)").font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .frame(minHeight: Metrics.touch)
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
                .fontWeight(.medium)
            Chart {
                ForEach(days.indices, id: \.self) { i in
                    BarMark(x: .value("Day", names[i]), y: .value("Done", days[i]))
                        .foregroundStyle(i == busiest ? Palette.highlight : Palette.series[1])
                        .cornerRadius(3)
                        .accessibilityLabel(names[i])
                        .accessibilityValue(String(localized: "\(days[i]) done"))
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 110)
            .accessibilityChartDescriptor(WorkspaceBarChart(title: String(localized: "Completions by weekday, last 8 weeks"), x: String(localized: "Day"), y: String(localized: "Tasks done"),
                                                           bars: days.indices.map { (names[$0], Double(days[$0])) }))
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
    let all: () -> Void
    @AppStorage("analytics.peopleSort") private var sort = "overdue"
    @State private var query = ""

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
        let shown = query.isEmpty ? Array(rows.prefix(5)) : rows
        WorkspaceCard(String(localized: "By Person"), caption: String(localized: "Who has the most overdue and open work")) {
            Picker("Sort", selection: $sort) {
                Text("Most Overdue").tag("overdue")
                Text("Most Open").tag("open")
                Text("Most Done").tag("done")
                Text("Name").tag("name")
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .help("Sort people")
        } content: {
            HStack(spacing: 8) {
                if load.rows.count > 5 {
                    TextField("Find a person", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                }
                if !load.unassigned.isEmpty {
                    Button { show(String(localized: "No One Assigned"), load.unassigned) } label: {
                        Label(String(localized: "\(load.unassigned.count) open tasks have no one assigned"), lucide: "user-plus")
                    }
                }
            }
            VStack(spacing: 0) {
                if rows.isEmpty { TeamEmptyLine(String(localized: "No one matches.")) }
                ForEach(shown) { r in
                    TeamDivider()
                    row(r, peak: peak)
                }
            }
            if load.rows.count > 5 && query.isEmpty {
                TeamMoreButton(String(localized: "View All \(load.rows.count) People…"), action: all)
                    .accessibilityIdentifier("analytics.allPeople")
            }
        }
    }

    private func row(_ r: TeamAnalytics.Load, peak: Int) -> some View {
        let allowed = AnalyticsModel.shared.canSeeScorecard(r.id)
        return Button {
            if allowed { scorecard(r) } else { show(String(localized: "\(r.person.name): Open"), r.open) }
        } label: {
            HStack(spacing: 10) {
                Avatar(name: r.person.name, color: r.person.color, image: r.person.avatar, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(r.person.name).font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
                        if let tag = r.tag { AnalyticsLoadTag(tag: tag) }
                    }
                    AnalyticsStackedBar(parts: [(r.overdue.count, Palette.danger), (r.open.count - r.overdue.count, Palette.series[1]), (r.done.count, Palette.success.opacity(0.5)), (peak - r.open.count - r.done.count, .clear)])
                    Text("\(r.open.count) open · \(r.overdue.count) overdue · \(r.done.count) done").font(.subheadline).monospacedDigit().foregroundStyle(Palette.secondary)
                }
                if allowed { Image(lucide: "chevron-right", size: 12).foregroundStyle(Palette.tertiary) }
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.teamRow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(r.person.name)
        .accessibilityValue(String(localized: "\(r.open.count) open, \(r.overdue.count) overdue, \(r.done.count) done") + (r.tag.map { ", \($0)" } ?? ""))
        .accessibilityHint(allowed ? String(localized: "Opens their scorecard") : String(localized: "Shows their open tasks"))
        .accessibilityAddTraits(.isButton)
    }
}

private struct AnalyticsLoadTag: View {
    let tag: String
    var body: some View {
        let high = tag == "High load"
        TeamTag(text: high ? String(localized: "High load") : String(localized: "Has room"),
                ink: high ? Palette.danger : Palette.success, fill: high ? Palette.dangerFill : Palette.successFill)
    }
}

/// Everyone's load in a sortable table (By person → View All People).
private struct AnalyticsPeopleSheet: View {
    let d: AnalyticsDerived
    let open: (TeamAnalytics.Load) -> Void
    @State private var sort: [KeyPathComparator<Row>] = [KeyPathComparator(\.overdue, order: .reverse), KeyPathComparator(\.open, order: .reverse)]
    @State private var selection: Set<String> = []
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    struct Row: Identifiable {
        let load: TeamAnalytics.Load
        var id: String { load.id }
        var name: String { load.person.name }
        var open: Int { load.open.count }
        var overdue: Int { load.overdue.count }
        var done: Int { load.done.count }
        var tag: String { load.tag ?? "" }
    }

    var body: some View {
        let rows = d.load.rows.map(Row.init).filter { TeamFormat.matches(query, $0.name) }.sorted(using: sort)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Everyone's Load").font(.dialogTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                TextField("Find a person", text: $query).textFieldStyle(.roundedBorder).frame(width: 200)
            }
            Table(rows, selection: $selection, sortOrder: $sort) {
                TableColumn("Person", value: \.name) { r in
                    HStack(spacing: 8) {
                        Avatar(name: r.name, color: r.load.person.color, image: r.load.person.avatar, size: 20)
                        Text(r.name)
                    }
                }
                .width(min: 160, ideal: 200)
                TableColumn("Load", value: \.tag) { r in if let t = r.load.tag { AnalyticsLoadTag(tag: t) } }
                    .width(min: 80, ideal: 90)
                TableColumn("Open", value: \.open) { r in Text("\(r.open)").monospacedDigit() }
                    .width(min: 44, ideal: 60)
                TableColumn("Overdue", value: \.overdue) { r in
                    Text("\(r.overdue)").monospacedDigit().foregroundStyle(r.overdue > 0 ? Palette.danger : Palette.ink)
                }
                .width(min: 54, ideal: 66)
                TableColumn("Done", value: \.done) { r in Text("\(r.done)").monospacedDigit() }
                    .width(min: 44, ideal: 60)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                if let id = ids.first, let r = rows.first(where: { $0.id == id }) {
                    Button(AnalyticsModel.shared.canSeeScorecard(id) ? "Open Scorecard" : "Show Open Tasks") { open(r.load) }
                }
            } primaryAction: { ids in
                if let id = ids.first, let r = rows.first(where: { $0.id == id }) { open(r.load) }
            }
            HStack {
                Text("Double-click a person for their scorecard.").font(.subheadline).foregroundStyle(Palette.secondary)
                Spacer()
                DialogDefaultButton(title: String(localized: "Done")) { dismiss() }
            }
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 620, minHeight: 440, idealHeight: 520)
    }
}

// MARK: - Sheets

/// One task behind a number, as a table row.
private struct AnalyticsTaskRow: Identifiable {
    let task: AData.Task
    let board: String
    let people: [String]
    var id: String { task.id }
    var title: String { task.title }
    var key: String { task.key }
    var due: String { task.dueDate ?? "9999" }
    var priority: Int { ["urgent": 0, "high": 1, "medium": 2, "low": 3][task.priority] ?? 4 }
    var state: Int { task.done ? 1 : 0 }
}

/// The tasks behind a number in a sortable table. Click a task to show it in the task panel;
/// double-click opens it.
struct AnalyticsTaskListSheet: View {
    let set: AnalyticsTaskSet
    let today: String
    @State private var query = ""
    @State private var selection: Set<String> = []
    @State private var sort: [KeyPathComparator<AnalyticsTaskRow>] = [KeyPathComparator(\.state), KeyPathComparator(\.due), KeyPathComparator(\.priority)]
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router

    var body: some View {
        let model = AnalyticsModel.shared
        let rows = set.tasks
            .filter { TeamFormat.matches(query, $0.title + " " + $0.key) }
            .map { AnalyticsTaskRow(task: $0, board: model.derived?.boardName($0.boardId) ?? "", people: $0.assigneeIds.compactMap { AccountStore.shared.users[$0]?.name }) }
            .sorted(using: sort)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(set.title).font(.dialogTitle).accessibilityAddTraits(.isHeader)
                    Text(set.tasks.count == 1 ? String(localized: "1 task") : String(localized: "\(set.tasks.count) tasks")).font(.subheadline).foregroundStyle(Palette.secondary)
                }
                Spacer()
                if set.tasks.count > 6 {
                    TextField("Search these tasks", text: $query).textFieldStyle(.roundedBorder).frame(width: 220)
                }
            }
            Table(rows, selection: $selection, sortOrder: $sort) {
                TableColumn("Task", value: \.title) { r in
                    HStack(spacing: 6) {
                        Icon(r.task.done ? "circle-check" : "circle", size: 13).foregroundStyle(r.task.done ? Palette.success : Palette.tertiary)
                        Text(r.title).font(.taskNameSmall).strikethrough(r.task.done, color: Palette.tertiary)
                    }
                }
                .width(min: 200, ideal: 280)
                TableColumn("Key", value: \.key) { r in Text(r.key).foregroundStyle(Palette.secondary).monospacedDigit() }
                    .width(min: 60, ideal: 76)
                TableColumn("Board", value: \.board) { r in Text(r.board).foregroundStyle(Palette.secondary) }
                    .width(min: 70, ideal: 100)
                TableColumn("Due", value: \.due) { r in DueBadge(status: DueStatus(due: r.task.dueDate, done: r.task.done, today: today)) }
                    .width(min: 70, ideal: 90)
                TableColumn("Priority", value: \.priority) { r in PriorityFlag(priority: r.task.priority, showsLabel: true) }
                    .width(min: 60, ideal: 80)
                TableColumn("Assigned") { r in AvatarStack(names: r.people, size: 18) }
                    .width(min: 60, ideal: 80)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                if let id = ids.first, let t = rows.first(where: { $0.id == id })?.task {
                    WorkspaceTaskMenu(key: t.key)
                }
            } primaryAction: { ids in
                if let id = ids.first, let t = rows.first(where: { $0.id == id })?.task {
                    dismiss()
                    router.openTaskPage(t.key)
                }
            }
            .onChange(of: selection) { _, ids in
                if ids.count == 1, let id = ids.first, let t = rows.first(where: { $0.id == id })?.task { router.openTask(t.key) }
            }
            .overlay {
                if rows.isEmpty {
                    EmptyState(String(localized: "Nothing Here"), icon: "circle-check", message: String(localized: "No tasks match this number right now."))
                }
            }
            .accessibilityIdentifier("analytics.tasks")
            HStack {
                Text("Select a task to see it in the task panel; double-click to open it.").font(.subheadline).foregroundStyle(Palette.secondary)
                Spacer()
                DialogDefaultButton(title: String(localized: "Done")) { dismiss() }
            }
        }
        .padding(20)
        .frame(minWidth: 640, idealWidth: 760, minHeight: 420, idealHeight: 520)
    }
}

/// A person's numbers against the team's, their weekly completions and recent updates.
struct AnalyticsScorecardSheet: View {
    let d: AnalyticsDerived
    let load: TeamAnalytics.Load
    @State private var card: TeamAnalytics.Scorecard?
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router

    var body: some View {
        let p = load.person
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Avatar(name: p.name, color: p.color, image: p.avatar, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.dialogTitle).accessibilityAddTraits(.isHeader)
                            Text("\(p.title ?? String(localized: "Member")) · last 30 days unless noted").font(.subheadline).foregroundStyle(Palette.secondary)
                        }
                        Spacer()
                        if AccountStore.shared.canManage, TeamStore.shared.person(p.id) != nil || AppState.shared.isDemo {
                            Button("Open 1:1 Page") {
                                dismiss()
                                router.openPerson(p.id)
                            }
                        }
                    }
                    if let card {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], spacing: 10) {
                            ForEach(card.stats) { s in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(s.label).foregroundStyle(Palette.secondary)
                                    Text(s.format(s.value)).font(.bigNumber(.title)).monospacedDigit()
                                        .foregroundStyle(s.tone < 0 ? Palette.danger : s.tone > 0 ? Palette.success : Palette.ink)
                                    Text("Team average \(s.format(s.team))").font(.subheadline).foregroundStyle(Palette.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                                .accessibilityElement(children: .combine)
                                .accessibilityValue(s.tone < 0 ? String(localized: "Worse than the team average") : s.tone > 0 ? String(localized: "Better than the team average") : "")
                            }
                        }
                        WorkspaceCard(String(localized: "Completed per Week")) {
                            AnalyticsWeekBars(values: card.weeks, labels: analyticsWeekLabels(d.a), name: String(localized: "done"), title: String(localized: "Completed per week"))
                        }
                        WorkspaceCard(String(localized: "Recent Updates")) {
                            if card.updates.isEmpty { TeamEmptyLine(String(localized: "No updates on their tasks yet.")) }
                            ForEach(card.updates, id: \.id) { u in
                                Button {
                                    dismiss()
                                    router.openTask(u.task.key)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(u.task.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                                        Text("\(u.text) · \(RelTime.text(u.at))").font(.subheadline).foregroundStyle(Palette.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 3)
                                }
                                .buttonStyle(.teamRow)
                            }
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(20)
            }
            // No painted page colour: the system sheet material separates it from the window.
            Divider()
            HStack {
                Spacer()
                DialogDefaultButton(title: String(localized: "Done")) { dismiss() }
            }
            .padding(12)
        }
        .frame(minWidth: 600, idealWidth: 680, minHeight: 560, idealHeight: 680)
        .task { card = d.a.scorecard(load.id) }
    }
}
