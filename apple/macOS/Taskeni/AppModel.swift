import AppKit
import Observation
import TaskeniKit

/// App-wide state shared by the menu bar popover, Settings, App Intents and the main window.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    @ObservationIgnored let session = TaskeniSession()
    var prefs: Preferences { session.prefs }

    private(set) var server: ServerConfig
    private(set) var hasToken = false
    private(set) var tokenHint: String?
    private(set) var linkInfo: LinkInfo?

    private(set) var boards: [Board] = []
    private(set) var workspaceName: String?
    private(set) var boardsError: String?
    private(set) var isLoadingBoards = false

    private(set) var dueToday: [TaskSummary] = []
    private(set) var dueError: String?
    private(set) var isLoadingDue = false
    private(set) var dueLoadedAt: Date?

    /// Your running time-tracking timer, if any (shown in the menu bar), from `TimerStore`.
    var timer: TimerInfo? {
        TimerStore.shared.running.map { TimerInfo(taskKey: $0.key, taskTitle: $0.title, boardName: $0.board, startedAt: $0.startedAt) }
    }
    /// Unread notifications (Dock badge).
    var badgeCount = 0 {
        didSet { NSApp.dockTile.badgeLabel = badgeCount > 0 ? String(badgeCount) : nil }
    }

    var defaultBoardID: String? {
        didSet {
            prefs.defaultBoardID = defaultBoardID
            prefs.defaultBoardName = boards.first { $0.id == defaultBoardID }?.name ?? prefs.defaultBoardName
        }
    }

    /// Bumped when the server changes so the main window reloads.
    private(set) var serverRevision = 0

    private init() {
        let s = TaskeniSession()
        server = s.server
        defaultBoardID = s.prefs.defaultBoardID
        refreshTokenState()
    }

    // MARK: server & token

    func api() -> TaskeniAPI? { session.api() }

    func requireAPI() throws -> TaskeniAPI { try session.requireAPI() }

    func reloadServer() {
        let next = session.server
        guard next != server else { return }
        server = next
        serverRevision += 1
        boards = []
        dueToday = []
        refreshTokenState()
    }

    func refreshTokenState() {
        server = session.server
        let t = session.token
        hasToken = t != nil
        tokenHint = t.map(TokenFormat.redacted)
        linkInfo = session.linkInfo
    }

    /// `{ type: "link" }` from the web app.
    func link(_ message: BridgeMessage.Link, from pageURL: URL?) {
        do {
            let previousWorkspace = linkInfo?.workspaceId
            try session.link(message, from: pageURL)
            refreshTokenState()
            if previousWorkspace != message.workspaceId { defaultBoardID = nil }
            NotificationCenter.default.post(name: .taskeniLinkChanged, object: nil)
            Task {
                await refreshAll()
                await PushRegistrar.shared.registerIfPossible()
            }
        } catch {
            // Wrong origin or Keychain failure: keep the current link.
        }
    }

    /// `{ type: "unlinked" }` from the web app (signed out), or Unlink in Settings.
    func unlink(revoke: Bool) async {
        if revoke { await session.revokeAndUnlink() } else { session.unlinkLocally() }
        refreshTokenState()
        boards = []
        dueToday = []
        badgeCount = 0
        NotificationCenter.default.post(name: .taskeniLinkChanged, object: nil)
    }

    /// Hidden fallback: paste a token in Settings.
    func saveToken(_ raw: String) throws {
        try session.saveManualToken(raw)
        refreshTokenState()
        Task { await refreshAll() }
    }

    // MARK: loading

    func refreshAll() async {
        async let b: Void = refreshBoards()
        async let d: Void = refreshDueToday()
        async let t: Void = TimerStore.shared.refresh()
        _ = await (b, d, t)
    }

    func refreshBoards() async {
        guard let api = api() else { boardsError = APIError.missingToken.localizedDescription; return }
        isLoadingBoards = true
        defer { isLoadingBoards = false }
        do {
            let r = try await api.boards()
            boards = r.boards
            workspaceName = r.workspace.name
            boardsError = nil
            if defaultBoardID == nil || !r.boards.contains(where: { $0.id == defaultBoardID }) {
                defaultBoardID = r.boards.first?.id
            } else {
                prefs.defaultBoardName = r.boards.first { $0.id == defaultBoardID }?.name
            }
        } catch {
            boardsError = error.localizedDescription
        }
    }

    func refreshDueToday() async {
        guard let api = api() else { dueError = APIError.missingToken.localizedDescription; dueToday = []; return }
        isLoadingDue = true
        defer { isLoadingDue = false }
        do {
            applyDueToday(try await api.myTasks(due: .today))
        } catch {
            dueError = error.localizedDescription
        }
    }

    func applyDueToday(_ r: TasksResponse) {
        dueToday = r.tasks
        dueError = nil
        dueLoadedAt = Date()
    }

    func setDone(_ task: TaskSummary, _ done: Bool) async {
        guard let i = dueToday.firstIndex(where: { $0.id == task.id }) else { return }
        dueToday[i].done = done // optimistic
        do {
            let updated = try await requireAPI().setDone(task.key, done)
            if let j = dueToday.firstIndex(where: { $0.id == task.id }) { dueToday[j] = updated }
            dueError = nil
        } catch {
            if let j = dueToday.firstIndex(where: { $0.id == task.id }) { dueToday[j].done = !done }
            dueError = error.localizedDescription
        }
    }

    // MARK: creating

    func createQuickTask(_ text: String, boardID: String) async throws -> QuickAddService.Outcome {
        let api = try requireAPI()
        return try await QuickAddService.create(text, boardID: boardID, api: api)
    }

    /// Creates a task on the default board (share extension hand-off).
    func createTask(title: String, description: String?) async throws -> TaskSummary {
        let api = try requireAPI()
        var board = defaultBoardID
        if board == nil { board = try await api.boards().boards.first?.id }
        guard let board else {
            throw APIError.badRequest("Pick a default board in Settings first.")
        }
        return try await api.createTask(NewTask(board: board, title: title, description: description))
    }

    func webURL(for task: TaskSummary) -> URL {
        server.taskURL(boardId: task.boardId, taskId: task.id)
    }
}
