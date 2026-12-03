import SwiftUI
import TaskeniKit

/// Home's Inbox preview (MyHome.jsx `HomeInbox`): one row per task, unread first, five at most.
struct HomeInboxCard: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        let s = engine.state
        let groups = InboxModel.groups(InboxModel.mine(s).filter { !$0.bool("archived") }, in: s)
        let unread = groups.filter(\.unread).count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("INBOX").tkFont(.section).foregroundStyle(TK.textPrimary)
                if unread > 0 {
                    Text("\(unread)").font(.custom("Geist-Medium", size: 11, relativeTo: .caption2)).foregroundStyle(.white)
                        .padding(.horizontal, 8).frame(minWidth: 20, minHeight: 18).background(TK.unread, in: .capsule)
                }
                Spacer()
                TKButton("Open Inbox", iconRight: "arrow-right", variant: .subtle, size: .sm) { router.go(.inbox) }
            }
            .frame(minHeight: 30)
            .padding(.bottom, 16)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(groups.prefix(5)) { g in
                        Button { InboxModel.open(g, engine: engine, router: router) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                if let t = g.task {
                                    Text(t.string("title"))
                                        .font(.custom(g.unread ? "Geist-SemiBold" : "Geist-Medium", size: 13, relativeTo: .subheadline))
                                        .foregroundStyle(TK.textPrimary).lineLimit(1)
                                }
                                InboxUpdate(n: g.latest, task: g.task)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(TK.row, in: .rect(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                    if groups.isEmpty {
                        VStack(spacing: 12) {
                            TKIcon("circle-check", size: 24).foregroundStyle(TK.textSuccess)
                                .frame(width: 48, height: 48).background(TK.surfaceSuccessSubtle, in: .circle)
                            Text("You’re all caught up").font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 180)
                    }
                    if groups.count > 5 {
                        Button("\(groups.count - 5) more in Inbox") { router.go(.inbox) }
                            .buttonStyle(.plain).tkFont(.meta).foregroundStyle(TK.textSecondary).padding(.vertical, 4)
                    }
                }
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, 16).padding(.horizontal, 20)
        .frame(height: 460, alignment: .top)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }
}

/// My home's data (MyHome.jsx `mine`).
struct MineData {
    struct Day { let iso: String; let dow: String; let day: Int; let weekend: Bool; let tasks: [Doc] }
    struct Health { let board: Doc; let status: String; let why: [String]; let open: Int; let mineOpen: Int; let mineOverdue: Int }
    struct Follow: Identifiable { let id: String; let who: String; let text: String; let at: Double; let task: Doc }

    var week: [Day] = []
    var overdue: [Doc] = []
    var blocking: [(task: Doc, waiting: [Doc])] = []
    var review: [Doc] = []
    var weeks: [Int] = []
    var doneWeek: [Doc] = []
    var usual: Int?
    var timeDays: [(iso: String, min: Double)] = []
    var timeBoards: [(board: Doc, min: Double)] = []
    var est: Double = 0, logged: Double = 0, estN = 0
    var myBoards: [Health] = []
    var follow: [Follow] = []

    nonisolated(unsafe) static let reviewRE = /(?i)review|verif|approv|\bqa\b|testing/
    static let day: Double = 86_400_000

    init(_ s: AppState) {
        let today = T.todayISO(), me = s.userId
        let boards = T.visibleBoards(s, me).filter { !$0.bool("archived") }
        let ids = Set(boards.map(\.id))
        let all = s.tasks.values.filter { !$0.bool("archived") && ids.contains($0.string("boardId")) }
        let isMine = { (t: Doc) in t.strings("assigneeIds").contains(me) }
        let my = all.filter(isMine)
        let open = my.filter { !$0.bool("done") }
        let start = { (iso: String) in T.fromISO(iso).timeIntervalSince1970 * 1000 }

        week = (0..<7).map { i in
            let iso = T.addDays(today, i)
            let wd = T.weekday(iso)
            return Day(iso: iso, dow: T.dow[wd], day: Calendar.current.component(.day, from: T.fromISO(iso)),
                       weekend: wd == 0 || wd == 6, tasks: open.filter { $0.str("dueDate") == iso })
        }
        overdue = open.filter { ($0.str("dueDate").map { $0 < today }) ?? false }.sorted { $0.string("dueDate") < $1.string("dueDate") }

        let openIds = Set(open.map(\.id))
        var holding: [String: [Doc]] = [:]
        for t in all where !t.bool("done") && !isMine(t) {
            for id in t.strings("blockedBy") where openIds.contains(id) { holding[id, default: []].append(t) }
        }
        blocking = holding.compactMap { id, w in s.tasks[id].map { ($0, w) } }.sorted { $0.waiting.count > $1.waiting.count }
        review = all.filter { t in
            !t.bool("done") && t.str("createdBy") == me && !isMine(t)
                && (s.lists[t.string("listId")]?.string("name").contains(Self.reviewRE) ?? false)
        }.sorted { ($0.num("updatedAt") ?? 0) < ($1.num("updatedAt") ?? 0) }

        let todayEnd = start(today) + Self.day
        var counts = Array(repeating: 0, count: 8)
        for t in my where t.bool("done") {
            guard let at = t.num("completedAt") else { continue }
            for i in 0..<8 where at >= todayEnd - Double(8 - i) * 7 * Self.day && at < todayEnd - Double(7 - i) * 7 * Self.day { counts[i] += 1 }
            if at >= todayEnd - 7 * Self.day { doneWeek.append(t) }
        }
        weeks = counts
        doneWeek.sort { ($0.num("completedAt") ?? 0) > ($1.num("completedAt") ?? 0) }
        usual = counts.prefix(7).sorted()[3]

        let wd = T.weekday(today)
        let monday = T.addDays(today, -((wd + 6) % 7))
        var days = (0..<7).map { (iso: T.addDays(monday, $0), min: 0.0) }
        var perBoard: [String: Double] = [:]
        let since30 = todayEnd - 30 * Self.day
        for t in all {
            let logs = t.docs("timeLogs").filter { $0.str("userId") == me }
            for l in logs {
                let at = l.num("at") ?? 0
                if let i = days.firstIndex(where: { at >= start($0.iso) && at < start($0.iso) + Self.day }) {
                    days[i].min += l.num("minutes") ?? 0
                    perBoard[t.string("boardId"), default: 0] += l.num("minutes") ?? 0
                }
            }
            if isMine(t), t.bool("done"), (t.num("completedAt") ?? 0) >= since30, (t.num("estimate") ?? 0) > 0 {
                let m = logs.reduce(0) { $0 + ($1.num("minutes") ?? 0) }
                if m > 0 { est += t.num("estimate") ?? 0; logged += m; estN += 1 }
            }
        }
        timeDays = days
        timeBoards = perBoard.compactMap { id, m in s.boards[id].map { ($0, m) } }.sorted { $0.min > $1.min }

        let byBoard = Dictionary(grouping: all, by: { $0.string("boardId") })
        let rank = ["risk": 0, "attention": 1, "good": 2]
        myBoards = boards.filter { b in b.strings("memberIds").contains(me) || open.contains { $0.str("boardId") == b.id } }
            .map { b in
                let list = byBoard[b.id] ?? []
                let h = Self.health(b, list, today: today)
                let mineOpen = list.filter { !$0.bool("done") && isMine($0) }
                return Health(board: b, status: h.status, why: h.why, open: h.open, mineOpen: mineOpen.count,
                              mineOverdue: mineOpen.filter { ($0.str("dueDate").map { $0 < today }) ?? false }.count)
            }
            .sorted { (rank[$0.status] ?? 2, -$0.mineOpen) < (rank[$1.status] ?? 2, -$1.mineOpen) }

        let since14 = todayEnd - 14 * Self.day
        var f: [Follow] = []
        for t in all where !isMine(t) && t.strings("followers").contains(me) {
            for a in s.activity[t.id] ?? [] where a.str("userId") != me && (a.num("at") ?? 0) >= since14 {
                f.append(Follow(id: a.id + t.id, who: a.string("userId"), text: a.string("text"), at: a.num("at") ?? 0, task: t))
            }
            for c in s.comments[t.id] ?? [] where c.str("authorId") != me && (c.num("createdAt") ?? 0) >= since14 {
                f.append(Follow(id: c.id + t.id, who: c.string("authorId"), text: "commented on", at: c.num("createdAt") ?? 0, task: t))
            }
        }
        follow = Array(f.sorted { $0.at > $1.at }.prefix(40))
    }

    /// `healthOf` + `boardStatus` (HomeExtras.jsx, src/shared/team.ts).
    static func health(_ b: Doc, _ all: [Doc], today: String) -> (status: String, why: [String], open: Int) {
        let since = T.fromISO(T.addDays(today, -13)).timeIntervalSince1970 * 1000
        let open = all.filter { !$0.bool("done") }
        let overdue = open.filter { ($0.str("dueDate").map { $0 < today }) ?? false }
        let doneRecent = all.filter { $0.bool("done") && ($0.num("completedAt") ?? 0) >= since }
        let unassigned = open.filter { $0.strings("assigneeIds").isEmpty }
        let share = open.isEmpty ? 0 : Double(overdue.count) / Double(open.count)
        let status: String
        if (overdue.count >= 2 && share >= 0.4) || (overdue.count >= 3 && doneRecent.isEmpty) { status = "risk" }
        else if !overdue.isEmpty || (!open.isEmpty && doneRecent.isEmpty) || (open.count >= 3 && Double(unassigned.count) / Double(open.count) > 0.5) { status = "attention" }
        else { status = "good" }
        var why: [String] = []
        if !overdue.isEmpty { why.append("\(overdue.count) of \(open.count) open \(overdue.count == 1 ? "is" : "are") overdue") }
        if !doneRecent.isEmpty { why.append("\(doneRecent.count) done in 14 days") } else if !open.isEmpty { why.append("nothing done in 14 days") }
        return (status, why, open.count)
    }

    static func healthLook(_ status: String) -> (label: String, ink: Color, bg: Color) {
        switch status {
        case "risk": ("At risk", TK.textDanger, TK.surfaceDangerSubtle)
        case "attention": ("Needs attention", TK.textWarning, TK.surfaceWarningSubtle)
        default: ("On track", TK.textSuccess, TK.surfaceSuccessSubtle)
        }
    }

    static func fmtMin(_ m: Double) -> String { m >= 60 ? "\(((m / 60) * 10).rounded() / 10)h".replacingOccurrences(of: ".0h", with: "h") : "\(Int(m))m" }
}

/// My home's cards (MyHome.jsx), in pairs on wide screens, one column on phones.
struct MyHomeCards: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var waitTab = "blocking"
    @State private var followN = 12

    var body: some View {
        let d = MineData(engine.state)
        let columns = width >= 2 * 440 + 2 * TKSpace.pagePadX(width: width) + 16 ? [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)] : [GridItem(.flexible())]
        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
            weekAhead(d)
            waiting(d)
            doneLately(d)
            TrackRecordCard()
            myTime(d)
            myBoards(d)
            following(d)
        }
    }

    // MARK: card frame

    private func card<C: View>(_ title: String, note: String? = nil, @ViewBuilder trailing: () -> some View = { EmptyView() },
                               @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title.uppercased()).tkFont(.section).foregroundStyle(TK.textPrimary)
                    if let note { Text(note).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                }
                Spacer(minLength: 0)
                trailing()
            }
            .padding(.bottom, 16)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .tkCard(shadow: .xs)
    }

    private func empty(_ text: String) -> some View {
        Text(text).tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(.vertical, 16)
    }

    private func taskRow(_ t: Doc, detail: String, tone: Color = TK.textTertiary, @ViewBuilder right: () -> some View = { EmptyView() }) -> some View {
        HStack(spacing: 12) {
            Button { router.open(path: "/b/\(t.string("boardId"))/t/\(t.id)") } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.string("title")).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary).lineLimit(1)
                    Text(detail).tkFont(.meta).foregroundStyle(tone).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            right()
        }
        .padding(.vertical, 8).padding(.horizontal, 12)
        .background(TK.row, in: .rect(cornerRadius: 6))
    }

    private func bars(_ values: [Double], max: Double, height: CGFloat, highlight: Int?, color: Color) -> some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(values.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3).fill(i == highlight ? TK.textPrimary : color)
                    .frame(height: Swift.max(3, values[i] / Swift.max(1, max) * height))
            }
        }
        .frame(height: height, alignment: .bottom)
    }

    // MARK: cards

    private func weekAhead(_ d: MineData) -> some View {
        let weekMax = Double(d.week.map(\.tasks.count).max() ?? 1)
        return card("My week ahead", note: "Next 7 days") {
            if !d.overdue.isEmpty {
                Button { router.go(.my) } label: {
                    HStack(spacing: 4) { TKIcon("triangle-alert", size: 14); Text("\(d.overdue.count) overdue") }
                        .tkFont(.control(13)).foregroundStyle(TK.textDanger).padding(.horizontal, 12).frame(height: 28)
                }
                .buttonStyle(.plain)
            }
        } content: {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(d.week.enumerated()), id: \.offset) { i, x in
                    VStack(spacing: 8) {
                        Text(x.tasks.isEmpty ? " " : "\(x.tasks.count)").tkFont(.labelSm).monospacedDigit()
                            .foregroundStyle(x.tasks.isEmpty ? TK.textTertiary : TK.textPrimary)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(i == 0 ? TK.textPrimary : x.weekend ? Color(light: 0xB4BCB6, dark: 0x414845) : Color(light: 0xA9D0D4, dark: 0x97C3C7))
                            .frame(maxWidth: 40)
                            .frame(height: Swift.max(x.tasks.isEmpty ? 2 : 6, Double(x.tasks.count) / max(1, weekMax) * 110))
                        Text(i == 0 ? "Today" : x.dow).tkFont(.meta).foregroundStyle(i == 0 ? TK.textPrimary : TK.textTertiary)
                        Text("\(x.day)").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(i == 0 ? "Today" : x.dow + " " + T.fmtShort(x.iso)): \(x.tasks.count) due"))
                }
            }
            .frame(minHeight: 180, alignment: .bottom)
        }
    }

    private func waiting(_ d: MineData) -> some View {
        let s = engine.state
        return card("Waiting on me") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                TKSegmented(options: [("blocking", "Holding up \(d.blocking.count)", nil), ("review", "To sign off \(d.review.count)", nil)],
                            selection: $waitTab, size: .sm, fullWidth: true)
                    .padding(.top, -4).padding(.bottom, 8)
                if waitTab == "blocking" {
                    ForEach(d.blocking, id: \.task.id) { x in
                        let people = Set(x.waiting.flatMap { $0.strings("assigneeIds") }).compactMap { s.users[$0] }
                        taskRow(x.task, detail: "Holding up " + x.waiting.map { $0.string("key").isEmpty ? $0.string("title") : $0.string("key") }.joined(separator: ", ")
                                + (people.isEmpty ? "" : " for " + people.map { String($0.string("name").split(separator: " ").first ?? "") }.joined(separator: ", ")),
                                tone: (x.task.str("dueDate").map { $0 < T.todayISO() } ?? false) ? TK.textDanger : TK.textTertiary) {
                            TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 3, size: .xs)
                        }
                    }
                    if d.blocking.isEmpty { empty("None of your tasks is holding anyone up.") }
                } else {
                    ForEach(d.review, id: \.id) { t in
                        taskRow(t, detail: (s.lists[t.string("listId")]?.string("name") ?? "") + " · " + (s.boards[t.string("boardId")]?.string("name") ?? "")
                                + " · moved " + T.relTime(t.num("updatedAt") ?? t.num("createdAt") ?? Clock.nowMs))
                    }
                    if d.review.isEmpty { empty("Nothing you asked for is waiting in review.") }
                }
            }
        }
    }

    private func doneLately(_ d: MineData) -> some View {
        let n = d.doneWeek.count
        let vs = d.usual.map { n > $0 ? "above usual (\($0))" : n < $0 ? "below usual (\($0))" : "about usual" } ?? ""
        return card("Done lately", note: "Last 7 days" + (vs.isEmpty ? "" : " · " + vs)) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .bottom, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(n)").font(.custom("Geist-Light", size: 44, relativeTo: .largeTitle)).tracking(-1.76).monospacedDigit().foregroundStyle(TK.textPrimary)
                        Text(n == 1 ? "task this week" : "tasks this week").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                    bars(d.weeks.map(Double.init), max: Double(d.weeks.max() ?? 1), height: 52, highlight: 7, color: Color(light: 0xB4D18E, dark: 0xA3C27E))
                }
                .padding(.bottom, 8)
                ForEach(d.doneWeek.prefix(8), id: \.id) { t in
                    taskRow(t, detail: (engine.state.boards[t.string("boardId")]?.string("name") ?? "") + " · done " + T.relTime(t.num("completedAt") ?? Clock.nowMs))
                }
                if n == 0 { empty("Nothing finished in the last 7 days yet.") }
            }
        }
    }

    private func myTime(_ d: MineData) -> some View {
        let total = d.timeDays.reduce(0) { $0 + $1.min }
        let mx = max(60, d.timeDays.map(\.min).max() ?? 0)
        let today = T.todayISO()
        return card("My time this week", note: total > 0 ? MineData.fmtMin(total) + " since Monday" : "None since Monday") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(d.timeDays, id: \.iso) { x in
                        VStack(spacing: 4) {
                            Text(x.min > 0 ? MineData.fmtMin(x.min) : " ").tkFont(.meta).foregroundStyle(TK.textSecondary)
                            RoundedRectangle(cornerRadius: 4).fill(x.iso == today ? TK.textPrimary : Color(light: 0xB4D18E, dark: 0xA3C27E))
                                .frame(maxWidth: 40).frame(height: max(2, x.min / mx * 70))
                            Text(T.dow[T.weekday(x.iso)]).tkFont(.meta).foregroundStyle(x.iso == today ? TK.textPrimary : TK.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 120, alignment: .bottom)
                ForEach(d.timeBoards.prefix(4), id: \.board.id) { x in
                    Button { router.go(.board(x.board.id, view: nil)) } label: {
                        HStack(spacing: 12) {
                            TKBoardIcon(board: x.board, size: .xs)
                            Text(x.board.string("name")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(TK.surfacePage).overlay(alignment: .leading) {
                                    Capsule().fill(Color(light: 0xB4D18E, dark: 0xA3C27E)).frame(width: g.size.width * (total > 0 ? x.min / total : 0))
                                }
                            }
                            .frame(height: 6)
                            Text(MineData.fmtMin(x.min)).tkFont(.meta).foregroundStyle(TK.textTertiary).frame(width: 48, alignment: .trailing)
                        }
                        .padding(4)
                    }
                    .buttonStyle(.plain)
                }
                Divider().overlay(TK.borderSubtle)
                Text(d.estN > 0
                     ? "On the \(d.estN) \(d.estN == 1 ? "task" : "tasks") you finished in 30 days with an estimate, you logged \(MineData.fmtMin(d.logged)) against \(MineData.fmtMin(d.est)) estimated."
                     : "Log time on tasks with an estimate to see how your estimates hold up.")
                    .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
            }
        }
    }

    private func myBoards(_ d: MineData) -> some View {
        card("My boards") {
            VStack(spacing: 8) {
                ForEach(d.myBoards, id: \.board.id) { h in
                    let look = MineData.healthLook(h.status)
                    Button { router.go(.board(h.board.id, view: nil)) } label: {
                        HStack(spacing: 12) {
                            TKBoardIcon(board: h.board, size: .sm)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(h.board.string("name")).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary).lineLimit(1)
                                Text((h.mineOpen > 0 ? "\(h.mineOpen) of yours open" + (h.mineOverdue > 0 ? ", \(h.mineOverdue) overdue" : "") : "Nothing of yours open") + " · \(h.open) open in all")
                                    .tkFont(.meta).foregroundStyle(h.mineOverdue > 0 ? TK.textDanger : TK.textTertiary).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(look.label).tkFont(.labelSm).foregroundStyle(look.ink)
                                .padding(.horizontal, 8).padding(.vertical, 2).background(look.bg, in: .rect(cornerRadius: 4))
                        }
                        .padding(.vertical, 8).padding(.horizontal, 12)
                        .background(TK.row, in: .rect(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
                if d.myBoards.isEmpty { empty("You aren’t on any boards yet.") }
            }
        }
    }

    private func following(_ d: MineData) -> some View {
        let s = engine.state
        return card("Following", note: "Last 14 days") {
            VStack(spacing: 8) {
                ForEach(d.follow.prefix(followN)) { x in
                    let who = s.users[x.who]
                    Button { router.open(path: "/b/\(x.task.string("boardId"))/t/\(x.task.id)") } label: {
                        HStack(spacing: 12) {
                            if let who { TKAvatar(name: who.string("name"), src: who.str("avatar"), color: who.str("color"), size: .sm) }
                            VStack(alignment: .leading, spacing: 3) {
                                (Text(String(who?.string("name").split(separator: " ").first ?? "Someone")).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline))
                                 + Text(" " + x.text).font(.custom("Geist-Regular", size: 13, relativeTo: .subheadline)))
                                    .foregroundStyle(TK.textPrimary).lineLimit(1)
                                Text(x.task.string("title") + " · " + T.relTime(x.at)).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 8).padding(.horizontal, 12)
                        .background(TK.row, in: .rect(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
                if d.follow.isEmpty { empty("Nothing new on the tasks you follow.") }
                if d.follow.count > followN { TKButton("Show more", variant: .subtle, size: .sm) { followN += 12 } }
            }
        }
    }
}

/// My track record (team:ranking for me): on-time rate and its band.
struct TrackRecordCard: View {
    @Environment(Engine.self) private var engine
    @State private var days = 30
    @State private var record: JSONValue?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("MY TRACK RECORD").tkFont(.section).foregroundStyle(TK.textPrimary)
            Text("Last \(label) · only you").tkFont(.meta).foregroundStyle(TK.textTertiary).padding(.top, 4)
            TKSegmented(options: [(30, "30 days", nil), (90, "90 days", nil), (182, "6 months", nil), (365, "1 year", nil)],
                        selection: $days, size: .sm, fullWidth: true)
                .padding(.vertical, 16)
            if let r = record?.object, !r.isEmpty {
                let band = r.string("band", "new")
                let look: (Color, Color) = band == "support" ? (TK.textDanger, TK.surfaceDangerSubtle) : band == "great" ? (TK.textSuccess, TK.surfaceSuccessSubtle) : (TK.textPrimary, TK.surfaceMuted)
                HStack(spacing: 16) {
                    Text(r.num("rate").map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                        .font(.custom("Geist-Light", size: 44, relativeTo: .largeTitle)).tracking(-1.76).foregroundStyle(look.0)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bandLabel(band)).tkFont(.label).foregroundStyle(TK.textPrimary)
                        Text(reason(r)).tkFont(.meta).foregroundStyle(TK.textSecondary)
                    }
                }
                .padding(.vertical, 12).padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(look.1, in: .rect(cornerRadius: 7))
                .padding(.bottom, 16)
                HStack(alignment: .top, spacing: 12) {
                    stat(r.int("due") ?? 0, "due")
                    stat(r.int("onTime") ?? 0, "on time")
                    stat(r.int("late") ?? 0, "finished late", danger: true)
                    stat(r.int("overdueNow") ?? 0, "overdue now", danger: true)
                    stat(r.int("done") ?? 0, "done")
                }
            } else {
                HStack(spacing: 8) { if !engine.isDemo { ProgressView().controlSize(.small) }; Text(engine.isDemo ? "Your record shows when you’re signed in." : "Working out your record…") }
                    .tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(.vertical, 20)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .tkCard(shadow: .xs)
        .task(id: days) { await load() }
    }

    private var label: String { [30: "30 days", 90: "90 days", 182: "6 months", 365: "1 year"][days] ?? "30 days" }

    private func load() async {
        guard !engine.isDemo, let ws = engine.state.currentWorkspaceId else { return }
        let hour = (Clock.nowMs / 3_600_000).rounded(.down) * 3_600_000
        if let data = try? await engine.query("team:ranking", ["wsId": .string(ws), "days": .num(days), "now": .number(hour), "boardIds": .null]) {
            record = data["records"].array.first { $0["userId"].string == engine.state.userId } ?? .object([:])
        }
    }

    private func bandLabel(_ b: String) -> String {
        ["great": "Doing great", "track": "On track", "support": "Needs support"][b] ?? "Not enough to judge"
    }

    private func reason(_ r: Doc) -> String {
        let due = r.int("due") ?? 0, onTime = r.int("onTime") ?? 0, od = r.int("overdueNow") ?? 0
        if r.str("band") == "new" { return due > 0 ? "Only \(due) due so far" : "Nothing due yet" }
        return "\(due > 0 ? Int((Double(onTime) / Double(due) * 100).rounded()) : 0)% on time · " + (od > 0 ? "\(od) overdue now" : "nothing overdue")
    }

    private func stat(_ n: Int, _ label: String, danger: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(n)").font(.custom("Geist-Light", size: 24, relativeTo: .title2)).tracking(-0.72).monospacedDigit()
                .foregroundStyle(danger && n > 0 ? TK.textDanger : TK.textPrimary)
            Text(label).tkFont(.meta).foregroundStyle(TK.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
