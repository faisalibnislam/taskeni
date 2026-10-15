import Network
import Observation
import SwiftUI
import TaskeniKit
import UserNotifications
import WidgetKit

/// App-wide state for the iOS app: account link, Today list, quick-add queue, routing.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    enum Tab: Hashable { case boards, today, quickAdd, settings }

    @ObservationIgnored let session = TaskeniSession()
    @ObservationIgnored let queue = OfflineQueue()
    @ObservationIgnored private let monitor = NWPathMonitor()
    var prefs: Preferences { session.prefs }

    // Routing
    var tab: Tab = .boards
    var showQuickAddSheet = false
    /// A web app URL the Boards tab should load next.
    var pendingWebURL: URL?

    // Account
    private(set) var server: ServerConfig
    private(set) var isLinked = false
    private(set) var linkInfo: LinkInfo?
    /// Bumped when the server or link changes so the web view reloads its user scripts.
    private(set) var webRevision = 0

    // Data
    private(set) var boards: [Board] = []
    private(set) var dueToday: [TaskSummary] = []
    private(set) var todayDate: String = QuickAdd.today()
    private(set) var dueError: String?
    private(set) var isLoadingDue = false
    private(set) var pending: [PendingTask] = []
    private(set) var isOnline = true

    var defaultBoardID: String? {
        didSet {
            prefs.defaultBoardID = defaultBoardID
            if let name = boards.first(where: { $0.id == defaultBoardID })?.name { prefs.defaultBoardName = name }
        }
    }

    private init() {
        let s = TaskeniSession()
        server = s.server
        defaultBoardID = s.prefs.defaultBoardID
        refreshLinkState()
        monitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            Task { @MainActor in AppState.shared.setOnline(online) }
        }
        monitor.start(queue: DispatchQueue(label: "app.taskeni.network"))
        #if DEBUG
        loadDemoDataIfRequested()
        if isDemo { return }
        #endif
        Task { pending = await queue.all() }
    }

    #if DEBUG
    /// Debug builds only: `--demo-data [--tab today|quickadd]` fills the native screens with sample
    /// tasks (no network) for README screenshots.
    private var isDemo = false
    /// Prefilled quick-add text in demo mode (no keyboard, so the chips and queue are visible).
    var demoQuickAddText: String?
    private func loadDemoDataIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--demo-data") else { return }
        isDemo = true
        let today = QuickAdd.today()
        let yesterday = QuickAdd.today(now: Date().addingTimeInterval(-86_400))
        isLinked = true
        linkInfo = LinkInfo(apiBase: server.apiURL, workspaceId: "ws_demo", workspaceName: "Airly Studio", userName: "Priya Shah")
        boards = [Board(id: "b1", name: "Marketing"), Board(id: "b2", name: "Website"), Board(id: "b3", name: "Operations")]
        defaultBoardID = "b1"
        todayDate = today
        dueToday = [
            TaskSummary(id: "t1", key: "TSK-9", title: "Send October invoices", board: "Operations", boardId: "b3", priority: "high", dueDate: yesterday),
            TaskSummary(id: "t2", key: "TSK-12", title: "Write launch brief", board: "Marketing", boardId: "b1", priority: "urgent", dueDate: today, dueTime: "15:00"),
            TaskSummary(id: "t3", key: "TSK-15", title: "Review pricing page copy", board: "Website", boardId: "b2", dueDate: today),
            TaskSummary(id: "t4", key: "TSK-18", title: "Book venue for team offsite", board: "Operations", boardId: "b3", dueDate: today, done: true),
        ]
        demoQuickAddText = "Write brief tomorrow 3pm !high #design @priya"
        pending = [PendingTask(line: "Call the printer tomorrow !high", boardID: "b1", boardName: "Marketing", parsedOn: today)]
        if let i = args.firstIndex(of: "--tab"), i + 1 < args.count {
            switch args[i + 1] {
            case "today": tab = .today
            case "quickadd": tab = .quickAdd
            case "settings": tab = .settings
            default: break
            }
        }
    }
    #endif

    // MARK: account

    func refreshLinkState() {
        server = session.server
        isLinked = session.isLinked
        linkInfo = session.linkInfo
    }

    func reloadServer() {
        refreshLinkState()
        boards = []
        dueToday = []
        webRevision += 1
        Task { await refreshAll() }
    }

    func link(_ m: BridgeMessage.Link, from pageURL: URL?) {
        let previous = linkInfo?.workspaceId
        do {
            try session.link(m, from: pageURL)
        } catch {
            return
        }
        refreshLinkState()
        if previous != m.workspaceId { defaultBoardID = nil }
        webRevision += 1
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            await refreshAll()
            await PushRegistrar.shared.registerIfPossible()
            await flushQueue()
        }
    }

    func unlink(revoke: Bool) async {
        if revoke { await session.revokeAndUnlink() } else { session.unlinkLocally() }
        refreshLinkState()
        boards = []
        dueToday = []
        webRevision += 1
        SharedStore.clearSnapshot()
        WidgetCenter.shared.reloadAllTimelines()
        await TimerActivityController.shared.endAll()
        try? await UNUserNotificationCenter.current().setBadgeCount(0)
    }

    func saveManualToken(_ raw: String) throws {
        try session.saveManualToken(raw)
        refreshLinkState()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await refreshAll() }
    }

    // MARK: data

    func refreshAll() async {
        #if DEBUG
        if isDemo { return }
        #endif
        async let b: Void = refreshBoards()
        async let d: Void = refreshDueToday()
        _ = await (b, d)
    }

    func refreshBoards() async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard let api = session.api() else { return }
        do {
            let r = try await api.boards()
            boards = r.boards
            if defaultBoardID == nil || !r.boards.contains(where: { $0.id == defaultBoardID }) {
                defaultBoardID = r.boards.first?.id
            }
        } catch {
            // Keep the last list; Today shows connectivity errors.
        }
    }

    func refreshDueToday() async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard let api = session.api() else { dueToday = []; dueError = nil; return }
        isLoadingDue = true
        defer { isLoadingDue = false }
        do {
            let r = try await api.myTasks(due: .today)
            dueToday = r.tasks
            todayDate = r.today ?? QuickAdd.today()
            dueError = nil
            SharedStore.saveSnapshot(WidgetSnapshot(today: todayDate, tasks: r.tasks, appURL: server.appURL))
            WidgetCenter.shared.reloadTimelines(ofKind: "DueToday")
        } catch {
            dueError = error.localizedDescription
        }
    }

    func setDone(_ task: TaskSummary, _ done: Bool = true) async {
        guard let i = dueToday.firstIndex(where: { $0.id == task.id }) else { return }
        dueToday[i].done = done
        do {
            let updated = try await session.requireAPI().setDone(task.key, done)
            if let j = dueToday.firstIndex(where: { $0.id == task.id }) { dueToday[j] = updated }
            SharedStore.saveSnapshot(WidgetSnapshot(today: todayDate, tasks: dueToday, appURL: server.appURL))
            WidgetCenter.shared.reloadTimelines(ofKind: "DueToday")
        } catch {
            if let j = dueToday.firstIndex(where: { $0.id == task.id }) { dueToday[j].done = !done }
            dueError = error.localizedDescription
        }
    }

    // MARK: quick add + offline queue

    enum AddResult {
        case created(QuickAddService.Outcome)
        case queued
    }

    func add(_ line: String, boardID: String) async throws -> AddResult {
        let api = try session.requireAPI()
        do {
            let outcome = try await QuickAddService.create(line, boardID: boardID, api: api)
            Task { await refreshDueToday() }
            return .created(outcome)
        } catch let error as APIError where error.isConnectivity {
            await queue.enqueue(line, boardID: boardID, boardName: boards.first { $0.id == boardID }?.name)
            pending = await queue.all()
            return .queued
        }
    }

    func flushQueue() async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard let api = session.api() else { return }
        pending = await queue.all()
        guard pending.contains(where: { $0.failure == nil }) else { return }
        let result = await queue.flush(using: api)
        pending = await queue.all()
        if !result.created.isEmpty { await refreshDueToday() }
    }

    func removePending(_ id: UUID) async {
        await queue.remove(id)
        pending = await queue.all()
    }

    func retryPending(_ id: UUID) async {
        await queue.retry(id)
        await flushQueue()
    }

    private func setOnline(_ online: Bool) {
        let cameOnline = online && !isOnline
        isOnline = online
        if cameOnline { Task { await flushQueue() } }
    }

    // MARK: routing

    func open(_ url: URL) {
        if url.scheme == DeepLink.scheme, let link = DeepLink(url: url) {
            switch link {
            case .quickAdd:
                showQuickAddSheet = true
            case .openPath(let path):
                openWeb(server.appURL(path: path))
            case .openTask(let key):
                Task {
                    if let task = try? await session.requireAPI().task(key) {
                        openWeb(server.taskURL(boardId: task.boardId, taskId: task.id))
                    }
                }
            case .addTask(let title, _):
                showQuickAddSheet = true
                _ = title
            }
            return
        }
        openWeb(url)
    }

    func openWeb(_ url: URL) {
        pendingWebURL = url
        tab = .boards
        showQuickAddSheet = false
    }

    func webURL(for task: TaskSummary) -> URL {
        server.taskURL(boardId: task.boardId, taskId: task.id)
    }
}
