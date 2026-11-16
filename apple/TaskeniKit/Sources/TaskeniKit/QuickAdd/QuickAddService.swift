import Foundation

/// Creates tasks from quick-add lines — shared by the menu bar, the iOS sheet, App Intents and the
/// offline queue.
public enum QuickAddService {
    public struct Outcome: Sendable, Equatable {
        public var task: TaskSummary
        public var note: String?
    }

    /// The POST body for `line`. `strict` leaves @people / #labels in the title (used after the
    /// server rejected one of them).
    public static func draft(_ line: String, boardID: String, today: String, strict: Bool = false,
                             description: String? = nil, dueDate: String? = nil, priority: QuickAddPriority? = nil,
                             clientKey: String? = nil) -> (NewTask, QuickAddResult) {
        let ctx = strict ? QuickAddContext(today: today, members: [], labels: []) : QuickAddContext(today: today)
        var parsed = QuickAdd.parse(line, context: ctx)
        if let dueDate { parsed.dueDate = dueDate }
        if let priority { parsed.priority = priority }
        var body = NewTask(parsed: parsed, board: boardID, description: description)
        body.clientKey = clientKey
        return (body, parsed)
    }

    /// Creates the task. If an @person or #label doesn't resolve on the server, retries once with
    /// those words left in the title. Pass the same `clientKey` when sending the same task again
    /// (after a timeout, from the offline queue) so the server never makes it twice.
    public static func create(_ line: String, boardID: String, api: TaskeniAPI, today: String = QuickAdd.today(),
                              description: String? = nil, dueDate: String? = nil, priority: QuickAddPriority? = nil,
                              clientKey: String = UUID().uuidString) async throws -> Outcome {
        let (body, parsed) = draft(line, boardID: boardID, today: today, description: description, dueDate: dueDate, priority: priority, clientKey: clientKey)
        guard !body.title.isEmpty else { throw APIError.badRequest("Give the task a title.") }
        do {
            let task = try await api.createTask(body)
            return Outcome(task: task, note: parsed.repeat != nil ? "Repeat rules can't be set from quick add — set the repeat in Taskeni." : nil)
        } catch let error as APIError where error.isUnresolvedReference {
            let (strict, _) = draft(line, boardID: boardID, today: today, strict: true, description: description, dueDate: dueDate, priority: priority, clientKey: clientKey)
            let task = try await api.createTask(strict)
            return Outcome(task: task, note: "\(error.localizedDescription) Left it in the title.")
        }
    }
}
