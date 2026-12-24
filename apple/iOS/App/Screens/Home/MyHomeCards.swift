import SwiftUI
import TaskeniKit

/// The cards about my own work (MyHome.jsx), in pairs on wide pages, one column on phones.
struct MyHomeCards: View {
    @Environment(Engine.self) private var engine
    @Environment(\.pageWidth) private var width

    var body: some View {
        let d = MineData(engine.state)
        VStack(spacing: 16) {
            pair { WeekAheadCard(d: d) } _: { WaitingCard(d: d) }
            pair { DoneLatelyCard(d: d) } _: { TrackRecordCard() }
            pair { MyTimeCard(d: d) } _: { MyBoardsCard(boards: d.myBoards) }
            FollowingCard(follow: d.follow)
        }
    }

    /// `repeat(auto-fit, minmax(min(100%, 440px), 1fr))`: side by side, equally tall, when both get 440.
    @ViewBuilder private func pair<A: View, B: View>(@ViewBuilder _ a: () -> A, @ViewBuilder _ b: () -> B) -> some View {
        if width - 2 * TKSpace.pagePadX(width: width) >= 2 * 440 + 16 {
            HStack(alignment: .top, spacing: 16) { a(); b() }.fixedSize(horizontal: false, vertical: true)
        } else {
            a()
            b()
        }
    }
}

// MARK: shared parts

private enum MyInk {
    static let data2 = Color(light: 0xA9D0D4, dark: 0x97C3C7)
    static let data3 = Color(light: 0xB4D18E, dark: 0xA3C27E)
    static let sage300 = Color(light: 0xB4BCB6, dark: 0x414845)
}

/// A card's frame and head. A `wide` control (a segmented switch) gets its own row.
private struct MyCard<Control: View, Content: View>: View {
    let title: String
    var note: String?
    var info: String?
    var wide = false
    @ViewBuilder let control: Control
    @ViewBuilder let content: Content

    init(_ title: String, note: String? = nil, info: String? = nil, wide: Bool = false,
         @ViewBuilder control: () -> Control = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title; self.note = note; self.info = info; self.wide = wide; self.control = control(); self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(title.uppercased()).tkFont(.section).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                            if let info { TKInfoTip(info) }
                        }
                        if let note { Text(note).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !wide { control }
                }
                if wide { control }
            }
            .padding(.bottom, 16)
            content
        }
        .padding(21)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tkCard(shadow: .xs)
    }
}

private struct MyEmpty: View {
    let text: String
    var body: some View { Text(text).tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(.vertical, 16) }
}

private struct MyRowBox: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.vertical, 8).padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
            .background(TK.row, in: .rect(cornerRadius: 6)).contentShape(.rect)
    }
}

/// A task as two lines, title over what it's about (`TaskRow`).
private struct MyTaskRow: View {
    let task: Doc
    let detail: String
    var danger = false
    var people: [Doc] = []
    var max = 3
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        Button { router.openTask(task.id, engine) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.string("title")).tkFont(.control(13)).lineHeight(.multiple(factor: 1.3)).foregroundStyle(TK.textPrimary)
                    Text(WorkText.join([WorkText.parentLabel(engine.state, task), detail])).tkFont(.meta).foregroundStyle(danger ? TK.textDanger : TK.textTertiary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !people.isEmpty {
                    TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: max, size: .xs)
                }
            }
            .modifier(MyRowBox())
        }
        .buttonStyle(.plain)
        .workTaskMenu(task.id)
    }
}

// MARK: My week ahead

private struct WeekAheadCard: View {
    let d: MineData
    @State private var open: HomeTaskSet?

    var body: some View {
        MyCard("My week ahead", note: "Next 7 days") {
            if !d.overdue.isEmpty {
                Button { open = HomeTaskSet(title: "Your overdue tasks", ids: d.overdue.map(\.id)) } label: {
                    HStack(spacing: 4) { TKIcon("triangle-alert", size: 14); Text("\(d.overdue.count) overdue") }
                        .tkFont(.control(13)).foregroundStyle(TK.textDanger).padding(.horizontal, 13).frame(minHeight: 28).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop()
            }
        } content: {
            HStack(alignment: .bottom, spacing: 8) { ForEach(d.week.indices, id: \.self) { bar($0, d.week[$0]) } }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .frame(minHeight: 180, alignment: .bottom)
        }
        .sheet(item: $open) { HomeTaskListDialog(set: $0) }
    }

    private func bar(_ i: Int, _ x: MineData.Day) -> some View {
        let n = x.tasks.count
        return Button {
            open = HomeTaskSet(title: "Due " + (i == 0 ? "today" : i == 1 ? "tomorrow" : x.dow + " " + T.fmtShort(x.iso)), ids: x.tasks.map(\.id))
        } label: {
            VStack(spacing: 8) {
                Text(n > 0 ? "\(n)" : " ").tkFont(.labelSm).monospacedDigit().foregroundStyle(TK.textPrimary)
                Color.clear.frame(maxWidth: 40 / 0.7).frame(height: Swift.max(n > 0 ? 6 : 2, CGFloat(n) / CGFloat(d.weekMax) * 110))
                    .overlay { GeometryReader { g in
                        RoundedRectangle(cornerRadius: 4).fill(i == 0 ? TK.textPrimary : x.weekend ? MyInk.sage300 : MyInk.data2)
                            .frame(width: min(40, g.size.width * 0.7)).frame(maxWidth: .infinity)
                    } }
                Text(i == 0 ? "Today" : x.dow).tkFont(.meta).foregroundStyle(i == 0 ? TK.textPrimary : TK.textTertiary)
                Text("\(x.day)").tkFont(.meta).foregroundStyle(TK.textTertiary)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(n == 0)
        .accessibilityLabel(Text((i == 0 ? "Today" : x.dow + " " + T.fmtShort(x.iso)) + ": \(n) due"))
    }
}

// MARK: Waiting on me

private struct WaitingCard: View {
    let d: MineData
    @State private var picked: String?
    @Environment(Engine.self) private var engine

    var body: some View {
        let s = engine.state
        let tab = picked ?? (!d.blocking.isEmpty || d.review.isEmpty ? "blocking" : "review")
        MyCard("Waiting on me", info: "Work others can’t start until yours is done, and tasks waiting for your sign-off.", wide: true) {
            TKSegmented(options: [("blocking", "Holding up \(d.blocking.count)", nil), ("review", "To sign off \(d.review.count)", nil)],
                        selection: Binding(get: { tab }, set: { picked = $0 }), size: .sm, fullWidth: true)
        } content: {
            CutScroll {
                if tab == "blocking" {
                    ForEach(d.blocking, id: \.task.id) { x in
                        let people = people(x.waiting, s)
                        MyTaskRow(task: x.task, detail: "Holding up " + x.waiting.map { w in WorkText.parent(s, w) != nil || w.string("key").isEmpty ? w.string("title") : w.string("key") }.joined(separator: ", ")
                                  + (people.isEmpty ? "" : " for " + people.map { WorkText.first($0.string("name")) }.joined(separator: ", ")),
                                  danger: dueInfo(x.task)?.status == "overdue", people: people)
                    }
                    if d.blocking.isEmpty { MyEmpty(text: "None of your tasks is holding anyone up.") }
                } else {
                    ForEach(d.review, id: \.id) { t in
                        MyTaskRow(task: t, detail: WorkText.join([s.lists[t.string("listId")]?.string("name"), s.boards[t.string("boardId")]?.string("name"),
                                                                 "moved " + T.relTime(t.num("updatedAt") ?? t.num("createdAt") ?? Clock.nowMs)]),
                                  people: people([t], s), max: 2)
                    }
                    if d.review.isEmpty { MyEmpty(text: "Nothing you asked for is waiting in review.") }
                }
            }
        }
    }

    private func people(_ tasks: [Doc], _ s: AppState) -> [Doc] {
        var seen = Set<String>()
        return tasks.flatMap { $0.strings("assigneeIds") }.filter { seen.insert($0).inserted }.compactMap { s.users[$0] }
    }
}

// MARK: Done lately

private struct DoneLatelyCard: View {
    let d: MineData
    @Environment(Engine.self) private var engine

    var body: some View {
        let n = d.doneWeek.count
        let top = CGFloat(max(1, d.weeks.map(\.n).max() ?? 1))
        MyCard("Done lately", note: "Last 7 days · " + d.versus, info: "“Usual” is your middle week of the 7 before.") {
            HStack(alignment: .bottom, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(n)").font(.custom("Geist-Light", size: 44, relativeTo: .largeTitle)).tracking(-1.76).monospacedDigit()
                        .lineHeight(.multiple(factor: 1)).foregroundStyle(TK.textPrimary)
                    Text(n == 1 ? "task this week" : "tasks this week").tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
                .fixedSize()
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(d.weeks.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3).fill(i == 7 ? TK.textPrimary : MyInk.data3).frame(height: max(3, CGFloat(d.weeks[i].n) / top * 52))
                    }
                }
                .frame(height: 52, alignment: .bottom)
                .accessibilityElement().accessibilityLabel(Text("Tasks finished each week, the last 8 weeks: " + d.weeks.map { "\($0.n)" }.joined(separator: ", ")))
            }
            .padding(.bottom, 16)
            CutScroll(maxHeight: 220) {
                ForEach(d.doneWeek, id: \.id) { t in
                    MyTaskRow(task: t, detail: WorkText.join([engine.state.boards[t.string("boardId")]?.string("name"), "done " + T.relTime(t.num("completedAt") ?? Clock.nowMs)]))
                }
                if n == 0 { MyEmpty(text: "Nothing finished in the last 7 days yet.") }
            }
        }
    }
}

// MARK: My track record

/// My own band and on-time rate (`team:ranking`, src/shared/team.ts). Only I see it here.
struct TrackRecordCard: View {
    @Environment(Engine.self) private var engine
    @State private var days = 30
    @State private var record: Doc?
    @State private var failed: String?
    @State private var tries = 0

    static let periods: [(days: Int, label: String)] = [(30, "30 days"), (90, "90 days"), (182, "6 months"), (365, "1 year")]

    var body: some View {
        MyCard("My track record", note: "Last \(Self.periods.first { $0.days == days }?.label ?? "") · only you",
               info: "Your tasks due in this period: how many were finished on time, and what is overdue now.", wide: true) {
            TKSegmented(options: Self.periods.map { ($0.days, $0.label, nil) }, selection: $days, size: .sm, fullWidth: true)
        } content: {
            if let r = record {
                let band = TrackBand(r.string("band"))
                HStack(spacing: 16) {
                    Text(r.num("rate").map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                        .font(.custom("Geist-Light", size: 44, relativeTo: .largeTitle)).tracking(-1.76).monospacedDigit().lineHeight(.multiple(factor: 1))
                        .foregroundStyle(band.ink).fixedSize()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(band.label).tkFont(.label).foregroundStyle(TK.textPrimary)
                        Text(TrackBand.reason(r) + " · " + band.rule).tkFont(.meta).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 12).padding(.horizontal, 16)
                .background(band.bg, in: .rect(cornerRadius: 7))
                .padding(.bottom, 16)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 12) {
                    stat(r, "due", "due"); stat(r, "onTime", "on time"); stat(r, "late", "finished late", danger: true)
                    stat(r, "overdueNow", "overdue now", danger: true); stat(r, "done", "done")
                }
            } else if let failed {
                TKErrorState(title: "Couldn’t load your record", description: failed, action: ("Try again", { tries += 1 }))
            } else {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Working out your record…") }
                    .tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(.vertical, 20).accessibilityElement(children: .combine)
            }
        }
        .task(id: "\(days)|\(tries)|\(engine.state.currentWorkspaceId ?? "")") { await load() }
    }

    private func load() async {
        record = nil; failed = nil
        guard !engine.isDemo, let ws = engine.state.currentWorkspaceId else { return }
        let hour = (Clock.nowMs / 3_600_000).rounded(.down) * 3_600_000
        do {
            let data = try await engine.query("team:ranking", ["wsId": .string(ws), "days": .num(days), "now": .number(hour), "boardIds": .null])
            guard !Task.isCancelled else { return }
            let mine = data["records"].array.first { $0["userId"].string == engine.state.userId }?.object
            if let mine { record = mine } else { failed = "There’s no record for you in this workspace yet." }
        } catch { if !Task.isCancelled { failed = WorkText.error(error) } }
    }

    private func stat(_ r: Doc, _ key: String, _ label: String, danger: Bool = false) -> some View {
        let n = r.int(key) ?? 0
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(n)").font(.custom("Geist-Light", size: 24, relativeTo: .title2)).tracking(-0.72).monospacedDigit().lineHeight(.multiple(factor: 1))
                .foregroundStyle(danger && n > 0 ? TK.textDanger : TK.textPrimary)
            Text(label).tkFont(.meta).foregroundStyle(TK.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// `BANDS`, `BAND_LOOK` and `bandReason` (src/shared/team.ts, team/teamStyle.js).
struct TrackBand {
    let label: String, rule: String, ink: Color, bg: Color

    init(_ band: String) {
        (label, rule, ink, bg) = switch band {
        case "great": ("Doing great", "90% or more on time, and nothing overdue now", TK.textSuccess, TK.surfaceSuccessSubtle)
        case "track": ("On track", "Between the other two", TK.textPrimary, TK.surfaceMuted)
        case "support": ("Needs support", "Under 60% on time, or 3 or more overdue now", TK.textDanger, TK.surfaceDangerSubtle)
        default: ("Not enough to judge", "Fewer than 5 tasks due in this period", TK.textSecondary, TK.surfaceMuted)
        }
    }

    static func reason(_ r: Doc) -> String {
        let due = r.int("due") ?? 0, overdue = r.int("overdueNow") ?? 0
        if r.str("band") == "new" || due == 0 { return due > 0 ? "Only \(due) due so far" : "Nothing due yet" }
        return "\(Int((Double(r.int("onTime") ?? 0) / Double(due) * 100).rounded()))% on time · " + (overdue > 0 ? "\(overdue) overdue now" : "nothing overdue")
    }
}

// MARK: My time this week

private struct MyTimeCard: View {
    let d: MineData
    @Environment(Router.self) private var router

    var body: some View {
        let total = d.timeTotal
        let top = max(60, d.timeDays.map(\.min).max() ?? 0)
        let today = T.todayISO()
        MyCard("My time this week", note: total > 0 ? MineData.fmtMin(total) + " since Monday" : "None since Monday") {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(d.timeDays, id: \.iso) { x in
                    VStack(spacing: 4) {
                        Text(x.min > 0 ? MineData.fmtMin(x.min) : " ").tkFont(.meta).monospacedDigit().foregroundStyle(TK.textSecondary)
                        Color.clear.frame(height: max(2, x.min / top * 70)).overlay { GeometryReader { g in
                            RoundedRectangle(cornerRadius: 4).fill(x.iso == today ? TK.textPrimary : MyInk.data3)
                                .frame(width: min(40, g.size.width * 0.7)).frame(maxWidth: .infinity)
                        } }
                        Text(T.dow[T.weekday(x.iso)]).tkFont(.meta).foregroundStyle(x.iso == today ? TK.textPrimary : TK.textTertiary)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
            }
            .frame(minHeight: 120, alignment: .bottom)
            .padding(.bottom, 12)
            .accessibilityElement().accessibilityLabel(Text("Time logged each day this week: " + d.timeDays.map { MineData.fmtMin($0.min) }.joined(separator: ", ")))
            if !d.timeBoards.isEmpty {
                VStack(spacing: 8) { ForEach(d.timeBoards.prefix(4), id: \.board.id) { board($0.board, $0.min, total) } }.padding(.bottom, 12)
            }
            estimate
                .tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private var estimate: Text {
        guard d.estN > 0 else { return Text("Estimate a task and log time on it to compare the two here.") }
        let ratio = d.est > 0 ? d.logged / d.est : 0
        let strong = { (m: Double, warn: Bool) in Text(MineData.fmtMin(m)).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(warn ? TK.textWarning : TK.textPrimary) }
        return Text("On the \(d.estN) \(d.estN == 1 ? "task" : "tasks") you finished in 30 days with an estimate, you logged \(strong(d.logged, ratio > 1.25)) against \(strong(d.est, false)) estimated (\(Int((ratio * 100).rounded()))%).")
    }

    /// `20px 1fr 1.2fr 48px`.
    private func board(_ b: Doc, _ m: Double, _ total: Double) -> some View {
        Button { router.go(.board(b.id, view: nil)) } label: {
            HStack(spacing: 12) {
                TKBoardIcon(board: b, size: .xs).frame(width: 20, alignment: .leading)
                FlexWrap(spacing: 12) {
                    Text(b.string("name")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).flex(1, basis: 0)
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 3).fill(TK.surfacePage).overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(MyInk.data3).frame(width: g.size.width * (total > 0 ? m / total : 0))
                        }
                    }
                    .frame(height: 6).flex(1.2, basis: 0)
                }
                Text(MineData.fmtMin(m)).tkFont(.meta).monospacedDigit().foregroundStyle(TK.textTertiary).frame(minWidth: 48, alignment: .trailing)
            }
            .padding(4).contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text(b.string("name") + ", " + MineData.fmtMin(m)))
    }
}

// MARK: My boards

private struct MyBoardsCard: View {
    let boards: [MineData.Health]
    @Environment(Router.self) private var router

    var body: some View {
        MyCard("My boards") {
            CutScroll {
                ForEach(boards, id: \.board.id) { row($0) }
                if boards.isEmpty { MyEmpty(text: "You aren’t on any boards yet.") }
            }
        }
    }

    private func row(_ h: MineData.Health) -> some View {
        let look = MineData.healthLook(h.status)
        return Button { router.go(.board(h.board.id, view: nil)) } label: {
            HStack(spacing: 12) {
                TKBoardIcon(board: h.board, size: .sm)
                VStack(alignment: .leading, spacing: 3) {
                    Text(h.board.string("name")).tkFont(.control(13)).lineHeight(.multiple(factor: 1.2)).foregroundStyle(TK.textPrimary)
                    Text((h.mineOpen > 0 ? "\(h.mineOpen) of yours open" + (h.mineOverdue > 0 ? ", \(h.mineOverdue) overdue" : "") : "Nothing of yours open") + " · \(h.open) open in all")
                        .tkFont(.meta).foregroundStyle(h.mineOverdue > 0 ? TK.textDanger : TK.textTertiary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(look.label).tkFont(.labelSm).foregroundStyle(look.ink).fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 2).background(look.bg, in: .rect(cornerRadius: 4))
            }
            .modifier(MyRowBox())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(h.why.joined(separator: ", ")))
    }
}

// MARK: Following

private struct FollowingCard: View {
    let follow: [MineData.Follow]
    @State private var n = 12
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        MyCard("Following", note: "Last 14 days", info: "Tasks you follow but aren’t assigned to.") {
            CutScroll {
                ForEach(follow.prefix(n)) { row($0) }
                if follow.isEmpty { MyEmpty(text: "Nothing new on the tasks you follow.") }
                if follow.count > n {
                    TKButton("Show more", variant: .subtle, size: .sm) { n += 12 }.frame(maxWidth: .infinity).padding(.top, 4).padding(.bottom, 8)
                }
            }
        }
    }

    private func row(_ x: MineData.Follow) -> some View {
        let who = engine.state.users[x.who]
        return Button { WorkUI.shared.setFocus(x.task.id, x.focus); router.openTask(x.task.id, engine) } label: {
            HStack(spacing: 12) {
                if let who { TKAvatar(name: who.string("name"), src: who.str("avatar"), color: who.str("color"), size: .sm) }
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(Text(who.map { WorkText.first($0.string("name")) } ?? "Someone").font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline))) \(x.text)")
                        .tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                    Text(x.task.string("title") + " · " + T.relTime(x.at)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .modifier(MyRowBox())
        }
        .buttonStyle(.plain)
        .workTaskMenu(x.task.id)
    }
}
