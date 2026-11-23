import Foundation
import TaskeniKit

/// CSV for tasks, as the web app writes and reads it (a port of `src/shared/csv.ts`): RFC 4180
/// with a UTF-8 BOM and CRLF line ends, formula-injection guarded cells, the same columns on
/// export, and the same header aliases, date formats and warnings on import.
enum WorkspaceCSV {
    // MARK: generic CSV

    private static let bom = "\u{FEFF}"

    /// One field: a leading =, +, -, @, tab or CR gets an apostrophe (so spreadsheets don't run it
    /// as a formula; plain negative numbers stay numbers), then quotes when needed.
    static func field(_ value: String) -> String {
        var s = value
        if let first = s.first, "=+-@\t\r".contains(first), s.range(of: #"^-\d+(\.\d+)?$"#, options: .regularExpression) == nil {
            s = "'" + s
        }
        if s.contains(where: { $0 == "\"" || $0 == "," || $0 == "\r" || $0 == "\n" }) || s.hasPrefix(" ") || s.hasSuffix(" ") {
            s = "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    static func toCsv(_ rows: [[String]]) -> String {
        bom + rows.map { $0.map(field).joined(separator: ",") + "\r\n" }.joined()
    }

    /// Rows of strings: a leading BOM, CRLF / LF / CR line ends, quoted fields with commas,
    /// newlines and doubled quotes, and an optional trailing newline.
    static func parse(_ text: String) -> [[String]] {
        var src = Substring(text)
        if src.hasPrefix(bom) { src = src.dropFirst() }
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var quoted = false
        func endField() { row.append(field); field = ""; quoted = false }
        func endRow() { endField(); rows.append(row); row = [] }
        let chars = Array(src.unicodeScalars)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { field.unicodeScalars.append("\""); i += 1 } else { inQuotes = false }
                } else {
                    field.unicodeScalars.append(c)
                }
            } else if c == "\"", field.isEmpty, !quoted {
                inQuotes = true
                quoted = true
            } else if c == "," {
                endField()
            } else if c == "\r" {
                if i + 1 < chars.count, chars[i + 1] == "\n" { i += 1 }
                endRow()
            } else if c == "\n" {
                endRow()
            } else {
                field.unicodeScalars.append(c)
            }
            i += 1
        }
        if !field.isEmpty || quoted || !row.isEmpty { endRow() }
        return rows
    }

    // MARK: export

    static let taskColumns = [
        "Key", "Title", "Board", "List", "Status", "Assignees", "Assignee emails", "Labels", "Priority",
        "Start date", "Due date", "Due time", "Estimate (h:mm)", "Tracked (h:mm)", "Description",
    ]

    struct Person { let id: String; let name: String; let email: String? }

    /// Minutes as "h:mm" (90 → "1:30").
    static func hm(_ minutes: Double?) -> String {
        guard let minutes, minutes.isFinite else { return "" }
        let m = max(0, Int(minutes.rounded()))
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    static func priorityLabel(_ p: String?) -> String {
        guard let p, p != "none" else { return "" }
        return priorities.first { $0.value == p }?.label ?? p
    }

    static let priorities: [(value: String, label: String)] = [
        ("none", "None"), ("low", "Low"), ("medium", "Medium"), ("high", "High"), ("urgent", "Urgent"),
    ]

    private struct FieldColumn { var header: String; let type: String; var ids: [String] }

    /// Tasks (rows from `app:workspaceTasks`) with their board, list, people, labels and custom
    /// fields. Fields with the same name and type on several boards share a column.
    static func tasksToCsv(tasks: [JSONValue], boards: [JSONValue], lists: [JSONValue], people: [Person]) -> String {
        let boardById = Dictionary(boards.compactMap { b in b["id"].string.map { ($0, b) } }, uniquingKeysWith: { a, _ in a })
        let listById = Dictionary(lists.compactMap { l in l["id"].string.map { ($0, l) } }, uniquingKeysWith: { a, _ in a })
        let personById = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var used: [String] = []
        for t in tasks {
            if let b = t["boardId"].string, boardById[b] != nil, !used.contains(b) { used.append(b) }
        }
        var cols: [FieldColumn] = []
        var byKey: [String: Int] = [:]
        for bid in used {
            for f in boardById[bid]?["fields"].array ?? [] {
                guard let id = f["id"].string, let name = f["name"].string, let type = f["type"].string else { continue }
                let key = name.trimmingCharacters(in: .whitespaces).lowercased() + "\u{0}" + type
                if let i = byKey[key] {
                    if !cols[i].ids.contains(id) { cols[i].ids.append(id) }
                    continue
                }
                let clash = cols.contains { $0.header.lowercased() == name.trimmingCharacters(in: .whitespaces).lowercased() }
                let board = boardById[bid]?["name"].string
                cols.append(FieldColumn(header: clash && board != nil ? "\(name) (\(board!))" : name, type: type, ids: [id]))
                byKey[key] = cols.count - 1
            }
        }

        var rows: [[String]] = [taskColumns + cols.map(\.header)]
        for t in tasks {
            let b = t["boardId"].string.flatMap { boardById[$0] }
            let who = t["assigneeIds"].array.compactMap { $0.string.flatMap { personById[$0] } }
            let labels = t["labelIds"].array.compactMap { id in b?["labels"].array.first { $0["id"] == id }?["name"].string }
            let tracked = t["timeLogs"].array.reduce(0.0) { $0 + ($1["minutes"].double ?? 0) }
            let boardFields = Set(b?["fields"].array.compactMap { $0["id"].string } ?? [])
            var row = [
                t["key"].string ?? "",
                t["title"].string ?? "",
                b?["name"].string ?? "",
                t["listId"].string.flatMap { listById[$0]?["name"].string } ?? "",
                t["done"].bool == true ? "Done" : "Open",
                who.map { $0.name.isEmpty ? ($0.email ?? "") : $0.name }.filter { !$0.isEmpty }.joined(separator: "; "),
                who.compactMap(\.email).filter { !$0.isEmpty }.joined(separator: "; "),
                labels.joined(separator: "; "),
                priorityLabel(t["priority"].string),
                t["startDate"].string ?? "",
                t["dueDate"].string ?? "",
                t["dueDate"].string != nil ? (t["dueTime"].string ?? "") : "",
                (t["estimate"].double ?? 0) > 0 ? hm(t["estimate"].double) : "",
                tracked > 0 ? hm(tracked) : "",
                t["description"].string ?? "",
            ]
            for c in cols { row.append(fieldValue(c, task: t, boardFields: boardFields)) }
            rows.append(row)
        }
        return toCsv(rows)
    }

    private static func fieldValue(_ col: FieldColumn, task: JSONValue, boardFields: Set<String>) -> String {
        let custom = task["custom"]
        let id = col.ids.first { id in
            let v = custom[id]
            if v.isNull { return false }
            if let s = v.string { return !s.isEmpty }
            return true
        }
        if col.type == "checkbox" {
            guard col.ids.contains(where: boardFields.contains) else { return "" }
            return id.map { custom[$0].bool == true } == true ? "Yes" : "No"
        }
        guard let id else { return "" }
        let v = custom[id]
        if case .array(let items) = v { return items.map { $0.string ?? $0.double.map { String($0) } ?? "" }.joined(separator: "; ") }
        if let s = v.string { return s }
        if let d = v.double { return d == d.rounded() && abs(d) < 1e15 ? String(Int(d)) : String(d) }
        if let b = v.bool { return b ? "true" : "false" }
        if let data = try? JSONEncoder().encode(v), let s = String(data: data, encoding: .utf8) { return s }
        return ""
    }

    // MARK: import

    struct Draft: Equatable {
        var title: String
        var listId: String
        var assigneeIds: [String]
        var labelIds: [String]
        var priority: String
        var startDate: String?
        var dueDate: String?
        var dueTime: String?
        var description: String
    }

    struct Label { let id: String; let name: String }
    struct List { let id: String; let name: String }

    private enum Col: CaseIterable { case title, list, status, due, dueTime, start, assignees, assigneeEmails, labels, priority, description }

    private static let aliases: [(Col, [String])] = [
        (.title, ["title", "name", "task", "task name", "summary"]),
        (.list, ["list", "column", "list name"]),
        (.status, ["status", "state", "stage"]),
        (.due, ["due", "due date", "deadline", "due on"]),
        (.dueTime, ["due time", "time"]),
        (.start, ["start", "start date", "starts"]),
        (.assignees, ["assignee", "assignees", "owner", "owners", "assigned to"]),
        (.assigneeEmails, ["assignee emails", "assignee email", "email", "emails"]),
        (.labels, ["label", "labels", "tags", "tag"]),
        (.priority, ["priority"]),
        (.description, ["description", "notes", "note", "details"]),
    ]
    private static let knownIgnored: Set<String> = ["key", "board", "estimate (h:mm)", "tracked (h:mm)", "estimate", "tracked"]

    private static func pad2(_ n: Int) -> String { String(format: "%02d", n) }

    private static func iso(_ y: Int, _ m: Int, _ d: Int) -> String? {
        guard (1000...9999).contains(y), (1...12).contains(m), d >= 1 else { return nil }
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        guard let date = c.date(from: DateComponents(year: y, month: m, day: 1)),
              let days = c.range(of: .day, in: .month, for: date)?.count, d <= days else { return nil }
        return "\(y)-\(pad2(m))-\(pad2(d))"
    }

    private static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]

    private static func monthIndex(_ name: String) -> Int {
        var n = name.lowercased()
        if n.hasSuffix(".") { n.removeLast() }
        guard n.count >= 3, let i = months.firstIndex(where: { $0.hasPrefix(String(n.prefix(3))) }) else { return -1 }
        return months[i].hasPrefix(n) || n == "sept" ? i + 1 : -1
    }

    private static func match(_ s: String, _ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            Range(m.range(at: i), in: s).map { String(s[$0]) } ?? ""
        }
    }

    /// "14:30", "2:30 pm", "2pm", "14:30:00" → "HH:MM".
    static func parseTime(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        let m = match(s, #"^(\d{1,2})(?::(\d{2}))?(?::\d{2})?\s*([ap])\.?\s*m?\.?$"#) ?? match(s, #"^(\d{1,2}):(\d{2})(?::\d{2})?$"#)
        guard let m, var h = Int(m[1]) else { return nil }
        let minute = Int(m[2]) ?? 0
        let ap = m.count > 3 ? m[3].lowercased() : ""
        if !ap.isEmpty {
            guard (1...12).contains(h) else { return nil }
            h = (h % 12) + (ap == "p" ? 12 : 0)
        }
        guard h <= 23, minute <= 59 else { return nil }
        return "\(pad2(h)):\(pad2(minute))"
    }

    /// YYYY-MM-DD, M/D/YYYY, "D Mon YYYY" and "Mon D, YYYY", optionally with a time after it.
    static func parseDate(_ raw: String) -> (date: String, time: String?)? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        var time: String?
        if let tm = match(s, #"^(.*?\d{4}(?:-\d{1,2}-\d{1,2})?)(?:[T ]|,\s*)(\d{1,2}(?::\d{2}){0,2}\s*(?:[ap]\.?m?\.?)?)$"#),
           let t = parseTime(tm[2]) {
            time = t
            s = tm[1].trimmingCharacters(in: .whitespaces)
        }
        var date: String?
        if let m = match(s, #"^(\d{4})-(\d{1,2})-(\d{1,2})$"#) {
            date = iso(Int(m[1])!, Int(m[2])!, Int(m[3])!)
        } else if let m = match(s, #"^(\d{1,2})/(\d{1,2})/(\d{4})$"#) {
            date = iso(Int(m[3])!, Int(m[1])!, Int(m[2])!)
        } else if let m = match(s, #"^(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]+\.?),?\s+(\d{4})$"#) {
            let mo = monthIndex(m[2])
            date = mo > 0 ? iso(Int(m[3])!, mo, Int(m[1])!) : nil
        } else if let m = match(s, #"^([A-Za-z]+\.?)\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})$"#) {
            let mo = monthIndex(m[1])
            date = mo > 0 ? iso(Int(m[3])!, mo, Int(m[2])!) : nil
        }
        return date.map { ($0, time) }
    }

    /// A spreadsheet's rows as task drafts for one board, with what was skipped and why.
    static func drafts(from text: String, lists: [List], labels: [Label], people: [Person]) -> (drafts: [Draft], warnings: [String]) {
        var warnings: [String] = []
        var drafts: [Draft] = []
        let rows = parse(text)
        let blank: ([String]) -> Bool = { $0.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }
        guard let headerIdx = rows.firstIndex(where: { !blank($0) }) else {
            return ([], ["The file is empty."])
        }
        let header = rows[headerIdx].map { $0.replacingOccurrences(of: bom, with: "").trimmingCharacters(in: .whitespaces).lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression) }
        var at: [Col: Int] = [:]
        var ignored: [String] = []
        for (i, h) in header.enumerated() {
            if let col = aliases.first(where: { $0.1.contains(h) })?.0 {
                if at[col] == nil { at[col] = i }
            } else if !h.isEmpty, !knownIgnored.contains(h) {
                ignored.append(rows[headerIdx][i].trimmingCharacters(in: .whitespaces))
            }
        }
        guard at[.title] != nil else {
            return ([], ["No title column found. Add a column named \"Title\", \"Name\" or \"Task\"."])
        }
        let listCol = at[.list] ?? at[.status]
        if !ignored.isEmpty { warnings.append("Ignored column\(ignored.count > 1 ? "s" : ""): \(ignored.joined(separator: ", ")).") }
        guard let first = lists.first else {
            return ([], warnings + ["This board has no lists to import into."])
        }
        func splitMulti(_ s: String) -> [String] {
            s.split(whereSeparator: { ";,\n".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        func unguard(_ s: String) -> String {
            s.range(of: #"^'[=+\-@\t\r]"#, options: .regularExpression) != nil ? String(s.dropFirst()) : s
        }

        for r in (headerIdx + 1)..<rows.count {
            let row = rows[r]
            if blank(row) { continue }
            let line = r + 1
            func cell(_ i: Int?) -> String {
                guard let i, i < row.count else { return "" }
                return unguard(row[i].trimmingCharacters(in: .whitespaces))
            }
            func cell(_ c: Col) -> String { cell(at[c]) }
            let title = cell(.title)
            guard !title.isEmpty else { warnings.append("Row \(line): no title, skipped."); continue }

            var listId = first.id
            let listName = cell(listCol)
            if !listName.isEmpty {
                if let hit = lists.first(where: { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == listName.lowercased() }) { listId = hit.id }
                else { warnings.append("Row \(line): list \"\(listName)\" not found, added to \"\(first.name)\".") }
            }

            var assignees: [String] = []
            let who = cell(.assigneeEmails).isEmpty ? cell(.assignees) : cell(.assigneeEmails)
            for tok in splitMulti(who) {
                let low = tok.lowercased()
                if let u = people.first(where: { ($0.email ?? "").lowercased() == low }) ?? people.first(where: { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == low }) {
                    if !assignees.contains(u.id) { assignees.append(u.id) }
                } else {
                    warnings.append("Row \(line): assignee \"\(tok)\" not found, skipped.")
                }
            }

            var labelIds: [String] = []
            for name in splitMulti(cell(.labels)) {
                if let l = labels.first(where: { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == name.lowercased() }) {
                    if !labelIds.contains(l.id) { labelIds.append(l.id) }
                } else {
                    warnings.append("Row \(line): label \"\(name)\" doesn't exist on this board, skipped.")
                }
            }

            var priority = "none"
            let pr = cell(.priority).lowercased()
            if !pr.isEmpty {
                if let p = priorities.first(where: { $0.value == pr || $0.label.lowercased() == pr }) { priority = p.value }
                else { warnings.append("Row \(line): priority \"\(cell(.priority))\" not recognised, set to None.") }
            }

            func dateOf(_ c: Col, _ what: String) -> (date: String, time: String?)? {
                let raw = cell(c)
                guard !raw.isEmpty else { return nil }
                let d = parseDate(raw)
                if d == nil { warnings.append("Row \(line): \(what) \"\(raw)\" isn't a date we understand (use YYYY-MM-DD), skipped.") }
                return d
            }
            let start = dateOf(.start, "start date")
            let due = dateOf(.due, "due date")
            var dueTime = due?.time
            let rawTime = cell(.dueTime)
            if !rawTime.isEmpty {
                if let t = parseTime(rawTime) {
                    if due == nil { warnings.append("Row \(line): due time ignored because there is no due date.") } else { dueTime = t }
                } else {
                    warnings.append("Row \(line): due time \"\(rawTime)\" not recognised, skipped.")
                }
            }
            var startDate = start?.date
            if let s = startDate, let d = due?.date, s > d {
                warnings.append("Row \(line): start date is after the due date, start date dropped.")
                startDate = nil
            }
            drafts.append(Draft(title: title, listId: listId, assigneeIds: assignees, labelIds: labelIds, priority: priority,
                                startDate: startDate, dueDate: due?.date, dueTime: due != nil ? dueTime : nil, description: cell(.description)))
        }
        return (drafts, warnings)
    }

    /// The sync ops that add `drafts` to `boardId`, after the list's last task, in chunks the
    /// server takes in one transaction.
    static func ops(_ drafts: [Draft], boardId: String, meId: String, startOrder: [String: Double], uid: (String) -> String) -> [[JSONValue]] {
        var next = startOrder
        var out: [[JSONValue]] = []
        var chunk: [JSONValue] = []
        for d in drafts {
            let order = (next[d.listId] ?? 0) + 1
            next[d.listId] = order
            chunk.append(ConvexClient.op("tasks", uid("t"), [
                "boardId": .string(boardId), "listId": .string(d.listId), "order": .number(order),
                "title": .string(d.title), "description": .string(d.description),
                "assigneeIds": .array(d.assigneeIds.map { .string($0) }), "priority": .string(d.priority),
                "labelIds": .array(d.labelIds.map { .string($0) }),
                "startDate": d.startDate.map { .string($0) } ?? .null,
                "dueDate": d.dueDate.map { .string($0) } ?? .null,
                "dueTime": d.dueTime.map { .string($0) } ?? .null,
                "done": false, "completedAt": .null, "checklists": [], "estimate": .null,
                "followers": [.string(meId)], "archived": false,
            ]))
            if chunk.count >= 200 { out.append(chunk); chunk = [] }
        }
        if !chunk.isEmpty { out.append(chunk) }
        return out
    }

    /// "Taskeni Team 2026-11-23.csv", without characters file systems reject.
    static func fileName(_ name: String, today: String) -> String {
        name.replacingOccurrences(of: #"[\\/:*?"<>|]+"#, with: "-", options: .regularExpression) + " " + today + ".csv"
    }
}
