import Charts
import SwiftUI
import TaskeniKit

/// Reports (Pro and Business): cycle time, throughput, time in each column and the overdue trend
/// per week, for a period and a board, person or label (all in the toolbar). Each chart's numbers
/// save as CSV.
struct ReportsView: View {
    @State private var store = ReportsStore()

    var body: some View {
        WorkspacePageScaffold(maxWidth: 1360) {
            if store.notInPlan {
                ReportsPlanGate()
            } else {
                content
            }
        }
        .navigationTitle("Reports")
        .navigationSubtitle(store.notInPlan ? "" : String(localized: "\(store.scopeName) · last \(store.weeks) weeks"))
        .toolbar {
            if !store.notInPlan {
                ToolbarItemGroup(placement: .automatic) {
                    Picker("Period", selection: $store.weeks) {
                        Text("Last 4 Weeks").tag(4)
                        Text("Last 12 Weeks").tag(12)
                        Text("Last 26 Weeks").tag(26)
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    .help("Period")
                    .accessibilityIdentifier("reports.period")
                    Menu {
                        Picker(selection: $store.boardId) {
                            Text("All Boards").tag(String?.none)
                            Divider()
                            ForEach(store.boards) { Text($0.name).tag(Optional($0.id)) }
                        } label: { Label("Board", lucide: "columns-3") }
                        Picker(selection: $store.assigneeId) {
                            Text("Anyone").tag(String?.none)
                            Divider()
                            ForEach(store.people) { Text($0.name).tag(Optional($0.id)) }
                        } label: { Label("Assignee", lucide: "user") }
                        Picker(selection: $store.label) {
                            Text("Any Label").tag(String?.none)
                            Divider()
                            ForEach(store.labelNames, id: \.self) { Text($0).tag(Optional($0)) }
                        } label: { Label("Label", lucide: "tag") }
                        if activeFilters > 0 {
                            Divider()
                            Button("Clear Filters") { store.boardId = nil; store.assigneeId = nil; store.label = nil }
                        }
                    } label: {
                        Label(activeFilters > 0 ? String(localized: "Filters, \(activeFilters) On") : String(localized: "Filters"), lucide: "funnel")
                            .labelStyle(.titleAndIcon)
                    }
                    .help("Filter by board, assignee and label")
                    .accessibilityIdentifier("reports.filters")
                }
            }
        }
        .task { await store.start() }
        .workspaceActions(WorkspaceActions(
            refresh: { Task { await store.refresh() } },
            exportCSV: store.notInPlan || !store.loaded ? [] : ReportsStore.Chart.allCases.map { chart in
                (title: String(localized: "\(String(localized: String.LocalizationValue(chart.rawValue)))…"), run: {
                    let csv = store.csv(chart)
                    TeamPagesCSV.save(name: csv.name, rows: csv.rows)
                })
            },
            period: store.notInPlan ? nil : WorkspaceFilter([4, 12, 26].map { (id: String($0), title: String(localized: "Last \($0) Weeks")) },
                                                            selection: Binding(get: { String(store.weeks) }, set: { store.weeks = Int($0) ?? store.weeks })),
            person: store.notInPlan ? nil : WorkspaceFilter(any: String(localized: "Anyone"), store.people.map { (id: $0.id, title: $0.name) }, selection: $store.assigneeId),
            board: store.notInPlan ? nil : WorkspaceFilter(any: String(localized: "All Boards"), store.boards.map { (id: $0.id, title: $0.name) }, selection: $store.boardId),
            label: store.notInPlan ? nil : WorkspaceFilter(any: String(localized: "Any Label"), store.labelNames.map { (id: $0, title: $0) }, selection: $store.label),
            clearFilters: activeFilters > 0 ? { store.boardId = nil; store.assigneeId = nil; store.label = nil } : nil))
    }

    private var activeFilters: Int { (store.boardId == nil ? 0 : 1) + (store.assigneeId == nil ? 0 : 1) + (store.label == nil ? 0 : 1) }

    @ViewBuilder private var content: some View {
        if !store.loaded {
            if let error = store.error {
                EmptyState(String(localized: "Couldn't Load Reports"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await store.load() } }
                }
                .frame(minHeight: 300)
            } else {
                ProgressView("Working out the numbers…").frame(maxWidth: .infinity, minHeight: 300)
            }
        } else if store.taskCount == 0 {
            EmptyState(String(localized: "Nothing to Report Yet"), icon: "chart-column", message: String(localized: "No tasks match these filters in this period. Try a longer period, or clear the filters."))
                .frame(minHeight: 300)
        } else {
            ReportsCycleCard(store: store)
            CardGrid(minimum: 440) {
                ReportsThroughputCard(store: store)
                ReportsColumnsCard(store: store)
            }
            ReportsOverdueCard(store: store)
            VStack(alignment: .leading, spacing: 6) {
                if store.truncated {
                    Label(String(localized: "This workspace has more tasks than one report reads, so the oldest ones may be missing. Filter by board for exact numbers."), lucide: "triangle-alert")
                        .foregroundStyle(Palette.warning)
                }
                Text("Weeks end on \(store.rows.last.map { AClock.short($0.end) } ?? "") in the workspace's time zone. Private boards you aren't on are never counted.")
                    .foregroundStyle(Palette.secondary)
            }
            .font(.subheadline)
            .padding(.horizontal, 4)
        }
    }
}

/// Reports aren't in this workspace's plan.
private struct ReportsPlanGate: View {
    var body: some View {
        let plan = AccountStore.shared.workspace?.plan ?? "free"
        EmptyState(String(localized: "Reports Are Part of Pro and Business"), icon: "chart-column",
                   message: String(localized: "Cycle time, throughput, and the overdue trend for any board or the whole workspace. This workspace is on \(plan.prefix(1).uppercased() + plan.dropFirst()). For a quick weekly snapshot on any plan, use This Week on Home."))
            .frame(minHeight: 420)
            .accessibilityIdentifier("reports.planGate")
    }
}

// MARK: - Cards

private struct ReportsCard<Content: View>: View {
    let chart: ReportsStore.Chart
    let store: ReportsStore
    var caption: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        WorkspaceCard(String(localized: String.LocalizationValue(chart.rawValue)), caption: caption) {
            Button {
                let csv = store.csv(chart)
                TeamPagesCSV.save(name: csv.name, rows: csv.rows)
            } label: {
                Label("Export CSV…", lucide: "download")
            }
            .controlSize(.small)
            .help(String(localized: "Save \(chart.rawValue) as a CSV file"))
            .accessibilityLabel(String(localized: "Download \(chart.rawValue) as CSV"))
            .accessibilityIdentifier("reports.csv.\(chart)")
        } content: {
            content
        }
    }
}

private struct ReportsNumber: View {
    let value: String
    let caption: String
    var tone: Color = Palette.ink
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.bigNumber(.title)).foregroundStyle(tone).monospacedDigit()
            Text(caption).font(.subheadline).foregroundStyle(Palette.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ReportsNumbers<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        HStack(alignment: .top, spacing: 28) { content; Spacer(minLength: 0) }
    }
}

enum ReportsFormat {
    static func days(_ d: Double?) -> String {
        guard let d else { return "—" }
        let n = d == d.rounded() ? String(Int(d)) : String(format: "%.1f", d)
        return n == "1" ? String(localized: "1 day") : String(localized: "\(n) days")
    }

    /// Week labels: every week for short periods, else about six.
    static func showsLabel(_ i: Int, count: Int) -> Bool {
        count <= 4 || i % max(1, count / 6) == 0
    }
}

/// X axis: each week's end date, thinned out for long periods.
private struct ReportsAxis: ViewModifier {
    let rows: [ReportsWeek]
    var height: CGFloat = 200
    func body(content: Content) -> some View {
        let shown = Set(rows.filter { ReportsFormat.showsLabel($0.id, count: rows.count) }.map { AClock.short($0.end) })
        content
            .chartXAxis {
                AxisMarks { v in
                    if let s = v.as(String.self), shown.contains(s) { AxisValueLabel(s).font(.caption2) }
                }
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.caption2) } }
            .frame(height: height)
    }
}

private struct ReportsCycleCard: View {
    let store: ReportsStore
    @State private var hovered: String?

    var body: some View {
        let rows = store.rows
        let latest = rows.last { $0.completed > 0 }
        ReportsCard(chart: .cycle, store: store, caption: String(localized: "Start to done, median days.")) {
            ReportsNumbers {
                ReportsNumber(value: ReportsFormat.days(latest?.median), caption: String(localized: "Median, latest week with completions"))
                ReportsNumber(value: ReportsFormat.days(latest?.p85), caption: String(localized: "85th percentile"))
            }
            if rows.allSatisfy({ $0.completed == 0 }) {
                TeamEmptyLine(String(localized: "No tasks were completed in this period."))
            } else {
                Chart {
                    ForEach(rows) { w in
                        if let m = w.median {
                            BarMark(x: .value("Week", AClock.short(w.end)), y: .value("Days", m))
                                .foregroundStyle(by: .value("Measure", String(localized: "Median")))
                                .cornerRadius(3)
                                .accessibilityLabel(String(localized: "Week ending \(AClock.short(w.end))"))
                                .accessibilityValue(String(localized: "Median \(ReportsFormat.days(m))"))
                        }
                    }
                    ForEach(rows.filter { $0.p85 != nil }) { w in
                        LineMark(x: .value("Week", AClock.short(w.end)), y: .value("Days", w.p85 ?? 0))
                            .foregroundStyle(by: .value("Measure", String(localized: "85th percentile")))
                            .symbol(.circle)
                            .accessibilityLabel(String(localized: "Week ending \(AClock.short(w.end))"))
                            .accessibilityValue(String(localized: "85th percentile \(ReportsFormat.days(w.p85))"))
                    }
                    if let hovered, let w = rows.first(where: { AClock.short($0.end) == hovered }) {
                        RuleMark(x: .value("Week", hovered))
                            .foregroundStyle(Palette.tertiary.opacity(0.4))
                            .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                                ReportsTip(lines: [String(localized: "Week ending \(AClock.short(w.end))"),
                                                   String(localized: "Median \(ReportsFormat.days(w.median))"),
                                                   String(localized: "85th percentile \(ReportsFormat.days(w.p85))"),
                                                   String(localized: "\(w.completed) completed")])
                            }
                    }
                }
                .chartForegroundStyleScale([String(localized: "Median"): Palette.data[1], String(localized: "85th percentile"): Palette.highlight])
                .chartLegend(position: .top, alignment: .leading)
                .chartXSelection(value: $hovered)
                .modifier(ReportsAxis(rows: rows, height: 220))
                .accessibilityChartDescriptor(WorkspaceBarChart(title: String(localized: "Median days from start to done, per week"), x: String(localized: "Week"), y: String(localized: "Median days"),
                                                               bars: rows.map { (AClock.short($0.end), $0.median ?? 0) }))
            }
        }
    }
}

/// A chart's hover readout.
private struct ReportsTip: View {
    let lines: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                Text(l).font(i == 0 ? .subheadline.weight(.semibold) : .subheadline).foregroundStyle(i == 0 ? Palette.ink : Palette.secondary)
            }
        }
        .padding(8)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
}

private struct ReportsThroughputCard: View {
    let store: ReportsStore
    @State private var hovered: String?

    var body: some View {
        let rows = store.rows
        let total = rows.reduce(0) { $0 + $1.throughput }
        let avg = rows.isEmpty ? 0 : Double(total) / Double(rows.count)
        ReportsCard(chart: .throughput, store: store) {
            ReportsNumbers {
                ReportsNumber(value: "\(total)", caption: String(localized: "Completed in this period"))
                ReportsNumber(value: String(format: "%.1f", avg), caption: String(localized: "Weekly average"))
            }
            if total == 0 {
                TeamEmptyLine(String(localized: "No tasks were completed in this period."))
            } else {
                Chart {
                    ForEach(rows) { w in
                        BarMark(x: .value("Week", AClock.short(w.end)), y: .value("Completed", w.throughput))
                            .foregroundStyle(Palette.data[2].opacity(hovered == nil || hovered == AClock.short(w.end) ? 1 : 0.5))
                            .cornerRadius(3)
                            .accessibilityLabel(String(localized: "Week ending \(AClock.short(w.end))"))
                            .accessibilityValue(String(localized: "\(w.throughput) completed"))
                    }
                    if let hovered, let w = rows.first(where: { AClock.short($0.end) == hovered }) {
                        RuleMark(x: .value("Week", hovered)).foregroundStyle(.clear)
                            .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                                ReportsTip(lines: [String(localized: "Week ending \(AClock.short(w.end))"), String(localized: "\(w.throughput) completed")])
                            }
                    }
                }
                .chartXSelection(value: $hovered)
                .modifier(ReportsAxis(rows: rows))
                .accessibilityChartDescriptor(WorkspaceBarChart(title: String(localized: "Tasks completed per week"), x: String(localized: "Week"), y: String(localized: "Tasks completed"),
                                                               bars: rows.map { (AClock.short($0.end), Double($0.throughput)) }))
            }
        }
    }
}

/// Time in each column: average days completed tasks spent in each list, as horizontal bars.
private struct ReportsColumnsCard: View {
    let store: ReportsStore

    var body: some View {
        let cols = store.columns
        let completed = store.rows.reduce(0) { $0 + $1.throughput }
        let longest = cols.max { $0.avgDays < $1.avgDays }
        ReportsCard(chart: .columns, store: store, caption: String(localized: "Average days completed tasks spent in each list")) {
            if let longest {
                ReportsNumbers {
                    ReportsNumber(value: longest.name, caption: String(localized: "Longest wait · \(ReportsFormat.days(longest.avgDays))"))
                }
            }
            if cols.isEmpty {
                TeamEmptyLine(completed > 0 ? String(localized: "Time in each column is recorded as tasks move between lists. Tasks completed from now on will show here.")
                                            : String(localized: "No tasks were completed in this period."))
            } else {
                // One bar per list in board order, as the web draws it: name, bar, days and tasks.
                let peak = max(0.1, cols.map(\.avgDays).max() ?? 1)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    ForEach(cols) { c in
                        GridRow {
                            Text(c.name).foregroundStyle(Palette.ink).lineLimit(1)
                                .frame(minWidth: 80, maxWidth: 150, alignment: .leading)
                            TeamBar(fraction: max(0.02, c.avgDays / peak), color: c.id == longest?.id ? Palette.highlight : Palette.data[1], height: 10)
                                .frame(minWidth: 80)
                            Text("\(ReportsFormat.days(c.avgDays)) · \(c.tasks == 1 ? String(localized: "1 task") : String(localized: "\(c.tasks) tasks"))")
                                .font(.subheadline).foregroundStyle(Palette.secondary).monospacedDigit()
                                .gridColumnAlignment(.trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(c.name)
                        .accessibilityValue(String(localized: "\(ReportsFormat.days(c.avgDays)) on average, \(c.tasks) tasks"))
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(String(localized: "Average days in each column"))
                .accessibilityChartDescriptor(WorkspaceBarChart(title: String(localized: "Average days in each column"), x: String(localized: "Column"), y: String(localized: "Average days"),
                                                               bars: cols.map { ($0.name, $0.avgDays) }))
                .accessibilityIdentifier("reports.columns")
            }
        }
    }
}

private struct ReportsOverdueCard: View {
    let store: ReportsStore
    @State private var hovered: String?

    var body: some View {
        let rows = store.rows
        let now = rows.last?.overdue ?? 0
        ReportsCard(chart: .overdue, store: store) {
            ReportsNumbers {
                ReportsNumber(value: "\(now)", caption: String(localized: "Overdue now"), tone: now > 0 ? Palette.danger : Palette.ink)
                ReportsNumber(value: "\(rows.first?.overdue ?? 0)", caption: String(localized: "At the start of the period"))
            }
            if rows.allSatisfy({ $0.overdue == 0 }) {
                TeamEmptyLine(String(localized: "Nothing was overdue at the end of any week."))
            } else {
                Chart {
                    ForEach(rows) { w in
                        AreaMark(x: .value("Week", AClock.short(w.end)), y: .value("Overdue", w.overdue))
                            .foregroundStyle(Palette.danger.opacity(0.15))
                        LineMark(x: .value("Week", AClock.short(w.end)), y: .value("Overdue", w.overdue))
                            .foregroundStyle(Palette.danger)
                            .accessibilityLabel(String(localized: "Week ending \(AClock.short(w.end))"))
                            .accessibilityValue(String(localized: "\(w.overdue) overdue"))
                    }
                    if let hovered, let w = rows.first(where: { AClock.short($0.end) == hovered }) {
                        RuleMark(x: .value("Week", hovered))
                            .foregroundStyle(Palette.tertiary.opacity(0.4))
                            .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                                ReportsTip(lines: [String(localized: "Week ending \(AClock.short(w.end))"), String(localized: "\(w.overdue) overdue")])
                            }
                    }
                }
                .chartXSelection(value: $hovered)
                .modifier(ReportsAxis(rows: rows))
                .accessibilityChartDescriptor(WorkspaceBarChart(title: String(localized: "Open overdue tasks at the end of each week"), x: String(localized: "Week"), y: String(localized: "Overdue tasks"),
                                                               bars: rows.map { (AClock.short($0.end), Double($0.overdue)) }))
            }
        }
    }
}
