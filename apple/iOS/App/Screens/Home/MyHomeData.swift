import SwiftUI

/// What the cards about my own work show (MyHome.jsx `mine`), worked out once per data change.
struct MineData {
    struct Day { let iso: String; let dow: String; let day: Int; let weekend: Bool; let tasks: [Doc] }
    struct Week { let from: Double; let to: Double; var n = 0 }
    struct Health { let board: Doc; let status: String; let why: [String]; let open: Int; let mineOpen: Int; let mineOverdue: Int }
    struct Follow: Identifiable { let id: String; let focus: String; let who: String; let text: String; let at: Double; let task: Doc }

    var week: [Day] = []
    var overdue: [Doc] = []
    var blocking: [(task: Doc, waiting: [Doc])] = []
    var review: [Doc] = []
    var weeks: [Week] = []
    var doneWeek: [Doc] = []
    var usual = 0
    var timeDays: [(iso: String, min: Double)] = []
    var timeBoards: [(board: Doc, min: Double)] = []
    var est: Double = 0, logged: Double = 0, estN = 0
    var myBoards: [Health] = []
    var follow: [Follow] = []

    var weekMax: Int { max(1, week.map(\.tasks.count).max() ?? 1) }
    var timeTotal: Double { timeDays.reduce(0) { $0 + $1.min } }
    /// "above usual (0)".
    var versus: String {
        let n = doneWeek.count
        return n > usual ? "above usual (\(usual))" : n < usual ? "below usual (\(usual))" : "about usual"
    }

    static let day: Double = 86_400_000

    static func isReview(_ list: String) -> Bool {
        list.contains(/review|verif|approv|\bqa\b|testing/.ignoresCase())
    }

    init(_ s: AppState, today: String = T.todayISO()) {
        let me = s.userId
        let boards = T.visibleBoards(s, me).filter { !$0.bool("archived") }
        let ids = Set(boards.map(\.id))
        let all = s.tasks.values.filter { !$0.bool("archived") && ids.contains($0.string("boardId")) }
            .sorted { (s.taskOrder[$0.id] ?? .max, $0.id) < (s.taskOrder[$1.id] ?? .max, $1.id) }
        let isMine = { (t: Doc) in t.strings("assigneeIds").contains(me) }
        let late = { (t: Doc) in !(t.str("dueDate") ?? "").isEmpty && t.string("dueDate") < today }
        let my = all.filter(isMine)
        let open = my.filter { !$0.bool("done") }
        let start = { (iso: String) in T.fromISO(iso).timeIntervalSince1970 * 1000 }

        week = (0..<7).map { i in
            let iso = T.addDays(today, i), wd = T.weekday(iso)
            return Day(iso: iso, dow: T.dow[wd], day: Int(iso.suffix(2)) ?? 0, weekend: wd == 0 || wd == 6, tasks: open.filter { $0.str("dueDate") == iso })
        }
        overdue = open.filter(late).stableSorted { $0.string("dueDate") < $1.string("dueDate") }

        // Others' work held up by mine, and work I asked for that waits for sign-off.
        let openIds = Set(open.map(\.id))
        var holding: [String: [Doc]] = [:], order: [String] = []
        for t in all where !t.bool("done") && !isMine(t) {
            for id in t.strings("blockedBy") where openIds.contains(id) {
                if holding[id] == nil { order.append(id) }
                holding[id, default: []].append(t)
            }
        }
        blocking = order.compactMap { id in s.tasks[id].map { ($0, holding[id] ?? []) } }.stableSorted { $0.waiting.count > $1.waiting.count }
        review = all.filter { t in
            !t.bool("done") && t.str("createdBy") == me && !isMine(t) && Self.isReview(s.lists[t.string("listId")]?.string("name") ?? "")
        }.stableSorted { ($0.num("updatedAt") ?? 0) < ($1.num("updatedAt") ?? 0) }

        // Finished: this week (the last 7 days) and the 7 weeks before it.
        let todayEnd = start(today) + Self.day
        weeks = (0..<8).map { Week(from: todayEnd - Double(8 - $0) * 7 * Self.day, to: todayEnd - Double(7 - $0) * 7 * Self.day) }
        for t in my where t.bool("done") {
            guard let at = t.num("completedAt"), at > 0 else { continue }
            if let i = weeks.firstIndex(where: { at >= $0.from && at < $0.to }) { weeks[i].n += 1 }
            if at >= weeks[7].from { doneWeek.append(t) }
        }
        doneWeek = doneWeek.stableSorted { ($0.num("completedAt") ?? 0) > ($1.num("completedAt") ?? 0) }
        usual = weeks.prefix(7).map(\.n).sorted()[3]

        // Time logged this week (from Monday) by day and board; logged against estimate over 30 days.
        let monday = T.addDays(today, -((T.weekday(today) + 6) % 7))
        timeDays = (0..<7).map { (iso: T.addDays(monday, $0), min: 0) }
        let starts = timeDays.map { start($0.iso) }
        var perBoard: [String: Double] = [:], boardOrder: [String] = []
        let since30 = todayEnd - 30 * Self.day
        for t in all {
            let logs = t.docs("timeLogs").filter { $0.str("userId") == me }
            for l in logs {
                let at = l.num("at") ?? 0, m = l.num("minutes") ?? 0
                guard let i = starts.firstIndex(where: { at >= $0 && at < $0 + Self.day }) else { continue }
                timeDays[i].min += m
                if perBoard[t.string("boardId")] == nil { boardOrder.append(t.string("boardId")) }
                perBoard[t.string("boardId"), default: 0] += m
            }
            if isMine(t), t.bool("done"), (t.num("completedAt") ?? 0) >= since30, let e = t.num("estimate"), e > 0 {
                let m = logs.reduce(0) { $0 + ($1.num("minutes") ?? 0) }
                if m > 0 { est += e; logged += m; estN += 1 }
            }
        }
        timeBoards = boardOrder.compactMap { id in s.boards[id].map { ($0, perBoard[id] ?? 0) } }.stableSorted { $0.min > $1.min }

        // Boards I'm on: a member, or with work of mine open there.
        let byBoard = Dictionary(grouping: all, by: { $0.string("boardId") })
        let rank = ["risk": 0, "attention": 1, "good": 2]
        let mineOn = Set(open.map { $0.string("boardId") })
        myBoards = boards.filter { $0.strings("memberIds").contains(me) || mineOn.contains($0.id) }.map { b in
            let list = byBoard[b.id] ?? []
            let h = Self.health(list, today: today)
            let mineOpen = list.filter { !$0.bool("done") && isMine($0) }
            return Health(board: b, status: h.status, why: h.why, open: h.open, mineOpen: mineOpen.count, mineOverdue: mineOpen.count(where: late))
        }
        .stableSorted { (rank[$0.status] ?? 2, -$0.mineOpen) < (rank[$1.status] ?? 2, -$1.mineOpen) }

        // Others' changes on tasks I follow but don't have, in the last 14 days.
        let since14 = todayEnd - 14 * Self.day
        var f: [Follow] = []
        for t in all where !isMine(t) && t.strings("followers").contains(me) {
            for a in s.activity[t.id] ?? [] where a.str("userId") != me && (a.num("at") ?? 0) >= since14 {
                f.append(Follow(id: a.id + t.id, focus: "a-" + a.id, who: a.string("userId"), text: a.string("text"), at: a.num("at") ?? 0, task: t))
            }
            for c in s.comments[t.id] ?? [] where c.str("authorId") != me && (c.num("createdAt") ?? 0) >= since14 {
                f.append(Follow(id: c.id + t.id, focus: "c-" + c.id, who: c.string("authorId"), text: "commented on", at: c.num("createdAt") ?? 0, task: t))
            }
        }
        follow = Array(f.stableSorted { $0.at > $1.at }.prefix(40))
    }

    /// `healthOf` + `boardStatus` (HomeExtras.jsx, src/shared/team.ts).
    static func health(_ all: [Doc], today: String) -> (status: String, why: [String], open: Int) {
        let since = T.fromISO(T.addDays(today, -13)).timeIntervalSince1970 * 1000
        let open = all.filter { !$0.bool("done") }
        let overdue = open.count { !($0.str("dueDate") ?? "").isEmpty && $0.string("dueDate") < today }
        let done = all.count { $0.bool("done") && ($0.num("completedAt") ?? 0) >= since }
        let unassigned = open.count { $0.strings("assigneeIds").isEmpty }
        let share = open.isEmpty ? 0 : Double(overdue) / Double(open.count)
        let loose = open.count >= 3 && Double(unassigned) / Double(open.count) > 0.5
        let status = (overdue >= 2 && share >= 0.4) || (overdue >= 3 && done == 0) ? "risk"
            : overdue > 0 || (!open.isEmpty && done == 0) || loose ? "attention" : "good"
        var why: [String] = []
        if overdue > 0 { why.append("\(overdue) of \(open.count) open \(overdue == 1 ? "is" : "are") overdue") }
        if done > 0 { why.append("\(done) done in 14 days") } else if !open.isEmpty { why.append("nothing done in 14 days") }
        if unassigned > 0, loose { why.append("\(unassigned) open with no one assigned") }
        if open.isEmpty { why.append(all.isEmpty ? "no tasks yet" : "all \(all.count) tasks done") } else if overdue == 0 { why.append("nothing overdue") }
        return (status, why, open.count)
    }

    static func healthLook(_ status: String) -> (label: String, ink: Color, bg: Color) {
        switch status {
        case "risk": ("At risk", TK.textDanger, TK.surfaceDangerSubtle)
        case "attention": ("Needs attention", TK.textWarning, TK.surfaceWarningSubtle)
        default: ("On track", TK.textSuccess, TK.surfaceSuccessSubtle)
        }
    }

    /// 45m, 1h, 4.3h.
    static func fmtMin(_ m: Double) -> String {
        guard m >= 60 else { return "\(Int(m.rounded()))m" }
        let h = (m / 60 * 10).rounded() / 10
        return (h == h.rounded() ? "\(Int(h))" : "\(h)") + "h"
    }
}
