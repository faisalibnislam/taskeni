import SwiftUI
import TaskeniKit

/// src/shared/team.ts: the bands, periods and rules behind each person's track record, and the
/// answer of `team:ranking` (convex/team.ts).
enum TeamBand: String, CaseIterable, Sendable {
    case support, track, great, new

    var label: String {
        switch self {
        case .great: "Doing great"
        case .track: "On track"
        case .support: "Needs support"
        case .new: "Not enough to judge"
        }
    }

    var rule: String {
        switch self {
        case .great: "90% or more on time, and nothing overdue now"
        case .track: "Between the other two"
        case .support: "Under 60% on time, or 3 or more overdue now"
        case .new: "Fewer than 5 tasks due in this period"
        }
    }

    /// Most urgent first (`byUrgency`).
    var order: Int {
        switch self { case .support: 0; case .track: 1; case .great: 2; case .new: 3 }
    }

    // BAND_LOOK (features/team/teamStyle.js)
    var ink: Color {
        switch self { case .support: TK.textDanger; case .track: TK.textPrimary; case .great: TK.textSuccess; case .new: TK.textSecondary }
    }

    var bg: Color {
        switch self { case .support: TK.surfaceDangerSubtle; case .track, .new: TK.surfaceMuted; case .great: TK.surfaceSuccessSubtle }
    }

    var bar: Color {
        switch self { case .support: TK.stateDanger; case .track: TK.stateInfo; case .great: TK.stateSuccess; case .new: TK.textTertiary }
    }
}

enum TeamPeriod {
    static let all: [(days: Int, label: String)] = [(30, "30 days"), (90, "90 days"), (182, "6 months"), (365, "1 year")]
    static func label(_ days: Int) -> String { all.first { $0.days == days }?.label ?? "30 days" }
}

/// One person's record over the period (`PersonRecord`).
struct TeamRecord: Identifiable, Equatable, Sendable {
    let userId: String
    var due = 0, onTime = 0, late = 0, missed = 0, overdueNow = 0, open = 0, done = 0
    /// Minutes estimated and logged on tasks they finished in the period.
    var estimated: Double = 0, logged: Double = 0
    var rate: Double?
    var band: TeamBand = .new

    var id: String { userId }

    init?(_ v: JSONValue) {
        guard let id = v["userId"].string else { return nil }
        userId = id
        due = v["due"].int ?? 0; onTime = v["onTime"].int ?? 0; late = v["late"].int ?? 0; missed = v["missed"].int ?? 0
        overdueNow = v["overdueNow"].int ?? 0; open = v["open"].int ?? 0; done = v["done"].int ?? 0
        estimated = v["estimated"].double ?? 0; logged = v["logged"].double ?? 0
        rate = v["rate"].double
        band = TeamBand(rawValue: v["band"].string ?? "new") ?? .new
    }

    init(userId: String, band: TeamBand, due: Int = 0, onTime: Int = 0, overdueNow: Int = 0, open: Int = 0) {
        self.userId = userId; self.band = band; self.due = due; self.onTime = onTime; self.overdueNow = overdueNow; self.open = open
        rate = due > 0 ? Double(onTime) / Double(due) : nil
    }

    /// Why they are in their band (`bandReason`).
    var reason: String {
        if band == .new { return due > 0 ? "Only \(due) due so far" : "Nothing due yet" }
        return "\(TeamMath.percent(onTime, of: due))% on time · " + (overdueNow > 0 ? "\(overdueNow) overdue now" : "nothing overdue")
    }

    var percent: String { rate.map { "\(TeamMath.round($0 * 100))%" } ?? "—" }

    static func byUrgency(_ a: TeamRecord, _ b: TeamRecord) -> Double {
        if a.band != b.band { return Double(a.band.order - b.band.order) }
        if a.overdueNow != b.overdueNow { return Double(b.overdueNow - a.overdueNow) }
        return (a.rate ?? 1) - (b.rate ?? 1)
    }
}

/// `team:ranking`.
struct TeamRankingData: Equatable, Sendable {
    var records: [TeamRecord] = []
    var truncated = false

    init(_ v: JSONValue) {
        records = v["records"].array.compactMap(TeamRecord.init)
        truncated = v["truncated"].bool ?? false
    }
}

/// `team:notes`.
struct TeamNote: Identifiable, Equatable, Sendable {
    let id: String
    let body: String
    let createdAt: Double
    let updatedAt: Double

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.id = id
        body = v["body"].string ?? ""
        createdAt = v["createdAt"].double ?? 0
        updatedAt = v["updatedAt"].double ?? createdAt
    }

    var edited: Bool { updatedAt > createdAt + 60_000 }

    /// "Tue, Dec 22, 2026".
    var when: String {
        Date(timeIntervalSince1970: createdAt / 1000).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
    }
}

/// `ai:teamBriefing`: points with the people and boards each is about.
struct TeamBriefingPoint: Identifiable, Equatable, Sendable {
    let id: Int
    let text: String
    let refs: [String]

    static func list(_ v: JSONValue) -> [TeamBriefingPoint] {
        v["points"].array.enumerated().map { i, p in TeamBriefingPoint(id: i, text: p["text"].string ?? "", refs: p["refs"].array.compactMap(\.string)) }
    }
}

/// JavaScript's number habits, so every figure reads the same as on the web.
enum TeamMath {
    /// `Math.round`: halves go up.
    static func round(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    static func percent(_ n: Int, of total: Int) -> Int { total > 0 ? round(Double(n) / Double(total) * 100) : 0 }

    /// One decimal at most: 4.5, 4.
    static func tenth(_ x: Double) -> String {
        let r = Double(round(x * 10)) / 10
        return r == r.rounded() ? "\(Int(r))" : "\(r)"
    }

    static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let a = xs.sorted(), m = a.count / 2
        return a.count % 2 == 1 ? a[m] : (a[m - 1] + a[m]) / 2
    }

    /// `daysTxt` (HomeExtras.jsx).
    static func days(_ n: Double?) -> String {
        guard let n else { return "—" }
        if n < 1 { return "under a day" }
        let text = n < 10 ? String(format: "%.1f", n).replacingOccurrences(of: ".0", with: "") : "\(round(n))"
        return text + (round(n) == 1 ? " day" : " days")
    }

    /// `fmtMin` (teamStyle.js): 45m, 8.9h.
    static func minutes(_ m: Double) -> String { m >= 60 ? tenth(m / 60) + "h" : tenth(m) + "m" }

    static func grouped(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: "en_US"))) }

    enum Load { case high, room }
    /// `loadOf`: "High load" at 1.5× the average (and 3 more), "Has room" at half or less.
    static func load(open: Double, average: Double) -> Load? {
        if open >= average * 1.5 && open - average >= 3 { return .high }
        if open <= average * 0.5 && average - open >= 2 { return .room }
        return nil
    }
}

extension Array {
    /// A stable sort with a JavaScript-style comparator (negative, zero, positive).
    func teamSorted(_ cmp: (Element, Element) -> Double) -> [Element] {
        enumerated().sorted { a, b in
            let c = cmp(a.element, b.element)
            return c == 0 ? a.offset < b.offset : c < 0
        }.map(\.element)
    }
}

extension String {
    /// `localeCompare`.
    func teamCompare(_ other: String) -> Double { Double(localizedCompare(other).rawValue) }

    /// Search words: every one must appear.
    var teamWords: [String] { lowercased().split(whereSeparator: \.isWhitespace).map(String.init) }
}
