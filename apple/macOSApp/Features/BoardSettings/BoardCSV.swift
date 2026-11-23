import Foundation
import TaskeniKit

/// A board's tasks to and from CSV, as the web app writes and reads them (src/shared/csv.ts:
/// tasksToCsv and csvToTaskDrafts): the same columns, header aliases, date formats and warnings.
enum BoardCSV {
    /// The fixed columns of an export (TASK_CSV_COLUMNS), then one per custom field.
    static let columns = ["Key", "Title", "Board", "List", "Status", "Assignees", "Assignee emails", "Labels", "Priority",
                          "Start date", "Due date", "Due time", "Estimate (h:mm)", "Tracked (h:mm)", "Description"]

    // MARK: export

    static func export(_ tasks: [JSONValue], board: BoardRecord, lists: [ListRecord], people: [AccountStore.Profile]) -> String {
        let listName = Dictionary(lists.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let person = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var rows: [[String]] = [columns + board.fields.map(\.name)]
        for t in tasks {
            let who = t["assigneeIds"].array.compactMap { $0.string.flatMap { person[$0] } }
            let labels = t["labelIds"].array.compactMap { id in board.labels.first { $0.id == id.string }?.name }
            let tracked = t["timeLogs"].array.reduce(0) { $0 + ($1["minutes"].double ?? 0) }
            var row = [
                t["key"].string ?? "", t["title"].string ?? "", board.name, t["listId"].string.flatMap { listName[$0] } ?? "",
                t["done"].bool == true ? "Done" : "Open",
                who.map(\.name).joined(separator: "; "), who.compactMap(\.email).joined(separator: "; "),
                labels.joined(separator: "; "), priorityLabel(t["priority"].string),
                t["startDate"].string ?? "", t["dueDate"].string ?? "", t["dueDate"].string != nil ? (t["dueTime"].string ?? "") : "",
                t["estimate"].int.map(hm) ?? "", tracked > 0 ? hm(Int(tracked)) : "", t["description"].string ?? "",
            ]
            for f in board.fields { row.append(fieldValue(f, t["custom"][f.id])) }
            rows.append(row)
        }
        return rows.map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    static func priorityLabel(_ p: String?) -> String {
        switch p {
        case "urgent": "Urgent"
        case "high": "High"
        case "medium": "Medium"
        case "low": "Low"
        default: ""
        }
    }

    /// 90 → "1:30".
    static func hm(_ minutes: Int) -> String { "\(minutes / 60):\(String(format: "%02d", minutes % 60))" }

    private static func fieldValue(_ f: BoardField, _ v: JSONValue) -> String {
        if f.type == "checkbox" { return v.bool == true ? "Yes" : "No" }
        switch v {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "Yes" : "No"
        case .array(let a): return a.compactMap(\.string).joined(separator: "; ")
        default: return ""
        }
    }

    /// Quotes a cell when it needs it, and guards against spreadsheet formula injection.
    static func cell(_ raw: String) -> String {
        var s = raw
        if let first = s.first, "=+-@\t\r".contains(first) { s = "'" + s }
        if s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    // MARK: import

    struct Draft: Equatable {
        var title: String
        var listId: String
        var assigneeIds: [String] = []
        var labelIds: [String] = []
        var priority = "none"
        var startDate: String?
        var dueDate: String?
        var dueTime: String?
        var description = ""
    }

    struct Import: Identifiable {
        let id = UUID()
        var drafts: [Draft]
        var warnings: [String]
    }

    private enum Col: CaseIterable { case title, list, status, due, dueTime, start, assignees, assigneeEmails, labels, priority, description }

    private static let aliases: [Col: [String]] = [
        .title: ["title", "name", "task", "task name", "summary"],
        .list: ["list", "column", "list name"],
        .status: ["status", "state", "stage"],
        .due: ["due", "due date", "deadline", "due on"],
        .dueTime: ["due time", "time"],
        .start: ["start", "start date", "starts"],
        .assignees: ["assignee", "assignees", "owner", "owners", "assigned to"],
        .assigneeEmails: ["assignee emails", "assignee email", "email", "emails"],
        .labels: ["label", "labels", "tags", "tag"],
        .priority: ["priority"],
        .description: ["description", "notes", "note", "details"],
    ]
    private static let ignoredQuietly: Set<String> = ["key", "board", "estimate (h:mm)", "tracked (h:mm)", "estimate", "tracked"]

    static func parse(_ text: String, board: BoardRecord, lists: [ListRecord], people: [AccountStore.Profile]) -> Import {
        var warnings: [String] = []
        var drafts: [Draft] = []
        let rows = rows(text)
        let blank = { (r: [String]) in r.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }
        guard let headerIdx = rows.firstIndex(where: { !blank($0) }) else {
            return Import(drafts: [], warnings: [String(localized: "The file is empty.")])
        }
        let header = rows[headerIdx].map { $0.replacingOccurrences(of: "\u{FEFF}", with: "").trimmingCharacters(in: .whitespaces).lowercased()
            .split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        var at: [Col: Int] = [:]
        var ignored: [String] = []
        for (i, h) in header.enumerated() {
            if let col = Col.allCases.first(where: { aliases[$0]?.contains(h) == true }), at[col] == nil { at[col] = i } else if !h.isEmpty, !ignoredQuietly.contains(h), Col.allCases.allSatisfy({ aliases[$0]?.contains(h) != true }) {
                ignored.append(rows[headerIdx][i].trimmingCharacters(in: .whitespaces))
            }
        }
        guard at[.title] != nil else {
            return Import(drafts: [], warnings: [String(localized: "No title column found. Add a column named \"Title\", \"Name\" or \"Task\".")])
        }
        if !ignored.isEmpty { warnings.append(String(localized: "Ignored columns: \(ignored.joined(separator: ", ")).")) }
        guard let first = lists.first else {
            return Import(drafts: [], warnings: [String(localized: "This board has no lists to import into.")])
        }
        let listCol = at[.list] ?? at[.status]
        for r in rows.indices where r > headerIdx {
            let row = rows[r]
            if blank(row) { continue }
            let line = r + 1
            func cell(_ i: Int?) -> String {
                guard let i, row.indices.contains(i) else { return "" }
                var s = row[i].trimmingCharacters(in: .whitespaces)
                if s.count > 1, s.first == "'", let second = s.dropFirst().first, "=+-@\t\r".contains(second) { s.removeFirst() }
                return s
            }
            let title = cell(at[.title])
            if title.isEmpty {
                warnings.append(String(localized: "Row \(line): no title, skipped."))
                continue
            }
            var d = Draft(title: title, listId: first.id)
            let ln = cell(listCol)
            if !ln.isEmpty {
                if let hit = lists.first(where: { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == ln.lowercased() }) { d.listId = hit.id } else {
                    warnings.append(String(localized: "Row \(line): list \"\(ln)\" not found, added to \"\(first.name)\"."))
                }
            }
            let who = cell(at[.assigneeEmails]).isEmpty ? cell(at[.assignees]) : cell(at[.assigneeEmails])
            for tok in split(who) {
                let low = tok.lowercased()
                if let u = people.first(where: { $0.email?.lowercased() == low }) ?? people.first(where: { $0.name.lowercased() == low }) {
                    if !d.assigneeIds.contains(u.id) { d.assigneeIds.append(u.id) }
                } else {
                    warnings.append(String(localized: "Row \(line): assignee \"\(tok)\" not found, skipped."))
                }
            }
            for tok in split(cell(at[.labels])) {
                if let l = board.labels.first(where: { $0.name.lowercased() == tok.lowercased() }) {
                    if !d.labelIds.contains(l.id) { d.labelIds.append(l.id) }
                } else {
                    warnings.append(String(localized: "Row \(line): label \"\(tok)\" isn't on this board, skipped."))
                }
            }
            let p = cell(at[.priority]).lowercased()
            if !p.isEmpty {
                if ["urgent", "high", "medium", "low", "none"].contains(p) { d.priority = p } else {
                    warnings.append(String(localized: "Row \(line): priority \"\(p)\" not recognised."))
                }
            }
            let s = cell(at[.start])
            if !s.isEmpty {
                if let v = parseDate(s) { d.startDate = v.date } else { warnings.append(String(localized: "Row \(line): start date \"\(s)\" not recognised.")) }
            }
            let due = cell(at[.due])
            if !due.isEmpty {
                if let v = parseDate(due) { d.dueDate = v.date; d.dueTime = v.time } else { warnings.append(String(localized: "Row \(line): due date \"\(due)\" not recognised.")) }
            }
            let tm = cell(at[.dueTime])
            if !tm.isEmpty, d.dueDate != nil {
                if let t = parseTime(tm) { d.dueTime = t } else { warnings.append(String(localized: "Row \(line): due time \"\(tm)\" not recognised.")) }
            }
            d.description = cell(at[.description])
            drafts.append(d)
        }
        return Import(drafts: drafts, warnings: warnings)
    }

    private static func split(_ s: String) -> [String] {
        s.split(whereSeparator: { $0 == ";" || $0 == "," || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// RFC 4180 rows: quoted cells with doubled quotes and line breaks inside.
    static func rows(_ text: String) -> [[String]] {
        var out: [[String]] = []
        var row: [String] = []
        var cell = ""
        var quoted = false
        var chars = Array(text.unicodeScalars).makeIterator()
        var pending: Unicode.Scalar?
        while let c = pending ?? chars.next() {
            pending = nil
            if quoted {
                if c == "\"" {
                    if let n = chars.next() {
                        if n == "\"" { cell.unicodeScalars.append("\"") } else { quoted = false; pending = n }
                    } else { quoted = false }
                } else { cell.unicodeScalars.append(c) }
                continue
            }
            switch c {
            case "\"": quoted = true
            case ",": row.append(cell); cell = ""
            case "\r":
                if let n = chars.next(), n != "\n" { pending = n }
                row.append(cell); out.append(row); row = []; cell = ""
            case "\n": row.append(cell); out.append(row); row = []; cell = ""
            default: cell.unicodeScalars.append(c)
            }
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell); out.append(row) }
        return out
    }

    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    private static let longMonths = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]

    private static func iso(_ y: Int, _ m: Int, _ d: Int) -> String? {
        guard (1000...9999).contains(y), (1...12).contains(m), d >= 1 else { return nil }
        var c = DateComponents()
        c.year = y
        c.month = m
        let cal = Calendar(identifier: .gregorian)
        guard let date = cal.date(from: c), let days = cal.range(of: .day, in: .month, for: date)?.count, d <= days else { return nil }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    private static func month(_ name: String) -> Int? {
        let n = name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard n.count >= 3, let i = months.firstIndex(of: String(n.prefix(3))) else { return nil }
        return longMonths[i].hasPrefix(n) || n == "sept" ? i + 1 : nil
    }

    /// "14:30", "2:30 pm", "2pm" → "HH:MM".
    static func parseTime(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if let m = s.wholeMatch(of: /(?i)(\d{1,2})(?::(\d{2}))?(?::\d{2})?\s*([ap])\.?\s*m?\.?/) {
            guard var h = Int(m.1), (1...12).contains(h) else { return nil }
            let min = m.2.flatMap { Int($0) } ?? 0
            h = h % 12 + (m.3.lowercased() == "p" ? 12 : 0)
            return min <= 59 ? String(format: "%02d:%02d", h, min) : nil
        }
        if let m = s.wholeMatch(of: /(\d{1,2}):(\d{2})(?::\d{2})?/), let h = Int(m.1), let min = Int(m.2), h <= 23, min <= 59 {
            return String(format: "%02d:%02d", h, min)
        }
        return nil
    }

    /// YYYY-MM-DD, M/D/YYYY, "14 Oct 2026", "Oct 14, 2026", with an optional time after.
    static func parseDate(_ raw: String) -> (date: String, time: String?)? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        var time: String?
        if let m = s.wholeMatch(of: /(?i)(.*?\d{4}(?:-\d{1,2}-\d{1,2})?)(?:[T ]|,\s*)(\d{1,2}(?::\d{2}){0,2}\s*(?:[ap]\.?m?\.?)?)/), let t = parseTime(String(m.2)) {
            time = t
            s = String(m.1).trimmingCharacters(in: .whitespaces)
        }
        var date: String?
        if let m = s.wholeMatch(of: /(\d{4})-(\d{1,2})-(\d{1,2})/) {
            date = iso(Int(m.1)!, Int(m.2)!, Int(m.3)!)
        } else if let m = s.wholeMatch(of: /(\d{1,2})\/(\d{1,2})\/(\d{4})/) {
            date = iso(Int(m.3)!, Int(m.1)!, Int(m.2)!)
        } else if let m = s.wholeMatch(of: /(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]+\.?),?\s+(\d{4})/), let mo = month(String(m.2)) {
            date = iso(Int(m.3)!, mo, Int(m.1)!)
        } else if let m = s.wholeMatch(of: /([A-Za-z]+\.?)\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})/), let mo = month(String(m.1)) {
            date = iso(Int(m.3)!, mo, Int(m.2)!)
        }
        return date.map { ($0, time) }
    }
}
