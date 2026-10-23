import Charts
import Observation
import SwiftUI
import TaskeniKit

/// One week's numbers from `reports:data` (convex/reports.ts).
struct ReportWeek: Identifiable {
    let id: Int
    let start: String
    let end: String
    let completed: Int
    let median: Double?
    let p85: Double?
    let throughput: Int
    let overdue: Int
}

/// Reports, as on the web (src/app-view/features/reports/Reports.jsx): cycle time, throughput and
/// the overdue trend for the boards you can see, with the same filters and CSV downloads.
@MainActor
@Observable
final class ReportsStore {
    var weeks = 12 { didSet { reload() } }
    var boardId: String? { didSet { if boardId != oldValue { label = nil }; reload() } }
    var assigneeId: String? { didSet { reload() } }
    var label: String? { didSet { reload() } }

    private(set) var rows: [ReportWeek] = []
    private(set) var taskCount = 0
    private(set) var truncated = false
    private(set) var loading = false
    private(set) var loaded = false
    private(set) var notInPlan = false
    private(set) var boards: [AData.Board] = []
    var error: String?

    private var now = Date().timeIntervalSince1970 * 1000
    private var request = 0

    /// Pro and Business include reports.
    static var planIncludesReports: Bool {
        guard let plan = AccountStore.shared.workspace?.plan else { return AccountStore.shared.workspace == nil }
        return plan == "pro" || plan == "business"
    }

    func start() async {
        if !Self.planIncludesReports { notInPlan = true; return }
        if boards.isEmpty, let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId,
           let core = try? await client.query("app:workspaceCore", ["wsId": .string(wsId)]) {
            boards = core["boards"].array.compactMap(AData.board).filter { !$0.archived }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        await load()
    }

    func refresh() async {
        now = Date().timeIntervalSince1970 * 1000
        await load()
    }

    private func reload() { Task { await load() } }

    func load() async {
        guard !notInPlan, let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { return }
        request += 1
        let mine = request
        loading = true
        let args: [String: JSONValue] = [
            "wsId": .string(wsId), "weeks": .number(Double(weeks)), "now": .number(now),
            "boardId": boardId.map(JSONValue.string) ?? .null,
            "assigneeId": assigneeId.map(JSONValue.string) ?? .null,
            "label": label.map(JSONValue.string) ?? .null,
        ]
        do {
            let r = try await client.query("reports:data", args)
            guard mine == request else { return }
            let cycle = r["cycle"].array, through = r["throughput"].array, over = r["overdue"].array
            rows = r["weeks"].array.enumerated().map { i, w in
                ReportWeek(id: i, start: w["start"].string ?? "", end: w["end"].string ?? "",
                           completed: cycle.indices.contains(i) ? cycle[i]["count"].int ?? 0 : 0,
                           median: cycle.indices.contains(i) ? cycle[i]["median"].double : nil,
                           p85: cycle.indices.contains(i) ? cycle[i]["p85"].double : nil,
                           throughput: through.indices.contains(i) ? through[i].int ?? 0 : 0,
                           overdue: over.indices.contains(i) ? over[i].int ?? 0 : 0)
            }
            taskCount = r["tasks"].int ?? 0
            truncated = r["truncated"].bool == true
            error = nil
            loaded = true
        } catch {
            guard mine == request else { return }
            let text = errorText(error)
            // The server's refusal for plans without reports (never shown as is: it talks about upgrading).
            if text.contains("part of the Pro plan") { notInPlan = true } else { self.error = text }
        }
        if mine == request { loading = false }
    }

    var people: [AccountStore.Profile] { AccountStore.shared.members.filter { $0.deleted != true } }

    var labelNames: [String] {
        let source = boardId.map { id in boards.filter { $0.id == id } } ?? boards
        return Array(Set(source.flatMap(\.labels).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }))
            .sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    var scopeName: String { boardId.flatMap { id in boards.first { $0.id == id }?.name } ?? (boardId == nil ? "All boards" : "Board") }

    func csvRows(_ chart: ReportsView.Chart) -> [[String]] {
        func n(_ d: Double?) -> String { d.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? "" }
        switch chart {
        case .cycle:
            return [["Week start", "Week end", "Tasks completed", "Median days", "85th percentile days"]] + rows.map { [$0.start, $0.end, String($0.completed), n($0.median), n($0.p85)] }
        case .throughput:
            return [["Week start", "Week end", "Tasks completed"]] + rows.map { [$0.start, $0.end, String($0.throughput)] }
        case .overdue:
            return [["Week start", "Week end", "Open overdue tasks at week end"]] + rows.map { [$0.start, $0.end, String($0.overdue)] }
        }
    }
}

struct ReportsView: View {
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var store = ReportsStore()

    private var planName: String {
        let p = AccountStore.shared.workspace?.plan ?? "free"
        return p.prefix(1).uppercased() + p.dropFirst()
    }
    @State private var file: CSVFile?
    @State private var error: String?

    enum Chart: String { case cycle = "Cycle time", throughput = "Throughput", overdue = "Overdue trend" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("How work is flowing on the boards you can see: how long tasks take, how many get done, and whether overdue work is piling up.")
                    .font(.geist(.subheadline)).foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if store.notInPlan {
                    // As on the web: a dashed panel that says which plans include reports.
                    VStack(spacing: 10) {
                        Image(systemName: "chart.bar.xaxis").font(.system(size: 20)).foregroundStyle(Theme.ink2)
                            .frame(width: 44, height: 44)
                            .background(Theme.muted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text("Reports are part of Pro and Business")
                            .font(.geist(size: 20, weight: .light, relativeTo: .title3))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.center)
                        Text("Cycle time, throughput, and the overdue trend for any board or the whole workspace. This workspace is on \(planName). For a quick weekly snapshot on any plan, use This week on Home.")
                            .font(.geist(size: 13, relativeTo: .footnote))
                            .foregroundStyle(Theme.ink2)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 440)
                    }
                    .padding(.vertical, 40)
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity)
                    .background(Theme.card.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.border, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                } else {
                    filters
                    content
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.vertical, hSize == .regular ? 4 : 16)
            .frame(maxWidth: 1000, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background)
        .navigationTitle("Reports")
        .inlineTitle()
        .refreshable { await store.refresh() }
        .toolbar {
            if !store.notInPlan {
                ToolbarItem(placement: .trailingBar) {
                    Button { Task { await store.refresh() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .disabled(store.loading)
                }
            }
        }
        .task { await store.start() }
        #if os(iOS)
        .sheet(item: $file) { ShareSheet(items: [$0.url]).sheetDetents([.medium, .large]) }
        #endif
        .errorAlert($error)
    }

    // MARK: filters

    private var filters: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Period", selection: $store.weeks) {
                Text("4 weeks").tag(4)
                Text("12 weeks").tag(12)
                Text("26 weeks").tag(26)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Period")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { boardMenu; personMenu; labelMenu; Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: 8) { boardMenu; personMenu; labelMenu }
            }
        }
    }

    private var boardMenu: some View {
        FilterMenu(title: "Board", value: store.boardId.flatMap { id in store.boards.first { $0.id == id }?.name } ?? "All boards") {
            Picker("Board", selection: $store.boardId) {
                Text("All boards").tag(String?.none)
                ForEach(store.boards) { Text($0.name).tag(String?.some($0.id)) }
            }
        }
    }

    private var personMenu: some View {
        FilterMenu(title: "Assignee", value: store.assigneeId.flatMap { AccountStore.shared.users[$0]?.name } ?? "Anyone") {
            Picker("Assignee", selection: $store.assigneeId) {
                Text("Anyone").tag(String?.none)
                ForEach(store.people) { Text($0.name).tag(String?.some($0.id)) }
            }
        }
    }

    private var labelMenu: some View {
        FilterMenu(title: "Label", value: store.label ?? "Any label") {
            Picker("Label", selection: $store.label) {
                Text("Any label").tag(String?.none)
                ForEach(store.labelNames, id: \.self) { Text($0).tag(String?.some($0)) }
            }
        }
    }

    // MARK: content

    @ViewBuilder private var content: some View {
        if let e = store.error, !store.loaded {
            EmptyState(icon: "wifi.exclamationmark", title: "Couldn't load reports", message: e, actionTitle: "Try again") {
                Task { await store.refresh() }
            }
            .frame(maxWidth: .infinity).padding(.vertical, 20)
        } else if !store.loaded {
            HStack(spacing: 10) {
                ProgressView()
                Text("Working out the numbers…").font(.geist(.subheadline)).foregroundStyle(Theme.ink2)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 40)
        } else if store.taskCount == 0 {
            EmptyState(icon: "chart.bar", title: "Nothing to report yet", message: "No tasks match these filters in this period. Try a longer period, or clear the filters.")
                .frame(maxWidth: .infinity).padding(.vertical, 20)
        } else {
            cycleCard
            throughputCard
            overdueCard
            if store.truncated {
                Label("This workspace has more tasks than one report reads, so the oldest ones may be missing. Filter by board for exact numbers.", systemImage: "info.circle")
                    .font(.geist(.footnote)).foregroundStyle(Theme.warning)
            }
            if let last = store.rows.last {
                Text("Weeks end on \(AClock.short(last.end)) in the workspace's time zone. Private boards you aren't on are never counted.")
                    .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
            }
        }
    }

    private var labels: [String] { store.rows.map { AClock.short($0.start) } }

    private var cycleCard: some View {
        let latest = store.rows.last { $0.completed > 0 }
        return ReportCard(title: Chart.cycle.rawValue,
                          description: "Days from when work started (the task left its board's first list, or its start date) to done, for tasks completed each week.",
                          download: { export(.cycle) }) {
            HStack(spacing: 24) {
                BigNumber(value: Self.days(latest?.median), caption: "Median, latest week with completions")
                BigNumber(value: Self.days(latest?.p85), caption: "85th percentile")
            }
            if store.rows.allSatisfy({ $0.completed == 0 }) {
                Text("No tasks were completed in this period.").font(.geist(.subheadline)).foregroundStyle(Theme.ink2)
            } else {
                Charts.Chart {
                    ForEach(store.rows) { w in
                        if let m = w.median {
                            BarMark(x: .value("Week", labels[w.id]), y: .value("Days", m))
                                .foregroundStyle(by: .value("Measure", "Median"))
                                .cornerRadius(3)
                                .accessibilityLabel("Week of \(labels[w.id]), median")
                                .accessibilityValue("\(Self.days(m)), \(w.completed) completed")
                        }
                    }
                    ForEach(store.rows.filter { $0.p85 != nil }) { w in
                        LineMark(x: .value("Week", labels[w.id]), y: .value("Days", w.p85 ?? 0))
                            .foregroundStyle(by: .value("Measure", "85th percentile"))
                            .symbol(Circle())
                            .accessibilityLabel("Week of \(labels[w.id]), 85th percentile")
                            .accessibilityValue(Self.days(w.p85))
                    }
                }
                .chartForegroundStyleScale(["Median": Theme.info, "85th percentile": Theme.yellow])
                .chartLegend(position: .top, alignment: .leading)
                .modifier(ReportAxes(count: store.rows.count))
                .frame(height: 200)
            }
        }
    }

    private var throughputCard: some View {
        let total = store.rows.reduce(0) { $0 + $1.throughput }
        let avg = store.rows.isEmpty ? 0 : Double(total) / Double(store.rows.count)
        return ReportCard(title: Chart.throughput.rawValue, description: "Tasks completed each week.", download: { export(.throughput) }) {
            HStack(spacing: 24) {
                BigNumber(value: "\(total)", caption: "Completed in this period")
                BigNumber(value: TeamInsightsCard.fmt((avg * 10).rounded() / 10), caption: "Weekly average")
            }
            Charts.Chart {
                ForEach(store.rows) { w in
                    BarMark(x: .value("Week", labels[w.id]), y: .value("Completed", w.throughput))
                        .foregroundStyle(Theme.success)
                        .cornerRadius(3)
                        .accessibilityLabel("Week of \(labels[w.id])")
                        .accessibilityValue("\(w.throughput) completed")
                }
            }
            .modifier(ReportAxes(count: store.rows.count))
            .frame(height: 180)
        }
    }

    private var overdueCard: some View {
        ReportCard(title: Chart.overdue.rawValue, description: "Open tasks that were overdue at the end of each week.", download: { export(.overdue) }) {
            HStack(spacing: 24) {
                BigNumber(value: "\(store.rows.last?.overdue ?? 0)", caption: "Overdue now", tone: (store.rows.last?.overdue ?? 0) > 0 ? Theme.danger : Theme.ink)
                BigNumber(value: "\(store.rows.first?.overdue ?? 0)", caption: "At the start of the period")
            }
            if store.rows.allSatisfy({ $0.overdue == 0 }) {
                Text("Nothing was overdue at the end of any week.").font(.geist(.subheadline)).foregroundStyle(Theme.ink2)
            } else {
                Charts.Chart {
                    ForEach(store.rows) { w in
                        AreaMark(x: .value("Week", labels[w.id]), y: .value("Overdue", w.overdue))
                            .foregroundStyle(Theme.danger.opacity(0.15))
                        LineMark(x: .value("Week", labels[w.id]), y: .value("Overdue", w.overdue))
                            .foregroundStyle(Theme.danger)
                            .symbol(Circle())
                            .accessibilityLabel("Week ending \(AClock.short(w.end))")
                            .accessibilityValue("\(w.overdue) overdue")
                    }
                }
                .modifier(ReportAxes(count: store.rows.count))
                .frame(height: 180)
            }
        }
    }

    // MARK: export

    private func export(_ chart: Chart) {
        do {
            let url = try CSVText.file(named: "\(chart.rawValue) \(store.scopeName) \(store.weeks) weeks", rows: store.csvRows(chart))
            #if os(iOS)
            file = CSVFile(url: url)
            #else
            CSVText.save(url)
            #endif
        } catch { self.error = errorText(error) }
    }

    static func days(_ d: Double?) -> String {
        guard let d else { return "—" }
        var s = String(format: "%.1f", d)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return "\(s) \(s == "1" ? "day" : "days")"
    }
}

/// The week axis: every label for 4 weeks, fewer as the period grows.
private struct ReportAxes: ViewModifier {
    let count: Int
    func body(content: Content) -> some View {
        content
            .chartXAxis {
                AxisMarks { v in
                    if count <= 4 || v.index % max(1, count / 6) == 0 {
                        AxisValueLabel().font(.geist(.caption2))
                    }
                }
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.geist(.caption2)) } }
    }
}

private struct ReportCard<Content: View>: View {
    let title: String
    let description: String
    let download: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        AnalyticsCard(title, subtitle: description) {
            Button(action: download) { Label("Download CSV", systemImage: "arrow.down.circle") }
                .font(.geist(.footnote).weight(.medium))
                .buttonStyle(.bordered)
                .tint(Theme.ink)
                .accessibilityLabel("Download \(title) as CSV")
        } content: {
            content()
        }
    }
}

/// A labelled filter button that opens a picker menu.
private struct FilterMenu<P: View>: View {
    let title: String
    let value: String
    @ViewBuilder var picker: () -> P

    var body: some View {
        Menu {
            picker()
        } label: {
            HStack(spacing: 4) {
                Text("\(title):").foregroundStyle(Theme.ink2)
                Text(value).foregroundStyle(Theme.ink).lineLimit(1)
                Image(systemName: "chevron.down").font(.geist(.caption2).weight(.semibold)).foregroundStyle(Theme.ink2)
            }
            .font(.geist(.subheadline))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.line))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(value)")
    }
}
