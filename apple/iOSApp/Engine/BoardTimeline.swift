import Foundation
import TaskeniKit

/// A board's Timeline: dated tasks as bars, from a week before the earliest date to three weeks
/// after the latest (30 to 400 days). Derived once per change by `BoardStore.timeline()`.
struct BoardTimeline {
    struct Row: Identifiable, Equatable {
        let task: BoardTask
        let start: Int // days from the first day shown
        let span: Int
        var id: String { task.id }
    }

    let today: String
    let firstDay: String
    let dayCount: Int
    /// Today's column, from the first day shown.
    let todayIndex: Int?
    /// The weekday of the first day shown (1 = Sunday … 7 = Saturday).
    let firstWeekday: Int
    let rows: [Row]
    let undatedCount: Int

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    init(tasks: [BoardTask], today: String) {
        let dated = tasks.filter { $0.startDate != nil || $0.dueDate != nil }
        let firstDay = DueText.add(-7, to: min(dated.compactMap { $0.startDate ?? $0.dueDate }.min() ?? today, today))
        let lastDay = DueText.add(21, to: max(dated.compactMap { $0.dueDate ?? $0.startDate }.max() ?? today, today))
        // Each date parsed once: a task's offset from the first day, then its span from that.
        let first = DueText.date(firstDay)
        func offset(_ day: String) -> Int? {
            guard let first, let d = DueText.date(day) else { return nil }
            return Int((d.timeIntervalSince(first) / 86_400).rounded())
        }
        self.today = today
        self.firstDay = firstDay
        dayCount = min(max(DueText.days(from: firstDay, to: lastDay) ?? 30, 30), 400)
        todayIndex = offset(today)
        firstWeekday = Self.utc.component(.weekday, from: first ?? Date())
        undatedCount = tasks.count - dated.count
        rows = dated.map { t -> Row in
            let s = t.startDate ?? t.dueDate!
            let e = max(t.dueDate ?? s, s)
            let start = offset(s)
            let end = e == s ? start : offset(e)
            let span = start.flatMap { a in end.map { $0 - a } } ?? 0
            return Row(task: t, start: start ?? 0, span: max(1, span + 1))
        }
        // Open work first, by start; finished tasks after it.
        .sorted { ($0.task.done ? 1 : 0, $0.start, $0.task.order) < ($1.task.done ? 1 : 0, $1.start, $1.task.order) }
    }
}
