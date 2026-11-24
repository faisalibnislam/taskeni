import Foundation
import TaskeniKit

// The task as the web app stores it (convex/schema.ts `tasks`), read from the workspace's synced
// documents (`app:workspaceTasks`, `workspaceCore`, `workspaceComments`, `workspacePlacements`)
// and written back field by field through `sync:apply`, exactly like the web app's store
// (src/app-view/sync.js). Plain values and pure helpers only: no views, no network.

typealias Doc = [String: JSONValue]

// MARK: - Task

/// One task document. Reads and writes the stored fields by name, so fields this app doesn't
/// know about pass through untouched.
struct TaskDoc: Equatable, Identifiable {
    var raw: Doc

    init(_ raw: Doc) { self.raw = raw }

    var id: String { raw["id"]?.string ?? "" }
    var key: String { raw["key"]?.string ?? "" }
    /// The key a router opens the task by (its key, else its id).
    var ref: String { key.isEmpty ? id : key }

    var title: String { get { s("title") ?? "" } set { raw["title"] = .string(newValue) } }
    var description: String { get { s("description") ?? "" } set { raw["description"] = .string(newValue) } }
    var boardId: String { get { s("boardId") ?? "" } set { raw["boardId"] = .string(newValue) } }
    var listId: String { get { s("listId") ?? "" } set { raw["listId"] = .string(newValue) } }
    var order: Double { get { raw["order"]?.double ?? 0 } set { raw["order"] = .number(newValue) } }
    var assigneeIds: [String] { get { strings("assigneeIds") } set { raw["assigneeIds"] = .array(newValue.map(JSONValue.string)) } }
    var labelIds: [String] { get { strings("labelIds") } set { raw["labelIds"] = .array(newValue.map(JSONValue.string)) } }
    var followers: [String] { get { strings("followers") } set { raw["followers"] = .array(newValue.map(JSONValue.string)) } }
    var blockedBy: [String] { get { strings("blockedBy") } set { raw["blockedBy"] = .array(newValue.map(JSONValue.string)) } }
    var priority: String { get { s("priority") ?? "none" } set { raw["priority"] = .string(newValue) } }
    var startDate: String? { get { s("startDate") } set { raw["startDate"] = .from(newValue) } }
    var dueDate: String? { get { s("dueDate") } set { raw["dueDate"] = .from(newValue) } }
    var dueTime: String? { get { s("dueTime") } set { raw["dueTime"] = .from(newValue) } }
    var done: Bool { get { raw["done"]?.bool ?? false } set { raw["done"] = .bool(newValue) } }
    var archived: Bool { raw["archived"]?.bool ?? false }
    var parentId: String? { s("parentId") }
    var seriesId: String? { s("seriesId") }
    var occurrenceDate: String? { s("occurrenceDate") }
    var coverAttachmentId: String? { s("coverAttachmentId") }
    var createdAt: Double { raw["createdAt"]?.double ?? 0 }
    var createdBy: String? { s("createdBy") }
    var updatedAt: Double { raw["updatedAt"]?.double ?? createdAt }
    var estimate: Int? { raw["estimate"]?.int.flatMap { $0 > 0 ? $0 : nil } }
    /// "none", "0" (on the due date), "1", "2" or "7" days before.
    var reminder: String { s("reminder") ?? "none" }
    var snoozedUntil: String? { s("snoozedUntil") }
    var custom: Doc { raw["custom"]?.object ?? [:] }
    /// A task placed here from a home board the viewer can't see (masked by the server).
    var homeHidden: Bool { raw["homeHidden"]?.bool ?? false }

    var timer: (userId: String, startedAt: Double)? {
        guard let t = raw["timer"], let u = t["userId"].string, let at = t["startedAt"].double else { return nil }
        return (u, at)
    }

    var checklists: [TaskChecklist] {
        get { (raw["checklists"]?.array ?? []).map(TaskChecklist.init) }
        set { raw["checklists"] = .array(newValue.map(\.json)) }
    }

    var attachments: [TaskAttachment] {
        get { (raw["attachments"]?.array ?? []).map(TaskAttachment.init) }
        set { raw["attachments"] = .array(newValue.map(\.json)) }
    }

    var timeLogs: [TimeLog] {
        get { (raw["timeLogs"]?.array ?? []).enumerated().map { TimeLog($1, index: $0) } }
        set { raw["timeLogs"] = .array(newValue.map(\.json)) }
    }

    var prs: [PullRequest] { (raw["prs"]?.array ?? []).map(PullRequest.init) }

    func isSnoozed(today: String) -> Bool { (snoozedUntil ?? "") > today }

    private func s(_ k: String) -> String? {
        guard let v = raw[k]?.string, !v.isEmpty else { return nil }
        return v
    }
    private func strings(_ k: String) -> [String] { (raw[k]?.array ?? []).compactMap(\.string) }

    /// Fields the server owns: never sent (src/app-view/sync.js SERVER_OWNED).
    static let serverOwned: Set<String> = ["id", "key", "comments", "activity", "wsId", "createdAt", "createdBy", "updatedAt", "startedAt",
                                           "settledAt", "listEnteredAt", "listTime", "idleFiredFor", "snoozedBy", "homeHidden", "prs",
                                           "deletedAt", "deletedBy", "overdueFiredFor", "_placement"]

    /// The fields to send when creating (or restoring) this task.
    var syncFields: Doc {
        var out = raw.filter { !Self.serverOwned.contains($0.key) }
        out["attachments"] = .array(attachments.map(\.json))
        return out
    }
}

struct TaskChecklist: Identifiable, Equatable, Hashable {
    struct Item: Identifiable, Equatable, Hashable {
        var id: String
        var text: String
        var done: Bool
        var json: JSONValue { ["id": .string(id), "text": .string(text), "done": .bool(done)] }
    }
    var id: String
    var title: String
    var items: [Item]

    init(id: String, title: String, items: [Item]) {
        self.id = id
        self.title = title
        self.items = items
    }

    init(_ v: JSONValue) {
        id = v["id"].string ?? UUID().uuidString
        title = v["title"].string ?? ""
        items = v["items"].array.map { Item(id: $0["id"].string ?? UUID().uuidString, text: $0["text"].string ?? "", done: $0["done"].bool ?? false) }
    }

    var json: JSONValue { ["id": .string(id), "title": .string(title), "items": .array(items.map(\.json))] }
    var doneCount: Int { items.count(where: \.done) }
    /// The checklist as plain text ("- [x] …" lines), for Copy.
    var plainText: String { ([title] + items.map { "- [\($0.done ? "x" : " ")] \($0.text)" }).joined(separator: "\n") }
}

struct TaskAttachment: Identifiable, Equatable, Hashable {
    var id: String
    var name: String
    var mime: String?
    var size: Double?
    var storageId: String?
    var uploaderId: String?
    var uploadedAt: Double?
    /// A signed download URL (from the server; never stored).
    var url: URL?

    init(id: String, name: String, mime: String?, size: Double?, storageId: String?, uploaderId: String?, uploadedAt: Double?, url: URL? = nil) {
        self.id = id
        self.name = name
        self.mime = mime
        self.size = size
        self.storageId = storageId
        self.uploaderId = uploaderId
        self.uploadedAt = uploadedAt
        self.url = url
    }

    init(_ v: JSONValue) {
        id = v["id"].string ?? UUID().uuidString
        name = v["name"].string ?? "File"
        mime = v["mime"].string
        size = v["size"].double
        storageId = v["storageId"].string
        uploaderId = v["uploaderId"].string
        uploadedAt = v["uploadedAt"].double
        url = v["url"].string.flatMap(URL.init(string:))
    }

    /// The stored shape (convex/schema.ts `attachment`): no URL.
    var json: JSONValue {
        var o: Doc = ["id": .string(id), "name": .string(name)]
        if let mime { o["mime"] = .string(mime) }
        if let size { o["size"] = .number(size) }
        if let storageId { o["storageId"] = .string(storageId) }
        if let uploaderId { o["uploaderId"] = .string(uploaderId) }
        if let uploadedAt { o["uploadedAt"] = .number(uploadedAt) }
        return .object(o)
    }

    var kind: FileKind { FileKind.of(name: name, mime: mime) }
    var ext: String { (name.split(separator: ".").last.map(String.init) ?? "").uppercased() }
}

/// What a file is, for its icon and whether it gets an image preview.
enum FileKind {
    case image, pdf, video, text, other

    static func of(name: String, mime: String?) -> FileKind {
        let m = (mime ?? "").lowercased()
        let e = name.lowercased().split(separator: ".").last.map(String.init) ?? ""
        if m.hasPrefix("image/") || ["png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "bmp", "svg"].contains(e) { return .image }
        if m == "application/pdf" || e == "pdf" { return .pdf }
        if m.hasPrefix("video/") || ["mp4", "mov", "m4v", "webm"].contains(e) { return .video }
        if m.hasPrefix("text/") || ["txt", "md", "csv", "json", "log"].contains(e) { return .text }
        return .other
    }

    var icon: String {
        switch self {
        case .image: "image"
        case .pdf, .text: "file-text"
        case .video: "monitor"
        case .other: "file"
        }
    }
}

struct TimeLog: Identifiable, Equatable, Hashable {
    var id: String
    var userId: String
    var minutes: Int
    var at: Double
    /// Billable (Timesheet). Unset rather than false, as the server stores it.
    var billable: Bool

    init(id: String, userId: String, minutes: Int, at: Double, billable: Bool = false) {
        self.id = id
        self.userId = userId
        self.minutes = minutes
        self.at = at
        self.billable = billable
    }

    init(_ v: JSONValue, index: Int) {
        id = v["id"].string ?? "missing-\(index)"
        userId = v["userId"].string ?? ""
        minutes = v["minutes"].int ?? 0
        at = v["at"].double ?? 0
        billable = v["billable"].bool == true
    }

    var json: JSONValue {
        var o: Doc = ["id": .string(id), "userId": .string(userId), "minutes": .number(Double(minutes)), "at": .number(at)]
        if billable { o["billable"] = true }
        return .object(o)
    }
}

struct PullRequest: Identifiable, Hashable {
    var repo: String
    var number: Int
    var title: String
    var url: URL?
    var state: String
    var id: String { "\(repo)#\(number)" }

    init(_ v: JSONValue) {
        repo = v["repo"].string ?? ""
        number = v["number"].int ?? 0
        title = v["title"].string ?? ""
        url = v["url"].string.flatMap(URL.init(string:))
        state = v["merged"].bool == true ? "merged" : (v["state"].string ?? "open")
    }
}

// MARK: - Comments

struct TaskComment: Identifiable, Equatable {
    struct Pin: Equatable, Hashable {
        var attachmentId: String
        var x: Double
        var y: Double
        var n: Int
        var resolved: Bool
        var json: JSONValue { ["attachmentId": .string(attachmentId), "x": .number(x), "y": .number(y), "n": .number(Double(n)), "resolved": .bool(resolved)] }
    }

    var id: String
    var taskId: String
    var authorId: String
    var body: String
    var createdAt: Double
    var editedAt: Double?
    /// Reaction key ("like", "agree", "great", "seen") → who reacted.
    var reactions: [String: [String]]
    var pin: Pin?
    /// Sent from this Mac and not confirmed by the server yet.
    var pending = false

    init(id: String, taskId: String, authorId: String, body: String, createdAt: Double, editedAt: Double? = nil,
         reactions: [String: [String]] = [:], pin: Pin? = nil, pending: Bool = false) {
        self.id = id
        self.taskId = taskId
        self.authorId = authorId
        self.body = body
        self.createdAt = createdAt
        self.editedAt = editedAt
        self.reactions = reactions
        self.pin = pin
        self.pending = pending
    }

    init(_ v: JSONValue) {
        id = v["id"].string ?? UUID().uuidString
        taskId = v["taskId"].string ?? ""
        authorId = v["authorId"].string ?? ""
        body = v["body"].string ?? ""
        createdAt = v["createdAt"].double ?? 0
        editedAt = v["editedAt"].double
        var r: [String: [String]] = [:]
        for (k, ids) in v["reactions"].object { r[k] = ids.array.compactMap(\.string) }
        reactions = r
        let p = v["pin"]
        if let a = p["attachmentId"].string {
            pin = Pin(attachmentId: a, x: p["x"].double ?? 0.5, y: p["y"].double ?? 0.5, n: p["n"].int ?? 1, resolved: p["resolved"].bool ?? false)
        }
    }

    var reactionsJSON: JSONValue { .object(reactions.mapValues { .array($0.map(JSONValue.string)) }) }

    /// The comment's reactions, in the web's order.
    static let reactionKinds: [(key: String, icon: String, label: String)] = [
        ("like", "thumbs-up", String(localized: "Like")), ("agree", "check", String(localized: "Agree")),
        ("great", "star", String(localized: "Great")), ("seen", "eye", String(localized: "Seen")),
    ]
}

/// A line of the task's history (from the task's detail: who, what, when).
struct TaskActivityLine: Identifiable, Equatable {
    var id: String
    var who: String
    var text: String
    var at: Double
}

// MARK: - Board

/// The parts of a board the task needs: lists in order, labels, people, custom fields, templates.
struct TaskBoardInfo: Equatable {
    struct List: Identifiable, Equatable, Hashable { var id: String; var name: String }
    struct Field: Identifiable, Equatable, Hashable {
        var id: String
        var name: String
        /// text, number, select, date, checkbox, url, formula
        var type: String
        var options: [String]
        var expr: String?
    }

    var id: String
    var name: String
    var icon: String?
    var color: String?
    var visibility: String
    var memberIds: [String]
    var completionListId: String?
    var lists: [List]
    var labels: [LabelTag]
    var fields: [Field]
    var archived: Bool
    var raw: Doc

    init(board b: Doc, lists all: [Doc]) {
        raw = b
        let v = JSONValue.object(b)
        id = v["id"].string ?? ""
        name = v["name"].string ?? String(localized: "Board")
        icon = v["icon"].string
        color = v["color"].string
        visibility = v["visibility"].string ?? "workspace"
        memberIds = v["memberIds"].array.compactMap(\.string)
        completionListId = v["completionListId"].string
        archived = v["archived"].bool ?? false
        labels = v["labels"].array.compactMap { l in l["id"].string.map { LabelTag(id: $0, name: l["name"].string ?? "", tone: l["tone"].string ?? "gray") } }
        fields = v["fields"].array.compactMap { f in
            f["id"].string.map { Field(id: $0, name: f["name"].string ?? "", type: f["type"].string ?? "text", options: f["options"].array.compactMap(\.string), expr: f["expr"].string) }
        }
        let bid = v["id"].string ?? ""
        let mine = all.filter { $0["boardId"]?.string == bid && $0["archived"]?.bool != true }
        let byId = Dictionary(mine.compactMap { d in d["id"]?.string.map { ($0, d) } }, uniquingKeysWith: { a, _ in a })
        let order = v["listOrder"].array.compactMap(\.string)
        var out: [List] = order.compactMap { lid in byId[lid].map { List(id: lid, name: $0["name"]?.string ?? "") } }
        // Lists missing from listOrder (older boards) go after, by their order.
        let rest = mine.filter { !order.contains($0["id"]?.string ?? "") }
            .sorted { ($0["order"]?.double ?? 0) < ($1["order"]?.double ?? 0) }
            .compactMap { d in d["id"]?.string.map { List(id: $0, name: d["name"]?.string ?? "") } }
        out += rest
        lists = out
    }

    var templates: [JSONValue] { raw["templates"]?.array ?? [] }
}

/// "Also show on…": the task in a column of another board.
struct TaskPlacement: Identifiable, Equatable {
    var id: String
    var taskId: String
    var boardId: String
    var listId: String
    var order: Double

    init(id: String, taskId: String, boardId: String, listId: String, order: Double) {
        self.id = id
        self.taskId = taskId
        self.boardId = boardId
        self.listId = listId
        self.order = order
    }

    init?(_ d: Doc) {
        guard let id = d["id"]?.string, let t = d["taskId"]?.string, let b = d["boardId"]?.string else { return nil }
        self.init(id: id, taskId: t, boardId: b, listId: d["listId"]?.string ?? "", order: d["order"]?.double ?? 0)
    }
}

// MARK: - Recurrence (src/shared/core.ts)

/// A recurring schedule's rule, as the web stores it on a series.
struct RecurrenceRule: Equatable {
    enum Freq: String, CaseIterable, Identifiable {
        case daily, weekdays, weekly, monthly, custom
        var id: String { rawValue }
        var label: String {
            switch self {
            case .daily: String(localized: "Daily")
            case .weekdays: String(localized: "Every Weekday")
            case .weekly: String(localized: "Weekly on Selected Days")
            case .monthly: String(localized: "Monthly")
            case .custom: String(localized: "Custom Interval")
            }
        }
    }
    enum End: String, CaseIterable, Identifiable {
        case never, on, after
        var id: String { rawValue }
        var label: String {
            switch self {
            case .never: String(localized: "Never")
            case .on: String(localized: "On a Date")
            case .after: String(localized: "After a Number of Times")
            }
        }
    }

    var freq: Freq = .weekly
    var interval = 1
    /// day, week or month (custom intervals).
    var unit = "week"
    /// 0 = Sunday.
    var weekdays: [Int] = []
    var monthDay = 1
    var startDate: String
    var time = "09:00"
    var end: End = .never
    var endDate: String?
    var endCount = 10

    init(startDate: String) { self.startDate = startDate }

    init(_ v: JSONValue, fallbackStart: String) {
        freq = Freq(rawValue: v["freq"].string ?? "") ?? .weekly
        interval = max(1, v["interval"].int ?? 1)
        unit = v["unit"].string ?? "week"
        weekdays = v["weekdays"].array.compactMap(\.int)
        startDate = v["startDate"].string ?? fallbackStart
        monthDay = v["monthDay"].int ?? Self.dayOfMonth(startDate)
        time = v["time"].string ?? "09:00"
        end = End(rawValue: v["end"]["type"].string ?? "never") ?? .never
        endDate = v["end"]["date"].string
        endCount = max(1, v["end"]["count"].int ?? 10)
    }

    var json: JSONValue {
        var e: Doc = ["type": .string(end.rawValue)]
        if end == .on { e["date"] = .from(endDate) }
        if end == .after { e["count"] = .number(Double(endCount)) }
        return [
            "freq": .string(freq.rawValue), "interval": .number(Double(interval)), "unit": .string(unit),
            "weekdays": .array(weekdays.sorted().map { .number(Double($0)) }), "monthDay": .number(Double(monthDay)),
            "startDate": .string(startDate), "time": .string(time), "end": .object(e),
        ]
    }

    var weeklyish: Bool { freq == .weekly || (freq == .custom && unit == "week") }
    var monthlyish: Bool { freq == .monthly || (freq == .custom && unit == "month") }

    private static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    static func weekday(_ iso: String) -> Int { DueText.date(iso).map { utc.component(.weekday, from: $0) - 1 } ?? 0 }
    static func dayOfMonth(_ iso: String) -> Int { DueText.date(iso).map { utc.component(.day, from: $0) } ?? 1 }
    static func lastDay(year: Int, month: Int) -> Int {
        var c = DateComponents()
        c.year = year
        c.month = month
        guard let d = utc.date(from: c), let r = utc.range(of: .day, in: .month, for: d) else { return 28 }
        return r.count
    }

    /// The same day `n` months on, on `day` (or the month's last day when it's shorter).
    static func addMonthsClamped(_ iso: String, _ n: Int, day: Int?) -> String {
        guard let d = DueText.date(iso) else { return iso }
        let c = utc.dateComponents([.year, .month, .day], from: d)
        var m = (c.month ?? 1) - 1 + n
        var y = c.year ?? 2000
        y += Int(floor(Double(m) / 12))
        m = ((m % 12) + 12) % 12
        let want = day ?? (c.day ?? 1)
        let dd = min(want, lastDay(year: y, month: m + 1))
        return String(format: "%04d-%02d-%02d", y, m + 1, dd)
    }

    /// The dates the rule lands on (src/shared/core.ts enumerateOccurrences).
    func occurrences(max: Int = 60) -> [String] {
        var res: [String] = []
        let stopOn: (String) -> Bool = { iso in end == .on && (endDate.map { iso > $0 } ?? false) }
        let countHit: () -> Bool = { end == .after && res.count >= endCount }
        if weeklyish {
            let step = Swift.max(1, interval)
            let days = weekdays.isEmpty ? [Self.weekday(startDate)] : weekdays.sorted()
            var weekStart = DueText.add(-Self.weekday(startDate), to: startDate)
            for _ in 0..<520 {
                for wd in days {
                    let iso = DueText.add(wd, to: weekStart)
                    if iso < startDate { continue }
                    if stopOn(iso) { return res }
                    res.append(iso)
                    if countHit() || res.count >= max { return res }
                }
                weekStart = DueText.add(7 * step, to: weekStart)
            }
            return res
        }
        var cur = startDate
        for _ in 0..<1400 {
            var ok = true
            if freq == .weekdays { let wd = Self.weekday(cur); ok = wd >= 1 && wd <= 5 }
            if ok {
                if stopOn(cur) { return res }
                res.append(cur)
                if countHit() || res.count >= max { return res }
            }
            if monthlyish { cur = Self.addMonthsClamped(cur, Swift.max(1, interval), day: monthDay) }
            else if freq == .custom && unit == "day" { cur = DueText.add(Swift.max(1, interval), to: cur) }
            else { cur = DueText.add(1, to: cur) }
        }
        return res
    }

    func isClamped(_ iso: String) -> Bool {
        guard monthlyish, let d = DueText.date(iso) else { return false }
        let c = Self.utc.dateComponents([.year, .month], from: d)
        return monthDay > Self.lastDay(year: c.year ?? 2000, month: c.month ?? 1)
    }

    static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    /// "Weekly on Mon, Wed", "Every 2 weeks on Mon, 12 times" (src/shared/core.ts summarizeRule).
    var summary: String {
        let i = Swift.max(1, interval)
        var base: String
        switch freq {
        case .daily: base = "Daily"
        case .weekdays: base = "Every weekday"
        case .weekly: base = "Weekly on " + (weekdays.isEmpty ? [Self.weekday(startDate)] : weekdays.sorted()).map { Self.dayNames[$0] }.joined(separator: ", ")
        case .monthly: base = "Monthly on day \(monthDay)"
        case .custom:
            let u = unit == "month" ? "month" : unit == "week" ? "week" : "day"
            base = i == 1 ? "Every \(u)" : "Every \(i) \(u)s"
            if unit == "week", !weekdays.isEmpty { base += " on " + weekdays.sorted().map { Self.dayNames[$0] }.joined(separator: ", ") }
        }
        if end == .on, let d = endDate { base += ", until " + DueText.short(d) }
        if end == .after { base += ", \(endCount) times" }
        return base
    }
}

// MARK: - Formula fields (src/shared/formula.ts)

/// `{Hours} * {Rate}`: numbers, field references, + − × ÷ and brackets. Nil when a field it uses is
/// empty, on division by zero, or when the text doesn't parse.
enum TaskFormula {
    static func evaluate(_ expr: String, values: [String: Double]) -> Double? {
        var p = Parser(chars: Array(expr), values: values)
        guard let v = p.expr(0) else { return nil }
        p.skip()
        guard p.i == p.chars.count, v.isFinite else { return nil }
        return v
    }

    private struct Parser {
        let chars: [Character]
        let values: [String: Double]
        var i = 0

        mutating func skip() { while i < chars.count, chars[i].isWhitespace { i += 1 } }

        mutating func expr(_ depth: Int) -> Double? {
            guard depth < 40, var a = term(depth) else { return nil }
            while true {
                skip()
                guard i < chars.count else { return a }
                let c = chars[i]
                if c == "+" { i += 1; guard let b = term(depth) else { return nil }; a += b }
                else if c == "-" || c == "−" { i += 1; guard let b = term(depth) else { return nil }; a -= b }
                else { return a }
            }
        }

        mutating func term(_ depth: Int) -> Double? {
            guard var a = factor(depth) else { return nil }
            while true {
                skip()
                guard i < chars.count else { return a }
                let c = chars[i]
                if c == "*" || c == "×" { i += 1; guard let b = factor(depth) else { return nil }; a *= b }
                else if c == "/" || c == "÷" { i += 1; guard let b = factor(depth) else { return nil }; if b == 0 { return nil }; a /= b }
                else { return a }
            }
        }

        mutating func factor(_ depth: Int) -> Double? {
            skip()
            guard i < chars.count else { return nil }
            let c = chars[i]
            if c == "-" || c == "−" { i += 1; return factor(depth + 1).map { -$0 } }
            if c == "+" { i += 1; return factor(depth + 1) }
            if c == "(" {
                i += 1
                let v = expr(depth + 1)
                skip()
                guard i < chars.count, chars[i] == ")" else { return nil }
                i += 1
                return v
            }
            if c == "{" {
                guard let close = chars[i...].firstIndex(of: "}") else { return nil }
                let name = String(chars[(i + 1)..<close]).trimmingCharacters(in: .whitespaces).lowercased()
                i = close + 1
                return values[name]
            }
            var j = i
            while j < chars.count, chars[j].isNumber || chars[j] == "." { j += 1 }
            guard j > i, let n = Double(String(chars[i..<j])) else { return nil }
            i = j
            return n
        }
    }

    /// Every formula field's value for a task (others' number values by lowercased name).
    static func values(fields: [TaskBoardInfo.Field], custom: Doc) -> [String: Double] {
        var nums: [String: Double] = [:]
        for f in fields where f.type == "number" {
            if let v = custom[f.id]?.double { nums[f.name.lowercased()] = v }
            else if let s = custom[f.id]?.string, let v = Double(s) { nums[f.name.lowercased()] = v }
        }
        var out: [String: Double] = [:]
        for f in fields where f.type == "formula" {
            if let e = f.expr, let v = evaluate(e, values: nums) { out[f.id] = v }
        }
        return out
    }

    static func format(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(0...2)))
    }
}

// MARK: - Copy as brief (src/shared/brief.ts)

enum TaskBrief {
    /// A clean Markdown brief of a task, for pasting into an AI tool.
    static func make(task t: TaskDoc, board: TaskBoardInfo?, listName: String?, names: (String) -> String, subtasks: [TaskDoc],
                     parent: TaskDoc?, blockers: [TaskDoc], comments: [TaskComment], url: URL?) -> String {
        let priority = ["urgent": "Urgent", "high": "High", "medium": "Medium", "low": "Low"]
        var out: [String] = ["# \(t.key): \(t.title)"]
        var meta: [String] = []
        if let board { meta.append("Board: \(board.name)" + (listName.map { " → \($0)" } ?? "")) }
        meta.append("Status: " + (t.done ? "Done" : "Open"))
        if let p = priority[t.priority] { meta.append("Priority: \(p)") }
        if !t.assigneeIds.isEmpty { meta.append("Assignees: " + t.assigneeIds.map(names).joined(separator: ", ")) }
        let labels = t.labelIds.compactMap { id in board?.labels.first { $0.id == id }?.name }
        if !labels.isEmpty { meta.append("Labels: " + labels.joined(separator: ", ")) }
        if let s = t.startDate { meta.append("Start: \(s)") }
        if let d = t.dueDate { meta.append("Due: \(d)" + (t.dueTime.map { " \($0)" } ?? "")) }
        if let url { meta.append("Link: \(url.absoluteString)") }
        out.append(meta.map { "- \($0)" }.joined(separator: "\n"))
        let fields = (board?.fields ?? []).compactMap { f -> String? in
            guard let v = t.custom[f.id], !v.isNull, v != .string("") else { return nil }
            let text: String
            switch v {
            case .bool(let b): text = b ? "Yes" : "No"
            case .number(let n): text = TaskFormula.format(n)
            case .string(let s): text = s
            default: return nil
            }
            return "- \(f.name): \(text)"
        }
        if !fields.isEmpty { out.append("## Fields\n" + fields.joined(separator: "\n")) }
        let desc = t.description.trimmingCharacters(in: .whitespacesAndNewlines)
        if !desc.isEmpty { out.append("## Description\n" + desc) }
        for c in t.checklists where !c.items.isEmpty {
            out.append("## \(c.title.isEmpty ? "Checklist" : c.title)\n" + c.items.map { "- [\($0.done ? "x" : " ")] \($0.text)" }.joined(separator: "\n"))
        }
        if !subtasks.isEmpty { out.append("## Subtasks\n" + subtasks.map { "- [\($0.done ? "x" : " ")] \($0.key) \($0.title)" }.joined(separator: "\n")) }
        var related: [String] = []
        if let parent { related.append("- Parent: \(parent.key) \(parent.title)") }
        for b in blockers { related.append("- Blocked by: \(b.key) \(b.title)" + (b.done ? " (done)" : "")) }
        for p in t.prs { related.append("- Pull request: \(p.repo)#\(p.number) (\(p.state)) \(p.url?.absoluteString ?? "")") }
        if !related.isEmpty { out.append("## Related\n" + related.joined(separator: "\n")) }
        if !t.attachments.isEmpty { out.append("## Files\n" + t.attachments.map { "- \($0.name)" }.joined(separator: "\n")) }
        let recent = comments.sorted { $0.createdAt < $1.createdAt }.suffix(10)
        if !recent.isEmpty {
            out.append("## Recent comments\n" + recent.map { c in
                let d = DueText.string(Date(ms: c.createdAt))
                return "**\(names(c.authorId))** (\(d)):\n\(c.body.trimmingCharacters(in: .whitespacesAndNewlines))"
            }.joined(separator: "\n\n"))
        }
        return out.joined(separator: "\n\n") + "\n"
    }
}

// MARK: - Mentions

enum Mentions {
    /// The people mentioned in a comment ("@Priya"), by first name, case-insensitively.
    static func mentioned(in body: String, people: [(id: String, name: String)]) -> [String] {
        people.filter { p in
            guard let first = p.name.split(separator: " ").first, !first.isEmpty else { return false }
            let pattern = "@" + NSRegularExpression.escapedPattern(for: String(first)) + "\\b"
            return body.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }.map(\.id)
    }

    /// The "@word" being typed at the end of the text, if any (the mention picker's query).
    static func query(in text: String) -> String? {
        guard let r = text.range(of: #"(^|[\s(])@([\p{L}\p{N}._-]{0,24})$"#, options: .regularExpression) else { return nil }
        let token = text[r]
        guard let at = token.lastIndex(of: "@") else { return nil }
        return String(token[token.index(after: at)...])
    }

    /// The people whose name matches a query: first-word matches first, then anywhere.
    static func matches(_ q: String, in people: [(id: String, name: String)]) -> [(id: String, name: String)] {
        let q = q.lowercased()
        let starts = people.filter { $0.name.lowercased().split(separator: " ").contains { $0.hasPrefix(q) } }
        let rest = people.filter { p in !starts.contains { $0.id == p.id } && p.name.lowercased().contains(q) }
        return Array((starts + rest).prefix(6))
    }
}

// MARK: - Snooze (src/shared/snooze.ts)

enum SnoozePicks {
    static func picks(today: String) -> [(label: String, date: String)] {
        [(String(localized: "Tomorrow"), DueText.add(1, to: today)),
         (String(localized: "Next Monday"), DueText.nextWeek(from: today)),
         (String(localized: "Next Month"), RecurrenceRule.addMonthsClamped(today, 1, day: nil))]
    }
}

extension Double {
    /// "182 KB", "1.2 MB".
    var fileSize: String { ByteCountFormatter.string(fromByteCount: Int64(self), countStyle: .file) }
}
