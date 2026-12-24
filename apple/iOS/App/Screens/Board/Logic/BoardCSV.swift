import Foundation
import TaskeniKit

/// Tasks as a spreadsheet, and back (src/shared/csv.ts).
enum BoardCSV {
    // MARK: generic CSV

    /// One field: formula injection neutralised (a leading apostrophe), then quoted if needed.
    static func field(_ v: String) -> String {
        var s = v
        if let c = s.first, "=+-@\t\r".contains(c), s.wholeMatch(of: /-\d+(\.\d+)?/) == nil { s = "'" + s }
        if s.contains(where: { ",\"".contains($0) || $0.isNewline }) || s.hasPrefix(" ") || s.hasSuffix(" ") {
            s = "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    /// RFC 4180 rows with CRLF line ends and a BOM, so Excel reads the encoding.
    static func text(_ rows: [[String]]) -> String { "\u{FEFF}" + rows.map { $0.map(field).joined(separator: ",") + "\r\n" }.joined() }

    static func parse(_ text: String) -> [[String]] {
        var src = Array(text.unicodeScalars)
        if src.first == "\u{FEFF}" { src.removeFirst() }
        var rows: [[String]] = [], row: [String] = [], field = String.UnicodeScalarView()
        var inQuotes = false, quoted = false, i = 0
        func endField() { row.append(String(field)); field = .init(); quoted = false }
        func endRow() { endField(); rows.append(row); row = [] }
        while i < src.count {
            let c = src[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < src.count, src[i + 1] == "\"" { field.append("\""); i += 1 } else { inQuotes = false }
                } else { field.append(c) }
            } else if c == "\"" && field.isEmpty && !quoted { inQuotes = true; quoted = true }
            else if c == "," { endField() }
            else if c == "\r" { if i + 1 < src.count, src[i + 1] == "\n" { i += 1 }; endRow() }
            else if c == "\n" { endRow() }
            else { field.append(c) }
            i += 1
        }
        if !field.isEmpty || quoted || !row.isEmpty { endRow() }
        return rows
    }

    // MARK: export

    static let columns = ["Key", "Title", "Board", "List", "Status", "Assignees", "Assignee emails", "Labels", "Priority",
                          "Start date", "Due date", "Due time", "Estimate (h:mm)", "Tracked (h:mm)", "Description"]

    /// Minutes as "1:30".
    static func hm(_ minutes: Double) -> String { let m = max(0, Int(minutes.rounded())); return "\(m / 60):" + T.pad(m % 60) }

    /// `tasksToCsv`: the tasks with their board, list, people, labels and custom fields.
    static func export(_ tasks: [Doc], _ s: AppState) -> String {
        var boards: [Doc] = []
        for t in tasks { if let b = s.boards[t.string("boardId")], !boards.contains(where: { $0.id == b.id }) { boards.append(b) } }
        // Fields sharing a name and type across boards share a column.
        var cols: [(header: String, name: String, type: String, ids: [String])] = []
        for b in boards {
            for f in b.docs("fields") {
                let name = f.string("name").trimmingCharacters(in: .whitespaces).lowercased()
                if let i = cols.firstIndex(where: { $0.name == name && $0.type == f.string("type") }) { cols[i].ids.append(f.id); continue }
                let clash = cols.contains { $0.header.lowercased() == name }
                cols.append((clash ? "\(f.string("name")) (\(b.string("name")))" : f.string("name"), name, f.string("type"), [f.id]))
            }
        }
        var rows = [columns + cols.map(\.header)]
        for t in tasks {
            let b = s.boards[t.string("boardId")] ?? [:]
            let people = t.strings("assigneeIds").compactMap { s.users[$0] }
            let labels = t.strings("labelIds").compactMap { id in b.docs("labels").first { $0.id == id }?.str("name") }
            let tracked = BoardNumbers.logged(t), estimate = t.num("estimate") ?? 0
            let p = TKPriority(t.str("priority")), custom = t.doc("custom"), own = Set(b.docs("fields").map(\.id))
            let due = t.string("dueDate")
            var row = [t.string("key"), t.string("title"), b.string("name"), s.lists[t.string("listId")]?.string("name") ?? "", t.bool("done") ? "Done" : "Open"]
            row.append(people.map { $0.string("name").isEmpty ? $0.string("email") : $0.string("name") }.filter { !$0.isEmpty }.joined(separator: "; "))
            row.append(people.map { $0.string("email") }.filter { !$0.isEmpty }.joined(separator: "; "))
            row += [labels.joined(separator: "; "), p == .none ? "" : p.label, t.string("startDate"), due, due.isEmpty ? "" : t.string("dueTime"),
                    estimate > 0 ? hm(estimate) : "", tracked > 0 ? hm(tracked) : "", t.string("description")]
            for c in cols {
                let v = c.ids.lazy.compactMap { custom[$0] }.first { $0 != .null && $0 != .string("") }
                if c.type == "checkbox" { row.append(c.ids.contains(where: own.contains) ? (v?.bool == true ? "Yes" : "No") : "") }
                else { row.append(BoardNumbers.plain(v)) }
            }
            rows.append(row)
        }
        return text(rows)
    }

    // MARK: import

    struct Draft: Equatable {
        var title: String, listId: String
        var assigneeIds: [String] = [], labelIds: [String] = []
        var priority = "none"
        var startDate: String?, dueDate: String?, dueTime: String?
        var description = ""
    }

    private static let aliases: [(col: String, names: [String])] = [
        ("title", ["title", "name", "task", "task name", "summary"]),
        ("list", ["list", "column", "list name"]),
        ("status", ["status", "state", "stage"]),
        ("due", ["due", "due date", "deadline", "due on"]),
        ("dueTime", ["due time", "time"]),
        ("start", ["start", "start date", "starts"]),
        ("assignees", ["assignee", "assignees", "owner", "owners", "assigned to"]),
        ("assigneeEmails", ["assignee emails", "assignee email", "email", "emails"]),
        ("labels", ["label", "labels", "tags", "tag"]),
        ("priority", ["priority"]),
        ("description", ["description", "notes", "note", "details"]),
    ]
    /// Columns our own export writes that import leaves out on purpose.
    private static let knownIgnored: Set = ["key", "board", "estimate (h:mm)", "tracked (h:mm)", "estimate", "tracked"]

    static func time(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        var h: Int, m: Int
        if let r = s.wholeMatch(of: /(\d{1,2})(?::(\d{2}))?(?::\d{2})?\s*([ap])\.?\s*m?\.?/) {
            h = Int(r.1) ?? 0; m = r.2.flatMap { Int($0) } ?? 0
            if h < 1 || h > 12 { return nil }
            h = h % 12 + (r.3 == "p" ? 12 : 0)
        } else if let r = s.wholeMatch(of: /(\d{1,2}):(\d{2})(?::\d{2})?/) {
            h = Int(r.1) ?? 0; m = Int(r.2) ?? 0
        } else { return nil }
        return h > 23 || m > 59 ? nil : T.pad(h) + ":" + T.pad(m)
    }

    /// YYYY-MM-DD, M/D/YYYY, "D Mon YYYY" or "Mon D, YYYY", with an optional time after it.
    static func date(_ raw: String) -> (date: String, time: String?)? {
        var s = raw.trimmingCharacters(in: .whitespaces), at: String?
        if s.isEmpty { return nil }
        if let r = s.wholeMatch(of: /(.*?\d{4}(?:-\d{1,2}-\d{1,2})?)(?:[T ]|,\s*)(\d{1,2}(?::\d{2}){0,2}\s*(?:[apAP]\.?[mM]?\.?)?)/), let t = time(String(r.2)) {
            at = t; s = String(r.1).trimmingCharacters(in: .whitespaces)
        }
        func iso(_ y: Substring, _ m: Int, _ d: Substring) -> String? {
            guard let y = Int(y), let d = Int(d), y >= 1000, (1...12).contains(m), d >= 1, d <= BoardCal.lastDayOfMonth(y, m - 1) else { return nil }
            return "\(y)-\(T.pad(m))-\(T.pad(d))"
        }
        var out: String?
        if let r = s.wholeMatch(of: /(\d{4})-(\d{1,2})-(\d{1,2})/) { out = iso(r.1, Int(r.2) ?? 0, r.3) }
        else if let r = s.wholeMatch(of: /(\d{1,2})\/(\d{1,2})\/(\d{4})/) { out = iso(r.3, Int(r.1) ?? 0, r.2) }
        else if let r = s.wholeMatch(of: /(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]+\.?),?\s+(\d{4})/) { out = iso(r.3, month(r.2), r.1) }
        else if let r = s.wholeMatch(of: /([A-Za-z]+\.?)\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})/) { out = iso(r.3, month(r.1), r.2) }
        return out.map { ($0, at) }
    }

    private static func month(_ name: Substring) -> Int {
        let n = name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard n.count >= 3, let i = T.monLong.firstIndex(where: { $0.lowercased().hasPrefix(n) || (n == "sept" && $0 == "September") }) else { return 0 }
        return i + 1
    }

    /// `csvToTaskDrafts`: a spreadsheet's rows as tasks for one board, with warnings instead of errors.
    static func drafts(_ text: String, board: Doc, lists: [Doc], users: [Doc]) -> (drafts: [Draft], warnings: [String]) {
        var warnings: [String] = [], drafts: [Draft] = []
        let rows = parse(text)
        let trim = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let blank = { (r: [String]) in r.allSatisfy { trim($0).isEmpty } }
        guard let head = rows.firstIndex(where: { !blank($0) }) else { return ([], ["The file is empty."]) }
        var at: [String: Int] = [:], ignored: [String] = []
        for (i, raw) in rows[head].enumerated() {
            let h = trim(raw).lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let col = aliases.first { $0.names.contains(h) }?.col
            if let col, at[col] == nil { at[col] = i } else if col == nil, !h.isEmpty, !knownIgnored.contains(h) { ignored.append(trim(raw)) }
        }
        guard at["title"] != nil else { return ([], ["No title column found. Add a column named \"Title\", \"Name\" or \"Task\"."]) }
        // Our export has List and Status (Open/Done): List wins, and Status is left out quietly.
        let listCol = at["list"] != nil ? "list" : "status"
        if !ignored.isEmpty { warnings.append("Ignored column\(ignored.count > 1 ? "s" : ""): \(ignored.joined(separator: ", ")).") }
        guard let first = lists.first else { return ([], warnings + ["This board has no lists to import into."]) }
        let labels = board.docs("labels"), norm = { (s: String) in trim(s).lowercased() }
        let many = { (s: String) in s.split(whereSeparator: { ";,\n".contains($0) }).map { trim(String($0)) }.filter { !$0.isEmpty } }

        for r in (head + 1)..<max(head + 1, rows.count) {
            let row = rows[r]
            if blank(row) { continue }
            let line = r + 1
            let cell = { (c: String) -> String in
                guard let i = at[c], row.indices.contains(i) else { return "" }
                let s = trim(row[i])
                // Undo the guard our export adds, so files round-trip.
                return s.hasPrefix("'") && s.dropFirst().first.map { "=+-@\t\r".contains($0) } ?? false ? String(s.dropFirst()) : s
            }
            let title = cell("title")
            if title.isEmpty { warnings.append("Row \(line): no title, skipped."); continue }
            var d = Draft(title: title, listId: first.id)
            let listName = cell(listCol)
            if !listName.isEmpty {
                if let hit = lists.first(where: { norm($0.string("name")) == norm(listName) }) { d.listId = hit.id }
                else { warnings.append("Row \(line): list \"\(listName)\" not found, added to \"\(first.string("name"))\".") }
            }
            let emails = cell("assigneeEmails")
            for tok in many(emails.isEmpty ? cell("assignees") : emails) {
                let hit = users.first { $0.string("email").lowercased() == norm(tok) } ?? users.first { norm($0.string("name")) == norm(tok) }
                if let hit { if !d.assigneeIds.contains(hit.id) { d.assigneeIds.append(hit.id) } }
                else { warnings.append("Row \(line): assignee \"\(tok)\" not found, skipped.") }
            }
            for name in many(cell("labels")) {
                if let l = labels.first(where: { norm($0.string("name")) == norm(name) }) { if !d.labelIds.contains(l.id) { d.labelIds.append(l.id) } }
                else { warnings.append("Row \(line): label \"\(name)\" doesn't exist on this board, skipped.") }
            }
            let pr = cell("priority")
            if !pr.isEmpty {
                if let p = TKPriority.allCases.first(where: { $0.rawValue == norm(pr) || $0.label.lowercased() == norm(pr) }) { d.priority = p.rawValue }
                else { warnings.append("Row \(line): priority \"\(pr)\" not recognised, set to None.") }
            }
            let parsed = { (col: String, what: String) -> (date: String, time: String?)? in
                let raw = cell(col)
                if raw.isEmpty { return nil }
                let v = date(raw)
                if v == nil { warnings.append("Row \(line): \(what) \"\(raw)\" isn't a date we understand (use YYYY-MM-DD), skipped.") }
                return v
            }
            let start = parsed("start", "start date"), due = parsed("due", "due date")
            d.dueDate = due?.date; d.dueTime = due?.time; d.startDate = start?.date
            let rawTime = cell("dueTime")
            if !rawTime.isEmpty {
                if let t = time(rawTime) {
                    if due == nil { warnings.append("Row \(line): due time ignored because there is no due date.") } else { d.dueTime = t }
                } else { warnings.append("Row \(line): due time \"\(rawTime)\" not recognised, skipped.") }
            }
            if let a = d.startDate, let b = d.dueDate, a > b {
                warnings.append("Row \(line): start date is after the due date, start date dropped.")
                d.startDate = nil
            }
            d.description = cell("description")
            drafts.append(d)
        }
        return (drafts, warnings)
    }
}
