import Foundation
import TaskeniKit

/// Durations, number fields, formulas and subtask roll-ups on a task
/// (src/shared/numbers.ts, src/shared/formula.ts and the controller's parseDuration/fmtMins).
enum TaskNumbers {
    /// "45m", "1h 30m", "2h", "90" (minutes) → minutes; 0 when it isn't a duration.
    static func parseDuration(_ text: String) -> Int {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.isEmpty { return 0 }
        if s.wholeMatch(of: /\d+(\.\d+)?/) != nil { return round(Double(s) ?? 0) }
        var m = 0
        if let h = s.firstMatch(of: /(\d+(?:\.\d+)?)\s*h/) { m += round((Double(h.1) ?? 0) * 60) }
        if let mi = s.firstMatch(of: /(\d+)\s*m/) { m += Int(mi.1) ?? 0 }
        return m
    }

    private static func round(_ x: Double) -> Int { x.isFinite && abs(x) < 1e9 ? Int((x + 0.5).rounded(.down)) : 0 }

    /// Minutes as "12h 30m", "45m" or "0m".
    static func fmtMins(_ minutes: Double?) -> String {
        let m = round(minutes ?? 0)
        if m <= 0 { return "0m" }
        let h = m / 60, r = m % 60
        return (h > 0 ? h.formatted(.number.locale(Locale(identifier: "en_US"))) + "h" : "") + (h > 0 && r > 0 ? " " : "") + (r > 0 ? "\(r)m" : "")
    }

    /// 1,234.5: thousands separators and at most two decimals.
    static func fmtNumber(_ n: Double?) -> String {
        guard let n, n.isFinite else { return "" }
        return n.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0...2)))
    }

    static func logged(_ t: Doc) -> Double { t.docs("timeLogs").reduce(0) { $0 + ($1.num("minutes") ?? 0) } }

    /// Whole minutes a running timer has been going, as saved when it stops (at least 1).
    static func timerMinutes(startedAt: Double, now: Double = Clock.nowMs) -> Int { max(1, round((now - startedAt) / 60_000)) }

    static func number(_ v: JSONValue?) -> Double? {
        switch v {
        case .number(let n): n.isFinite ? n : nil
        case .string(let s): s.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Double(s.trimmingCharacters(in: .whitespaces))
        default: nil
        }
    }

    struct Rollup: Equatable {
        var estimate = 0.0, logged = 0.0
        var fields: [String: Double] = [:]
        var counted: [String: Int] = [:]
    }

    /// A parent's subtasks added up: estimates, logged time, and each number or formula field.
    static func rollup(_ subs: [Doc], fields: [Doc]) -> Rollup {
        let fs = fields.filter { ["number", "formula"].contains($0.string("type")) }
        var out = Rollup()
        for s in subs {
            if let e = s.num("estimate"), e > 0 { out.estimate += e }
            out.logged += logged(s)
            let formulas = TaskFormula.values(custom: s.doc("custom"), fields: fs)
            for f in fs {
                guard let v = f.str("type") == "number" ? number(s.doc("custom")[f.id]) : formulas[f.id] else { continue }
                out.fields[f.id] = (((out.fields[f.id] ?? 0) + v) * 1e6).rounded() / 1e6
                out.counted[f.id, default: 0] += 1
            }
        }
        return out
    }
}

/// Formula custom fields: numbers, {Field name}, + − × ÷ and brackets.
enum TaskFormula {
    indirect enum Node { case num(Double), ref(String), neg(Node), op(Character, Node, Node) }
    private struct Bad: Error {}

    static func parse(_ src: String) -> Node? {
        guard !src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, src.count <= 500 else { return nil }
        var p = Parser(s: Array(src))
        guard let ast = try? p.expr(0) else { return nil }
        p.ws()
        return p.i == p.s.count ? ast : nil
    }

    private struct Parser {
        let s: [Character]
        var i = 0

        mutating func ws() { while i < s.count, s[i].isWhitespace { i += 1 } }

        mutating func expr(_ depth: Int) throws -> Node {
            if depth > 40 { throw Bad() }
            var a = try term(depth)
            while true {
                ws()
                guard i < s.count, "+-−".contains(s[i]) else { return a }
                let plus = s[i] == "+"
                i += 1
                a = .op(plus ? "+" : "-", a, try term(depth))
            }
        }

        mutating func term(_ depth: Int) throws -> Node {
            var a = try factor(depth)
            while true {
                ws()
                guard i < s.count, "*×/÷".contains(s[i]) else { return a }
                let times = "*×".contains(s[i])
                i += 1
                a = .op(times ? "*" : "/", a, try factor(depth))
            }
        }

        mutating func factor(_ depth: Int) throws -> Node {
            if depth > 60 { throw Bad() }
            ws()
            guard i < s.count else { throw Bad() }
            let c = s[i]
            if "-−".contains(c) { i += 1; return .neg(try factor(depth + 1)) }
            if c == "+" { i += 1; return try factor(depth + 1) }
            if c == "(" {
                i += 1
                let inner = try expr(depth + 1)
                ws()
                guard i < s.count, s[i] == ")" else { throw Bad() }
                i += 1
                return inner
            }
            if c == "{" {
                guard let end = s[i...].firstIndex(of: "}") else { throw Bad() }
                let name = String(s[(i + 1)..<end]).trimmingCharacters(in: .whitespaces)
                if name.isEmpty { throw Bad() }
                i = end + 1
                return .ref(name)
            }
            var j = i
            while j < s.count, s[j].isASCII, s[j].isNumber { j += 1 }
            if j < s.count, s[j] == "." { j += 1; while j < s.count, s[j].isASCII, s[j].isNumber { j += 1 } }
            var text = String(s[i..<j])
            if text.hasSuffix(".") { text += "0" }
            if text.hasPrefix(".") { text = "0" + text }
            guard j > i, let v = Double(text) else { throw Bad() }
            i = j
            return .num(v)
        }
    }

    static func eval(_ n: Node, _ lookup: (String) -> Double?) -> Double? {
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
        return go(n).map { ($0 * 1e9).rounded() / 1e9 }
    }

    /// Every formula field's value for one task, by field id; empty ones (and loops) are left out.
    static func values(custom: Doc, fields: [Doc]) -> [String: Double] {
        let formulas = fields.filter { $0.str("type") == "formula" }
        guard !formulas.isEmpty else { return [:] }
        let key = { (s: String) in s.trimmingCharacters(in: .whitespaces).lowercased() }
        let byName = Dictionary(fields.map { (key($0.string("name")), $0) }, uniquingKeysWith: { _, b in b })
        var out: [String: Double] = [:], done: Set<String> = [], busy: Set<String> = []
        func value(_ f: Doc) -> Double? {
            guard f.str("type") == "formula" else { return f.str("type") == "number" ? TaskNumbers.number(custom[f.id]) : nil }
            if done.contains(f.id) { return out[f.id] }
            if busy.contains(f.id) { return nil }
            busy.insert(f.id)
            let v = parse(f.string("expr")).flatMap { eval($0) { name in byName[key(name)].flatMap(value) } }
            busy.remove(f.id)
            done.insert(f.id)
            out[f.id] = v
            return v
        }
        for f in formulas { _ = value(f) }
        return out
    }
}
