import Foundation
import TaskeniKit

/// Quick add's rules beyond the parser (the web's QuickAdd.jsx), with no views: which parsed
/// tokens the person kept (clicking a chip keeps its words as plain text), the lines of a
/// multi-line paste, and the tasks to create.
enum QuickAddModel {
    /// A token's identity while the text doesn't change ("12:date").
    static func key(_ t: QuickAddToken) -> String { "\(t.start):\(t.kind.rawValue)" }

    /// What gets created from one line: the title without the kept tokens' words, and the
    /// fields of those tokens only.
    struct Applied: Equatable {
        var title: String
        var assigneeIds: [String] = []
        var labelIds: [String] = []
        var priority: QuickAddPriority = .none
        var dueDate: String?
        var dueTime: String?
        var `repeat`: QuickAddRepeat?
    }

    static func apply(_ input: String, _ parsed: QuickAddResult, ignored: Set<String>) -> Applied {
        let keep = parsed.tokens.filter { !ignored.contains(key($0)) }.sorted { $0.start < $1.start }
        let ns = input as NSString
        var title = ""
        var at = 0
        for t in keep where t.start >= at && t.end <= ns.length {
            title += ns.substring(with: NSRange(location: at, length: t.start - at))
            at = t.end
        }
        if at < ns.length { title += ns.substring(from: at) }
        title = tidy(title)
        if title.isEmpty { title = input.trimmingCharacters(in: .whitespacesAndNewlines) }
        let has = { (k: QuickAddToken.Kind) in keep.contains { $0.kind == k } }
        return Applied(
            title: title,
            assigneeIds: keep.filter { $0.kind == .assignee }.map(\.value),
            labelIds: keep.filter { $0.kind == .label }.map(\.value),
            priority: has(.priority) ? parsed.priority : .none,
            dueDate: has(.date) || has(.repeat) || has(.time) ? parsed.dueDate : nil,
            dueTime: has(.time) ? parsed.dueTime : nil,
            repeat: has(.repeat) ? parsed.repeat : nil)
    }

    /// Collapses spaces and drops spaces before punctuation left where a token was.
    static func tidy(_ s: String) -> String {
        var out = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        out = out.replacingOccurrences(of: #"\s+([,.;:!?])"#, with: "$1", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// The lines of a paste, without list bullets ("- ", "* ", "• ", "1. ", "[ ] "), blank lines
    /// dropped. More than one line offers one task per line.
    static func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { line in
            String(line).replacingOccurrences(of: #"^\s*(?:[-*•]|\d+[.)]|\[[ xX]\])\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        .filter { !$0.isEmpty }
    }

    /// One task in the review list (one per line, or an action item Keni AI found).
    struct Draft: Identifiable, Equatable {
        let id = UUID()
        var on = true
        var title: String
        var assigneeIds: [String] = []
        var labelIds: [String] = []
        var priority = "none"
        var dueDate: String?
        var dueTime: String?

        init(title: String, assigneeIds: [String] = [], labelIds: [String] = [], priority: String = "none", dueDate: String? = nil, dueTime: String? = nil) {
            self.title = title
            self.assigneeIds = assigneeIds
            self.labelIds = labelIds
            self.priority = priority
            self.dueDate = dueDate
            self.dueTime = dueTime
        }

        init(line: String, context: QuickAddContext) {
            let p = QuickAdd.parse(line, context: context)
            self.init(title: p.title, assigneeIds: p.assigneeIds, labelIds: p.labelIds, priority: p.priority.rawValue,
                      dueDate: p.dueDate, dueTime: p.dueTime)
        }

        func task(board: String, list: String?) -> NewTask {
            NewTask(board: board, list: list, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                    assignees: assigneeIds.isEmpty ? nil : assigneeIds, dueDate: dueDate, dueTime: dueTime,
                    priority: priority == "none" ? nil : priority, labels: labelIds.isEmpty ? nil : labelIds)
        }
    }

    /// The first 50 lines as drafts.
    static func drafts(_ text: String, context: QuickAddContext) -> [Draft] {
        lines(text).prefix(50).map { Draft(line: $0, context: context) }
    }

    /// Keni AI's action items (`ai:parseNotes`) as drafts.
    static func drafts(fromNotes v: JSONValue) -> [Draft] {
        v["tasks"].array.compactMap { t in
            guard let title = t["title"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
            return Draft(title: title, assigneeIds: t["assigneeId"].string.map { [$0] } ?? [],
                         labelIds: t["labelIds"].array.compactMap(\.string), priority: t["priority"].string ?? "none",
                         dueDate: t["dueDate"].string)
        }
    }

    /// The POST body for one line with the kept tokens applied.
    static func task(_ a: Applied, board: String, list: String?, clientKey: String) -> NewTask {
        NewTask(board: board, list: list, title: a.title, assignees: a.assigneeIds.isEmpty ? nil : a.assigneeIds,
                dueDate: a.dueDate, dueTime: a.dueTime, priority: a.priority == .none ? nil : a.priority.rawValue,
                labels: a.labelIds.isEmpty ? nil : a.labelIds, clientKey: clientKey)
    }
}

/// Sends quick-add tasks. A plain line on the default list goes through `AppState.add` (which
/// queues it while offline); a line with a chosen list or chips kept as text, and the review
/// list's tasks, are sent as built (with `--demo-data`, pretends to).
@MainActor
enum QuickAddSender {
    enum Sent {
        case created(TaskSummary, note: String?)
        case queued
    }

    static func add(_ line: String, boardID: String, key: UUID) async throws -> Sent {
        #if DEBUG
        if AppState.shared.isDemo { return try await demo(QuickAdd.parse(line, context: QuickAddContext(today: AppState.shared.today)).title, boardID: boardID) }
        #endif
        switch try await AppState.shared.add(line, boardID: boardID, clientKey: key) {
        case .created(let outcome): return .created(outcome.task, note: outcome.note)
        case .queued: return .queued
        }
    }

    static func create(_ task: NewTask) async throws -> TaskSummary {
        #if DEBUG
        if AppState.shared.isDemo, case .created(let t, _) = try await demo(task.title, boardID: task.board) { return t }
        #endif
        guard !task.title.isEmpty else { throw APIError.badRequest(String(localized: "Give the task a title.")) }
        let api = try AppState.shared.session.requireAPI()
        return try await api.createTask(task)
    }

    /// Keni AI's action items from notes (`ai:parseNotes`).
    static func actionItems(_ text: String, boardID: String) async throws -> [QuickAddModel.Draft] {
        #if DEBUG
        if AppState.shared.isDemo {
            try await Task.sleep(for: .milliseconds(600))
            let today = AppState.shared.today
            return [
                QuickAddModel.Draft(title: "Send the venue the final head count", assigneeIds: ["u_priya"], priority: "high", dueDate: DueText.add(2, to: today)),
                QuickAddModel.Draft(title: "Draft the launch email", dueDate: DueText.add(4, to: today)),
                QuickAddModel.Draft(title: "Book the photographer"),
            ]
        }
        #endif
        guard let c = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { throw ConvexClient.Failure.signedOut }
        let v = try await c.action("ai:parseNotes", ["wsId": .string(wsId), "boardId": .string(boardID), "text": .string(String(text.prefix(12000)))])
        return QuickAddModel.drafts(fromNotes: v)
    }

    /// Whether the workspace's Keni AI is on (for "Find Action Items").
    static func keniOn() async -> Bool {
        #if DEBUG
        if AppState.shared.isDemo { return true }
        #endif
        guard let c = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { return false }
        let hour = (Date().timeIntervalSince1970 * 1000 / 3600e3).rounded(.down) * 3600e3
        guard let s = try? await c.query("ai:status", ["wsId": .string(wsId), "now": .number(hour)]) else { return false }
        return s["configured"].bool == true && s["enabled"].bool == true
    }

    #if DEBUG
    private static func demo(_ title: String, boardID: String) async throws -> Sent {
        try await Task.sleep(for: .milliseconds(300))
        let task = TaskSummary(id: UUID().uuidString, key: "TSK-99", title: title, board: AppState.shared.boards.first { $0.id == boardID }?.name ?? "", boardId: boardID)
        return .created(task, note: nil)
    }
    #endif
}
