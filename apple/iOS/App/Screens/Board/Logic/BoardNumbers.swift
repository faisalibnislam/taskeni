import Foundation
import TaskeniKit

/// Formula custom fields (src/shared/formula.ts): arithmetic over a task's other number fields,
/// such as `{Hours} * {Rate}`. Values are worked out where they're shown, never stored.
enum BoardFormula {
    indirect enum Node: Equatable {
        case num(Double), ref(String), neg(Node), op(Character, Node, Node)
    }

    struct Problem: Error, Equatable { let message: String }
    static let maxExpr = 500
    private static let maxDepth = 40

    static func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    static func parse(_ src: String?) -> Result<(ast: Node, refs: [String]), Problem> {
        guard let src, !src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(Problem(message: "Write a formula, such as {Hours} * {Rate}."))
        }
        if src.count > maxExpr { return .failure(Problem(message: "Keep the formula under \(maxExpr) characters.")) }
        var p = Parser(s: Array(src))
        do {
            let ast = try p.expr(0)
            p.skipSpace()
            if p.i < p.s.count {
                throw Problem(message: p.s[p.i] == ")" ? "There’s a closing bracket without an opening one." : Parser.unusable(p.s[p.i]))
            }
            return .success((ast, p.refs))
        } catch let e as Problem { return .failure(e) } catch { return .failure(Problem(message: "The formula ends too early.")) }
    }

    private struct Parser {
        let s: [Character]
        var i = 0
        var refs: [String] = []

        init(s: [Character]) { self.s = s }

        static func unusable(_ c: Character) -> String { "“\(c)” can’t be used here. Use numbers, {Field name}, + − × ÷ and brackets." }

        mutating func skipSpace() { while i < s.count, s[i].isWhitespace { i += 1 } }
        var cur: Character? { i < s.count ? s[i] : nil }

        mutating func expr(_ depth: Int) throws -> Node {
            if depth > maxDepth { throw Problem(message: "That formula has too many brackets.") }
            var a = try term(depth)
            while true {
                skipSpace()
                guard let c = cur, c == "+" || c == "-" || c == "−" else { return a }
                i += 1
                a = .op(c == "+" ? "+" : "-", a, try term(depth))
            }
        }

        mutating func term(_ depth: Int) throws -> Node {
            var a = try factor(depth)
            while true {
                skipSpace()
                guard let c = cur, "*×/÷".contains(c) else { return a }
                i += 1
                a = .op("*×".contains(c) ? "*" : "/", a, try factor(depth))
            }
        }

        mutating func factor(_ depth: Int) throws -> Node {
            if depth > maxDepth { throw Problem(message: "That formula has too many brackets.") }
            skipSpace()
            guard let c = cur else { throw Problem(message: "The formula ends too early.") }
            if c == "-" || c == "−" { i += 1; return .neg(try factor(depth + 1)) }
            if c == "+" { i += 1; return try factor(depth + 1) }
            if c == "(" {
                i += 1
                let inner = try expr(depth + 1)
                skipSpace()
                if cur != ")" { throw Problem(message: "A bracket isn’t closed.") }
                i += 1
                return inner
            }
            if c == "{" {
                guard let end = s[(i + 1)...].firstIndex(of: "}") else { throw Problem(message: "A field name is missing its closing }.") }
                let name = String(s[(i + 1)..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
                if name.isEmpty { throw Problem(message: "Put a field name between { and }.") }
                i = end + 1
                if !refs.contains(where: { key($0) == key(name) }) { refs.append(name) }
                return .ref(name)
            }
            var num = "", dot = false
            while let d = cur, (d.isASCII && d.isNumber) || (d == "." && !dot) { if d == "." { dot = true }; num.append(d); i += 1 }
            if num == "." || num.isEmpty { throw Problem(message: Parser.unusable(c)) }
            guard let v = Double(num.hasSuffix(".") ? num + "0" : num) else { throw Problem(message: Parser.unusable(c)) }
            return .num(v)
        }
    }

    static func eval(_ ast: Node, _ lookup: (String) -> Double?) -> Double? {
        func go(_ n: Node) -> Double? {
            switch n {
            case .num(let v): return v
            case .ref(let name): return lookup(name)
            case .neg(let a): return go(a).map { -$0 }
            case .op(let op, let a, let b):
                guard let x = go(a), let y = go(b) else { return nil }
                if op == "/" && y == 0 { return nil }
                let r = op == "+" ? x + y : op == "-" ? x - y : op == "*" ? x * y : x / y
                return r.isFinite ? r : nil
            }
        }
        // Tame float noise (0.1 + 0.2) without hiding real precision.
        return go(ast).map { ($0 * 1e9).rounded() / 1e9 }
    }

    /// `formulaProblem`: why a formula field can't be saved among these fields, or nil when it can.
    static func problem(_ field: Doc, _ fields: [Doc]) -> String? {
        let refs: [String]
        switch parse(field.str("expr")) {
        case .failure(let e): return e.message
        case .success(let r): refs = r.refs
        }
        let byName = Dictionary(fields.map { (key($0.string("name")), $0) }, uniquingKeysWith: { _, b in b })
        for r in refs {
            guard let f = byName[key(r)] else { return "There’s no field called \(r) on this board." }
            if f.id == field.id { return "A formula can’t use itself." }
            if f.str("type") != "number" && f.str("type") != "formula" { return "\(f.string("name")) isn’t a number field, so a formula can’t use it." }
        }
        let all = fields.contains { $0.id == field.id } ? fields.map { $0.id == field.id ? field : $0 } : fields + [field]
        let names = Dictionary(all.map { (key($0.string("name")), $0) }, uniquingKeysWith: { _, b in b })
        var seen = Set<String>()
        func walk(_ f: Doc, _ trail: [String]) -> String? {
            guard case .success(let p) = parse(f.str("expr")) else { return nil }
            for r in p.refs {
                guard let g = names[key(r)], g.str("type") == "formula" else { continue }
                if g.id == field.id { return "These formulas use each other in a loop: \((trail + [g.string("name")]).joined(separator: " → "))." }
                if !seen.insert(g.id).inserted { continue }
                if let found = walk(g, trail + [g.string("name")]) { return found }
            }
            return nil
        }
        return walk(field, [field.string("name")])
    }

    static func numberOf(_ v: JSONValue?) -> Double? {
        if let n = v?.double { return n.isFinite ? n : nil }
        if let s = v?.string?.trimmingCharacters(in: .whitespaces), !s.isEmpty { return Double(s) }
        return nil
    }

    /// `computeFormulas`: every formula field's value for one task, by field id (missing = empty).
    static func compute(_ custom: Doc, _ fields: [Doc]) -> [String: Double] {
        let formulas = fields.filter { $0.str("type") == "formula" }
        guard !formulas.isEmpty else { return [:] }
        let byName = Dictionary(fields.map { (key($0.string("name")), $0) }, uniquingKeysWith: { _, b in b })
        var out: [String: Double?] = [:]
        var busy = Set<String>()
        func value(_ f: Doc) -> Double? {
            if f.str("type") == "number" { return numberOf(custom[f.id]) }
            guard f.str("type") == "formula" else { return nil }
            if let hit = out[f.id] { return hit }
            if busy.contains(f.id) { return nil }
            busy.insert(f.id)
            var v: Double?
            if case .success(let p) = parse(f.str("expr")) { v = eval(p.ast) { byName[key($0)].flatMap(value) } }
            busy.remove(f.id)
            out[f.id] = .some(v)
            return v
        }
        for f in formulas { _ = value(f) }
        return out.compactMapValues { $0 }
    }
}

/// Totals on list headers and the Table footer (src/shared/numbers.ts).
enum BoardNumbers {
    struct Source: Equatable { let value: String; let label: String }

    static func sources(_ fields: [Doc]) -> [Source] {
        [Source(value: "estimate", label: "Estimate"), Source(value: "logged", label: "Time logged")]
            + fields.filter { ["number", "formula"].contains($0.string("type")) }.map { Source(value: "field:" + $0.id, label: $0.string("name")) }
    }

    static func logged(_ t: Doc) -> Double { t.docs("timeLogs").reduce(0) { $0 + ($1.num("minutes") ?? 0) } }

    static func value(_ t: Doc, _ source: String, _ fields: [Doc]) -> Double? {
        if source == "estimate" { return t.num("estimate").flatMap { $0 > 0 ? $0 : nil } }
        if source == "logged" { let m = logged(t); return m > 0 ? m : nil }
        guard source.hasPrefix("field:"), let f = fields.first(where: { $0.id == source.dropFirst(6) }) else { return nil }
        return f.str("type") == "number" ? BoardFormula.numberOf(t.doc("custom")[f.id]) : BoardFormula.compute(t.doc("custom"), fields)[f.id]
    }

    static func aggregate(_ tasks: [Doc], _ source: String, _ op: String, _ fields: [Doc]) -> (value: Double?, count: Int) {
        let v = tasks.compactMap { value($0, source, fields) }
        let sum = v.reduce(0, +)
        let r: Double? = op == "avg" ? (v.isEmpty ? nil : sum / Double(v.count)) : sum
        return (r.map { ($0 * 1e6).rounded() / 1e6 }, v.count)
    }

    /// Minutes as "12h 30m", "45m" or "0m".
    static func minutes(_ m: Double?) -> String {
        let r = Int((m ?? 0).rounded())
        if r == 0 { return "0m" }
        let a = abs(r), h = a / 60, mm = a % 60
        return (r < 0 ? "−" : "") + (h > 0 ? number(Double(h)) + "h" : "") + (h > 0 && mm > 0 ? " " : "") + (mm > 0 ? "\(mm)m" : "")
    }

    /// 1,234.5: thousands separators, at most two decimals.
    static func number(_ n: Double?) -> String {
        guard let n, n.isFinite else { return "" }
        return n.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0...2)).rounded(rule: .toNearestOrAwayFromZero))
    }

    static func format(_ v: Double?, _ source: String) -> String {
        guard let v else { return "—" }
        return source == "estimate" || source == "logged" ? minutes(v) : number(v)
    }

    struct ListTotal: Equatable { let text: String; let label: String; let tip: String }

    /// `listTotal` (controller.jsx): what a list header shows, when the board totals something.
    static func listTotal(_ board: Doc, _ tasks: [Doc]) -> ListTotal? {
        let lt = board.doc("listTotals")
        guard let source = lt.str("source") else { return nil }
        let fields = board.docs("fields"), avg = lt.str("op") == "avg"
        guard let src = sources(fields).first(where: { $0.value == source }) else { return nil }
        let r = aggregate(tasks, source, avg ? "avg" : "sum", fields)
        let text = format(r.value, source), name = src.label.lowercased()
        return ListTotal(text: text, label: (avg ? "average " : "") + name,
                         tip: (avg ? "Average " : "Total ") + name + ": " + text
                            + (r.count > 0 ? " across \(r.count)" + (r.count == 1 ? " task" : " tasks") + " with a value" : ". No task here has one yet") + ".")
    }

    /// A stored custom value as text (the web’s `String(v)`).
    static func plain(_ v: JSONValue?) -> String {
        switch v ?? .null {
        case .null: ""
        case .string(let s): s
        case .bool(let b): b ? "true" : "false"
        case .number(let n): n == n.rounded() && abs(n) < 1e15 ? String(Int64(n)) : String(n)
        case .array(let a): a.map { plain($0) }.joined(separator: "; ")
        case .object: String(data: (try? JSONEncoder().encode(v ?? .null)) ?? Data(), encoding: .utf8) ?? ""
        }
    }
}
