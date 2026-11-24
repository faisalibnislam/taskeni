#if DEBUG
import Foundation
import TaskeniKit

/// Copied from iOSApp/Features/Keni/KeniDemo.swift for the Mac (Mac prefix: no clash with a future shared copy).
/// A sample Keni AI conversation (`--demo-data`, Debug only): saved chats, an answer, and an
/// answer with proposed changes to review. Asking, applying, undoing and discarding work on it
/// without a server. Used only when `AppState.shared.isDemo`.
@MainActor
enum MacKeniDemo {
    private static var now: Double { Date().timeIntervalSince1970 * 1000 }

    static func load(_ store: KeniStore) {
        let t = now
        let threads = [thread("th1", "Launch week plan", t - 60_000), thread("th2", "Overdue this week", t - 26 * 3_600_000), thread("th3", "Offsite board", t - 4 * 86_400_000)]
        store.demoLoad(status: KeniStatus(["configured": true, "enabled": true, "exhausted": false, "canManage": true]),
                       threads: threads, threadId: "th1", messages: conversation(t))
    }

    static func open(_ store: KeniStore, _ id: String?) {
        guard let id else { store.demoOpen(nil, messages: []); return }
        store.demoOpen(id, messages: id == "th1" ? conversation(now) : [
            message("\(id)-q", "user", "What's overdue for me this week?", now - 26 * 3_600_000),
            message("\(id)-a", "assistant", "Two things are overdue for you:\n\n- **TSK-9** Send October invoices (Operations), 2 days late\n- **TSK-11** Reply to the venue about catering (Operations), 1 day late", now - 26 * 3_600_000 + 9_000, credits: 0.4),
        ])
    }

    static func ask(_ store: KeniStore, _ question: String) async {
        store.demoBegin(question)
        try? await Task.sleep(for: .seconds(1.4))
        let t = now
        let id = UUID().uuidString.prefix(6)
        let isCatchUp = question.lowercased().contains("catch")
        let answer = isCatchUp
            ? message("a\(id)", "assistant", "Here's where things stand:\n\n- **2 overdue** for you on Operations: the October invoices and the venue reply.\n- **3 due today**, including the launch brief with Marco at 3 PM.\n- Marco mentioned you on **TSK-12** asking you to check the dates.\n\nWant me to move the venue reply to tomorrow?", t, credits: 0.6,
                      changes: [change("due", "Move TSK-11 “Reply to the venue about catering” to tomorrow")])
            : message("a\(id)", "assistant", "I looked through the work you can see. **TSK-20** Record the product tour is the only launch task without a reviewer, so I'd add Marco to it.", t, credits: 0.5,
                      changes: [change("assign", "Add Marco Ruiz to TSK-20 “Record the product tour”"), change("comment", "Comment on TSK-20: “Marco, can you review the tour script?”")])
        store.demoFinish([message("q\(id)", "user", question, t - 2_000), answer])
        Haptics.success()
    }

    static func apply(_ store: KeniStore, _ m: KeniMessage) async {
        let chosen = store.chosen(m).intersection(m.proposedIndexes)
        guard !chosen.isEmpty else { return }
        store.demoApplying(m.id)
        try? await Task.sleep(for: .seconds(0.8))
        var states: [Int: (state: String, note: String?)] = [:]
        var applied: [Int] = []
        for i in m.proposedIndexes {
            if !chosen.contains(i) { states[i] = ("dismissed", nil); continue }
            if m.changes[i].type == "unassign" {
                states[i] = ("skipped", "They're not on it any more.")
            } else {
                states[i] = ("applied", nil)
                applied.append(i)
            }
        }
        store.demoSetStates(m.id, states, undoIndexes: applied.isEmpty ? nil : applied)
        store.demoApplying(nil)
        let skipped = chosen.count - applied.count
        if !applied.isEmpty {
            Haptics.success()
            var toast = ToastMessage(text: (applied.count == 1 ? String(localized: "1 change applied") : String(localized: "\(applied.count) changes applied")) + (skipped > 0 ? String(localized: ". \(skipped) couldn't be.") : ""))
            toast.undoTitle = String(localized: "Undo")
            let id = m.id
            toast.undo = { Task { @MainActor in await undo(store, id) } }
            AppState.shared.toast = toast
        } else {
            Haptics.warning()
        }
    }

    static func discard(_ store: KeniStore, _ m: KeniMessage) {
        store.demoSetStates(m.id, Dictionary(uniqueKeysWithValues: m.proposedIndexes.map { ($0, (state: "dismissed", note: String?.none)) }))
    }

    static func undo(_ store: KeniStore, _ id: String) async {
        guard let u = store.undo[id] else { return }
        store.demoSetStates(id, Dictionary(uniqueKeysWithValues: u.indexes.map { ($0, (state: "undone", note: String?.none)) }))
        AppState.shared.toast = ToastMessage(text: String(localized: "Undone"), icon: "rotate-ccw")
    }

    // MARK: fixtures

    private static func conversation(_ t: Double) -> [KeniMessage] {
        [
            message("m1", "user", "What's due for the launch this week?", t - 2 * 3_600_000),
            message("m2", "assistant", "Four launch tasks are due this week:\n\n- **TSK-12** Write the launch brief, today at 3 PM (you and Marco)\n- **TSK-20** Record the product tour, tomorrow (you and Amara)\n- **TSK-21** Draft September product notes, in 3 days\n- **TSK-26** Press kit screenshots, in 6 days\n\nThe brief is blocked by *Final pricing decision*, so it's the one to watch.", t - 2 * 3_600_000 + 8_000, credits: 0.7),
            message("m3", "user", "Move everything tagged launch to next Monday", t - 90_000),
            message("m4", "assistant", "I found three open tasks tagged **Launch**. Here's what I'd change. Nothing happens until you tap Apply.", t - 60_000, credits: 1.2,
                    changes: [
                        change("due", "Move TSK-12 “Write the launch brief” to Monday"),
                        change("due", "Move TSK-20 “Record the product tour” to Monday"),
                        change("due", "Move TSK-21 “Draft September product notes” to Monday", warn: "It's due sooner than Monday now, so this pushes it later."),
                        change("comment", "Comment on TSK-12: “Moved to Monday with the rest of the launch work.”", deps: [0]),
                    ],
                    dropped: ["TSK-8 Final pricing decision is done, so I left it alone."]),
        ]
    }

    private static func thread(_ id: String, _ title: String, _ at: Double) -> KeniThread {
        KeniThread(["id": .string(id), "title": .string(title), "createdAt": .number(at - 3_600_000), "updatedAt": .number(at)])!
    }

    private static func change(_ type: String, _ line: String, warn: String? = nil, deps: [Int] = []) -> JSONValue {
        var o: [String: JSONValue] = ["type": .string(type), "line": .string(line), "state": "proposed"]
        if let warn { o["warn"] = .string(warn) }
        if !deps.isEmpty { o["deps"] = .array(deps.map { .number(Double($0)) }) }
        return .object(o)
    }

    private static func message(_ id: String, _ role: String, _ text: String, _ at: Double, credits: Double? = nil, changes: [JSONValue] = [], dropped: [String] = []) -> KeniMessage {
        var o: [String: JSONValue] = ["id": .string(id), "role": .string(role), "text": .string(text), "createdAt": .number(at),
                                      "changes": .array(changes), "dropped": .array(dropped.map { .string($0) })]
        if let credits { o["credits"] = .number(credits) }
        return KeniMessage(.object(o))!
    }
}
#endif
