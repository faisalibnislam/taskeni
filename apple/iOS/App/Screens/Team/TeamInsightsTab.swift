import SwiftUI
import TaskeniKit

/// The Insights tab: logged time against estimates, every board at a glance, the overview, pace,
/// the deep dive, signals, load per person, and the team's activity (TeamAnalytics.jsx).
struct TeamInsightsTab: View {
    let set: TeamInsightSet
    let ranking: ServerQuery
    let days: Int
    let aiOn: Bool
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TeamTimeCard(index: set.index, ranking: ranking, days: days, retry: retry)
            TeamGlanceCard(index: set.index, glance: set.glance, aiOn: aiOn)
            TeamOverviewCard(index: set.index, b: set.breakdown)
            TeamPaceCard(index: set.index, pace: set.pace)
            TeamDeepDiveCard(dive: set.dive)
            TeamSignalsCard(index: set.index, sg: set.signals)
            TeamGrid(minimum: 360) {
                TeamLoadCard(index: set.index, people: set.load)
                TeamActivityCard(index: set.index, acts: set.acts)
            }
        }
    }
}

/// Logged time vs estimate: finished tasks with both, per person; the line marks the estimate.
struct TeamTimeCard: View {
    let index: TeamIndex
    let ranking: ServerQuery
    let days: Int
    let retry: () -> Void
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let records = ranking.value.map(TeamRankingData.init)?.records
        let rows = (records ?? []).filter { $0.estimated > 0 && index.person($0.userId) != nil }.teamSorted { $1.logged / $1.estimated - $0.logged / $0.estimated }
        let most = max(1.5, rows.map { $0.logged / $0.estimated }.max() ?? 0)
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("Logged time vs estimate", note: "Finished in the last " + TeamPeriod.label(days), info: "Tasks with an estimate and logged time. The line marks the estimate.")
            if let why = ranking.failure {
                TKErrorState(title: "Couldn’t load the logged time", description: why, action: ("Try again", retry))
            } else if rows.isEmpty {
                TeamEmpty(records == nil ? "Loading…" : "No finished tasks with both an estimate and logged time in this period.")
            } else {
                TeamScroll(maxHeight: 360) {
                    TeamGrid(minimum: 380, spacing: 24, lineSpacing: 8, fill: true) { ForEach(rows) { row($0, most) } }
                }
            }
        }
        .teamCard()
    }

    @ViewBuilder private func row(_ r: TeamRecord, _ most: Double) -> some View {
        if let u = index.person(r.userId) {
            let ratio = r.logged / r.estimated, over = ratio > 1.25
            Button { router.go(.person(u.id)) } label: {
                let name = Text(u.name).tkLine(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                let hours = TeamMeta(TeamMath.minutes(r.logged) + " / " + TeamMath.minutes(r.estimated), color: over ? TK.textWarning : TK.textSecondary).monospacedDigit().lineLimit(1)
                HStack(spacing: 12) {
                    TKAvatar(u, size: .xs).frame(width: 24, alignment: .leading)
                    if textSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 8) { name; hours; bar(ratio, most, over) }
                    } else {
                        name.frame(width: 130, alignment: .leading)
                        bar(ratio, most, over)
                        hours.fixedSize().frame(minWidth: 92, alignment: .trailing)
                    }
                }
                .padding(8).contentShape(.rect)
            }
            .buttonStyle(TeamRowStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(u.name): \(TeamMath.minutes(r.logged)) logged of \(TeamMath.minutes(r.estimated)) estimated"))
            .accessibilityAddTraits(.isButton)
        }
    }

    private func bar(_ ratio: Double, _ most: Double, _ over: Bool) -> some View {
        GeometryReader { g in
            RoundedRectangle(cornerRadius: 4).fill(TK.surfacePage)
                .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 4).fill(over ? TK.stateWarning : TeamInk.data[2]).frame(width: g.size.width * min(1, ratio / most)) }
                .overlay(alignment: .topLeading) { RoundedRectangle(cornerRadius: 1).fill(TK.textPrimary).frame(width: 2, height: 14).offset(x: g.size.width / most, y: -3) }
        }
        .frame(maxWidth: .infinity).frame(height: 8)
    }
}

/// Every board at a glance: the week's totals, an optional summary by Keni AI, and one row per
/// board with its week and its last 14 days.
struct TeamGlanceCard: View {
    let index: TeamIndex
    let glance: TeamGlance
    let aiOn: Bool
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var open: TeamTaskList?
    @State private var everything = false
    @State private var prose: String?
    @State private var busy = false

    var body: some View {
        let g = glance
        VStack(alignment: .leading, spacing: 0) {
            TeamFlex {
                TeamTitle("Every board at a glance")
                if aiOn { TKButton(busy ? "Keni AI is writing…" : prose == nil ? "Summarise" : "Rewrite summary", icon: "keni-ai", variant: .keni, size: .sm, action: summarise).disabled(busy) }
            }
            TeamMeta("This week \(T.fmtShort(g.from)) – \(T.fmtShort(g.to)) · lines show the last 14 days").padding(.top, 3)
            TeamGrid(minimum: 120, spacing: 8) {
                tile(g.done, "Done", "Done this week", ink: TK.textSuccess, bg: TK.surfaceSuccessSubtle)
                tile(g.slipped, "Missed this week", "Missed this week", ink: TK.textDanger, bg: TK.surfaceDangerSubtle)
                tile(g.started, "Started", "Started this week", ink: TK.textInfo, bg: TK.surfaceInfoSubtle)
                tile(g.created, "New", "Created this week", ink: TK.textPrimary, bg: TK.surfacePage)
            }
            .padding(.top, 16)
            if let prose {
                (Text(prose).foregroundStyle(TK.textPrimary) + Text(" (by Keni AI)").foregroundStyle(TK.textTertiary)).tkLine(.bodySm)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
            }
            if g.rows.isEmpty {
                Text("No boards yet. Create one and its tasks show up here.").tkLine(.bodySm).foregroundStyle(TK.textTertiary).padding(.top, 16)
            } else if g.rows.count > 3 {
                // Three rows show with the top of the next one peeking out; the rest scroll, to the card's edge.
                TeamScroll(maxHeight: 378, spacing: 12, cutTop: false, cutBottom: false, bleed: 0, bottom: 18) { ForEach(g.rows.prefix(12)) { row($0) { t, ts in open = TeamTaskList(t, ts) } } }
                    .padding(.top, 16).padding(.bottom, -18)
            } else {
                VStack(spacing: 12) { ForEach(g.rows) { row($0) { t, ts in open = TeamTaskList(t, ts) } } }.padding(.top, 16)
            }
            if g.rows.count > 12 { TeamViewAll(count: g.rows.count, noun: "boards") { everything = true }.padding(.top, 34) }
        }
        .teamCard()
        .teamTasks($open)
        .sheet(isPresented: $everything) {
            TeamPagedSheet(title: "Every board at a glance", description: "\(TeamMath.grouped(g.rows.count)) boards · this week and the last 14 days", items: g.rows, noun: "boards", text: \.name,
                           sorts: sorts) { r, show in row(r, show: show) }
        }
    }

    private var sorts: [TeamSort<TeamGlance.Row>] {
        let h = index.healthById
        let order = h.mapValues { (rank: $0.status.rank, score: $0.score, open: $0.open) }
        return [
            TeamSort("risk", "Needs help first") { a, b in
                let x = order[a.board.id], y = order[b.board.id]
                return (x?.rank ?? 3) != (y?.rank ?? 3) ? Double((x?.rank ?? 3) - (y?.rank ?? 3)) : (x?.score ?? 0) - (y?.score ?? 0)
            },
            TeamSort("open", "Most open") { a, b in Double((order[b.board.id]?.open ?? 0) - (order[a.board.id]?.open ?? 0)) },
            TeamSort("name", "Name") { a, b in a.board.string("name").teamCompare(b.board.string("name")) },
        ]
    }

    private func tile(_ tasks: [TeamTask], _ label: String, _ title: String, ink: Color, bg: Color) -> some View {
        Button { open = TeamTaskList(title, tasks) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(tasks.count)").tkLine(.teamMetric).foregroundStyle(tasks.isEmpty ? TK.textPrimary : ink)
                Text(label).tkLine(.labelSm).foregroundStyle(TK.textSecondary)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(tasks.isEmpty ? TK.surfacePage : bg, in: .rect(cornerRadius: 7)).contentShape(.rect)
        }
        .buttonStyle(.plain).allowsHitTesting(!tasks.isEmpty)
        .accessibilityLabel(Text("\(tasks.count) \(label)"))
    }

    private func row(_ r: TeamGlance.Row, show: @escaping (String, [TeamTask]) -> Void) -> some View {
        TeamGlanceRow(row: r, health: index.healthById[r.id], peak: glance.peak, show: show)
    }

    private func summarise() {
        busy = true
        Task {
            defer { busy = false }
            do {
                let r = try await engine.teamAction("ai:weeklyProse", ["wsId": .string(engine.state.currentWorkspaceId ?? ""), "facts": .string(glance.facts(index))])
                prose = r["text"].string
            } catch { toasts.push(Toast(tone: .error, title: "Couldn't write the summary", description: error.localizedDescription)) }
        }
    }
}

/// One board: its health, this week's chips, its size, and its done, open and overdue lines.
struct TeamGlanceRow: View {
    let row: TeamGlance.Row
    let health: TeamIndex.BoardHealth?
    let peak: Int
    let show: (String, [TeamTask]) -> Void
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inTeamSheet) private var inSheet

    var body: some View {
        let name = row.name
        VStack(alignment: .leading, spacing: 12) {
            TeamFlex(spacing: 8) {
                TKBoardIcon(board: row.board, size: .sm)
                Text(name).tkLine(TKType.label.with(size: 13)).foregroundStyle(TK.textPrimary).lineLimit(1)
                if let health { TeamPill(health.status, text: health.open > 0 ? health.status.label : "All done").accessibilityHint(Text(health.why.joined(separator: ", "))) }
                Color.clear.frame(height: 1).teamFlex(basis: 0, grow: 1)
                if !row.week.done.isEmpty || !row.week.slipped.isEmpty { TeamMeta("This week") }
                chip(row.week.done, "done", TK.textSuccess, TK.surfaceSuccessSubtle)
                chip(row.week.slipped, "missed", TK.textDanger, TK.surfaceDangerSubtle)
                Text("\(row.total) \(row.total == 1 ? "task" : "tasks") · \(row.percent)% done").tkLine(.labelSm).foregroundStyle(TK.textTertiary).padding(.leading, 8)
            }
            HStack(spacing: 12) {
                spark(row.done, "done", TK.stateSuccess, TK.textSuccess)
                spark(row.open, "open", TK.stateInfo, TK.textInfo)
                spark(row.overdue, "overdue", TK.stateDanger, row.overdue.last ?? 0 > 0 ? TK.textDanger : TK.textTertiary)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).teamRow()
        .contentShape(.rect)
        .onTapGesture(perform: openBoard)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(name))
        .accessibilityAction(named: Text("Open the board"), openBoard)
        .contextMenu { Button("Open", systemImage: "arrow.up.right", action: openBoard) }
    }

    private func openBoard() {
        if inSheet { dismiss() }
        router.go(.board(row.id, view: nil))
    }

    @ViewBuilder private func chip(_ tasks: [TeamTask], _ label: String, _ ink: Color, _ bg: Color) -> some View {
        if !tasks.isEmpty {
            Button { show("\(row.name) · \(label) this week", tasks) } label: {
                Text("\(tasks.count) \(label)").tkLine(.labelSm).monospacedDigit().foregroundStyle(ink).padding(.horizontal, 8).frame(minHeight: 22)
                    .background(bg, in: .rect(cornerRadius: 4)).contentShape(.rect)
            }
            .buttonStyle(.plain).tkHitSlop(36)
            .accessibilityLabel(Text("Show \(tasks.count) \(label) on \(row.name) this week"))
        }
    }

    private func spark(_ values: [Int], _ label: String, _ color: Color, _ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text("\(values.last ?? 0)").font(TKType.control(13).font).foregroundStyle(ink) + Text(" " + label).font(TKType.control(13, .regular).font).foregroundStyle(TK.textSecondary))
                .padding(.vertical, -1.95) // a line height of 1, as on the web
            TeamSpark(values: values, peak: peak, color: color).frame(height: 30)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(values.last ?? 0) \(label), \(values.first ?? 0) two weeks ago"))
    }
}

/// A small filled line on the shared scale (the web's 76 × 30 sparkline).
struct TeamSpark: View {
    let values: [Int]
    let peak: Int
    let color: Color

    var body: some View {
        Canvas { c, size in
            let points = values.enumerated().map { i, v in
                CGPoint(x: CGFloat(i) / CGFloat(max(1, values.count - 1)) * size.width, y: 29 - CGFloat(v) / CGFloat(peak) * 25)
            }
            guard let first = points.first else { return }
            c.stroke(Path { $0.move(to: CGPoint(x: 0, y: 29)); $0.addLine(to: CGPoint(x: size.width, y: 29)) }, with: .color(TK.textPrimary.opacity(0.18)), lineWidth: 1)
            var line = Path()
            line.move(to: first)
            points.dropFirst().forEach { line.addLine(to: $0) }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: 29)); area.addLine(to: CGPoint(x: 0, y: 29)); area.closeSubpath()
            c.fill(area, with: .color(color.opacity(0.22)))
            c.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Team overview: the whole count, when open work is due, and how urgent it is.
struct TeamOverviewCard: View {
    let index: TeamIndex
    let b: TeamBreakdown
    @Environment(Router.self) private var router
    @State private var open: TeamTaskList?

    private struct Part: Identifiable { let label: String; let tasks: [TeamTask]; let color: Color; var ink: Color = TK.textPrimary; var title: String?; var id: String { label } }

    var body: some View {
        let boards = index.boards.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    TeamTitle("Team overview")
                    TeamMeta("\(boards) \(boards == 1 ? "board" : "boards") · \(index.state.workspace?.strings("memberIds").count ?? 0) people · as of \(T.fmtLong(index.today))")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TKIconButton("arrow-right", label: "Open all boards", size: .sm) { router.go(.boards) }
            }
            .padding(.bottom, 20)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(b.total)").tkLine(TKType.metric.with(tracking: -0.055)).foregroundStyle(TK.textPrimary)
                Text("tasks across \(boards) \(boards == 1 ? "board" : "boards") · \(b.donePercent)% done").tkLine(.label).foregroundStyle(TK.textTertiary)
            }
            .accessibilityElement(children: .combine)
            TeamGrid(minimum: 260, spacing: 12) {
                tile("When open work is due", b.live.count, "open tasks", [
                    Part(label: "Overdue", tasks: b.overdue, color: TK.stateDanger, ink: TK.textDanger),
                    Part(label: "Due in 7 days", tasks: b.soon, color: TK.stateWarning, title: "Due in the next 7 days"),
                    Part(label: "Due later", tasks: b.later, color: TK.stateInfo),
                    Part(label: "No due date", tasks: b.undated, color: TeamInk.sage300, title: "Open, no due date"),
                ])
                tile("How urgent it is", b.urgent.count + b.high.count, "urgent or high", ink: b.urgent.isEmpty ? TK.textPrimary : TK.textDanger, [
                    Part(label: "Urgent", tasks: b.urgent, color: TK.stateDanger, ink: TK.textDanger, title: "Urgent, open"),
                    Part(label: "High", tasks: b.high, color: TK.stateWarning, title: "High priority, open"),
                    Part(label: "Medium", tasks: b.medium, color: TK.stateInfo, title: "Medium priority, open"),
                    Part(label: "Low or none", tasks: b.low, color: TeamInk.sage300, title: "Low or no priority, open"),
                ])
            }
            .padding(.top, 16)
        }
        .teamCard(24)
        .teamTasks($open)
    }

    private func tile(_ title: String, _ value: Int, _ caption: String, ink: Color = TK.textPrimary, _ parts: [Part]) -> some View {
        let total = Double(max(1, parts.reduce(0) { $0 + $1.tasks.count }))
        return VStack(alignment: .leading, spacing: 0) {
            Text(title).tkLine(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(value)").tkLine(.teamMetric).foregroundStyle(ink)
                TeamMeta(caption)
            }
            .padding(.top, 8).accessibilityElement(children: .combine)
            TeamSplitBar(parts: parts.map { (Double($0.tasks.count) / total, $0.color) }).padding(.top, 12).padding(.bottom, 8)
            ForEach(parts) { p in
                Button { open = TeamTaskList(p.title ?? p.label, p.tasks) } label: {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(p.color).frame(width: 8, height: 8)
                        Text(p.label).tkLine(.bodySm).foregroundStyle(TK.textSecondary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        TeamFigure("\(p.tasks.count)", ink: p.tasks.isEmpty ? TK.textTertiary : p.ink)
                    }
                    .padding(8).contentShape(.rect)
                }
                .buttonStyle(TeamRowStyle()).allowsHitTesting(!p.tasks.isEmpty).padding(.horizontal, -8)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).teamRow()
    }
}
