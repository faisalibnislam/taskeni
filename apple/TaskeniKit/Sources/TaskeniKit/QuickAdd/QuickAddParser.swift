import Foundation

// Swift port of src/shared/quickAdd.ts — the deterministic natural-language parser behind
// "quick add". Keep the two in step: the cases in TaskeniCoreTests/QuickAddParserTests.swift are
// copied from src/shared/quickAdd.test.ts.
//
// Every date is computed from `context.today` ("YYYY-MM-DD", local) with integer day math, so the
// parser is pure. Weekdays use 0 = Sun … 6 = Sat. Token ranges are UTF-16 offsets, the same
// offsets JavaScript reports, so `(input as NSString).substring(with:)` reproduces them.
//
// One addition over the web parser: the REST API has no member or label lists, so when
// `context.members` / `context.labels` is nil the parser runs in "loose" mode and passes
// `@name` / `#label` through as raw references (the API resolves names, first names, emails and
// label names itself). An empty array means "known, and nothing matches".

public struct QuickAddMember: Sendable, Equatable {
    public var id: String
    public var name: String
    public var email: String?
    public init(id: String, name: String, email: String? = nil) {
        self.id = id
        self.name = name
        self.email = email
    }
}

public struct QuickAddLabel: Sendable, Equatable {
    public var id: String
    public var name: String
    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct QuickAddContext: Sendable {
    public var today: String
    public var members: [QuickAddMember]?
    public var labels: [QuickAddLabel]?
    public init(today: String, members: [QuickAddMember]? = nil, labels: [QuickAddLabel]? = nil) {
        self.today = today
        self.members = members
        self.labels = labels
    }
}

public enum QuickAddPriority: String, Sendable, CaseIterable, Codable {
    case none, low, medium, high, urgent
    public var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

public struct QuickAddRepeat: Sendable, Equatable {
    public enum Freq: String, Sendable { case daily, weekdays, weekly, monthly }
    public var freq: Freq
    public var weekdays: [Int]?
    public var monthDay: Int?
    public init(freq: Freq, weekdays: [Int]? = nil, monthDay: Int? = nil) {
        self.freq = freq
        self.weekdays = weekdays
        self.monthDay = monthDay
    }
}

public struct QuickAddToken: Sendable, Equatable {
    public enum Kind: String, Sendable { case assignee, label, priority, date, time, `repeat` }
    public var start: Int
    public var end: Int
    public var kind: Kind
    public var value: String
    public var display: String
    public init(start: Int, end: Int, kind: Kind, value: String, display: String) {
        self.start = start
        self.end = end
        self.kind = kind
        self.value = value
        self.display = display
    }
}

public struct QuickAddResult: Sendable, Equatable {
    public var title: String
    public var assigneeIds: [String]
    public var labelIds: [String]
    public var priority: QuickAddPriority
    public var dueDate: String?
    public var dueTime: String?
    public var `repeat`: QuickAddRepeat?
    public var tokens: [QuickAddToken]
}

public enum QuickAdd {
    /// Today's date as "YYYY-MM-DD" in `timeZone`.
    public static func today(in timeZone: TimeZone = .current, now: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: now)
        return DayMath.ymd(c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    public static func parse(_ input: String, context: QuickAddContext) -> QuickAddResult {
        var parser = Parser(input: input, ctx: context)
        return parser.run()
    }
}

// MARK: - Date math on YYYY-MM-DD strings

enum DayMath {
    static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
    static func ymd(_ y: Int, _ m: Int, _ d: Int) -> String { "\(y)-\(pad(m))-\(pad(d))" }

    static func parts(_ iso: String) -> (Int, Int, Int) {
        let p = iso.split(separator: "-").map { Int($0) ?? 0 }
        return (p.count > 0 ? p[0] : 1970, p.count > 1 ? p[1] : 1, p.count > 2 ? p[2] : 1)
    }

    /// Days since 1970-01-01 (proleptic Gregorian), Howard Hinnant's algorithm.
    static func toDays(_ iso: String) -> Int {
        let (y0, m, d) = parts(iso)
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (m + 9) % 12
        let doy = (153 * mp + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    static func fromDays(_ n: Int) -> String {
        let z = n + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        let y = yoe + era * 400 + (m <= 2 ? 1 : 0)
        return ymd(y, m, d)
    }

    static func addDays(_ iso: String, _ n: Int) -> String { fromDays(toDays(iso) + n) }

    static func weekdayOf(_ iso: String) -> Int {
        let r = (toDays(iso) + 4) % 7 // 1970-01-01 was a Thursday
        return r < 0 ? r + 7 : r
    }

    static func daysInMonth(_ y: Int, _ m: Int) -> Int {
        switch m {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        default: return (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 ? 29 : 28
        }
    }

    static func isValidYmd(_ y: Int, _ m: Int, _ d: Int) -> Bool {
        m >= 1 && m <= 12 && d >= 1 && d <= daysInMonth(y, m)
    }

    static func addMonths(_ iso: String, _ n: Int, dayOverride: Int? = nil) -> String {
        let (y, m, d) = parts(iso)
        let total = y * 12 + (m - 1) + n
        let ny = Int((Double(total) / 12).rounded(.down))
        let nm = total - ny * 12 + 1
        return ymd(ny, nm, min(dayOverride ?? d, daysInMonth(ny, nm)))
    }

    /// First date ≥ today (or > today when excludeToday) falling on weekday `wd`.
    static func nextWeekday(_ today: String, _ wd: Int, excludeToday: Bool) -> String {
        var diff = (wd - weekdayOf(today) + 7) % 7
        if diff == 0 && excludeToday { diff = 7 }
        return addDays(today, diff)
    }

    /// Monday of the week after today's (weeks run Mon–Sun).
    static func nextWeekMonday(_ today: String) -> String {
        let dow = weekdayOf(today)
        let diff = (1 - dow + 7) % 7
        return addDays(today, diff == 0 ? 7 : diff)
    }

    static func nextMonthDay(_ today: String, _ monthDay: Int) -> String {
        let (y, m, d) = parts(today)
        let thisMonth = min(monthDay, daysInMonth(y, m))
        if thisMonth >= d { return ymd(y, m, thisMonth) }
        return addMonths(ymd(y, m, 1), 1, dayOverride: monthDay)
    }

    static func rollMonthDay(_ today: String, _ m: Int, _ d: Int, year: Int?) -> String? {
        if let year { return isValidYmd(year, m, d) ? ymd(year, m, d) : nil }
        let ty = parts(today).0
        if isValidYmd(ty, m, d) && ymd(ty, m, d) >= today { return ymd(ty, m, d) }
        return isValidYmd(ty + 1, m, d) ? ymd(ty + 1, m, d) : nil
    }

    static func endOfMonth(_ today: String) -> String {
        let (y, m, _) = parts(today)
        return ymd(y, m, daysInMonth(y, m))
    }
}

// MARK: - Vocabulary

private enum Vocab {
    static let weekdays: [String: Int] = [
        "sunday": 0, "sun": 0,
        "monday": 1, "mon": 1,
        "tuesday": 2, "tue": 2, "tues": 2,
        "wednesday": 3, "wed": 3,
        "thursday": 4, "thu": 4, "thur": 4, "thurs": 4,
        "friday": 5, "fri": 5,
        "saturday": 6, "sat": 6,
    ]
    /// Abbreviations that are also ordinary English words.
    static let ambiguousWeekdays: Set<String> = ["sun", "sat"]
    static let weekdayContext: Set<String> = ["on", "by", "due", "next", "this", "every"]

    static let months: [String: Int] = [
        "january": 1, "jan": 1, "february": 2, "feb": 2, "march": 3, "mar": 3, "april": 4, "apr": 4,
        "may": 5, "june": 6, "jun": 6, "july": 7, "jul": 7, "august": 8, "aug": 8,
        "september": 9, "sep": 9, "sept": 9, "october": 10, "oct": 10, "november": 11, "nov": 11,
        "december": 12, "dec": 12,
    ]

    static let countWords: [String: Int] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
    ]

    static let priorities: [String: QuickAddPriority] = [
        "!urgent": .urgent, "!high": .high, "!medium": .medium, "!med": .medium, "!low": .low,
        "!1": .urgent, "!2": .high, "!3": .medium, "!4": .low,
        "p1": .urgent, "p2": .high, "p3": .medium, "p4": .low,
    ]

    static let wdShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static let monthShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
}

// MARK: - Regex helper (NSRegularExpression works in UTF-16, like JavaScript)

struct Rx: Sendable {
    let re: NSRegularExpression
    init(_ pattern: String) {
        // Patterns are compile-time constants; a bad one is a programming error.
        re = try! NSRegularExpression(pattern: pattern, options: [])
    }

    /// Whole-string match; returns capture groups (nil when a group didn't take part).
    func exec(_ s: String) -> [String?]? {
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }

    func test(_ s: String) -> Bool { exec(s) != nil }

    func matches(in s: String) -> [NSTextCheckingResult] {
        re.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length))
    }
}

private enum Pattern {
    static let dayNum = Rx(#"^(\d{1,2})(?:st|nd|rd|th)?$"#)
    static let year = Rx(#"^(20\d\d)$"#)
    static let meridiem = Rx(#"^(am|pm|a\.m\.?|p\.m\.?)$"#)
    static let words = Rx(#"\S+"#)
    static let quotedLabel = Rx(#"#["“]([^"”]+)["”]"#)
    static let digits3 = Rx(#"^\d{1,3}$"#)
    static let slashDate = Rx(#"^(\d{1,2})/(\d{1,2})(?:/(\d{2}|\d{4}))?$"#)
    static let isoDate = Rx(#"^(\d{4})-(\d{2})-(\d{2})$"#)
    static let timeOne = Rx(#"^(\d{1,2})(?::(\d{2}))?(am|pm|a\.m\.?|p\.m\.?)$"#)
    static let time24 = Rx(#"^(\d{1,2}):(\d{2})$"#)
    static let timeBare = Rx(#"^(\d{1,2})(?::(\d{2}))?$"#)
    static let endsComma = Rx(#",\s*$"#)
    static let lead = Rx(#"^\s*([,.;:!?])(?=\s|$)"#)
    static let trailingSpace = Rx(#"\s+$"#)
    static let endsSep = Rx(#"[,;:]$"#)
    static let isSep = Rx(#"[,;:]"#)
    static let trailingSepWithSpace = Rx(#"\s*[,;:]$"#)
    static let manySpaces = Rx(#"\s+"#)
    static let labelNorm = Rx(#"[\s_-]+"#)
    static let looseRef = Rx(#"^[\p{L}\p{N}][\p{L}\p{N}._'-]*$"#)
    static let allDigits = Rx(#"^\d+$"#)
}

private extension Rx {
    func replace(_ s: String, with template: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: template)
    }
}

// MARK: - Parser

private struct Word {
    var core: String
    var lower: String
    var start: Int
    var end: Int
    var rawEnd: Int
    var consumed: Bool
}

private struct DateMatch { var len: Int; var date: String; var time: String? }
private struct TimeMatch { var len: Int; var time: String }
private struct RepeatMatch { var len: Int; var rule: QuickAddRepeat; var implicit: Bool }

private struct Parser {
    let input: String
    let ns: NSString
    let ctx: QuickAddContext
    let today: String
    var words: [Word]
    var tokens: [QuickAddToken] = []
    var result: QuickAddResult

    init(input: String, ctx: QuickAddContext) {
        self.input = input
        self.ns = input as NSString
        self.ctx = ctx
        self.today = ctx.today
        self.words = Parser.splitWords(input)
        self.result = QuickAddResult(title: "", assigneeIds: [], labelIds: [], priority: .none, dueDate: nil, dueTime: nil, repeat: nil, tokens: [])
    }

    static func splitWords(_ input: String) -> [Word] {
        let ns = input as NSString
        let leading: Set<unichar> = Set("([".utf16)
        let trailing: Set<unichar> = Set(",.;:!?)]\"'”’".utf16)
        var out: [Word] = []
        for m in Pattern.words.matches(in: input) {
            let raw = m.range
            var s = 0
            var e = raw.length
            while s < e - 1 && leading.contains(ns.character(at: raw.location + s)) { s += 1 }
            while e > s + 1 && trailing.contains(ns.character(at: raw.location + e - 1)) { e -= 1 }
            let core = ns.substring(with: NSRange(location: raw.location + s, length: e - s))
            out.append(Word(core: core, lower: core.lowercased(), start: raw.location + s, end: raw.location + e, rawEnd: raw.location + raw.length, consumed: false))
        }
        return out
    }

    func lw(_ j: Int) -> String? { j >= 0 && j < words.count && !words[j].consumed ? words[j].lower : nil }

    func free(_ i: Int, _ len: Int) -> Bool {
        for k in i..<(i + len) where k >= words.count || words[k].consumed { return false }
        return true
    }

    @discardableResult
    mutating func consume(_ i: Int, _ len: Int, _ kind: QuickAddToken.Kind, _ value: String, _ display: String) -> Int {
        for k in i..<(i + len) { words[k].consumed = true }
        tokens.append(QuickAddToken(start: words[i].start, end: words[i + len - 1].end, kind: kind, value: value, display: display))
        return tokens.count - 1
    }

    func isAmbiguousWeekdayOk(_ j: Int) -> Bool {
        let prev = j > 0 ? words[j - 1].lower : ""
        return Vocab.weekdayContext.contains(prev) || j == words.count - 1
    }

    // MARK: matchers

    func matchDate(_ j: Int) -> DateMatch? {
        guard let w0 = lw(j) else { return nil }
        let w1 = lw(j + 1), w2 = lw(j + 2), w3 = lw(j + 3)

        switch w0 {
        case "today": return DateMatch(len: 1, date: today)
        case "tonight": return DateMatch(len: 1, date: today, time: "18:00")
        case "tomorrow", "tmrw": return DateMatch(len: 1, date: DayMath.addDays(today, 1))
        case "eow": return DateMatch(len: 1, date: DayMath.nextWeekday(today, 5, excludeToday: false))
        case "eom": return DateMatch(len: 1, date: DayMath.endOfMonth(today))
        default: break
        }

        if let wd = Vocab.weekdays[w0] {
            if Vocab.ambiguousWeekdays.contains(w0) && !isAmbiguousWeekdayOk(j) { return nil }
            return DateMatch(len: 1, date: DayMath.nextWeekday(today, wd, excludeToday: true))
        }
        if w0 == "next", let w1 {
            if let wd = Vocab.weekdays[w1] { return DateMatch(len: 2, date: DayMath.addDays(DayMath.nextWeekMonday(today), (wd + 6) % 7)) }
            if w1 == "week" { return DateMatch(len: 2, date: DayMath.nextWeekMonday(today)) }
            if w1 == "month" { return DateMatch(len: 2, date: DayMath.addMonths(today, 1, dayOverride: 1)) }
        }
        if w0 == "this", let w1, let wd = Vocab.weekdays[w1] {
            return DateMatch(len: 2, date: DayMath.nextWeekday(today, wd, excludeToday: false))
        }
        if w0 == "in", let w1, let w2 {
            let n = Pattern.digits3.test(w1) ? Int(w1) : Vocab.countWords[w1]
            if let n, n > 0 {
                let unit = w2.hasSuffix("s") ? String(w2.dropLast()) : w2
                if unit == "day" { return DateMatch(len: 3, date: DayMath.addDays(today, n)) }
                if unit == "week" { return DateMatch(len: 3, date: DayMath.addDays(today, 7 * n)) }
                if unit == "month" { return DateMatch(len: 3, date: DayMath.addMonths(today, n)) }
            }
        }
        if w0 == "end" && w1 == "of" {
            let off = w2 == "the" ? 1 : 0
            let unit = off == 1 ? w3 : w2
            if unit == "week" { return DateMatch(len: 3 + off, date: DayMath.nextWeekday(today, 5, excludeToday: false)) }
            if unit == "month" { return DateMatch(len: 3 + off, date: DayMath.endOfMonth(today)) }
        }

        // month day [year]
        if let month = Vocab.months[w0], let w1, let dm = Pattern.dayNum.exec(w1), let day = Int(dm[1] ?? "") {
            let year = w2.flatMap { Pattern.year.test($0) ? Int($0) : nil }
            if let date = DayMath.rollMonthDay(today, month, day, year: year) {
                return DateMatch(len: year != nil ? 3 : 2, date: date)
            }
        }
        // day [of] month [year]
        if let dm0 = Pattern.dayNum.exec(w0), let day = Int(dm0[1] ?? ""), let w1 {
            let off = (w1 == "of" && w2 != nil && Vocab.months[w2!] != nil) ? 1 : 0
            let mw = off == 1 ? w2 : w1
            if let mw, let month = Vocab.months[mw] {
                let yw = lw(j + 2 + off)
                let year = yw.flatMap { Pattern.year.test($0) ? Int($0) : nil }
                if let date = DayMath.rollMonthDay(today, month, day, year: year) {
                    return DateMatch(len: 2 + off + (year != nil ? 1 : 0), date: date)
                }
            }
        }
        // M/D[/YYYY|/YY]
        if let md = Pattern.slashDate.exec(w0), let m = Int(md[1] ?? ""), let d = Int(md[2] ?? "") {
            var year: Int?
            if let y = md[3] { year = y.count == 2 ? 2000 + (Int(y) ?? 0) : Int(y) }
            if let date = DayMath.rollMonthDay(today, m, d, year: year) { return DateMatch(len: 1, date: date) }
        }
        // ISO
        if let iso = Pattern.isoDate.exec(w0), let y = Int(iso[1] ?? ""), let m = Int(iso[2] ?? ""), let d = Int(iso[3] ?? ""),
           DayMath.isValidYmd(y, m, d) {
            return DateMatch(len: 1, date: w0)
        }
        return nil
    }

    func matchTime(_ j: Int) -> TimeMatch? {
        guard let w0 = lw(j) else { return nil }
        if w0 == "noon" { return TimeMatch(len: 1, time: "12:00") }
        if w0 == "midnight" { return TimeMatch(len: 1, time: "00:00") }
        if let one = Pattern.timeOne.exec(w0) {
            guard let t = Parser.to24(Int(one[1] ?? "") ?? -1, one[2], one[3] ?? "") else { return nil }
            return TimeMatch(len: 1, time: t)
        }
        let h24 = Pattern.time24.exec(w0)
        let bare = Pattern.timeBare.exec(w0)
        if let bare, let w1 = lw(j + 1), Pattern.meridiem.test(w1) {
            guard let t = Parser.to24(Int(bare[1] ?? "") ?? -1, bare[2], w1) else { return nil }
            return TimeMatch(len: 2, time: t)
        }
        if let h24, let h = Int(h24[1] ?? ""), let m = Int(h24[2] ?? ""), h <= 23, m <= 59 {
            return TimeMatch(len: 1, time: "\(DayMath.pad(h)):\(DayMath.pad(m))")
        }
        return nil
    }

    func matchRepeat(_ j: Int) -> RepeatMatch? {
        guard let w0 = lw(j) else { return nil }
        let w1 = lw(j + 1)
        let todayWd = DayMath.weekdayOf(today)
        if w0 == "daily" || w0 == "everyday" { return RepeatMatch(len: 1, rule: .init(freq: .daily), implicit: false) }
        if w0 == "weekdays" { return RepeatMatch(len: 1, rule: .init(freq: .weekdays), implicit: false) }
        if w0 == "weekly" { return RepeatMatch(len: 1, rule: .init(freq: .weekly, weekdays: [todayWd]), implicit: true) }
        if w0 == "monthly" { return monthly(j + 1, baseLen: 1) }
        guard w0 == "every", let w1 else { return nil }
        if w1 == "day" { return RepeatMatch(len: 2, rule: .init(freq: .daily), implicit: false) }
        if w1 == "weekday" || w1 == "weekdays" { return RepeatMatch(len: 2, rule: .init(freq: .weekdays), implicit: false) }
        if w1 == "week" { return RepeatMatch(len: 2, rule: .init(freq: .weekly, weekdays: [todayWd]), implicit: true) }
        if w1 == "month" { return monthly(j + 2, baseLen: 2) }
        if let first = Vocab.weekdays[w1] {
            var days = [first]
            var k = j + 2
            while true {
                // "mon and thu", "mon & thu", "mon, thu", "mon, and thu"
                let sep = lw(k)
                if sep == "and" || sep == "&" || sep == "+" {
                    if let next = lw(k + 1), let wd = Vocab.weekdays[next] { days.append(wd); k += 2; continue }
                    break
                }
                let prev = words[k - 1]
                let prevEndsComma = Pattern.endsComma.test(ns.substring(with: NSRange(location: prev.start, length: prev.rawEnd - prev.start)))
                if prevEndsComma, let sep, let wd = Vocab.weekdays[sep] { days.append(wd); k += 1; continue }
                break
            }
            return RepeatMatch(len: k - j, rule: .init(freq: .weekly, weekdays: Array(Set(days)).sorted()), implicit: false)
        }
        return nil
    }

    func monthly(_ k: Int, baseLen: Int) -> RepeatMatch {
        // optional "on the 15th" / "on the 15" / "on 15th"
        if lw(k) == "on" {
            let off = lw(k + 1) == "the" ? 1 : 0
            if let dw = lw(k + 1 + off), let dm = Pattern.dayNum.exec(dw), let n = Int(dm[1] ?? ""), n >= 1, n <= 31 {
                return RepeatMatch(len: baseLen + 2 + off, rule: .init(freq: .monthly, monthDay: n), implicit: false)
            }
        }
        return RepeatMatch(len: baseLen, rule: .init(freq: .monthly, monthDay: DayMath.parts(today).2), implicit: true)
    }

    /// Offsets to try for optional leading prefix words, longest first.
    func prefixOffsets(_ i: Int, _ second: Set<String>) -> [Int] {
        let w0 = lw(i)
        if w0 == "due" { return second.contains(lw(i + 1) ?? "") ? [2, 1, 0] : [1, 0] }
        if let w0, second.contains(w0) { return [1, 0] }
        return [0]
    }

    // MARK: people and labels

    func findMember(_ query: String) -> (id: String, name: String)? {
        let q = query.lowercased()
        guard let members = ctx.members else {
            // Loose mode: pass the reference through for the server to resolve.
            return Pattern.looseRef.test(query) ? (q, "@" + query) : nil
        }
        func keys(_ m: QuickAddMember) -> [String] {
            let name = m.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var k = [String(name.split(whereSeparator: { $0.isWhitespace }).first ?? ""), name.filter { !$0.isWhitespace }]
            if let email = m.email { k.append(String(email.lowercased().split(separator: "@", omittingEmptySubsequences: false).first ?? "")) }
            return k.filter { !$0.isEmpty }
        }
        let exact = members.filter { keys($0).contains(q) }
        if exact.count == 1 { return (exact[0].id, exact[0].name) }
        if exact.count > 1 { return nil } // two people share the name: don't guess
        if (q as NSString).length < 2 { return nil }
        let prefix = members.filter { keys($0).contains { $0.hasPrefix(q) } }
        return prefix.count == 1 ? (prefix[0].id, prefix[0].name) : nil
    }

    func findLabel(_ query: String) -> (id: String, name: String)? {
        guard let labels = ctx.labels else {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || Pattern.allDigits.test(trimmed) { return nil } // "Fix #42" is an issue number
            return (trimmed, trimmed)
        }
        func norm(_ s: String) -> String { Pattern.labelNorm.replace(s.lowercased(), with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
        let raw = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = labels.first(where: { $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == raw }) { return (exact.id, exact.name) }
        let q = norm(query)
        let loose = labels.filter { norm($0.name) == q }
        return loose.count == 1 ? (loose[0].id, loose[0].name) : nil
    }

    // MARK: main

    mutating func run() -> QuickAddResult {
        var timeIsSoft = false
        var repeatImplicit = false
        var repeatTokenIndex: Int?

        // labels written as #"Multi word" (span several words)
        for m in Pattern.quotedLabel.matches(in: input) {
            guard let label = findLabel(ns.substring(with: m.range(at: 1))) else { continue }
            let start = m.range.location
            let end = start + m.range.length
            let covered = words.indices.filter { words[$0].start < end && words[$0].rawEnd > start }
            if covered.contains(where: { words[$0].consumed }) { continue }
            for k in covered { words[k].consumed = true }
            tokens.append(QuickAddToken(start: start, end: end, kind: .label, value: label.id, display: label.name))
            if !result.labelIds.contains(label.id) { result.labelIds.append(label.id) }
        }

        let datePrefix: Set<String> = ["on", "by"]
        let timePrefix: Set<String> = ["at", "by"]

        var i = 0
        while i < words.count {
            defer { i += 1 }
            if words[i].consumed { continue }
            let w = words[i].lower

            if result.repeat == nil, let r = matchRepeat(i), free(i, r.len) {
                result.repeat = r.rule
                repeatImplicit = r.implicit
                repeatTokenIndex = consume(i, r.len, .repeat, "", "")
                i += r.len - 1
                continue
            }

            if result.dueDate == nil {
                var hit = false
                for off in prefixOffsets(i, datePrefix) {
                    guard let d = matchDate(i + off), free(i, off + d.len) else { continue }
                    result.dueDate = d.date
                    consume(i, off + d.len, .date, d.date, Parser.dateDisplay(d.date, today))
                    if let t = d.time, result.dueTime == nil {
                        result.dueTime = t
                        timeIsSoft = true
                    }
                    i += off + d.len - 1
                    hit = true
                    break
                }
                if hit { continue }
            }

            if result.dueTime == nil || timeIsSoft {
                var hit = false
                for off in prefixOffsets(i, timePrefix) {
                    guard let t = matchTime(i + off), free(i, off + t.len) else { continue }
                    result.dueTime = t.time
                    timeIsSoft = false
                    consume(i, off + t.len, .time, t.time, Parser.timeDisplay(t.time))
                    i += off + t.len - 1
                    hit = true
                    break
                }
                if hit { continue }
            }

            if let p = Vocab.priorities[w], result.priority == .none {
                result.priority = p
                consume(i, 1, .priority, p.rawValue, p.label)
                continue
            }

            if (w as NSString).length > 1 && w.hasPrefix("@") {
                if let member = findMember(String(words[i].core.dropFirst())) {
                    consume(i, 1, .assignee, member.id, member.name)
                    if !result.assigneeIds.contains(member.id) { result.assigneeIds.append(member.id) }
                    continue
                }
            }

            if (w as NSString).length > 1 && w.hasPrefix("#") {
                if let label = findLabel(String(words[i].core.dropFirst())) {
                    consume(i, 1, .label, label.id, label.name)
                    if !result.labelIds.contains(label.id) { result.labelIds.append(label.id) }
                    continue
                }
            }
        }

        // repeat post-processing
        if var r = result.repeat, let ti = repeatTokenIndex {
            if repeatImplicit, let due = result.dueDate {
                // "weekly on friday" / "monthly starting oct 20": anchor on the explicit date.
                if r.freq == .weekly { r.weekdays = [DayMath.weekdayOf(due)] }
                if r.freq == .monthly { r.monthDay = DayMath.parts(due).2 }
            }
            if result.dueDate == nil { result.dueDate = Parser.firstOccurrence(r, today) }
            tokens[ti].value = Parser.repeatValue(r)
            tokens[ti].display = Parser.repeatDisplay(r)
            result.repeat = r
        }

        tokens.sort { $0.start < $1.start }

        // Title: remove token ranges; only tidy punctuation at the seams a removal created.
        var title = ""
        var cursor = 0
        for end in tokens.map({ ($0.start, $0.end) }) + [(ns.length, ns.length)] {
            var seg = ns.substring(with: NSRange(location: cursor, length: max(0, end.0 - cursor)))
            if cursor > 0, let lead = Pattern.lead.exec(seg), let punct = lead[1], let whole = lead[0] {
                title = Pattern.trailingSpace.replace(title, with: "")
                if Pattern.endsSep.test(title) && Pattern.isSep.test(punct) {
                    seg = (seg as NSString).substring(from: (whole as NSString).length)
                } else if title.isEmpty {
                    seg = (seg as NSString).substring(from: (whole as NSString).length)
                }
            }
            title += seg + " "
            cursor = end.1
        }
        title = Pattern.manySpaces.replace(title, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEndLength = (Pattern.trailingSpace.replace(input, with: "") as NSString).length
        if let last = tokens.last, last.end >= trimmedEndLength - 1 {
            title = Pattern.trailingSepWithSpace.replace(title, with: "")
        }
        result.title = title.isEmpty ? input.trimmingCharacters(in: .whitespacesAndNewlines) : title
        result.tokens = tokens
        return result
    }

    // MARK: helpers

    static func to24(_ h: Int, _ mm: String?, _ meridiem: String) -> String? {
        let m = mm.flatMap { Int($0) } ?? 0
        if h < 1 || h > 12 || m > 59 { return nil }
        let hour = (h % 12) + (meridiem.hasPrefix("p") ? 12 : 0)
        return "\(DayMath.pad(hour)):\(DayMath.pad(m))"
    }

    static func firstOccurrence(_ r: QuickAddRepeat, _ today: String) -> String {
        switch r.freq {
        case .daily:
            return today
        case .weekdays:
            let dow = DayMath.weekdayOf(today)
            return dow == 6 ? DayMath.addDays(today, 2) : dow == 0 ? DayMath.addDays(today, 1) : today
        case .weekly:
            let days = (r.weekdays?.isEmpty == false) ? r.weekdays! : [DayMath.weekdayOf(today)]
            return days.map { DayMath.nextWeekday(today, $0, excludeToday: false) }.sorted()[0]
        case .monthly:
            return DayMath.nextMonthDay(today, r.monthDay ?? DayMath.parts(today).2)
        }
    }

    static func repeatValue(_ r: QuickAddRepeat) -> String {
        switch r.freq {
        case .weekly: return "weekly:" + (r.weekdays ?? []).map(String.init).joined(separator: ",")
        case .monthly: return "monthly:\(r.monthDay ?? 1)"
        default: return r.freq.rawValue
        }
    }

    static func ordinal(_ n: Int) -> String {
        let suffixes = ["th", "st", "nd", "rd"]
        let s = (n % 100 >= 11 && n % 100 <= 13) ? "th" : (n % 10 < 4 ? suffixes[n % 10] : "th")
        return "\(n)\(s)"
    }

    static func repeatDisplay(_ r: QuickAddRepeat) -> String {
        switch r.freq {
        case .daily: return "Every day"
        case .weekdays: return "Every weekday"
        case .weekly:
            let names = (r.weekdays ?? []).map { Vocab.wdShort[$0] }
            if names.count > 1 { return "Every " + names.dropLast().joined(separator: ", ") + " & " + names.last! }
            return "Every " + (names.first ?? "")
        case .monthly: return "Every month on the \(ordinal(r.monthDay ?? 1))"
        }
    }

    static func dateDisplay(_ date: String, _ today: String) -> String {
        if date == today { return "Today" }
        if date == DayMath.addDays(today, 1) { return "Tomorrow" }
        let (y, m, d) = DayMath.parts(date)
        guard (1...12).contains(m), Vocab.wdShort.indices.contains(DayMath.weekdayOf(date)) else { return date }
        let base = "\(Vocab.wdShort[DayMath.weekdayOf(date)]), \(Vocab.monthShort[m - 1]) \(d)"
        return y == DayMath.parts(today).0 ? base : "\(base), \(y)"
    }

    static func timeDisplay(_ time: String) -> String {
        let p = time.split(separator: ":").map { Int($0) ?? 0 }
        guard let h = p.first else { return time }
        let m = p.count > 1 ? p[1] : 0
        let h12 = h % 12 == 0 ? 12 : h % 12
        let suffix = h < 12 ? "AM" : "PM"
        return m == 0 ? "\(h12) \(suffix)" : "\(h12):\(DayMath.pad(m)) \(suffix)"
    }
}
