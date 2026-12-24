import SwiftUI

/// The values Home's top row is built from (controller.jsx renderVals + chartsVM).
struct HomeData {
    let overdue: [Doc]
    let upcoming: [Doc]
    let noDue: [Doc]
    let mineAll: Int
    let mineDone: Int
    /// "At a glance" counts every task of mine, snoozed ones too.
    let overdueCount: Int
    let soonCount: Int
    var pct: Double { mineAll == 0 ? 0 : Double(mineDone) / Double(mineAll) }
    var pctLabel: String { "\(Int((pct * 100).rounded()))%" }

    init(_ s: AppState, today: String = T.todayISO()) {
        let mine = WorkText.visibleTasks(s).filter { $0.strings("assigneeIds").contains(s.userId) }
        let week = T.addDays(today, 7)
        let due = { (t: Doc) in t.str("dueDate") ?? "" }
        let late = { (t: Doc) in !due(t).isEmpty && due(t) < today }, soon = { (t: Doc) in due(t) >= today && due(t) <= week }
        let open = mine.filter { !$0.bool("done") }
        let shown = open.filter { !WorkSnooze.isSnoozed($0, today) }
        overdue = shown.filter(late).stableSorted { due($0) < due($1) }
        upcoming = shown.filter(soon).stableSorted { due($0) < due($1) }
        noDue = shown.filter { due($0).isEmpty }
        mineAll = mine.count
        mineDone = mine.count - open.count
        overdueCount = open.count(where: late)
        soonCount = open.count(where: soon)
    }

    func list(tab: String) -> [Doc] {
        switch tab {
        case "overdue": overdue
        case "soon": upcoming
        case "none": noDue
        default: overdue + upcoming + noDue
        }
    }

    static func empty(tab: String) -> (title: String, text: String) {
        switch tab {
        case "overdue": ("Nothing overdue", "Every task assigned to you is still inside its due date.")
        case "soon": ("Nothing due this week", "Tasks assigned to you show up here, overdue first.")
        case "none": ("Everything has a date", "Every open task assigned to you carries a due date.")
        default: ("Nothing assigned to you", "Tasks assigned to you show up here, overdue first.")
        }
    }
}

/// The colours of a task in the deck and the tickets (controller.jsx PALETTE and `look`): the same in
/// both themes, always with dark ink.
enum DueLook {
    static let muted = Color(hex: 0xE3E7E4), stone = Color(hex: 0x98A19B)
    static let yellow = Color(hex: 0xE6CFA6), blue = Color(hex: 0xA9D0D4), coral = Color(hex: 0xE8A38B)
    static let coralInk = Color(hex: 0xC68577), blueInk = Color(hex: 0x7AB5BA), yellowInk = Color(hex: 0x7A6400)
    static let deckInk = Color(hex: 0x1B1A14)

    static func days(late t: Doc, today: String) -> Int? {
        guard let due = t.str("dueDate"), !due.isEmpty else { return nil }
        return Calendar.current.dateComponents([.day], from: T.fromISO(due), to: T.fromISO(today)).day ?? 0
    }

    static func chip(_ t: Doc, today: String = T.todayISO()) -> String {
        guard let diff = days(late: t, today: today) else { return "No due date" }
        if diff > 0 { return "Overdue · \(diff) \(diff == 1 ? "day" : "days")" }
        return diff == 0 ? "Due today" : "Due in \(-diff) \(diff == -1 ? "day" : "days")"
    }

    static func of(_ t: Doc, today: String = T.todayISO()) -> (fill: Color, ink: Color, chip: String) {
        let text = chip(t, today: today)
        guard let diff = days(late: t, today: today) else { return (muted, stone, text) }
        return diff > 0 ? (coral, coralInk, text) : diff == 0 ? (yellow, yellowInk, text) : (blue, blueInk, text)
    }
}
