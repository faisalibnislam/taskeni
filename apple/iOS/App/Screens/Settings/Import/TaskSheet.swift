import Foundation
import TaskeniKit

/// Spreadsheets of tasks (src/shared/csv.ts): RFC 4180 with a byte-order mark so Excel reads it right,
/// and imports that match columns by name and say what they couldn't read.
enum TaskSheet {
    // MARK: writing

    static func field(_ v: String) -> String {
        var s = v
        // Spreadsheets run cells that start like formulas; an apostrophe makes them text.
        if let c = s.unicodeScalars.first, "=+-@\t\r".unicodeScalars.contains(c), s.wholeMatch(of: /-\d+(\.\d+)?/) == nil { s = "'" + s }
        if s.contains(where: { "\",".contains($0) || $0.isNewline }) || s.hasPrefix(" ") || s.hasSuffix(" ") { s = "\"" + s.replacing("\"", with: "\"\"") + "\"" }
        return s
    }

    static func csv(_ rows: [[String]]) -> String { "\u{FEFF}" + rows.map { $0.map(field).joined(separator: ",") + "\r\n" }.joined() }

    static func hm(_ minutes: Double) -> String { let m = max(0, Int(minutes.rounded())); return "\(m / 60):\(T.pad(m % 60))" }

    private struct Column { let header: String, type: String; var ids: [String] }

    static func export(_ tasks: [Doc], _ s: AppState) -> String {
        var used: [Doc] = []
        for t in tasks { if let b = s.boards[t.string("boardId")], !used.contains(where: { $0.id == b.id }) { used.append(b) } }
        var cols: [Column] = []
        for b in used {
            for f in b.docs("fields") {
                let name = f.string("name").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if let i = cols.firstIndex(where: { ($0.header.lowercased() == name || $0.header.lowercased() == name + " (\(b.string("name").lowercased()))") && $0.type == f.string("type") }) {
                    if !cols[i].ids.contains(f.id) { cols[i].ids.append(f.id) }
                    continue
                }
                let clash = cols.contains { $0.header.lowercased() == name }
                cols.append(Column(header: clash ? "\(f.string("name")) (\(b.string("name")))" : f.string("name"), type: f.string("type"), ids: [f.id]))
            }
        }
        var rows = [["Key", "Title", "Board", "List", "Status", "Assignees", "Assignee emails", "Labels", "Priority", "Start date", "Due date", "Due time",
                     "Estimate (h:mm)", "Tracked (h:mm)", "Description"] + cols.map(\.header)]
        for t in tasks {
            let b = s.boards[t.string("boardId")] ?? [:]
            let people = t.strings("assigneeIds").compactMap { s.users[$0] }
            let join = { (a: [String]) in a.filter { !$0.isEmpty }.joined(separator: "; ") }
            let tracked = t.docs("timeLogs").reduce(0) { $0 + ($1.num("minutes") ?? 0) }
            let fields = Set(b.docs("fields").map(\.id))
            let priority = TKPriority(t.str("priority"))
            rows.append([
                t.string("key"), t.string("title"), b.string("name"), s.lists[t.string("listId")]?.string("name") ?? "", t.bool("done") ? "Done" : "Open",
                join(people.map { $0.str("name") ?? $0.string("email") }), join(people.map { $0.string("email") }),
                join(t.strings("labelIds").compactMap { id in b.docs("labels").first { $0.id == id }?.string("name") }),
                priority == .none ? "" : priority.label, t.string("startDate"), t.string("dueDate"), t.string("dueDate").isEmpty ? "" : t.string("dueTime"),
                (t.num("estimate") ?? 0) > 0 ? hm(t.num("estimate") ?? 0) : "", tracked > 0 ? hm(tracked) : "", t.string("description"),
            ] + cols.map { value($0, t, fields) })
        }
        return csv(rows)
    }

    private static func value(_ c: Column, _ t: Doc, _ boardFields: Set<String>) -> String {
        let custom = t.doc("custom")
        let hit = c.ids.lazy.compactMap { custom[$0] }.first { $0 != .null && $0 != "" }
        if c.type == "checkbox" { return c.ids.contains(where: boardFields.contains) ? (hit?.bool == true ? "Yes" : "No") : "" }
        func text(_ v: JSONValue) -> String {
            switch v {
            case .string(let s): s
            case .number(let n): n == n.rounded() && abs(n) < 1e15 ? "\(Int(n))" : "\(n)"
            case .bool(let b): b ? "true" : "false"
            case .array(let a): a.map(text).joined(separator: "; ")
            default: ""
            }
        }
        return hit.map(text) ?? ""
    }

    // MARK: reading

    static func parse(_ text: String) -> [[String]] {
        let src = Array(text.unicodeScalars.drop { $0 == "\u{FEFF}" })
        var rows: [[String]] = [], row: [String] = [], field = String.UnicodeScalarView()
        var inQuotes = false, quoted = false
        func endField() { row.append(String(field)); field = .init(); quoted = false }
        func endRow() { endField(); rows.append(row); row = [] }
        var i = 0
        while i < src.count {
            let c = src[i]
            let next: Unicode.Scalar? = i + 1 < src.count ? src[i + 1] : nil
            if inQuotes {
                if c == "\"" { if next == "\"" { field.append("\""); i += 1 } else { inQuotes = false } } else { field.append(c) }
            } else if c == "\"", field.isEmpty, !quoted { inQuotes = true; quoted = true }
            else if c == "," { endField() }
            else if c == "\r" { if next == "\n" { i += 1 }; endRow() }
            else if c == "\n" { endRow() }
            else { field.append(c) }
            i += 1
        }
        if !field.isEmpty || quoted || !row.isEmpty { endRow() }
        return rows
    }

    /// "14:30", "2:30 pm", "2pm" → "HH:MM".
    static func time(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        guard let m = s.wholeMatch(of: /(\d{1,2})(?::(\d{2}))?(?::\d{2})?\s*(?:([ap])\.?\s*m?\.?)?/), var h = Int(m.1) else { return nil }
        let min = m.2.flatMap { Int($0) } ?? 0
        if let ap = m.3 {
            guard (1...12).contains(h) else { return nil }
            h = h % 12 + (ap == "p" ? 12 : 0)
        } else if m.2 == nil { return nil }
        return h > 23 || min > 59 ? nil : T.pad(h) + ":" + T.pad(min)
    }

    /// YYYY-MM-DD, M/D/YYYY, "14 Oct 2026" and "Oct 14, 2026", with an optional time after it.
    static func date(_ raw: String) -> (date: String, time: String?)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var at: String?
        if let m = s.wholeMatch(of: /(.*?\d{4}(?:-\d{1,2}-\d{1,2})?)(?:[T ]|,\s*)(\d{1,2}(?::\d{2}){0,2}\s*(?:[aApP]\.?[mM]?\.?)?)/), let t = time(String(m.2)) {
            at = t
            s = String(m.1).trimmingCharacters(in: .whitespaces)
        }
        func iso(_ y: Int?, _ mo: Int?, _ d: Int?) -> String? {
            guard let y, let mo, let d, (1000...9999).contains(y), (1...12).contains(mo), d >= 1 else { return nil }
            let days = [31, (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
            return d <= days[mo - 1] ? "\(y)-\(T.pad(mo))-\(T.pad(d))" : nil
        }
        func month(_ n: Substring) -> Int? {
            let n = n.lowercased().replacing(".", with: "")
            guard n.count >= 3, let i = T.monLong.firstIndex(where: { $0.lowercased().hasPrefix(n.prefix(3)) }) else { return nil }
            return T.monLong[i].lowercased().hasPrefix(n) || n == "sept" ? i + 1 : nil
        }
        let out: String? = if let m = s.wholeMatch(of: /(\d{4})-(\d{1,2})-(\d{1,2})/) { iso(Int(m.1), Int(m.2), Int(m.3)) }
            else if let m = s.wholeMatch(of: /(\d{1,2})\/(\d{1,2})\/(\d{4})/) { iso(Int(m.3), Int(m.1), Int(m.2)) }
            else if let m = s.wholeMatch(of: /(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]+\.?),?\s+(\d{4})/) { iso(Int(m.3), month(m.2), Int(m.1)) }
            else if let m = s.wholeMatch(of: /([A-Za-z]+\.?)\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})/) { iso(Int(m.3), month(m.1), Int(m.2)) }
            else { nil }
        return out.map { ($0, at) }
    }

    struct Draft { var title: String, listId: String, extra: Doc }

    private static let aliases: [(key: String, names: [String])] = [
        ("title", ["title", "name", "task", "task name", "summary"]), ("list", ["list", "column", "list name"]), ("status", ["status", "state", "stage"]),
        ("due", ["due", "due date", "deadline", "due on"]), ("dueTime", ["due time", "time"]), ("start", ["start", "start date", "starts"]),
        ("assignees", ["assignee", "assignees", "owner", "owners", "assigned to"]), ("emails", ["assignee emails", "assignee email", "email", "emails"]),
        ("labels", ["label", "labels", "tags", "tag"]), ("priority", ["priority"]), ("description", ["description", "notes", "note", "details"]),
    ]
    private static let known: Set<String> = ["key", "board", "estimate (h:mm)", "tracked (h:mm)", "estimate", "tracked"]

    static func drafts(_ text: String, board: Doc, lists: [Doc], users: [Doc]) -> (drafts: [Draft], warnings: [String]) {
        let rows = parse(text)
        let low = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let blank = { (r: [String]) in r.allSatisfy { low($0).isEmpty } }
        guard let head = rows.firstIndex(where: { !blank($0) }) else { return ([], ["The file is empty."]) }
        var at: [String: Int] = [:], ignored: [String] = [], warnings: [String] = []
        for (i, h) in rows[head].enumerated() {
            let n = low(h).replacing(/\s+/, with: " ")
            if let col = aliases.first(where: { $0.names.contains(n) })?.key { if at[col] == nil { at[col] = i } }
            else if !n.isEmpty && !known.contains(n) { ignored.append(h.trimmingCharacters(in: .whitespaces)) }
        }
        guard at["title"] != nil else { return ([], ["No title column found. Add a column named \"Title\", \"Name\" or \"Task\"."]) }
        if !ignored.isEmpty { warnings.append("Ignored column\(ignored.count > 1 ? "s" : ""): \(ignored.joined(separator: ", ")).") }
        guard let first = lists.first else { return ([], warnings + ["This board has no lists to import into."]) }
        var out: [Draft] = []
        for (r, row) in rows.enumerated().dropFirst(head + 1) where !blank(row) {
            let line = r + 1
            let cell = { (k: String) -> String in
                guard let i = at[k], row.indices.contains(i) else { return "" }
                let v = row[i].trimmingCharacters(in: .whitespacesAndNewlines)
                return v.prefixMatch(of: /'[=+\-@\t\r]/) != nil ? String(v.dropFirst()) : v
            }
            let many = { (s: String) in s.split { ";,\n".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
            let title = cell("title")
            if title.isEmpty { warnings.append("Row \(line): no title, skipped."); continue }
            var list = first.id
            let wanted = cell(at["list"] != nil ? "list" : "status")
            if !wanted.isEmpty {
                if let hit = lists.first(where: { low($0.string("name")) == wanted.lowercased() }) { list = hit.id }
                else { warnings.append("Row \(line): list \"\(wanted)\" not found, added to \"\(first.string("name"))\".") }
            }
            var who: [String] = [], labels: [String] = []
            let emails = cell("emails")
            for p in many(emails.isEmpty ? cell("assignees") : emails) {
                if let u = users.first(where: { low($0.string("email")) == p.lowercased() }) ?? users.first(where: { low($0.string("name")) == p.lowercased() }) {
                    if !who.contains(u.id) { who.append(u.id) }
                } else { warnings.append("Row \(line): assignee \"\(p)\" not found, skipped.") }
            }
            for n in many(cell("labels")) {
                if let l = board.docs("labels").first(where: { low($0.string("name")) == n.lowercased() }) { if !labels.contains(l.id) { labels.append(l.id) } }
                else { warnings.append("Row \(line): label \"\(n)\" doesn't exist on this board, skipped.") }
            }
            var priority = "none"
            let pr = cell("priority")
            if !pr.isEmpty {
                if let p = TKPriority(rawValue: pr.lowercased()) { priority = p.rawValue } else { warnings.append("Row \(line): priority \"\(pr)\" not recognised, set to None.") }
            }
            let day = { (k: String, what: String) -> (date: String, time: String?)? in
                let raw = cell(k)
                if raw.isEmpty { return nil }
                let d = date(raw)
                if d == nil { warnings.append("Row \(line): \(what) \"\(raw)\" isn't a date we understand (use YYYY-MM-DD), skipped.") }
                return d
            }
            var start = day("start", "start date")?.date
            let due = day("due", "due date")
            var dueTime = due?.time
            let rawTime = cell("dueTime")
            if !rawTime.isEmpty {
                if let t = time(rawTime) { if due == nil { warnings.append("Row \(line): due time ignored because there is no due date.") } else { dueTime = t } }
                else { warnings.append("Row \(line): due time \"\(rawTime)\" not recognised, skipped.") }
            }
            if let s = start, let d = due?.date, s > d { warnings.append("Row \(line): start date is after the due date, start date dropped."); start = nil }
            let or = { (s: String?) in s.map(JSONValue.string) ?? .null }
            out.append(Draft(title: title, listId: list, extra: [
                "description": .string(cell("description")), "assigneeIds": .strings(who), "labelIds": .strings(labels), "priority": .string(priority),
                "startDate": or(start), "dueDate": or(due?.date), "dueTime": or(dueTime),
            ]))
        }
        return (out, warnings)
    }
}
