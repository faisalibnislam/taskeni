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
