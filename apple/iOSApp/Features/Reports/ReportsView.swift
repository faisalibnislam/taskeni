import Charts
import SwiftUI
import TaskeniKit

/// Reports (Pro and Business): cycle time, throughput and the overdue trend per week, for a
/// period and a board, person or label. Each chart's numbers download as CSV.
struct ReportsView: View {
    @State private var store = ReportsStore()

    var body: some View {
        TeamPage(maxWidth: 1100) {
            if store.notInPlan {
                ReportsPlanGate()
            } else {
                ReportsFilters(store: store)
                content
            }
        }
        .navigationTitle("Reports")
        .toolbar {
            if !store.notInPlan {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await store.refresh() } } label: { Label("Refresh", lucide: "rotate-ccw") }
                        .disabled(store.loading)
                }
            }
        }
        .refreshable { await store.refresh() }
        .task { await store.start() }
        .workspaceRootToolbar(.reports)
    }

    @ViewBuilder private var content: some View {
        if !store.loaded {
            if let error = store.error {
                EmptyState(String(localized: "Couldn't Load Reports"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await store.load() } }.buttonStyle(.bordered)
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
            TeamPair {
                ReportsThroughputCard(store: store)
            } trailing: {
                ReportsOverdueCard(store: store)
            }
            VStack(alignment: .leading, spacing: 6) {
                if store.truncated {
                    Label("This workspace has more tasks than one report reads, so the oldest ones may be missing. Filter by board for exact numbers.", lucide: "triangle-alert")
                        .foregroundStyle(Palette.warning)
                }
                Text("Weeks end on \(store.rows.last.map { AClock.short($0.end) } ?? "") in the workspace's time zone. Private boards you aren't on are never counted.")
                    .foregroundStyle(Palette.secondary)
            }
            .font(.footnote)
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

/// Period, board, assignee and label.
private struct ReportsFilters: View {
    @Bindable var store: ReportsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Period", selection: $store.weeks) {
                Text("4 Weeks").tag(4)
                Text("12 Weeks").tag(12)
                Text("26 Weeks").tag(26)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("reports.period")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { pickers }
                VStack(alignment: .leading, spacing: 8) { pickers }
            }
        }
    }

    @ViewBuilder private var pickers: some View {
        Group {
            Picker(selection: $store.boardId) {
                Text("All Boards").tag(String?.none)
                ForEach(store.boards) { Text($0.name).tag(Optional($0.id)) }
            } label: { Label("Board", lucide: "columns-3") }
            Picker(selection: $store.assigneeId) {
                Text("Anyone").tag(String?.none)
                ForEach(store.people) { Text($0.name).tag(Optional($0.id)) }
            } label: { Label("Assignee", lucide: "user") }
            Picker(selection: $store.label) {
                Text("Any Label").tag(String?.none)
                ForEach(store.labelNames, id: \.self) { Text($0).tag(Optional($0)) }
            } label: { Label("Label", lucide: "tag") }
            if store.loading { ProgressView().controlSize(.small) }
        }
        .pickerStyle(.menu)
        .buttonStyle(.bordered)
        .fixedSize()
        .frame(minHeight: Metrics.touch)
    }
}

// MARK: - Cards

private struct ReportsCard<Content: View>: View {
    let chart: ReportsStore.Chart
    let store: ReportsStore
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack { title; Spacer(minLength: 8); csv }
                VStack(alignment: .leading, spacing: 8) { title; csv }
            }
            content
        }
        .card()
    }

    private var title: some View {
        Text(String(localized: String.LocalizationValue(chart.rawValue))).font(.headline).foregroundStyle(Palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private var csv: some View {
        ShareLink(item: store.csv(chart), preview: SharePreview(store.csv(chart).fileName)) {
            Label("CSV", lucide: "download").font(.subheadline.weight(.medium)).fixedSize()
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(String(localized: "Download \(chart.rawValue) as CSV"))
        .accessibilityIdentifier("reports.csv.\(chart)")
    }
}

private struct ReportsNumber: View {
    let value: String
    let caption: String
    var tone: Color = Palette.ink
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.bigNumber(.title)).foregroundStyle(tone).monospacedDigit()
            Text(caption).font(.footnote).foregroundStyle(Palette.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct ReportsNumbers<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if type.isAccessibilitySize { VStack(alignment: .leading, spacing: 12) { content } } else { HStack(alignment: .top, spacing: 16) { content } }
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
    func body(content: Content) -> some View {
        let shown = Set(rows.filter { ReportsFormat.showsLabel($0.id, count: rows.count) }.map { AClock.short($0.end) })
        content
            .chartXAxis {
                AxisMarks { v in
                    if let s = v.as(String.self), shown.contains(s) { AxisValueLabel(s).font(.caption2) }
                }
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.caption2) } }
            .frame(height: 200)
    }
}

private struct ReportsCycleCard: View {
    let store: ReportsStore
    var body: some View {
        let rows = store.rows
        let latest = rows.last { $0.completed > 0 }
        ReportsCard(chart: .cycle, store: store) {
            TeamCaption("Start to done, median days.")
            ReportsNumbers {
                ReportsNumber(value: ReportsFormat.days(latest?.median), caption: String(localized: "Median, latest week with completions"))
                ReportsNumber(value: ReportsFormat.days(latest?.p85), caption: String(localized: "85th percentile"))
            }
            if rows.allSatisfy({ $0.completed == 0 }) {
                TeamEmptyLine("No tasks were completed in this period.")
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
                }
                .chartForegroundStyleScale([String(localized: "Median"): Palette.data[1], String(localized: "85th percentile"): Palette.highlight])
                .chartLegend(position: .top, alignment: .leading)
                .modifier(ReportsAxis(rows: rows))
            }
        }
    }
}

private struct ReportsThroughputCard: View {
    let store: ReportsStore
    var body: some View {
        let rows = store.rows
        let total = rows.reduce(0) { $0 + $1.throughput }
        let avg = rows.isEmpty ? 0 : Double(total) / Double(rows.count)
        ReportsCard(chart: .throughput, store: store) {
            ReportsNumbers {
                ReportsNumber(value: "\(total)", caption: String(localized: "Completed in this period"))
                ReportsNumber(value: String(format: "%.1f", avg), caption: String(localized: "Weekly average"))
            }
            Chart(rows) { w in
                BarMark(x: .value("Week", AClock.short(w.end)), y: .value("Completed", w.throughput))
                    .foregroundStyle(Palette.data[2])
                    .cornerRadius(3)
                    .accessibilityLabel(String(localized: "Week ending \(AClock.short(w.end))"))
                    .accessibilityValue(String(localized: "\(w.throughput) completed"))
            }
            .modifier(ReportsAxis(rows: rows))
        }
    }
}

private struct ReportsOverdueCard: View {
    let store: ReportsStore
    var body: some View {
        let rows = store.rows
        let now = rows.last?.overdue ?? 0
        ReportsCard(chart: .overdue, store: store) {
            ReportsNumbers {
                ReportsNumber(value: "\(now)", caption: String(localized: "Overdue now"), tone: now > 0 ? Palette.danger : Palette.ink)
                ReportsNumber(value: "\(rows.first?.overdue ?? 0)", caption: String(localized: "At the start of the period"))
            }
            if rows.allSatisfy({ $0.overdue == 0 }) {
                TeamEmptyLine("Nothing was overdue at the end of any week.")
            } else {
                Chart(rows) { w in
                    AreaMark(x: .value("Week", AClock.short(w.end)), y: .value("Overdue", w.overdue))
                        .foregroundStyle(Palette.danger.opacity(0.15))
                    LineMark(x: .value("Week", AClock.short(w.end)), y: .value("Overdue", w.overdue))
                        .foregroundStyle(Palette.danger)
                        .accessibilityLabel(String(localized: "Week ending \(AClock.short(w.end))"))
                        .accessibilityValue(String(localized: "\(w.overdue) overdue"))
                }
                .modifier(ReportsAxis(rows: rows))
            }
        }
    }
}
