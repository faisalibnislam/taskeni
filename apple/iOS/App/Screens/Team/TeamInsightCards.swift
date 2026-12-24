import SwiftUI
import TaskeniKit

/// Team insights: velocity, aging and stuck work, and the on-time rate.
struct TeamPaceCard: View {
    let index: TeamIndex
    let pace: TeamPace
    @Environment(Router.self) private var router
    @State private var open: TeamTaskList?
    @State private var byPerson = false
    @State private var allRates = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TeamTitle("Team insights")
            TeamMeta("Pace, stalled work and reliability · as of \(T.fmtShort(index.today))").padding(.top, 3)
            TeamGrid(minimum: 260, spacing: 12, equalRows: true) { velocity; aging; onTime }.padding(.top, 16)
        }
        .teamCard()
        .teamTasks($open)
        .sheet(isPresented: $allRates) {
            TeamPagedSheet(title: "On-time rate by " + (byPerson ? "person" : "board"), description: "Finished by the due date, last 30 days",
                           items: pace.groups(byPerson: byPerson), noun: byPerson ? "people" : "boards", text: \.name, sorts: [
                               TeamSort("low", "Lowest first") { a, b in Double(a.rate != b.rate ? a.rate - b.rate : b.tasks.count - a.tasks.count) },
                               TeamSort("high", "Highest first") { a, b in Double(a.rate != b.rate ? b.rate - a.rate : b.tasks.count - a.tasks.count) },
                               TeamSort("name", "Name") { a, b in a.name.teamCompare(b.name) },
                           ]) { g, show in rateRow(g, show) }
        }
    }

    private func show(_ title: String, _ tasks: [TeamTask]) { open = TeamTaskList(title, tasks) }

    private var velocity: some View {
        let against = pace.diff > 0 ? "\(pace.diff) above" : pace.diff < 0 ? "\(-pace.diff) below" : "level with"
        return TeamTile(title: "Velocity") {
            TeamTileNote("Completed per week", icon: "chart-column")
        } content: {
            TeamHeadline(value: "\(pace.thisWeek)", caption: "this week · \(against) the 8-week average")
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(pace.weeks, id: \.week.id) { w, done in
                    let now = w.id == 7
                    TeamColumn(count: done.count, height: CGFloat(done.count) / CGFloat(pace.peak) * 60, strong: now,
                               color: now ? TK.stateSuccess : TK.stateSuccess.opacity(0.45), label: "\(done.count) completed, week of \(w.label)") {
                        show("Completed in the week of " + w.label, done)
                    }
                }
            }
            .frame(minHeight: 92, alignment: .bottom).padding(.top, 12)
            TeamWeekLabels(weeks: pace.weeks.map(\.week))
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Median \(strong(TeamMath.days(pace.cycle))) from created to done")
                let b = pace.backlog
                Text("Backlog \(strong(b > 0 ? "+\(b)" : b < 0 ? "−\(-b)" : "±0", b > 0 ? TK.textDanger : TK.textSuccess)) in 14 days \(Text("(\(pace.created14) created, \(pace.done14) done)").foregroundStyle(TK.textTertiary))")
            }
            .tkLine(.bodySm).foregroundStyle(TK.textSecondary).padding(.top, 12)
        }
    }

    private func strong(_ s: String, _ ink: Color = TK.textPrimary) -> Text {
        Text(s).font(TKType.bodySm.with(weight: .medium).font).foregroundStyle(ink)
    }

    private var aging: some View {
        let stuck = pace.stuck, rows = (stuck.isEmpty ? pace.oldest : stuck).prefix(4)
        return TeamTile(title: "Aging & stuck work") {
            TeamTileNote(stuck.isEmpty ? "Nothing stuck" : "\(stuck.count) stuck 7+ days", warns: !stuck.isEmpty)
        } content: {
            TeamHeadline(value: TeamMath.days(pace.medianAge), caption: "median age of open work")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { t in
                    let idle = TeamPace.idle(t, index)
                    TeamInsightRow(t.title, sub: "\(index.keyOrParent(t)) · \(index.boardName(t.boardId))", action: { router.go(.task(t.id)) }) {
                        TeamMeta(idle >= 7 ? "idle " + TeamMath.days(idle) : TeamMath.days(TeamPace.age(t, index)) + " old", color: idle >= 7 ? TK.textWarning : TK.textTertiary)
                    }
                    .teamTaskMenu(t.id)
                }
                if rows.isEmpty { Text("No open work.").tkLine(.bodySm).foregroundStyle(TK.textTertiary) }
            }
            .padding(.top, 8)
        } footer: {
            if stuck.count > 4 {
                TeamAllButton("All \(stuck.count) stuck tasks") { show("Stuck for 7+ days", stuck) }
            } else if stuck.isEmpty && index.live.count > 4 {
                TeamAllButton("All open work by age") { show("Open work, oldest first", pace.oldest) }
            }
        }
    }

    private var onTime: some View {
        let groups = pace.groups(byPerson: byPerson)
        var caption = "nothing with a due date finished in 30 days"
        if let r = pace.rate {
            caption = "finished by the due date, last 30 days" + (pace.previousRate.map { " · " + (r - $0 >= 0 ? "up " : "down ") + "\(abs(r - $0)) pts" } ?? "")
        }
        return TeamTile(title: "On-time rate") {
            TKSegmented(options: [(false, "Boards", nil), (true, "People", nil)], selection: $byPerson, size: .sm)
        } content: {
            TeamHeadline(value: pace.rate.map { "\($0)%" } ?? "—", ink: ink(pace.rate), caption: caption)
                .accessibilityHint(Text("Lowest first. 80%+ is healthy; under 60% means due dates are slipping."))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(groups.prefix(4)) { rateRow($0, show) }
                if groups.isEmpty { Text("Shows up once tasks with due dates get done.").tkLine(.bodySm).foregroundStyle(TK.textTertiary) }
            }
            .padding(.top, 8)
        } footer: {
            if groups.count > 4 { TeamAllButton("All \(TeamMath.grouped(groups.count)) \(byPerson ? "people" : "boards")") { allRates = true } }
        }
    }

    private func ink(_ r: Int?) -> Color {
        guard let r else { return TK.textTertiary }
        return r >= 80 ? TK.textSuccess : r >= 60 ? TK.textWarning : TK.textDanger
    }

    private func rateRow(_ g: TeamPace.Group, _ show: @escaping (String, [TeamTask]) -> Void) -> some View {
        TeamInsightRow(g.name, sub: "\(g.onTime) of \(g.tasks.count) on time", action: { show(g.name + " · finished in the last 30 days", g.tasks) }) {
            HStack(spacing: 12) {
                TeamBar(share: Double(g.rate) / 100, color: g.rate >= 80 ? TK.stateSuccess : g.rate >= 60 ? TK.stateWarning : TK.stateDanger, width: 90)
                TeamFigure("\(g.rate)%", ink: ink(g.rate)).frame(minWidth: 36, alignment: .trailing)
            }
        }
    }
}

/// One bar of a small chart with its count above; tapping it opens the tasks behind it.
struct TeamColumn: View {
    let count: Int
    let height: CGFloat
    var strong = false
    let color: Color
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                TeamMeta("\(count)", color: strong ? TK.textPrimary : TK.textTertiary).monospacedDigit()
                RoundedRectangle(cornerRadius: 3).fill(color).frame(height: max(3, height))
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .bottom).contentShape(.rect)
        }
        .buttonStyle(.plain).allowsHitTesting(count > 0)
        .accessibilityLabel(Text(label))
    }
}

/// Productivity deep dive: throughput by person, where work waits, quality and slippage.
struct TeamDeepDiveCard: View {
    let dive: TeamDeepDive
    @State private var open: TeamTaskList?
    @State private var allStages = false
    @State private var picked: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TeamTitle("Productivity deep dive")
            TeamGrid(minimum: 260, spacing: 16, equalRows: true) { throughput; waits; quality }.padding(.top, 16)
        }
        .teamCard()
        .teamTasks($open)
        .sheet(isPresented: $allStages) {
            TeamPagedSheet(title: "Where work waits", description: "Open work by stage, slowest first", items: dive.stages, noun: "stages", text: \.name, sorts: [
                TeamSort("slow", "Slowest first") { a, b in b.average - a.average },
                TeamSort("most", "Most open") { a, b in Double(b.tasks.count - a.tasks.count) },
                TeamSort("name", "Name") { a, b in a.name.teamCompare(b.name) },
            ]) { g, show in stageRow(g, show) }
        }
    }

    private func show(_ title: String, _ tasks: [TeamTask]) { open = TeamTaskList(title, tasks) }
    private func color(_ s: TeamDeepDive.Series) -> Color { s.index.map { TeamInk.data[$0] } ?? TeamInk.sage300 }

    private var throughput: some View {
        TeamTile(title: "Throughput by person") {
            TeamTileNote("Weekly", icon: "users")
        } content: {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(dive.columns) { column($0) }
            }
            .frame(minHeight: 120, alignment: .bottom).padding(.top, 4)
            TeamWeekLabels(weeks: dive.columns.map(\.week))
        } footer: {
            if dive.series.isEmpty {
                Text("Nothing completed by assigned people in 8 weeks.").tkLine(.bodySm).foregroundStyle(TK.textTertiary).padding(.top, 12)
            } else {
                FlowRow(spacing: 16, lineSpacing: 8) {
                    ForEach(dive.series) { s in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 2).fill(color(s)).frame(width: 8, height: 8)
                            TeamMeta(s.name, color: TK.textSecondary)
                            Text("\(s.total)").tkLine(TKType.meta.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    /// A week's stack: each person's share opens the tasks behind it (thin ones through the week's menu).
    private func column(_ c: TeamDeepDive.Column) -> some View {
        let parts = c.parts.filter { !$0.tasks.isEmpty }
        let h = max(3, CGFloat(c.count) / CGFloat(dive.peak) * 88)
        let room = h - CGFloat(max(0, parts.count - 1))
        return Menu {
            Section("Week of " + c.week.label) {
                ForEach(parts, id: \.series.id) { p in Button("\(p.series.name), \(p.tasks.count)") { show("\(p.series.name) · week of \(c.week.label)", p.tasks) } }
            }
        } label: {
            VStack(spacing: 2) {
                TeamMeta("\(c.count)", color: c.id == 7 ? TK.textPrimary : TK.textTertiary)
                VStack(spacing: 1) {
                    ForEach(parts.reversed(), id: \.series.id) { p in
                        Rectangle().fill(color(p.series)).frame(height: max(2, room * CGFloat(p.tasks.count) / CGFloat(max(1, c.count))))
                    }
                }
                .frame(maxWidth: .infinity).frame(height: h, alignment: .bottom)
                .background(c.count > 0 ? .clear : TeamInk.track).clipShape(.rect(cornerRadius: 3))
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .bottom).contentShape(.rect)
        }
        .buttonStyle(.plain).allowsHitTesting(c.count > 0)
        .accessibilityLabel(Text("\(c.count) completed, week of \(c.week.label)" + (parts.isEmpty ? "" : ": " + parts.map { "\($0.series.name) \($0.tasks.count)" }.joined(separator: ", "))))
    }

    private var waits: some View {
        let worst = dive.worst, slow = (worst?.average ?? 0) >= 5
        return TeamTile(title: "Where work waits") {
            TeamTileNote(worst?.name ?? "Flowing", warns: slow)
        } content: {
            ForEach(dive.stages.prefix(5)) { stageRow($0, show) }
            if dive.stages.isEmpty { Text("No open work.").tkLine(.bodySm).foregroundStyle(TK.textTertiary) }
        } footer: {
            HStack(spacing: 8) {
                if dive.stages.count > 5 { TKButton("All \(TeamMath.grouped(dive.stages.count)) stages", iconRight: "arrow-right", variant: .subtle, size: .sm) { allStages = true } }
                Spacer(minLength: 0)
                TeamMeasured().lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.top, 8)
        }
    }

    private func stageRow(_ g: TeamDeepDive.Stage, _ show: @escaping (String, [TeamTask]) -> Void) -> some View {
        TeamInsightRow(g.name + (g.backlog ? " (not started)" : ""), sub: "\(g.tasks.count) open · \(TeamMath.days(g.average)) avg", action: { show(g.name + " · open", g.tasks) }) {
            TeamBar(share: g.average / dive.stagePeak, color: g.backlog ? TeamInk.sage400 : g.average >= 5 ? TK.stateWarning : TK.stateInfo, width: 110)
        }
    }

    private var quality: some View {
        TeamTile(title: "Quality & slippage") {
            TeamTileNote("Last 30 days", icon: "calendar")
        } content: {
            count("Reopened after done", "Marked done, then reopened", dive.reopened, TK.textWarning, "Reopened after being done")
            count("Due date changed", "Rescheduled after it was set", dive.rescheduled, TK.textWarning, "Due date changed after it was set")
            count("Urgent & high, open 7+ days", "Important work waiting too long", dive.urgentOld, TK.textDanger, "Urgent or high, open 7+ days")
            let sub = dive.pace == nil ? "Needs finished work of both kinds" : "Urgent & high: \(TeamMath.days(dive.urgentDays)) to done · others: \(TeamMath.days(dive.otherDays))"
            TeamInsightRow("Priority respected?", sub: sub) {
                switch dive.pace {
                case .faster: TeamPill("Yes, faster", ink: TK.textSuccess, bg: TK.surfaceSuccessSubtle)
                case .slower: TeamPill("No, slower", ink: TK.textDanger, bg: TK.surfaceDangerSubtle)
                case .same: TeamPill("Same pace", ink: TK.textSecondary, bg: TK.surfaceDefault)
                case nil: TeamPill("Not enough data", ink: TK.textSecondary, bg: TK.surfaceDefault)
                }
            }
        }
    }

    private func count(_ title: String, _ sub: String, _ tasks: [TeamTask], _ ink: Color, _ dialog: String) -> some View {
        TeamInsightRow(title, sub: sub, action: tasks.isEmpty ? nil : { show(dialog, tasks) }) { TeamFigure("\(tasks.count)", ink: tasks.isEmpty ? TK.textTertiary : ink) }
    }
}

/// "How it’s measured ⓘ"
private struct TeamMeasured: View {
    @State private var open = false
    var body: some View {
        Button { open = true } label: { TeamMeta("How it’s measured ⓘ") }
            .buttonStyle(.plain).tkHitSlop()
            .popover(isPresented: $open) {
                Text("Time since each open task entered its current list, grouped by list name across boards.").tkLine(.meta).foregroundStyle(TK.textInverse)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.vertical, 8).frame(width: 240, alignment: .leading)
                    .presentationBackground(TK.surfaceInverse).presentationCompactAdaptation(.popover)
            }
    }
}

/// Team signals: work in progress, unanswered mentions, scope growth, when work gets done.
struct TeamSignalsCard: View {
    let index: TeamIndex
    let sg: TeamSignals
    @State private var open: TeamTaskList?
    @State private var list: Full?

    private enum Full: String, Identifiable { case progress, mentions, growth; var id: String { rawValue } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TeamTitle("Team signals")
            TeamGrid(minimum: 300, spacing: 16, equalRows: true) { progress; mentions; growth; weekdays }.padding(.top, 16)
        }
        .teamCard()
        .teamTasks($open)
        .sheet(item: $list) { which in
            switch which {
            case .progress:
                TeamPagedSheet(title: "Work in progress", description: "Started but not finished, by person", items: sg.inProgress, noun: "people", text: \.person.name, sorts: [
                    TeamSort("most", "Most first") { a, b in Double(b.tasks.count - a.tasks.count) }, TeamSort("name", "Name") { a, b in a.person.name.teamCompare(b.person.name) },
                ]) { progressRow($0, $1) }
            case .mentions:
                TeamPagedSheet(title: "Unanswered mentions", description: "@mentions with no reply after 48 hours", items: sg.mentions, noun: "people", text: \.person.name, sorts: [
                    TeamSort("most", "Most first") { a, b in Double(b.count - a.count) }, TeamSort("oldest", "Oldest first") { a, b in a.oldest - b.oldest },
                ]) { mentionRow($0, $1) }
            case .growth:
                TeamPagedSheet(title: "Scope growth", description: "Tasks added vs finished, last 14 days", items: sg.growth, noun: "boards", text: \.name, sorts: [
                    TeamSort("grow", "Growing most") { a, b in Double((b.created.count - b.done.count) - (a.created.count - a.done.count)) },
                    TeamSort("shrink", "Shrinking most") { a, b in Double((a.created.count - a.done.count) - (b.created.count - b.done.count)) },
                    TeamSort("name", "Name") { a, b in a.board.string("name").teamCompare(b.board.string("name")) },
                ]) { growthRow($0, $1) }
            }
        }
    }

    private func show(_ title: String, _ tasks: [TeamTask]) { open = TeamTaskList(title, tasks) }

    private var progress: some View {
        TeamTile(title: "Work in progress") {
            TeamTileNote(sg.jugglers > 0 ? "\(sg.jugglers) juggling 6+" : "No one juggling", warns: sg.jugglers > 0)
        } content: {
            TeamHeadline(value: TeamMath.tenth(TeamMath.median(sg.inProgress.map { Double($0.tasks.count) }) ?? 0), caption: "tasks in progress per person (median), most first")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sg.inProgress.prefix(4)) { progressRow($0, show) }
                if sg.inProgress.isEmpty { Text("Nothing in progress.").tkLine(.bodySm).foregroundStyle(TK.textTertiary) }
            }
            .padding(.top, 8)
        } footer: { all(sg.inProgress.count, "people", .progress) }
    }

    private var mentions: some View {
        TeamTile(title: "Unanswered mentions") {
            TeamTileNote("After 48 hours", icon: "bell")
        } content: {
            TeamHeadline(value: "\(sg.mentionCount)", ink: sg.mentionCount > 0 ? TK.textWarning : TK.textPrimary,
                         caption: sg.mentionCount > 0 ? "@mentions still waiting for a reply, by person" : "every @mention got a reply within 48 hours")
            VStack(alignment: .leading, spacing: 0) { ForEach(sg.mentions.prefix(4)) { mentionRow($0, show) } }.padding(.top, 8)
        } footer: { all(sg.mentions.count, "people", .mentions) }
    }

    private var growth: some View {
        TeamTile(title: "Scope growth") {
            TeamTileNote(sg.growing > 0 ? "\(sg.growing) growing fast" : "Under control", warns: sg.growing > 0)
        } content: {
            TeamHeadline(value: "\(sg.growing)", ink: sg.growing > 0 ? TK.textDanger : TK.textPrimary, caption: "boards adding 5+ more tasks than they finished, last 14 days")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sg.growth.prefix(4)) { growthRow($0, show) }
                if sg.growth.isEmpty { Text("No boards changed in 14 days.").tkLine(.bodySm).foregroundStyle(TK.textTertiary) }
            }
            .padding(.top, 8)
        } footer: { all(sg.growth.count, "boards", .growth) }
    }

    private var weekdays: some View {
        let peak = CGFloat(max(1, sg.days.map(\.count).max() ?? 1))
        return TeamTile(title: "When work gets done") {
            TeamTileNote("Last 8 weeks", icon: "calendar")
        } content: {
            TeamHeadline(value: sg.busiest ?? "—", caption: sg.completed > 0 ? "busiest day · \(sg.weekendPercent)% done on weekends · \(TeamMath.grouped(sg.completed)) completed" : "nothing completed in 8 weeks")
        } footer: {
            VStack(spacing: 4) {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        let n = sg.days[i].count, day = TeamSignals.weekdays[i]
                        TeamColumn(count: n, height: CGFloat(n) / peak * 80, color: i >= 5 ? TK.stateWarning.opacity(0.7) : TK.stateSuccess.opacity(0.6), label: "\(n) completed on \(day)s") {
                            show("Completed on \(day)s, last 8 weeks", sg.days[i])
                        }
                    }
                }
                HStack(spacing: 8) {
                    ForEach(TeamSignals.weekdays, id: \.self) { Text($0).tkLine(TKType.meta.with(size: 10.5)).foregroundStyle(TK.textTertiary).fixedSize().frame(minWidth: 0, maxWidth: .infinity) }
                }
                .accessibilityHidden(true).dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .frame(minHeight: 110, alignment: .bottom).padding(.top, 12)
        }
    }

    @ViewBuilder private func all(_ n: Int, _ noun: String, _ which: Full) -> some View {
        if n > 4 { TeamAllButton("All \(TeamMath.grouped(n)) \(noun)") { list = which } }
    }

    private func progressRow(_ x: TeamSignals.InProgress, _ show: @escaping (String, [TeamTask]) -> Void) -> some View {
        TeamInsightRow(x.person.name, action: { show(x.person.name + " · in progress", x.tasks) }) { TKAvatar(x.person, size: .xs) } right: {
            TeamFigure(TeamMath.grouped(x.tasks.count), ink: x.tasks.count >= TeamSignals.juggling ? TK.textDanger : TK.textPrimary)
        }
    }

    private func mentionRow(_ x: TeamSignals.Waiting, _ show: @escaping (String, [TeamTask]) -> Void) -> some View {
        TeamInsightRow(x.person.name, sub: "Oldest " + T.fmtShort(TeamIndex.iso(x.oldest)), action: { show(x.person.name + " · unanswered mentions", x.tasks) }) { TKAvatar(x.person, size: .xs) } right: {
            TeamFigure(TeamMath.grouped(x.count), ink: TK.textWarning)
        }
    }

    private func growthRow(_ g: TeamSignals.Growth, _ show: @escaping (String, [TeamTask]) -> Void) -> some View {
        TeamInsightRow(g.name, sub: "\(g.created.count) added · \(g.done.count) done", action: { show(g.name + " · added in 14 days", g.created) }) {
            TeamFigure((g.net > 0 ? "+" : "") + "\(g.net)", ink: g.net >= 5 ? TK.textDanger : g.net < 0 ? TK.textSuccess : TK.textPrimary)
        }
    }
}

/// By person: who has the most overdue and open work, against the team's average.
struct TeamLoadCard: View {
    let index: TeamIndex
    let people: [TeamLoadRow]
    @Environment(Router.self) private var router
    @State private var query = ""
    @State private var sort = "overdue"
    @State private var open: TeamTaskList?
    @State private var everyone = false

    private var average: Double { people.isEmpty ? 0 : Double(people.reduce(0) { $0 + $1.open }) / Double(people.count) }
    private var most: Int { max(1, people.map { $0.open + $0.done }.max() ?? 1) }

    var body: some View {
        let words = query.teamWords, none = index.unassigned
        let cmp = (TeamLoadRow.sorts.first { $0.value == sort } ?? TeamLoadRow.sorts[0]).cmp
        let list = people.filter { p in let hay = (p.name + " " + p.role).lowercased(); return words.allSatisfy { hay.contains($0) } }.teamSorted(cmp)
        VStack(alignment: .leading, spacing: 0) {
            TeamTitle("By person")
            TeamMeta("Who has the most overdue and open work").padding(.top, 4).padding(.bottom, 16)
            if !people.isEmpty {
                HStack(spacing: 8) {
                    TKSearchField(placeholder: "Search \(TeamMath.grouped(people.count)) people", text: $query)
                    TeamSelect(options: TeamLoadRow.sorts.map { .init(id: $0.value, label: $0.label) }, value: sort, label: "Sort by", size: .md) { sort = $0 }.frame(width: 160)
                }
                .padding(.bottom, 12)
            }
            if !words.isEmpty { TeamMeta("\(TeamMath.grouped(list.count)) of \(TeamMath.grouped(people.count)) people").padding(.bottom, 8) }
            if !none.isEmpty && words.isEmpty {
                Button { open = TeamTaskList("Open with no one assigned", none) } label: {
                    HStack(spacing: 8) {
                        TKIcon("user", size: 14).foregroundStyle(TK.textTertiary)
                        Text("\(Text(TeamMath.grouped(none.count)).font(TKType.bodySm.with(weight: .medium).font).foregroundStyle(TK.textPrimary)) open \(none.count == 1 ? "task has" : "tasks have") no one assigned")
                            .tkLine(.bodySm).foregroundStyle(TK.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                        TKIcon("arrow-right", size: 14).foregroundStyle(TK.textTertiary)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))).contentShape(.rect)
                }
                .buttonStyle(.plain).padding(.bottom, 8)
            }
            VStack(spacing: 8) { ForEach(list.prefix(5)) { card($0) } }
            if list.isEmpty {
                Text(people.isEmpty ? "No one on this workspace yet." : "No one matches “\(query.trimmingCharacters(in: .whitespaces))”.").tkLine(.bodySm).foregroundStyle(TK.textTertiary).padding(.top, 12)
            }
            if list.count > 5 { TeamViewAll(count: list.count, noun: words.isEmpty ? "people" : "matches") { everyone = true }.padding(.top, 8) }
        }
        .teamCard().frame(maxHeight: .infinity, alignment: .top)
        .teamTasks($open)
        .sheet(isPresented: $everyone) {
            TeamPagedSheet(title: "By person", description: "\(TeamMath.grouped(people.count)) people · " + (none.isEmpty ? "every open task has someone" : "\(TeamMath.grouped(none.count)) open tasks unassigned"),
                           items: people, noun: "people", text: { $0.name + " " + $0.role }, sorts: TeamLoadRow.sorts) { p, _ in card(p) }
        }
    }

    private func card(_ p: TeamLoadRow) -> some View { TeamLoadPerson(row: p, average: average, most: most) }
}

struct TeamLoadPerson: View {
    let row: TeamLoadRow
    let average: Double
    let most: Int
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.inTeamSheet) private var inSheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let p = row, onTrack = max(0, p.open - p.overdue)
        let parts: [(Int, Color, String)] = [(p.overdue, TK.stateDanger, "overdue"), (onTrack, TK.stateInfo, "on track"), (p.done, TK.stateSuccess, "done")]
        Button {
            guard engine.state.users[p.id] != nil else { return }
            if inSheet { dismiss() }
            router.go(.person(p.id))
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    TKAvatar(p.person)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).tkLine(.control(13)).foregroundStyle(TK.textPrimary)
                        TeamMeta(p.role)
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    switch TeamMath.load(open: Double(p.open), average: average) {
                    case .high: TeamPill("High load", ink: TK.textDanger, bg: TK.surfaceDangerSubtle)
                    case .room: TeamPill("Has room", ink: TK.textSuccess, bg: TK.surfaceSuccessSubtle)
                    case nil: EmptyView()
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(p.open)").tkLine(.teamMetric).foregroundStyle(TK.textPrimary)
                        TeamMeta("open")
                    }
                    .fixedSize()
                }
                TeamSplitBar(parts: parts.map { (Double($0.0) / Double(most), $0.1) })
                HStack(spacing: 16) {
                    ForEach(parts, id: \.2) { n, color, label in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
                            Text("\(n)").tkLine(TKType.meta.with(weight: .medium)).foregroundStyle(label == "overdue" && n > 0 ? TK.textDanger : TK.textPrimary)
                            TeamMeta(label, color: TK.textSecondary)
                        }
                    }
                }
                .monospacedDigit().lineLimit(1)
            }
            .padding(.horizontal, 16).padding(.vertical, 12).teamRow().contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Opens their 1:1 page. The team averages \(TeamMath.tenth(average)) open."))
    }
}

/// Team activity: the last 20 updates on these boards.
struct TeamActivityCard: View {
    let index: TeamIndex
    let acts: [TeamAct]
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                TeamTitle("Team activity")
                Text("\(acts.count)").tkLine(.labelSm).foregroundStyle(TK.textTertiary)
                Spacer(minLength: 0)
                if !acts.isEmpty { TKButton("See all", iconRight: "arrow-right", variant: .subtle, size: .sm) { router.go(.activity) } }
            }
            .frame(minHeight: 30).padding(.bottom, 12)
            if acts.isEmpty {
                TKEmptyState(icon: "inbox", title: "No activity yet", description: "Comments, moves, and edits show up here as your team works.")
                    .padding(20).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                    .padding(.bottom, 20)
            } else {
                TeamScroll(maxHeight: 490, cutBottom: false, bleed: 20, bottom: 32) { ForEach(acts.prefix(20)) { row($0) } }
            }
        }
        .padding(.horizontal, 20).padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).tkCard(shadow: .xs)
    }

    private func row(_ a: TeamAct) -> some View {
        let look = a.look, first = index.person(a.userId)?.first ?? "Someone"
        return Button { router.go(.task(a.task.id)) } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 4) {
                    TKIcon(look.icon, size: 14).foregroundStyle(Color(hex: 0x1B1A14)).frame(width: 28, height: 28).background(Color(hex: look.tint), in: .rect(cornerRadius: 7))
                    RoundedRectangle(cornerRadius: 1).fill(TK.surfaceMuted).frame(width: 2).frame(minHeight: 8, maxHeight: .infinity)
                }
                VStack(alignment: .leading, spacing: 4) {
                    // The task's name keeps to one piece: beside the sentence when it fits, else on its own line.
                    ViewThatFits(in: .horizontal) {
                        Text("\(strong(first)) \(a.text) \(strong(a.task.title))").lineLimit(1)
                        Text("\(strong(first)) \(a.text)\n\(strong(a.task.title))").fixedSize(horizontal: false, vertical: true)
                    }
                    .tkLine(TKType(size: 13, weight: .regular, lineHeight: 1.4, relativeTo: .subheadline)).foregroundStyle(TK.textSecondary)
                    Text("\(index.boardName(a.task.boardId)) · \(T.relTime(a.at))").textCase(.uppercase)
                        .tkLine(TKType(size: 10.5, weight: .regular, lineHeight: 1.2, relativeTo: .caption2)).foregroundStyle(TK.textTertiary)
                }
                .multilineTextAlignment(.leading)
                .padding(.top, 3).padding(.bottom, 12).frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .teamTaskMenu(a.task.id)
    }

    private func strong(_ s: String) -> Text { Text(s).font(TKType.control(13).font).foregroundStyle(TK.textPrimary) }
}
