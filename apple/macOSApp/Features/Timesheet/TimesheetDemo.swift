#if DEBUG
import Foundation
import TaskeniKit

/// The sample workspace's logged time (`--demo-data`, Debug only): a working week for most of the
/// team, some of it billable, on the sample tasks. Used only when `AppState.shared.isDemo`.
@MainActor
enum TimesheetDemo {
    static let tasks: [(id: String, key: String, title: String, board: String, estimate: Double?)] = [
        ("t3", "TSK-12", "Write the launch brief", "b_marketing", 240),
        ("t4", "TSK-15", "Review pricing page copy", "b_website", 90),
        ("t6", "TSK-20", "Record the product tour", "b_marketing", 300),
        ("t15", "TSK-40", "Fix signup form validation", "b_website", 180),
        ("t16", "TSK-41", "Migrate the blog to the new CMS", "b_website", 600),
        ("t1", "TSK-9", "Send October invoices", "b_operations", 60),
        ("t12", "TSK-34", "Webinar deck for partners", "b_marketing", nil),
        ("t18", "TSK-43", "Support macros for launch week", "b_operations", 120),
    ]

    static func sheet(start: String, boardId: String?) -> Timesheet {
        let zone = TimesheetStore.zone
        let clock = AClock(today: start, zone: zone)
        let people = TeamDemo.people.map(\.id)
        let today = TimesheetStore.today()
        // Weeks further back have less; future days have nothing.
        let weeksBack = max(0, (DueText.days(from: start, to: TimesheetStore.monday(of: today)) ?? 0) / 7)
        let seed = weeksBack * 3
        var out: [Timesheet.SheetTask] = []
        for (n, t) in tasks.enumerated() where boardId == nil || t.board == boardId {
            var logs: [(id: String?, userId: String?, minutes: Double, at: Double?, billable: Bool)] = []
            // Earlier time on the task, before this week.
            logs.append((id: "\(t.id)-old", userId: people[(n * 3) % people.count], minutes: Double(30 + (n * 25) % 120), at: clock.start(start) - 9 * AClock.day, billable: false))
            for d in 0..<7 {
                let day = DueText.add(d, to: start)
                if day > today || d >= 5 && (n + d) % 3 != 0 { continue }
                let who = people[(n * 2 + d + seed) % 6]
                let minutes = Double(((n + 2) * (d + 3) * 7 + seed * 11) % 150 + 15)
                if (n + d + seed) % 4 == 3 { continue }
                logs.append((id: "\(t.id)-\(start)-\(d)", userId: who, minutes: minutes, at: clock.start(day) + Double(9 + (n + d) % 8) * 3_600_000,
                             billable: t.board != "b_operations" && (n + d) % 3 != 1))
            }
            out.append(Timesheet.SheetTask(id: t.id, key: t.key, title: t.title, boardId: t.board, estimate: t.estimate, logs: logs))
        }
        return Timesheet.compute(out, start: start, zone: zone, people: people)
    }
}
#endif
