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

    /// My open tasks by due date, from GET /home: overdue, today, the next 7 days. Tasks ticked
    /// off in the menu bar stay (struck through) until the next load.
    private(set) var overdue: [TaskSummary] = []
    private(set) var today: [TaskSummary] = []
    private(set) var upcoming: [TaskSummary] = []
    private(set) var doneToday = 0
    /// The server's "today" (yyyy-MM-dd) for the lists above.
    private(set) var todayISO = QuickAdd.today()
    private(set) var dueError: String?
    private(set) var isLoadingDue = false
    private(set) var dueLoadedAt: Date?

    /// Overdue and due today (Dock menu, daily summary).
    var dueToday: [TaskSummary] { overdue + today }

    /// Recent notifications (not archived), newest first.
    private(set) var inbox: [NotificationItem] = []
    private(set) var inboxError: String?
    private(set) var isLoadingInbox = false
    private(set) var inboxLoadedAt: Date?

    /// The web app's running time-tracking timer, if any (shown in the menu bar).
    var timer: TimerInfo?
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
        clearLists()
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
        clearLists()
        timer = nil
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
        async let t: Void = refreshTasks()
        async let i: Void = refreshInbox()
        _ = await (b, t, i)
    }

    private func clearLists() {
        overdue = []
        today = []
        upcoming = []
        doneToday = 0
        dueLoadedAt = nil
        inbox = []
        inboxLoadedAt = nil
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

    /// Overdue, today and the next 7 days.
    func refreshTasks() async {
        guard let api = api() else { dueError = APIError.missingToken.localizedDescription; clearLists(); return }
        isLoadingDue = true
        defer { isLoadingDue = false }
        do {
            let h = try await api.home()
            todayISO = h.today
            overdue = h.overdue
            today = h.dueToday
            upcoming = h.upcoming
            doneToday = h.counts.doneToday
            workspaceName = h.workspace.name
            dueError = nil
            dueLoadedAt = Date()
        } catch {
            dueError = error.localizedDescription
        }
    }

    /// GET /tasks?due=today (the daily summary): overdue and due today, without the next 7 days.
    func applyDueToday(_ r: TasksResponse) {
        let day = r.today ?? QuickAdd.today()
        todayISO = day
        overdue = r.tasks.filter { ($0.dueDate ?? day) < day }
        today = r.tasks.filter { ($0.dueDate ?? day) >= day }
        dueError = nil
        dueLoadedAt = Date()
    }

    func refreshInbox() async {
        guard let api = api() else { inbox = []; return }
        isLoadingInbox = true
        defer { isLoadingInbox = false }
        do {
            let r = try await api.notifications(limit: 40)
            inbox = r.items.filter { !$0.isArchived }
            inboxError = nil
            inboxLoadedAt = Date()
        } catch {
            inboxError = error.localizedDescription
        }
    }

    // MARK: editing

    /// Calls `change` on the task wherever it is listed.
    private func update(_ id: String, _ change: (inout TaskSummary) -> Void) {
        if let i = overdue.firstIndex(where: { $0.id == id }) { change(&overdue[i]) }
        if let i = today.firstIndex(where: { $0.id == id }) { change(&today[i]) }
        if let i = upcoming.firstIndex(where: { $0.id == id }) { change(&upcoming[i]) }
    }

    func setDone(_ task: TaskSummary, _ done: Bool) async {
        update(task.id) { $0.done = done } // optimistic
        doneToday = max(0, doneToday + (done ? 1 : -1))
        do {
            let updated = try await requireAPI().setDone(task.key, done)
            update(task.id) { $0 = updated }
            dueError = nil
        } catch {
            update(task.id) { $0.done = !done }
            doneToday = max(0, doneToday + (done ? -1 : 1))
            dueError = error.localizedDescription
        }
    }

    /// Moves the due date (nil removes it), then reloads the lists so the task lands in its place.
    func reschedule(_ task: TaskSummary, to day: String?) async {
        var edit = TaskEdit()
        edit.dueDate = day.map { .set($0) } ?? .clear
        do {
            _ = try await requireAPI().editTask(task.key, edit)
            dueError = nil
        } catch {
            dueError = error.localizedDescription
            return
        }
        await refreshTasks()
    }

    /// Marks a notification read (optimistically) and returns where it leads.
    func openNotification(_ n: NotificationItem) -> URL {
        if !n.read, let i = inbox.firstIndex(where: { $0.id == n.id }) {
            inbox[i].read = true
            Task {
                do { try await requireAPI().markRead(ids: [n.id]) } catch { inbox.firstIndex(where: { $0.id == n.id }).map { inbox[$0].read = false } }
            }
        }
        if let t = n.task { return server.taskURL(boardId: t.boardId, taskId: t.id) }
        return server.appURL(path: "/inbox")
    }

    // MARK: creating

    func createQuickTask(_ text: String, boardID: String, clientKey: String = UUID().uuidString) async throws -> QuickAddService.Outcome {
        let api = try requireAPI()
        return try await QuickAddService.create(text, boardID: boardID, api: api, clientKey: clientKey)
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
