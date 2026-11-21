import Foundation
import TaskeniKit

/// A saved Keni AI chat (convex/assistant.ts `threads`).
struct KeniThread: Identifiable, Hashable {
    let id: String
    var title: String
    var createdAt: Double
    var updatedAt: Double

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.id = id
        title = v["title"].string ?? "New chat"
        createdAt = v["createdAt"].double ?? 0
        updatedAt = v["updatedAt"].double ?? 0
    }
}

/// One proposed change in an answer: the server's resolved change plus what happened to it.
struct KeniChange: Hashable {
    /// Everything the server sent (type, line, ids, values), used when applying.
    let raw: JSONValue
    var state: String
    var stateNote: String?

    var type: String { raw["type"].string ?? "" }
    var line: String { raw["line"].string ?? "" }
    var warn: String? { raw["warn"].string }
    var deps: [Int] { raw["deps"].array.compactMap(\.int) }
    var undoable: Bool { raw["undoable"].bool != false }
    var isProposed: Bool { state == "proposed" }

    /// What apply.js calls coversUndo: Undo takes it back.
    var coversUndo: Bool { undoable && !KeniApplier.settingsTypes.contains(type) && !KeniApplier.serverTypes.contains(type) }
}

/// A message in a chat (convex/assistant.ts `messages`).
struct KeniMessage: Identifiable, Hashable {
    let id: String
    let role: String
    let text: String
    let createdAt: Double
    var changes: [KeniChange]
    let dropped: [String]
    let credits: Double?
    let note: String?

    var isUser: Bool { role == "user" }

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.id = id
        role = v["role"].string ?? "assistant"
        text = v["text"].string ?? ""
        createdAt = v["createdAt"].double ?? 0
        changes = v["changes"].array.map { c in
            var plain = c.object
            let state = plain.removeValue(forKey: "state")?.string ?? "proposed"
            let note = plain.removeValue(forKey: "stateNote")?.string
            return KeniChange(raw: .object(plain), state: state, stateNote: note)
        }
        dropped = v["dropped"].array.compactMap(\.string)
        credits = v["credits"].double
        note = v["note"].string
    }

    var proposedIndexes: [Int] { changes.indices.filter { changes[$0].isProposed } }
}

/// ai:status: whether Keni AI can answer in this workspace.
struct KeniStatus: Equatable {
    var configured: Bool
    var enabled: Bool
    var exhausted: Bool
    var canManage: Bool

    init(_ v: JSONValue) {
        configured = v["configured"].bool ?? false
        enabled = v["enabled"].bool ?? false
        exhausted = v["exhausted"].bool ?? false
        canManage = v["canManage"].bool ?? false
    }

    var ready: Bool { configured && enabled && !exhausted }
}

enum KeniText {
    static let examples = ["What’s overdue for me this week?", "Move everything tagged launch to next Monday", "Set up a board for our product launch"]

    static func credits(_ n: Double) -> String {
        if n < 0.1 { return "less than 0.1 Keni AI credits" }
        let r = (n * 10).rounded() / 10
        let s = r == r.rounded() ? String(Int(r)) : String(format: "%.1f", r)
        return s + (r == 1 ? " Keni AI credit" : " Keni AI credits")
    }

    /// Markdown from the model: inline styles, with its line breaks and bullets kept as written.
    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }

    static func stateTag(_ state: String) -> (label: String, tone: String) {
        switch state {
        case "applied": return ("Applied", "leaf")
        case "undone": return ("Undone", "gray")
        case "skipped": return ("Skipped", "amber")
        case "failed": return ("Failed", "danger")
        default: return ("Not applied", "gray")
        }
    }
}

/// When Keni AI chats and messages happened, as the chat shows it.
enum KeniTime {
    /// Server times are milliseconds; seconds are accepted too.
    static func date(_ t: Double) -> Date? {
        guard t > 0 else { return nil }
        return Date(timeIntervalSince1970: t > 100_000_000_000 ? t / 1000 : t)
    }

    /// The day divider: Today, Yesterday, a weekday this week, else "Mon 28 Oct" (with the year
    /// when it isn't this one).
    static func day(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        if let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: .now)).day, days < 7 {
            return d.formatted(.dateTime.weekday(.wide))
        }
        let sameYear = cal.component(.year, from: d) == cal.component(.year, from: .now)
        return sameYear ? d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        : d.formatted(.dateTime.day().month(.abbreviated).year())
    }

    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

    /// The chat list's right-hand time: "9:13 AM" today, then Yesterday, a weekday, "28 Oct".
    static func short(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return time(d) }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        if let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: .now)).day, days < 7 {
            return d.formatted(.dateTime.weekday(.abbreviated))
        }
        let sameYear = cal.component(.year, from: d) == cal.component(.year, from: .now)
        return sameYear ? d.formatted(.dateTime.day().month(.abbreviated)) : d.formatted(.dateTime.day().month(.abbreviated).year())
    }
}
