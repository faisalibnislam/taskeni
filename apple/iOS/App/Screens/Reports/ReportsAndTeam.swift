import Charts
import SwiftUI
import TaskeniKit

/// Reports (features/reports/Reports.jsx): throughput, cycle time and overdue trend over 4, 12 or
/// 26 weeks, for a board or a person (reports:data, Pro and Business).
struct ReportsScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(\.pageWidth) private var width
    @State private var weeks = 12
    @State private var board = "all"
    @State private var person = "all"
    @State private var data: JSONValue?
    @State private var error: String?

    var body: some View {
        let s = engine.state
        Page {
            Text("Reports").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary)
            Text("How work flows through your boards, week by week.").tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.top, 8).padding(.bottom, 16)
            FlowRow(spacing: 8) {
                TKSegmented(options: [(4, "4 weeks", nil), (12, "12 weeks", nil), (26, "26 weeks", nil)], selection: $weeks, size: .sm)
                TKSelect(options: [("all", "All boards")] + T.visibleBoards(s, s.userId).map { ($0.id, $0.string("name")) }, selection: $board).frame(width: 180)
                TKSelect(options: [("all", "Everyone")] + (s.workspace?.strings("memberIds") ?? []).compactMap { id in s.users[id].map { (id, $0.string("name")) } },
                         selection: $person).frame(width: 170)
            }
            .padding(.bottom, 20)
            if engine.isDemo {
                TKEmptyState(icon: "chart-column", title: "Reports need your workspace", description: "Sign in to see throughput, cycle time and overdue trends.", big: true)
            } else if let error {
                TKEmptyState(icon: "chart-column", title: "Reports aren’t available", description: error, big: true)
            } else if let d = data {
                let starts = d["weeks"].array.map { T.fmtShort($0["start"].string) }
                VStack(spacing: 16) {
                    chartCard("Throughput", "Tasks completed each week") {
                        Chart(Array(d["throughput"].array.enumerated()), id: \.offset) { i, v in
                            BarMark(x: .value("Week", starts[safe: i] ?? "\(i)"), y: .value("Done", v.double ?? 0)).foregroundStyle(Color(light: 0x6A8642, dark: 0xA3C27A))
                        }
                    }
                    chartCard("Cycle time", "Median days from start to done") {
                        Chart(Array(d["cycle"].array.enumerated()), id: \.offset) { i, v in
                            LineMark(x: .value("Week", starts[safe: i] ?? "\(i)"), y: .value("Days", v["median"].double ?? 0)).foregroundStyle(TK.textPrimary)
                            PointMark(x: .value("Week", starts[safe: i] ?? "\(i)"), y: .value("Days", v["median"].double ?? 0)).foregroundStyle(TK.textPrimary)
                        }
                    }
                    chartCard("Overdue trend", "Open overdue tasks at the end of each week") {
                        Chart(Array(d["overdue"].array.enumerated()), id: \.offset) { i, v in
                            AreaMark(x: .value("Week", starts[safe: i] ?? "\(i)"), y: .value("Overdue", v.double ?? 0)).foregroundStyle(TK.stateDanger.opacity(0.6))
                        }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(40)
            }
        }
        .task(id: "\(weeks)|\(board)|\(person)") { await load() }
    }

    private func chartCard<C: View>(_ title: String, _ note: String, @ViewBuilder _ chart: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).tkFont(.section).foregroundStyle(TK.textPrimary)
            Text(note).tkFont(.meta).foregroundStyle(TK.textTertiary).padding(.bottom, 12)
            chart().frame(height: 180).chartXAxis { AxisMarks { _ in AxisValueLabel().font(.custom("Geist-Regular", size: 9)) } }
        }
        .padding(20)
        .tkCard(shadow: .xs)
    }

    private func load() async {
        guard !engine.isDemo, let ws = engine.state.currentWorkspaceId else { return }
        do {
            data = try await engine.query("reports:data", ["wsId": .string(ws), "weeks": .num(weeks), "now": .number(Clock.nowMs),
                                                           "boardId": board == "all" ? .null : .string(board),
                                                           "assigneeId": person == "all" ? .null : .string(person), "label": .null])
            error = nil
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "Reports are part of Pro and Business."
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Team monitoring (features/team/TeamPage.jsx, owners and admins): each person's on-time record
/// and load, with their open and overdue work.
struct TeamScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var days = 30
    @State private var records: [JSONValue] = []
    @State private var loaded = false

    var body: some View {
        let s = engine.state
        let today = T.todayISO()
        let tasks = T.visibleTasks(s, s.userId)
        let people = (s.workspace?.strings("memberIds") ?? []).compactMap { id in s.users[id].map { (id, $0) } }
        Page {
            Text("Team monitoring").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary)
            Text("Who’s on track, who needs support, and the work behind it.").tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.top, 8).padding(.bottom, 16)
            TKSegmented(options: [(30, "30 days", nil), (90, "90 days", nil), (182, "6 months", nil), (365, "1 year", nil)], selection: $days, size: .sm)
                .padding(.bottom, 20)
            let columns = width >= 700 ? [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)] : [GridItem(.flexible())]
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(people, id: \.0) { id, u in
                    let mine = tasks.filter { $0.strings("assigneeIds").contains(id) && !$0.bool("done") }
                    let overdue = mine.filter { ($0.str("dueDate").map { $0 < today }) ?? false }
                    let r = records.first { $0["userId"].string == id }?.object
                    let band = r?.str("band") ?? "new"
                    let look: (String, Color, Color) = band == "support" ? ("Needs support", TK.textDanger, TK.surfaceDangerSubtle)
                        : band == "great" ? ("Doing great", TK.textSuccess, TK.surfaceSuccessSubtle)
                        : band == "track" ? ("On track", TK.textPrimary, TK.surfaceMuted) : ("Not enough to judge", TK.textSecondary, TK.surfaceMuted)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .lg)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(u.string("name")).font(.custom("Geist-Medium", size: 14, relativeTo: .body)).foregroundStyle(TK.textPrimary)
                                Text(u.string("title").isEmpty ? "—" : u.string("title")).tkFont(.meta).foregroundStyle(TK.textTertiary)
                            }
                            Spacer()
                            if loaded || engine.isDemo {
                                Text(look.0).tkFont(.labelSm).foregroundStyle(look.1).padding(.horizontal, 8).padding(.vertical, 2).background(look.2, in: .rect(cornerRadius: 4))
                            }
                        }
                        HStack(alignment: .top, spacing: 12) {
                            stat("\(mine.count)", "open")
                            stat("\(overdue.count)", "overdue", danger: !overdue.isEmpty)
                            stat(r?.num("rate").map { "\(Int(($0 * 100).rounded()))%" } ?? "—", "on time")
                            stat("\(r?.int("done") ?? 0)", "done")
                        }
                        ForEach(overdue.prefix(3), id: \.id) { t in
                            Button { router.go(.task(t.id)) } label: {
                                HStack {
                                    Text(t.string("title")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                                    Spacer()
                                    if let due = dueInfo(t) { TKDueBadge(date: due.label, status: due.status, size: .sm) }
                                }
                                .padding(.vertical, 6).padding(.horizontal, 10).background(TK.row, in: .rect(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .tkCard(shadow: .xs)
                }
            }
        }
        .task(id: days) { await load() }
    }

    private func stat(_ v: String, _ label: String, danger: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(v).font(.custom("Geist-Light", size: 24, relativeTo: .title2)).monospacedDigit().foregroundStyle(danger ? TK.textDanger : TK.textPrimary)
            Text(label).tkFont(.meta).foregroundStyle(TK.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func load() async {
        guard !engine.isDemo, let ws = engine.state.currentWorkspaceId else { return }
        let hour = (Clock.nowMs / 3_600_000).rounded(.down) * 3_600_000
        if let d = try? await engine.query("team:ranking", ["wsId": .string(ws), "days": .num(days), "now": .number(hour), "boardIds": .null]) {
            records = d["records"].array
        }
        loaded = true
    }
}
