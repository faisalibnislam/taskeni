import Foundation
import TaskeniKit

// The board's pure logic, ported from the web's shared modules (src/shared/lanes.ts, guide.ts,
// core.ts recurrence, csv.ts, votes.ts) and the board filter in controller.jsx. No views, no state.

// MARK: - Filters

/// The board's filters, as the web stores them (`ui.filters` and saved filters' `filters`):
/// people, labels, priorities, a due range and a done state.
struct BoardFilterSpec: Codable, Equatable, Hashable {
    enum Due: String, Codable, CaseIterable, Identifiable {
        case any, overdue, today, week, none
        var id: String { rawValue }
        var label: String {
            switch self {
            case .any: String(localized: "Any Time")
            case .overdue: String(localized: "Overdue")
            case .today: String(localized: "Due Today")
            case .week: String(localized: "Due This Week")
            case .none: String(localized: "No Due Date")
            }
        }
    }
    enum Done: String, Codable, CaseIterable, Identifiable {
        case any, open, done
        var id: String { rawValue }
        var label: String {
            switch self {
            case .any: String(localized: "Open and Done")
            case .open: String(localized: "Open Only")
            case .done: String(localized: "Done Only")
            }
        }
    }

    var assignees: [String] = []
    var labels: [String] = []
    var priority: [String] = []
    var due: Due = .any
    var done: Done = .any

    var isEmpty: Bool { assignees.isEmpty && labels.isEmpty && priority.isEmpty && due == .any && done == .any }
    var count: Int { assignees.count + labels.count + priority.count + (due == .any ? 0 : 1) + (done == .any ? 0 : 1) }

    init() {}

    // Saved filters written by the web may leave keys out or use values this app doesn't know.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        assignees = (try? c.decode([String].self, forKey: .assignees)) ?? []
        labels = (try? c.decode([String].self, forKey: .labels)) ?? []
        priority = (try? c.decode([String].self, forKey: .priority)) ?? []
        due = (try? c.decode(String.self, forKey: .due)).flatMap(Due.init(rawValue:)) ?? .any
        done = (try? c.decode(String.self, forKey: .done)).flatMap(Done.init(rawValue:)) ?? .any
    }

    /// Whether a task passes (the web's `pass` in boardVM). `q` is lowercased and trimmed.
    func passes(_ t: BoardTask, q: String, today: String, description: String? = nil) -> Bool {
        if !q.isEmpty, !t.title.lowercased().contains(q), !t.key.lowercased().contains(q), !(description?.lowercased().contains(q) ?? false) { return false }
        if !assignees.isEmpty, !assignees.contains(where: t.assigneeIds.contains) { return false }
        if !labels.isEmpty, !labels.contains(where: t.labelIds.contains) { return false }
        if !priority.isEmpty, !priority.contains(t.priority) { return false }
        switch done {
        case .open: if t.done { return false }
        case .done: if !t.done { return false }
        case .any: break
        }
        switch due {
        case .overdue: if !(t.dueDate.map { $0 < today } ?? false) || t.done { return false }
        case .today: if t.dueDate != today { return false }
        case .week:
            guard let d = t.dueDate, d >= today, d <= DueText.add(7, to: today) else { return false }
        case .none: if t.dueDate != nil { return false }
        case .any: break
        }
        return true
    }
}

/// A filter saved on the board for everyone (`board.savedFilters`).
struct SavedBoardFilter: Codable, Equatable, Identifiable, Hashable {
    var id: String
    var name: String
    var filters: BoardFilterSpec
    var q: String?
    var ownerId: String?
}

// MARK: - Sort

/// How List and Table order tasks: the web's sorts plus votes when the board has them on.
enum BoardOrder: String, CaseIterable, Identifiable {
    case list, due, priority, title, updated, votes
    var id: String { rawValue }
    var label: String {
        switch self {
        case .list: String(localized: "List Order")
        case .due: String(localized: "Due Date")
        case .priority: String(localized: "Priority")
        case .title: String(localized: "Title")
        case .updated: String(localized: "Recently Updated")
        case .votes: String(localized: "Votes")
        }
    }

    static let rank = ["urgent": 0, "high": 1, "medium": 2, "low": 3, "none": 4]

    /// `tasks` in this order. `listIndex`: each list's place on the board; `updated` and `votes`
    /// look up a task's last change and its votes.
    func sorted(_ tasks: [BoardTask], listIndex: [String: Int], updated: (BoardTask) -> Double, votes: (String) -> Int) -> [BoardTask] {
        func listKey(_ t: BoardTask) -> (Int, Double) { (listIndex[t.listId] ?? .max, t.order) }
        switch self {
        case .list: return tasks.sorted { listKey($0) < listKey($1) }
        case .due: return tasks.sorted { ($0.dueDate ?? "9999", $0.dueTime ?? "99", listKey($0).0, $0.order) < ($1.dueDate ?? "9999", $1.dueTime ?? "99", listKey($1).0, $1.order) }
        case .priority: return tasks.sorted { (Self.rank[$0.priority] ?? 4, listKey($0).0, $0.order) < (Self.rank[$1.priority] ?? 4, listKey($1).0, $1.order) }
        case .title: return tasks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .updated: return tasks.sorted { updated($0) > updated($1) }
        case .votes:
            // Most votes first; ties keep list order (a stable sort over the list-ordered tasks).
            let base = tasks.sorted { listKey($0) < listKey($1) }
            let counts = Dictionary(base.map { ($0.id, votes($0.id)) }, uniquingKeysWith: { a, _ in a })
            return base.enumerated().sorted { a, b in
                let (va, vb) = (counts[a.element.id] ?? 0, counts[b.element.id] ?? 0)
                return va != vb ? va > vb : a.offset < b.offset
            }.map(\.element)
        }
    }
}

// MARK: - Custom fields

/// A board's custom field (`board.fields`): text, number, select, date, checkbox, URL or formula.
struct BoardViewField: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var name: String
    var type: String
    var options: [String]?
    var formula: String?

    init(id: String, name: String, type: String, options: [String]? = nil, formula: String? = nil) {
        self.id = id; self.name = name; self.type = type; self.options = options; self.formula = formula
    }

    /// The web stores a formula in `expr` (`src/shared/numbers.ts`).
    enum CodingKeys: String, CodingKey {
        case id, name, type, options
        case formula = "expr"
    }

    var isNumeric: Bool { type == "number" || type == "formula" }

    /// A task's value as the Table shows it.
    func text(_ value: JSONValue?) -> String {
        guard let value else { return "" }
        switch value {
        case .string(let s): return type == "date" ? (DueText.date(s).map { _ in DueText.short(s) } ?? s) : s
        case .number(let n): return BoardNumbers.format(n)
        case .bool(let b): return b ? "✓" : ""
        default: return ""
        }
    }

    func number(_ value: JSONValue?) -> Double? {
        switch value {
        case .number(let n)?: return n
        case .string(let s)?: return Double(s)
        default: return nil
        }
    }
}

enum BoardNumbers {
    static func format(_ n: Double) -> String {
        n.rounded() == n && abs(n) < 1e15 ? String(Int(n)) : n.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// "2h 30m" from minutes.
    static func duration(minutes: Double) -> String {
        let m = Int(minutes.rounded())
        if m < 60 { return "\(m)m" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }
}

/// What each list header (and the Table's footer) adds up (`board.listTotals`).
struct BoardListTotals: Codable, Equatable, Hashable {
    /// "estimate", "logged" or "field:<id>".
    var source: String
    /// "sum" or "avg".
    var op: String
}

// MARK: - Swimlanes (src/shared/lanes.ts)

let laneNone = "__none"

/// What the Board view's rows group by: nothing, assignee, priority, label or a dropdown field.
enum LaneBy: Hashable, Codable, RawRepresentable {
    case none, assignee, priority, label
    case field(String)

    init?(rawValue: String) {
        switch rawValue {
        case "none": self = .none
        case "assignee": self = .assignee
        case "priority": self = .priority
        case "label": self = .label
        default:
            guard rawValue.hasPrefix("field:") else { return nil }
            self = .field(String(rawValue.dropFirst(6)))
        }
    }

    var rawValue: String {
        switch self {
        case .none: "none"
        case .assignee: "assignee"
        case .priority: "priority"
        case .label: "label"
        case .field(let id): "field:\(id)"
        }
    }
}

struct Lane: Identifiable, Equatable, Hashable {
    let key: String
    let name: String
    var tone: String?
    var userId: String?
    var id: String { key }
}

/// The board facts lanes need: members, labels and dropdown fields.
struct LaneBoard {
    var memberIds: [String]
    var labels: [LabelTag]
    var fields: [BoardViewField]
    var selectFields: [BoardViewField] { fields.filter { $0.type == "select" } }
}

enum Lanes {
    static let priorityLanes: [Lane] = [
        Lane(key: "urgent", name: String(localized: "Urgent")), Lane(key: "high", name: String(localized: "High")),
        Lane(key: "medium", name: String(localized: "Medium")), Lane(key: "low", name: String(localized: "Low")),
        Lane(key: "none", name: String(localized: "No Priority")),
    ]

    /// A saved choice that still makes sense on this board (a deleted field falls back to none).
    static func clean(_ by: LaneBy, board: LaneBoard) -> LaneBy {
        if case .field(let id) = by { return board.selectFields.contains { $0.id == id } ? by : .none }
        return by
    }

    /// The Rows menu's choices.
    static func choices(_ board: LaneBoard) -> [(LaneBy, String)] {
        var out: [(LaneBy, String)] = [(.none, String(localized: "No Rows")), (.assignee, String(localized: "Assignee")), (.priority, String(localized: "Priority"))]
        if !board.labels.isEmpty { out.append((.label, String(localized: "Label"))) }
        out += board.selectFields.map { (.field($0.id), $0.name) }
        return out
    }

    /// The lane a task belongs to: its first assignee, its first board label, its priority or its value.
    static func key(of t: BoardTask, custom: [String: JSONValue]?, by: LaneBy, board: LaneBoard) -> String {
        switch by {
        case .assignee: return t.assigneeIds.first ?? laneNone
        case .priority: return priorityLanes.contains { $0.key == t.priority } && t.priority != "none" ? t.priority : "none"
        case .label:
            let ids = Set(board.labels.map(\.id))
            return t.labelIds.first(where: ids.contains) ?? laneNone
        case .field(let id):
            if case .string(let s)? = custom?[id], !s.isEmpty { return s }
            return laneNone
        case .none: return laneNone
        }
    }

    /// The lanes in order: every possible value, then values tasks use that aren't listed, then "No …".
    static func lanes(_ by: LaneBy, board: LaneBoard, keys usedKeys: [String], people: [Person]) -> [Lane] {
        if by == .priority { return priorityLanes }
        let used = usedKeys.filter { $0 != laneNone }
        func add(_ lanes: [Lane], _ extra: (String) -> Lane) -> [Lane] {
            var out = lanes
            var seen = Set(lanes.map(\.key))
            for k in used where !seen.contains(k) { seen.insert(k); out.append(extra(k)) }
            return out
        }
        switch by {
        case .assignee:
            let names = Dictionary(people.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
            let members = board.memberIds.filter { names[$0] != nil }.map { Lane(key: $0, name: names[$0]!, userId: $0) }
            return add(members) { Lane(key: $0, name: names[$0] ?? String(localized: "Former Member"), userId: $0) }
                + [Lane(key: laneNone, name: String(localized: "No Assignee"))]
        case .label:
            return board.labels.map { Lane(key: $0.id, name: $0.name.isEmpty ? String(localized: "Label") : $0.name, tone: $0.tone) }
                + [Lane(key: laneNone, name: String(localized: "No Label"))]
        case .field(let id):
            let f = board.selectFields.first { $0.id == id }
            return add((f?.options ?? []).map { Lane(key: $0, name: $0) }) { Lane(key: $0, name: $0) }
                + [Lane(key: laneNone, name: String(localized: "No \(f?.name ?? String(localized: "Value"))"))]
        default: return []
        }
    }

    /// What changes when a card is dropped in another lane (nil: nothing).
    enum Change: Equatable {
        case assignees([String])
        case priority(String)
        case labels([String])
        case custom(String, String?)
    }

    static func change(_ t: BoardTask, custom: [String: JSONValue]?, by: LaneBy, to: String, board: LaneBoard) -> Change? {
        let from = key(of: t, custom: custom, by: by, board: board)
        guard from != to else { return nil }
        switch by {
        case .assignee:
            if to == laneNone { return .assignees([]) }
            return .assignees([to] + t.assigneeIds.dropFirst().filter { $0 != to })
        case .priority: return .priority(to)
        case .label:
            if to == laneNone { return .labels([]) }
            return .labels([to] + t.labelIds.filter { $0 != from && $0 != to })
        case .field(let id): return .custom(id, to == laneNone ? nil : to)
        case .none: return nil
        }
    }
}

// MARK: - Guide (src/shared/guide.ts)

enum BoardGuideText {
    static let maxLength = 20_000

    /// FNV-1a over the trimmed text's UTF-16 units, as the web hashes it, plus its length.
    static func hash(_ text: String?) -> String {
        let s = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }
        var h: UInt32 = 0x811c9dc5
        var n = 0
        for u in s.utf16 {
            h ^= UInt32(u)
            h = h &* 0x01000193
            n += 1
        }
        return String(h, radix: 36) + "." + String(n, radix: 36)
    }

    static func shouldShow(_ guide: String?, seen: String?) -> Bool {
        let h = hash(guide)
        return !h.isEmpty && seen != h
    }
}

// MARK: - Recurrence (src/shared/core.ts)

/// A recurring series' rule (`series.rule`).
struct BoardRecurrenceRule: Codable, Equatable, Hashable {
    struct End: Codable, Equatable, Hashable { var type: String; var date: String?; var count: Int? }
    var freq: String
    var interval: Int?
    var unit: String?
    var weekdays: [Int]?
    var monthDay: Int?
    var startDate: String
    var time: String?
    var end: End?
}

/// A recurring task's series on this board.
struct BoardSeries: Codable, Equatable, Identifiable, Hashable {
    var id: String
    var boardId: String
    var listId: String?
    var rule: BoardRecurrenceRule
    var title: String
    var paused: Bool
    var ended: Bool
    var skipped: [String]
    var generated: Set<String>
}

enum Recurrence {
    private static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 0 = Sunday … 6 = Saturday.
    static func weekday(_ iso: String) -> Int {
        guard let d = DueText.date(iso) else { return 0 }
        return cal.component(.weekday, from: d) - 1
    }

    static func lastDay(year: Int, month: Int) -> Int {
        let d = cal.date(from: DateComponents(year: year, month: month, day: 1))!
        return cal.range(of: .day, in: .month, for: d)!.count
    }

    /// `iso` plus `months`, on `monthDay` (or the same day) clipped to the month's end.
    static func addMonthsClamped(_ iso: String, _ months: Int, day monthDay: Int? = nil) -> String {
        guard let d = DueText.date(iso) else { return iso }
        let c = cal.dateComponents([.year, .month, .day], from: d)
        var m = (c.month ?? 1) - 1 + months
        var y = c.year ?? 2000
        y += Int((Double(m) / 12).rounded(.down))
        m = ((m % 12) + 12) % 12
        let want = monthDay ?? c.day ?? 1
        let day = min(want, lastDay(year: y, month: m + 1))
        return String(format: "%04d-%02d-%02d", y, m + 1, day)
    }

    /// The rule's dates in order (the web's enumerateOccurrences).
    static func occurrences(_ rule: BoardRecurrenceRule, until: String? = nil, max: Int = 600) -> [String] {
        var res: [String] = []
        let end = rule.end ?? .init(type: "never")
        func stop(_ iso: String) -> Bool { end.type == "on" && end.date.map { iso > $0 } == true }
        func countHit() -> Bool { end.type == "after" && res.count >= (end.count ?? 1) }
        let weeklyish = rule.freq == "weekly" || (rule.freq == "custom" && rule.unit == "week")
        let interval = Swift.max(1, rule.interval ?? 1)
        if weeklyish {
            let days = (rule.weekdays?.isEmpty == false ? rule.weekdays! : [weekday(rule.startDate)]).sorted()
            var weekStart = DueText.add(-weekday(rule.startDate), to: rule.startDate)
            for _ in 0..<520 {
                for wd in days {
                    let iso = DueText.add(wd, to: weekStart)
                    if iso < rule.startDate { continue }
                    if stop(iso) { return res }
                    res.append(iso)
                    if countHit() || res.count >= max { return res }
                }
                if let until, weekStart > until { return res }
                weekStart = DueText.add(7 * interval, to: weekStart)
            }
            return res
        }
        var cur = rule.startDate
        for _ in 0..<1400 {
            var ok = true
            if rule.freq == "weekdays" { let wd = weekday(cur); ok = wd >= 1 && wd <= 5 }
            if ok {
                if stop(cur) { return res }
                res.append(cur)
                if countHit() || res.count >= max { return res }
            }
            if let until, cur > until { return res }
            if rule.freq == "monthly" || (rule.freq == "custom" && rule.unit == "month") {
                cur = addMonthsClamped(cur, interval, day: rule.monthDay)
            } else if rule.freq == "custom" && rule.unit == "day" {
                cur = DueText.add(interval, to: cur)
            } else {
                cur = DueText.add(1, to: cur)
            }
        }
        return res
    }

    /// How far ahead the server makes real tasks; later dates are projected.
    static let lookahead = 7

    /// The series' projected dates in [from, to]: past the lookahead, not skipped or generated.
    static func projected(_ s: BoardSeries, from: String, to: String, today: String) -> [String] {
        guard !s.ended else { return [] }
        let after = DueText.add(lookahead, to: today)
        return occurrences(s.rule, until: to, max: 400).filter {
            $0 >= from && $0 <= to && $0 > after && !s.skipped.contains($0) && !s.generated.contains($0)
        }
    }
}

// MARK: - Calendar grids

enum BoardCalendarMath {
    /// The 42 days of the month grid holding `anchor`, starting on `firstWeekday` (0 = Sunday).
    static func monthGrid(_ anchor: String, firstWeekday: Int) -> [String] {
        let first = String(anchor.prefix(8)) + "01"
        let back = (Recurrence.weekday(first) - firstWeekday + 7) % 7
        let start = DueText.add(-back, to: first)
        return (0..<42).map { DueText.add($0, to: start) }
    }

    static func weekGrid(_ anchor: String, firstWeekday: Int) -> [String] {
        let back = (Recurrence.weekday(anchor) - firstWeekday + 7) % 7
        let start = DueText.add(-back, to: anchor)
        return (0..<7).map { DueText.add($0, to: start) }
    }

    static func shiftMonth(_ anchor: String, by n: Int) -> String {
        Recurrence.addMonthsClamped(String(anchor.prefix(8)) + "01", n, day: 1)
    }
}

// MARK: - CSV (src/shared/csv.ts)

enum BoardViewCSV {
    static func escape(_ s: String) -> String {
        s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    static func line(_ cells: [String]) -> String { cells.map(escape).joined(separator: ",") }

    /// RFC 4180 rows: quoted cells, doubled quotes, CRLF or LF line ends; blank lines dropped.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var cell = ""
        var quoted = false
        var chars = Array(text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text)
        chars.append("\n")
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { cell.append("\""); i += 1 } else { quoted = false }
                } else { cell.append(c) }
            } else {
                switch c {
                case "\"": quoted = true
                case ",": row.append(cell); cell = ""
                case "\r\n", "\n", "\r":
                    row.append(cell); cell = ""
                    if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                    row = []
                default: cell.append(c)
                }
            }
            i += 1
        }
        return rows
    }

    /// One row of an import: the columns Taskeni understands, read by header name.
    struct ImportRow: Equatable {
        var title: String
        var list: String?
        var description: String?
        var dueDate: String?
        var priority: String?
        var assignees: [String] = []
        var labels: [String] = []
        var done = false
    }

    /// Rows with a title; headers matched loosely (Title/Name/Task, List/Status/Column, Due/Due date,
    /// Priority, Assignees/Assignee, Labels/Tags, Description/Notes, Done/Completed).
    static func importRows(_ text: String) -> [ImportRow] {
        let rows = parse(text)
        guard let header = rows.first else { return [] }
        let h = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func col(_ names: [String]) -> Int? { h.firstIndex { names.contains($0) } }
        guard let ti = col(["title", "name", "task", "summary"]) else { return [] }
        let li = col(["list", "status", "column", "stage"])
        let di = col(["due", "due date", "duedate", "due_date"])
        let pi = col(["priority"])
        let ai = col(["assignees", "assignee", "owner"])
        let lbi = col(["labels", "label", "tags"])
        let dsi = col(["description", "notes", "details"])
        let dni = col(["done", "completed", "complete"])
        func cell(_ r: [String], _ i: Int?) -> String? {
            guard let i, i < r.count else { return nil }
            let s = r[i].trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
        func split(_ s: String?) -> [String] {
            (s ?? "").split(whereSeparator: { $0 == ";" || $0 == "," || $0 == "|" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        return rows.dropFirst().compactMap { r in
            guard let title = cell(r, ti) else { return nil }
            let p = cell(r, pi)?.lowercased()
            let due = cell(r, di).flatMap { s -> String? in DueText.date(String(s.prefix(10))) != nil ? String(s.prefix(10)) : nil }
            let done = cell(r, dni).map { ["yes", "true", "1", "done", "x", "✓"].contains($0.lowercased()) } ?? false
            return ImportRow(title: String(title.prefix(500)), list: cell(r, li), description: cell(r, dsi), dueDate: due,
                             priority: p.flatMap { Palette.priorities.contains($0) ? $0 : nil }, assignees: split(cell(r, ai)), labels: split(cell(r, lbi)), done: done)
        }
    }
}
