import Foundation
import TaskeniKit

/// One record as the web app's store keeps it: a JSON object keyed by field name. Boards, lists,
/// tasks and the rest stay in this shape (like `S.tasks[id]` in src/app-view/controller.jsx), so
/// the web's sync rules and screen logic port field for field.
typealias Doc = [String: JSONValue]

extension Dictionary where Key == String, Value == JSONValue {
    func str(_ k: String) -> String? { self[k]?.string }
    func string(_ k: String, _ fallback: String = "") -> String { self[k]?.string ?? fallback }
    func num(_ k: String) -> Double? { self[k]?.double }
    func int(_ k: String) -> Int? { self[k]?.double.map { Int($0) } }
    func bool(_ k: String) -> Bool { self[k]?.bool ?? false }
    func strings(_ k: String) -> [String] { (self[k]?.array ?? []).compactMap(\.string) }
    func docs(_ k: String) -> [Doc] { (self[k]?.array ?? []).map(\.object) }
    func doc(_ k: String) -> Doc { self[k]?.object ?? [:] }
    var id: String { self["id"]?.string ?? "" }

    /// The web's `null` and `undefined` are both "empty" to the server: drop nils.
    mutating func put(_ k: String, _ v: JSONValue?) {
        if let v { self[k] = v } else { self[k] = .null }
    }
}

extension JSONValue {
    static func strings(_ a: [String]) -> JSONValue { .array(a.map(JSONValue.string)) }
    static func docs(_ a: [Doc]) -> JSONValue { .array(a.map(JSONValue.object)) }
    static func num(_ n: Double) -> JSONValue { .number(n) }
    static func num(_ n: Int) -> JSONValue { .number(Double(n)) }
    static var nowMs: JSONValue { .number(Date().timeIntervalSince1970 * 1000) }

    /// `deepEqual` in src/app-view/sync.js: null and a missing value are the same; object keys
    /// holding null are ignored.
    static func same(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
        let a = a ?? .null, b = b ?? .null
        switch (a, b) {
        case (.null, .null): return true
        case (.object(let x), .object(let y)):
            let kx = x.filter { $0.value != .null }, ky = y.filter { $0.value != .null }
            guard kx.count == ky.count else { return false }
            return kx.allSatisfy { same($0.value, ky[$0.key]) }
        case (.array(let x), .array(let y)):
            return x.count == y.count && zip(x, y).allSatisfy { same($0, $1) }
        default: return a == b
        }
    }
}

enum Clock {
    static var nowMs: Double { Date().timeIntervalSince1970 * 1000 }
}

/// Client ids exactly like the web's `uid(p)` (src/shared/core.ts):
/// `p_<ms base36>_<counter base36><4 random base36>`, e.g. `t_mi3k2x1a_0q8z1`.
enum UID {
    nonisolated(unsafe) private static var counter = 0
    private static let lock = NSLock()

    static func make(_ prefix: String = "x") -> String {
        lock.lock(); defer { lock.unlock() }
        let ms = String(Int64(Clock.nowMs), radix: 36)
        let n = String(counter, radix: 36)
        counter += 1
        let rand = String((0..<4).map { _ in Array("abcdefghijklmnopqrstuvwxyz0123456789").randomElement()! })
        return "\(prefix)_\(ms)_\(n)\(rand)"
    }
}
