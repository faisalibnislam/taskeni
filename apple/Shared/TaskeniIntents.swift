import AppIntents
import Foundation
import TaskeniKit

// App Intents for Shortcuts, Siri and Spotlight — compiled into both the macOS and iOS apps.
// They use the same Keychain token as the rest of the app (TaskeniSession) and stay
// platform-neutral: opening something in the UI is a `.taskeniOpenURL` notification each app handles.

// MARK: - Board entity

struct BoardEntity: AppEntity, Identifiable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Board"
    static let defaultQuery = BoardQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct BoardQuery: EntityStringQuery {
    private func load() async throws -> [BoardEntity] {
        try await TaskeniSession().requireAPI().boards().boards.map { BoardEntity(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [BoardEntity.ID]) async throws -> [BoardEntity] {
        try await load().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [BoardEntity] {
        try await load().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [BoardEntity] {
        try await load()
    }
}

// MARK: - Priority

enum TaskPriorityOption: String, AppEnum {
    case low, medium, high, urgent

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Priority"
    static let caseDisplayRepresentations: [TaskPriorityOption: DisplayRepresentation] = [
        .low: "Low", .medium: "Medium", .high: "High", .urgent: "Urgent",
    ]
}

private func openInApp(_ url: URL) async {
    await MainActor.run { NotificationCenter.default.post(name: .taskeniOpenURL, object: url) }
}

// MARK: - Add task

struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Task"
    static let description = IntentDescription(
        "Adds a task to Taskeni. Type a date, priority, label or person in the title, like “tomorrow !high #design @priya”.",
        categoryName: "Tasks")

    @Parameter(title: "Title", requestValueDialog: "What's the task?")
    var title: String

    @Parameter(title: "Board", description: "Leave empty to use the default board from Settings.")
    var board: BoardEntity?

    @Parameter(title: "Due Date")
    var dueDate: Date?

    @Parameter(title: "Priority")
    var priority: TaskPriorityOption?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$title) to \(\.$board)") {
            \.$dueDate
            \.$priority
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let session = TaskeniSession()
        let api = try session.requireAPI()
        var boardID = board?.id ?? session.prefs.defaultBoardID
        if boardID == nil { boardID = try await api.boards().boards.first?.id }
        guard let boardID else {
            throw APIError.badRequest("Pick a default board in Taskeni Settings first.")
        }
        let outcome = try await QuickAddService.create(
            title, boardID: boardID, api: api,
            dueDate: dueDate.map(Self.ymd),
            priority: priority.flatMap { QuickAddPriority(rawValue: $0.rawValue) })
        return .result(value: outcome.task.key, dialog: "Added \(outcome.task.key): \(outcome.task.title)")
    }

    static func ymd(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }
}

// MARK: - Due today

struct ShowTasksDueTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Tasks Due Today"
    static let description = IntentDescription("Lists your open Taskeni tasks that are due today or overdue.", categoryName: "Tasks")

    func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog {
        let response = try await TaskeniSession().requireAPI().myTasks(due: .today)
        let open = response.tasks.filter { !$0.done }
        let titles = open.map(\.title)
        let dialog: IntentDialog
        switch open.count {
        case 0: dialog = "Nothing due today."
        case 1: dialog = "1 task due today: \(titles[0])"
        default: dialog = "\(open.count) tasks due today: \(titles.prefix(5).joined(separator: "; "))"
        }
        return .result(value: titles, dialog: dialog)
    }
}

// MARK: - Open task

struct OpenTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Task"
    static let description = IntentDescription("Opens a task in Taskeni by its key, like TSK-42.", categoryName: "Tasks")
    static let openAppWhenRun = true

    @Parameter(title: "Task Key", requestValueDialog: "Which task? (like TSK-42)")
    var key: String

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$key)")
    }

    func perform() async throws -> some IntentResult {
        let session = TaskeniSession()
        let task = try await session.requireAPI().task(key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
        await openInApp(session.server.taskURL(boardId: task.boardId, taskId: task.id))
        return .result()
    }
}

// MARK: - Complete task

struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete Task"
    static let description = IntentDescription("Marks a Taskeni task done by its key, like TSK-42.", categoryName: "Tasks")

    @Parameter(title: "Task Key", requestValueDialog: "Which task? (like TSK-42)")
    var key: String

    static var parameterSummary: some ParameterSummary {
        Summary("Complete \(\.$key)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let task = try await TaskeniSession().requireAPI().setDone(key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), true)
        return .result(dialog: "Done: \(task.key) \(task.title)")
    }
}

// MARK: - Shortcuts / Spotlight / Siri

struct TaskeniShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "Add a task in \(.applicationName)",
                "New \(.applicationName) task",
                "Add a task to \(\.$board) in \(.applicationName)",
            ],
            shortTitle: "Add Task",
            systemImageName: "plus.circle")
        AppShortcut(
            intent: ShowTasksDueTodayIntent(),
            phrases: [
                "What's due today in \(.applicationName)",
                "Show my \(.applicationName) tasks due today",
            ],
            shortTitle: "Due Today",
            systemImageName: "calendar")
        AppShortcut(
            intent: OpenTaskIntent(),
            phrases: ["Open a task in \(.applicationName)"],
            shortTitle: "Open Task",
            systemImageName: "arrow.up.forward.app")
        AppShortcut(
            intent: CompleteTaskIntent(),
            phrases: ["Complete a task in \(.applicationName)", "Mark a \(.applicationName) task done"],
            shortTitle: "Complete Task",
            systemImageName: "checkmark.circle")
    }

    static let shortcutTileColor: ShortcutTileColor = .yellow
}
