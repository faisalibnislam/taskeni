import SwiftUI
import TaskeniKit

/// Reports (features/reports/Reports.jsx), on Pro and Business: cycle time, throughput, time in each
/// column and the overdue trend over 4, 12 or 26 weeks, by board, person and label; and the timesheet.
struct ReportsScreen: View {
    enum Tab: Hashable { case overview, timesheet }

    @Environment(Engine.self) private var engine
    @Environment(\.pageWidth) private var width
    @State private var tab: Tab
    @State private var weeks = 12
    @State private var board = "all"
    @State private var person = "any"
    @State private var label = "any"
    /// Queries don't read the clock: the page passes "now", refreshed on demand.
    @State private var now = Clock.nowMs.rounded()
    @State private var query = ServerQuery()
    @State private var retry = 0

    init(tab: Tab = .overview) { _tab = State(initialValue: tab) }

    var body: some View {
        let s = engine.state
        let plan = s.workspace?.string("plan") ?? "free"
        let allowed = plan == "pro" || plan == "business"
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        Page {
            TeamFlex(alignment: .bottom) {
                Text("Reports").tkLine(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading).teamFlex(basis: 260, grow: 1)
                if allowed {
                    TKSegmented(options: [(.overview, "Overview", nil), (.timesheet, "Timesheet", nil)], selection: $tab, size: .sm, fullWidth: true).teamFlex(basis: 280)
                }
            }
            .padding(.bottom, 20)
            if !allowed {
                ReportEmptyCard(icon: "chart-column", title: "Reports are part of Pro and Business",
                                text: "Cycle time, throughput, and the overdue trend for any board or the whole workspace. This workspace is on Free. For a quick weekly snapshot on any plan, use This week on Home.")
            } else if tab == .timesheet {
                TimesheetView(boards: boards)
            } else {
                filters(s, boards)
                overview(s)
            }
        }
        .following(query, "reports:data", [
            "wsId": .string(s.currentWorkspaceId ?? ""), "weeks": .num(weeks), "now": .number(now), "boardId": board == "all" ? .null : .string(board),
            "assigneeId": person == "any" ? .null : .string(person), "label": label == "any" ? .null : .string(label),
        ], on: allowed && tab == .overview, retry: retry)
        .onChange(of: s.currentWorkspaceId) { board = "all"; person = "any"; label = "any" }
    }

    private func filters(_ s: AppState, _ boards: [Doc]) -> some View {
        let people = (s.workspace?.strings("memberIds") ?? []).compactMap { id in s.users[id].flatMap { $0.bool("deleted") ? nil : ($0.id.isEmpty ? id : $0.id, $0.string("name")) } }
        var seen = Set<String>()
        let labels = boards.filter { board == "all" || $0.id == board }.flatMap { $0.docs("labels") }
            .map { $0.string("name").trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }.teamSorted { $0.teamCompare($1) }
        // The row is filled: the period switch and the three filters share it; Refresh sits at the end.
        return TeamFlex {
            TKSegmented(options: [(4, "4 weeks", nil), (12, "12 weeks", nil), (26, "26 weeks", nil)], selection: $weeks, size: .sm, fullWidth: true).teamFlex(basis: 240, grow: 1)
            TeamSelect(options: [.init(id: "all", label: "All boards")] + boards.map { .init(id: $0.id, label: $0.string("name"), board: $0) }, value: board, label: "Board") { board = $0; label = "any" }
                .teamFlex(basis: 170, grow: 1)
            TeamSelect(options: [.init(id: "any", label: "Anyone")] + people.map { .init(id: $0.0, label: $0.1) }, value: person, label: "Person") { person = $0 }
                .teamFlex(basis: 150, grow: 1)
            TeamSelect(options: [.init(id: "any", label: "Any label")] + labels.map { .init(id: $0, label: $0) }, value: label, label: "Label") { label = $0 }
                .teamFlex(basis: 150, grow: 1)
            TKButton("Refresh", icon: "repeat", variant: .subtle, size: .sm) { now = Clock.nowMs.rounded(); retry += 1 }
        }
        .padding(.bottom, 20)
    }

    @ViewBuilder private func overview(_ s: AppState) -> some View {
        let data = query.value.flatMap(ReportData.init)
        if let why = query.failure {
            TKErrorState(title: "Couldn’t load the report", description: why, action: ("Try again", { retry += 1 }))
        } else if query.value == nil {
            TeamLoading(text: "Working out the numbers…")
        } else if let data {
            ReportCharts(data: data, scope: board == "all" ? "All boards" : s.boards[board]?.string("name") ?? "Board", weeks: weeks)
        } else {
            ReportEmptyCard(icon: "chart-column", title: "Nothing to report yet", text: "No tasks match these filters in this period. Try a longer period, or clear the filters.")
        }
        if data?.truncated == true {
            TKNote("This workspace has more tasks than one report reads, so the oldest ones may be missing. Filter by board for exact numbers.").padding(.top, 16)
        }
        TeamMeta("Weeks end on \(data?.weeks.last.map { T.fmtShort($0.end) } ?? "today") in the workspace’s time zone. Private boards you aren’t on are never counted.")
            .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
    }
}

/// The dashed card an empty report sits in.
struct ReportEmptyCard: View {
    let icon: String, title: String, text: String
    var body: some View {
        TKEmptyState(icon: icon, title: title, description: text, big: true)
            .padding(.horizontal, 20).padding(.vertical, 40)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
    }
}

/// The four charts. Each downloads as CSV through the share sheet.
struct ReportCharts: View {
    let data: ReportData
    let scope: String
    let weeks: Int

    var body: some View {
        let d = data, none = d.completed > 0 ? nil : "No tasks were completed in this period."
        let starts = d.weeks.map(\.start)
        let weekly = { (values: [String]) in zip(starts, values).map { "\(T.fmtShort($0)): \($1)" }.joined(separator: ", ") }
        TeamGrid(minimum: 440) {
            ReportCard("Cycle time", text: "Start to done, median days", empty: none, export: name("Cycle time"), rows: d.cycleRows) {
                if let c = d.lastCycle {
                    ReportStat("Median, latest week with completions", days(c.median))
                    ReportStat("85th percentile", days(c.p85))
                }
            } content: {
                VStack(alignment: .leading, spacing: 12) {
                    legend
                    ReportChart(starts: starts, series: [.init(name: "Median", kind: .bar, color: TeamInk.data[1], values: d.cycle.map(\.median)),
                                                        .init(name: "85th percentile", kind: .line, color: TeamInk.data[3], values: d.cycle.map(\.p85))],
                                unit: "days", summary: "Cycle time per week. " + weekly(d.cycle.map { "median " + ($0.median.map(TeamMath.tenth) ?? "none") }))
                }
            }
            ReportCard("Throughput", empty: none, export: name("Throughput"), rows: d.throughputRows) {
                ReportStat("Completed in this period", "\(d.completed)")
                ReportStat("Weekly average", d.weeklyAverage)
            } content: {
                ReportChart(starts: starts, series: [.init(name: "Completed", kind: .bar, color: TeamInk.data[2], values: d.throughput.map(Double.init))],
                            unit: "tasks", summary: "Tasks completed per week. " + weekly(d.throughput.map(String.init)))
            }
            ReportCard("Time in each column", text: "Average days completed tasks spent in each list",
                       empty: !d.columns.isEmpty ? nil : none ?? "Time in each column is recorded as tasks move between lists. Tasks completed from now on will show here.",
                       export: name("Time in each column"), rows: d.columnRows) {
                if let w = d.longestWait { ReportStat("Longest wait", w) }
            } content: {
                ReportColumnBars(columns: d.columns, color: TeamInk.data[1])
            }
            ReportCard("Overdue trend", empty: d.overdue.contains { $0 > 0 } ? nil : "Nothing was overdue at the end of any week.", export: name("Overdue trend"), rows: d.overdueRows) {
                ReportStat("Overdue now", "\(d.overdue.last ?? 0)")
                ReportStat("At the start of the period", "\(d.overdue.first ?? 0)")
            } content: {
                ReportChart(starts: starts, series: [.init(name: "Overdue", kind: .bar, color: TeamInk.data[4], values: d.overdue.map(Double.init))],
                            unit: "tasks", summary: "Open overdue tasks at the end of each week. " + zip(d.weeks, d.overdue).map { "\(T.fmtShort($0.end)): \($1)" }.joined(separator: ", "))
            }
        }
    }

    private func name(_ chart: String) -> String { "\(chart) \(scope) \(weeks) weeks" }
    private func days(_ n: Double?) -> String { (n.map(TeamMath.tenth) ?? "–") + " days" }

    private var legend: some View {
        HStack(spacing: 16) {
            HStack(spacing: 8) { RoundedRectangle(cornerRadius: 3).fill(TeamInk.data[1]).frame(width: 10, height: 10); TeamMeta("Median", color: TK.textSecondary) }
            HStack(spacing: 8) { Circle().strokeBorder(TeamInk.data[3], lineWidth: 2).frame(width: 10, height: 10); TeamMeta("85th percentile", color: TK.textSecondary) }
        }
        .accessibilityHidden(true)
    }
}

/// `ChartCard`: title, description, Download CSV, the headline figures, then the chart or why
/// there isn't one.
struct ReportCard<Stats: View, Content: View>: View {
    let title: String
    var text: String?
    var empty: String?
    let export: String
    let rows: [[CSV.Cell]]
    @ViewBuilder let stats: Stats
    @ViewBuilder let content: Content

    init(_ title: String, text: String? = nil, empty: String? = nil, export: String, rows: [[CSV.Cell]], @ViewBuilder stats: () -> Stats, @ViewBuilder content: () -> Content) {
        self.title = title; self.text = text; self.empty = empty; self.export = export; self.rows = rows; self.stats = stats(); self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReportCardHead(title, text: text) { ReportCSVButton("Download CSV", name: export) { rows } }
            TeamFlex(spacing: 24, alignment: .top) { stats }.padding(.bottom, 12)
            if let empty {
                Text(empty).tkLine(.bodySm).foregroundStyle(TK.textTertiary).multilineTextAlignment(.center).padding(.vertical, 28).frame(maxWidth: .infinity)
            } else {
                content
            }
        }
        .teamCard(24).frame(maxHeight: .infinity, alignment: .top)
    }
}

struct ReportCardHead<Actions: View>: View {
    let title: String
    var text: String?
    @ViewBuilder let actions: Actions

    init(_ title: String, text: String? = nil, @ViewBuilder actions: () -> Actions) { self.title = title; self.text = text; self.actions = actions() }

    var body: some View {
        TeamFlex(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                TeamTitle(title)
                if let text { Text(text).tkLine(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).teamFlex(basis: 240, grow: 1)
            if Actions.self != EmptyView.self { actions }
        }
        .padding(.bottom, 16)
    }
}

/// `Stat`: a quiet label over a medium 20 pt figure.
struct ReportStat: View {
    let label: String, value: String
    init(_ label: String, _ value: String) { self.label = label; self.value = value }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TeamMeta(label)
            Text(value).tkLine(TKType(size: 20, weight: .medium, lineHeight: 1.2, relativeTo: .title3)).foregroundStyle(TK.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Writes the rows to a CSV file and opens the share sheet with it.
struct ReportCSVButton: View {
    let title: String, name: String
    var variant: TKButton.Variant = .secondary
    let rows: () -> [[CSV.Cell]]
    @Environment(Toasts.self) private var toasts
    @State private var file: File?

    private struct File: Identifiable { let url: URL; var id: URL { url } }

    init(_ title: String, name: String, variant: TKButton.Variant = .secondary, rows: @escaping () -> [[CSV.Cell]]) { self.title = title; self.name = name; self.variant = variant; self.rows = rows }

    var body: some View {
        TKButton(title, icon: "download", variant: variant, size: .sm) {
            do { file = File(url: try CSV.write(name, rows())) } catch {
                toasts.push(Toast(tone: .error, title: "Couldn’t save the file", description: error.localizedDescription))
            }
        }
        .sheet(item: $file) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]).ignoresSafeArea() }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
