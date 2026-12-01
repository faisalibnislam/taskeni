import AppKit
import Observation
import TaskeniKit

/// App-wide state shared by the menu bar popover, Settings, App Intents and the main window.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    @ObservationIgnored let session: TaskeniSession
    @ObservationIgnored private let apiOverride: TaskeniAPI?
    @ObservationIgnored private var credential: String?
    private(set) var sessionRevision = 0
    private var boardsRequest = 0
    private var tasksRequest = 0
    private var inboxRequest = 0
    private var editRevision = 0
    private var pendingEdits: Set<String> = []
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
        didSet { NSApp?.dockTile.badgeLabel = badgeCount > 0 ? String(badgeCount) : nil }
    }

    var defaultBoardID: String? {
        didSet {
            prefs.defaultBoardID = defaultBoardID
            prefs.defaultBoardName = defaultBoardID == nil ? nil : (boards.first { $0.id == defaultBoardID }?.name ?? prefs.defaultBoardName)
        }
    }

    /// Bumped when the server changes so the main window reloads.
    private(set) var serverRevision = 0

    init(session: TaskeniSession = TaskeniSession(), api: TaskeniAPI? = nil) {
        self.session = session
        self.apiOverride = api
        server = session.server
        defaultBoardID = session.prefs.defaultBoardID
        credential = session.token
        refreshTokenState()
    }

    // MARK: server & token

    func api() -> TaskeniAPI? { apiOverride ?? session.api() }

    func requireAPI() throws -> TaskeniAPI { guard let api = api() else { throw APIError.missingToken }; return api }

    func reloadServer() {
        let next = session.server
        guard next != server else { return }
        serverRevision += 1
        refreshTokenState()
    }

    func refreshTokenState() {
        let next = session.server
        let t = session.token
        if next != server || t != credential {
            resetSessionData()
            credential = t
        }
        server = next
        hasToken = t != nil
        tokenHint = t.map(TokenFormat.redacted)
        linkInfo = session.linkInfo
        CrashReporter.setWorkspace(linkInfo?.workspaceId)
    }

    /// `{ type: "link" }` from the web app.
    func link(_ message: BridgeMessage.Link, from pageURL: URL?) {
        do {
            let previousWorkspace = linkInfo?.workspaceId
            let keptBoard = defaultBoardID
            try session.link(message, from: pageURL)
            // A new token resets account data (and the default board) in refreshTokenState.
            // "Link again" to the same workspace keeps the chosen board; refreshBoards
            // replaces it if this account can't see it.
            refreshTokenState()
            defaultBoardID = previousWorkspace == message.workspaceId ? keptBoard : nil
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
        if revoke {
            guard await session.revokeAndUnlink() else { return }
        } else { session.unlinkLocally() }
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

    /// Invalidate responses and optimistic state from the previous account or server.
    func resetSessionData() {
        sessionRevision += 1
        pendingEdits = []
        editRevision += 1
        boards = []
        clearLists()
        workspaceName = nil
        boardsError = nil; dueError = nil; inboxError = nil
        isLoadingBoards = false; isLoadingDue = false; isLoadingInbox = false
        defaultBoardID = nil
        prefs.defaultBoardName = nil
        timer = nil
        badgeCount = 0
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
        let session = sessionRevision
        boardsRequest += 1
        let request = boardsRequest
        isLoadingBoards = true
        defer { if session == sessionRevision && request == boardsRequest { isLoadingBoards = false } }
        do {
            let r = try await api.boards()
            guard session == sessionRevision, request == boardsRequest else { return }
            boards = r.boards
            workspaceName = r.workspace.name
            boardsError = nil
            if defaultBoardID == nil || !r.boards.contains(where: { $0.id == defaultBoardID }) {
                defaultBoardID = r.boards.first?.id
            } else {
                prefs.defaultBoardName = r.boards.first { $0.id == defaultBoardID }?.name
            }
        } catch {
            guard session == sessionRevision, request == boardsRequest else { return }
            boardsError = error.localizedDescription
        }
    }

    /// Overdue, today and the next 7 days.
    func refreshTasks() async {
        guard pendingEdits.isEmpty else { return }
        guard let api = api() else { dueError = APIError.missingToken.localizedDescription; clearLists(); return }
        let session = sessionRevision
        tasksRequest += 1
        let request = tasksRequest
        let edits = editRevision
        isLoadingDue = true
        defer { if session == sessionRevision && request == tasksRequest { isLoadingDue = false } }
        do {
            let h = try await api.home()
            guard session == sessionRevision, request == tasksRequest, edits == editRevision, pendingEdits.isEmpty else { return }
            todayISO = h.today
            overdue = h.overdue
            today = h.dueToday
            upcoming = h.upcoming
            doneToday = h.counts.doneToday
            workspaceName = h.workspace.name
            dueError = nil
            dueLoadedAt = Date()
        } catch {
            guard session == sessionRevision, request == tasksRequest else { return }
            dueError = error.localizedDescription
        }
    }

    func refreshInbox() async {
        guard let api = api() else { inbox = []; return }
        let session = sessionRevision
        inboxRequest += 1
        let request = inboxRequest
        isLoadingInbox = true
        defer { if session == sessionRevision && request == inboxRequest { isLoadingInbox = false } }
        do {
            // One page of 40 (the server reads about that many rows; the one-shot list read 600).
            let r = try await api.notifications(pageSize: 40, before: nil)
            guard session == sessionRevision, request == inboxRequest else { return }
            inbox = r.items.filter { !$0.isArchived }
            inboxError = nil
            inboxLoadedAt = Date()
        } catch {
            guard session == sessionRevision, request == inboxRequest else { return }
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
        let current = (overdue + today + upcoming).first { $0.id == task.id } ?? task
        guard !pendingEdits.contains(task.id), current.done != done else { return }
        let session = sessionRevision
        let api: TaskeniAPI
        do { api = try requireAPI() } catch { dueError = error.localizedDescription; return }
        pendingEdits.insert(task.id)
        editRevision += 1
        defer {
            if session == sessionRevision { pendingEdits.remove(task.id); editRevision += 1 }
        }
        update(task.id) { $0.done = done } // optimistic
        doneToday = max(0, doneToday + (done ? 1 : -1))
        do {
            let updated = try await api.setDone(task.key, done)
            guard session == sessionRevision else { return }
            update(task.id) { $0 = updated }
            dueError = nil
        } catch {
            guard session == sessionRevision else { return }
            update(task.id) { $0.done = !done }
            doneToday = max(0, doneToday + (done ? -1 : 1))
            dueError = error.localizedDescription
        }
    }

    /// Moves the due date (nil removes it), then reloads the lists so the task lands in its place.
    func reschedule(_ task: TaskSummary, to day: String?) async {
        guard !pendingEdits.contains(task.id) else { return }
        let session = sessionRevision
        pendingEdits.insert(task.id)
        editRevision += 1
        defer { if session == sessionRevision { pendingEdits.remove(task.id); editRevision += 1 } }
        var edit = TaskEdit()
        edit.dueDate = day.map { .set($0) } ?? .clear
        do {
            _ = try await requireAPI().editTask(task.key, edit)
            guard session == sessionRevision else { return }
            dueError = nil
        } catch {
            guard session == sessionRevision else { return }
            dueError = error.localizedDescription
            return
        }
        pendingEdits.remove(task.id)
        await refreshTasks()
    }

    /// Marks a notification read (optimistically) and returns where it leads.
    func openNotification(_ n: NotificationItem) -> URL {
        if !n.read, let i = inbox.firstIndex(where: { $0.id == n.id }) {
            inbox[i].read = true
            let session = sessionRevision
            let api = api()
            Task {
                do {
                    guard let api else { throw APIError.missingToken }
                    try await api.markRead(ids: [n.id])
                } catch {
                    guard session == sessionRevision else { return }
                    inbox.firstIndex(where: { $0.id == n.id }).map { inbox[$0].read = false }
                }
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
