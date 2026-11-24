import Foundation

/// Due dates as the API sends them ("yyyy-MM-dd", local days): moving them and naming them.
enum DueDay {
    private static let iso: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(_ day: String) -> Date? { iso.date(from: day) }
    static func string(_ date: Date) -> String { iso.string(from: date) }

    static func adding(_ days: Int, to day: String) -> String {
        guard let d = date(day), let next = Calendar.current.date(byAdding: .day, value: days, to: d) else { return day }
        return string(next)
    }

    /// The Monday after `day` (a week from Monday when `day` is one).
    static func nextWeek(from day: String) -> String {
        guard let d = date(day) else { return day }
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: d) // 1 = Sunday
        let ahead = (9 - weekday) % 7
        return adding(ahead == 0 ? 7 : ahead, to: day)
    }

    /// "Yesterday", "Tomorrow", "Friday" within the week, else "Mon 10 Nov".
    static func name(_ day: String, today: String) -> String {
        guard let d = date(day), let t = date(today) else { return day }
        let diff = Calendar.current.dateComponents([.day], from: t, to: d).day ?? 0
        switch diff {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case 2...6: return d.formatted(.dateTime.weekday(.wide))
        default: return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }

    /// "Mon 10 Nov" for menus.
    static func short(_ day: String) -> String {
        date(day)?.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) ?? day
    }
}
