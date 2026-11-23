import Network
import Observation
import SwiftUI
import TaskeniKit
import UserNotifications
import WebKit
import WidgetKit

/// Where the app is: a top-level section, plus the task or board stacked on it.
enum AppSection: Hashable {
    case home, myTasks, boards, inbox, search, settings, reports, analytics, members, team, activity
    case board(String)
}

enum Route: Hashable {
    case task(String) // key or id
    case board(String)
    case myTasks
    case person(String) // a Team 1:1 page
    /// A workspace page (Settings, Team, Activity, Reports, Members, Team analytics) pushed inside
    /// the current tab on iPhone; iPad shows them as sidebar tabs.
    case section(AppSection)
}

/// App-wide state for the iOS/iPadOS app: account link, cached data, edits, routing.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    /// Debug sample data (`--demo-data`) gets a session with no token: the app's network paths then
    /// find nothing to call, instead of using (or signing out) the real account in the Keychain.
    @ObservationIgnored let session: TaskeniSession = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--demo-data") { return TaskeniSession(tokens: .detached) }
        #endif
        return TaskeniSession()
    }()
    @ObservationIgnored let queue = OfflineQueue()
    @ObservationIgnored private let monitor = NWPathMonitor()
    var prefs: Preferences { session.prefs }

    // MARK: routing
    /// Where the front window is (iPhone/iPad have one; each Mac window has its own, and the one in
    /// front is set here). Links, notifications and shortcuts go to it.
    var router = Router()
    var section: AppSection { get { router.section } set { router.section = newValue } }
    var homePath: [Route] { get { router.homePath } set { router.homePath = newValue } }
    var boardsPath: [Route] { get { router.boardsPath } set { router.boardsPath = newValue } }
    var inboxPath: [Route] { get { router.inboxPath } set { router.inboxPath = newValue } }
    var searchPath: [Route] { get { router.searchPath } set { router.searchPath = newValue } }
    var teamPath: [Route] { get { router.teamPath } set { router.teamPath = newValue } }
    var showQuickAdd: Bool { get { router.showQuickAdd } set { router.showQuickAdd = newValue } }
    var quickAddDraft: String? { get { router.quickAddDraft } set { router.quickAddDraft = newValue } }
    var quickAddBoardID: String? { get { router.quickAddBoardID } set { router.quickAddBoardID = newValue } }
    var showSettings: Bool { get { router.showSettings } set { router.showSettings = newValue } }
    var showAssistant: Bool { get { router.showAssistant } set { router.showAssistant = newValue } }
    var wide: Bool { get { router.wide } set { router.wide = newValue } }
    var toast: ToastMessage?

    // MARK: account
    private(set) var server: ServerConfig
    private(set) var isLinked = false
    private(set) var linkInfo: LinkInfo?
    /// Bumped when the server or link changes so web views reload their user scripts.
    private(set) var webRevision = 0
    @ObservationIgnored private(set) var dataRevision = 0

    // MARK: data
    private(set) var home: HomeData? { didSet { syncDerived(); rebuildLooks() } }
    private(set) var homeError: String?
    private(set) var isLoadingHome = false
    private(set) var boards: [Board] = []
    var failedBoardAdds: [String: [BoardStore.FailedAdd]] = [:]

    func keepFailedAdds(_ drafts: [BoardStore.FailedAdd], board: String) {
        failedBoardAdds[board] = drafts
        saveCache()
    }
    var inbox: NotificationsResponse? {
        didSet {
            inboxRevision &+= 1
            syncDerived()
            syncHomeInbox()
        }
    }
    /// Bumped on every change to `inbox` (rows, flags, a page added): the Inbox derives its cards and
    /// counts once per revision instead of on every render.
    private(set) var inboxRevision = 0
    private(set) var inboxError: String?
    /// The Inbox comes in pages (newest first): the first on load and refresh, the next as the list
    /// nears its end (`loadMoreInbox`). `inbox.next` is the cursor; nil when everything is loaded.
    private(set) var isLoadingMoreInbox = false
    private(set) var inboxMoreError: String?
    static let inboxPageSize = 60
    /// The ids already in `inbox`, so a page is deduped without rebuilding the set each time.
    @ObservationIgnored private var inboxSeen: Set<String> = []
    /// Each row's lowercased search text (task, key, board, person, line, comment), made the first
    /// time a search reaches it. None of it changes with read, archive or bookmark.
    @ObservationIgnored private var inboxHay: [String: String] = [:]
    /// The page being loaded. It isn't the caller's task, so the footer scrolling away doesn't throw
    /// away a page the server already read; a second caller waits for it.
    @ObservationIgnored private var inboxMoreTask: Task<Void, Never>?
    /// Opened boards' details, the 8 most recently used (each holds its lists, labels and people).
    private(set) var boardDetails: [String: BoardDetail] = [:] { didSet { rebuildLooks() } }
    @ObservationIgnored private var boardDetailOrder: [String] = []
    static let boardDetailLimit = 8
    /// Each task as last opened, while the app is open: a task opens on it at once, then refreshes.
    /// Keeps the 40 most recently added (each holds comments and activity).
    @ObservationIgnored var taskDetailCache: [String: TaskDetail] = [:] {
        didSet {
            taskDetailOrder.removeAll { taskDetailCache[$0] == nil }
            for key in taskDetailCache.keys where !taskDetailOrder.contains(key) { taskDetailOrder.append(key) }
            while taskDetailOrder.count > 40 { taskDetailCache.removeValue(forKey: taskDetailOrder.removeFirst()) }
        }
    }
    @ObservationIgnored private var taskDetailOrder: [String] = []
    private(set) var people: [Person] = [] { didSet { rebuildLooks() } }
    private(set) var pending: [PendingTask] = []
    private(set) var isOnline = true

    /// Today and the unread count are kept as values, not derived on each read: every card and row
    /// reads `today`, and deriving it from `home` made them all depend on the whole of `home`.
    private(set) var today: String = QuickAdd.today()
    private(set) var unread = 0

    private func syncDerived() {
        let t = home?.today ?? QuickAdd.today()
        if t != today { today = t }
        let u = inbox?.unread ?? home?.unread ?? 0
        if u != unread { unread = u }
    }

    /// What Home's Inbox card shows: the first five cards, how many there are, how many are unread.
    struct HomeInboxDigest: Equatable {
        /// The Inbox has been read (from the server or the snapshot).
        var loaded = false
        var top: [InboxView.Group] = []
        var count = 0
        var unread = 0
    }
    /// Derived once per Inbox change (Home's card showed 5 rows but grouped and sorted every row on
    /// each render).
    private(set) var homeInbox = HomeInboxDigest()

    private func syncHomeInbox() {
        let groups = Self.homeInboxGroups(inbox?.items ?? [])
        let digest = HomeInboxDigest(loaded: inbox != nil, top: Array(groups.prefix(5)), count: groups.count, unread: groups.count(where: \.unread))
        if digest != homeInbox { homeInbox = digest }
    }

    /// Home's Inbox: one card per task (not archived), unread first, then newest.
    static func homeInboxGroups(_ items: [NotificationItem]) -> [InboxView.Group] {
        var order: [String] = []
        var by: [String: InboxView.Group] = [:]
        for n in items where !n.isArchived {
            let key = n.task?.id ?? n.id
            if by[key] == nil { order.append(key); by[key] = InboxView.Group(id: key, task: n.task, items: []) }
            by[key]!.items.append(n)
        }
        var out = order.compactMap { by[$0] }
        for i in out.indices { out[i].items.sort { $0.at > $1.at } }
        return out.sorted { a, b in a.unread != b.unread ? a.unread : a.items[0].at > b.items[0].at }
    }

    /// A row's lowercased search text, made once per row (and again after a refresh replaced it).
    func inboxSearchText(_ n: NotificationItem) -> String {
        if let hay = inboxHay[n.id] { return hay }
        let hay = [n.task?.title, n.task?.key, n.task?.board, n.actor?.name, n.text, n.comment?.body].compactMap { $0 }.joined(separator: " ").lowercased()
        inboxHay[n.id] = hay
        return hay
    }

    /// A new first page (refresh, cache, sample data): the seen ids and search text start over.
    private func replaceInbox(_ response: NotificationsResponse?) {
        inboxSeen = Set(response?.items.map(\.id) ?? [])
        inboxHay = [:]
        inbox = response
    }
    private var isDemoMode: Bool {
        #if DEBUG
        return isDemo
        #else
        return false
        #endif
    }

    var defaultBoardID: String? {
        didSet {
            prefs.defaultBoardID = defaultBoardID
            // Cleared on a workspace switch: the old board's name must not label the new workspace's
            // quick add or share extension.
            if defaultBoardID == nil { prefs.defaultBoardName = nil }
            else if let name = boards.first(where: { $0.id == defaultBoardID })?.name { prefs.defaultBoardName = name }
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
        if loadDemoDataIfRequested() { return }
        applyDebugLaunchOptions()
        #endif
        loadCache()
        Self.pruneCaches(keeping: cacheURL)
        Task { await refreshPending() }
    }

    // MARK: - account

    func refreshLinkState() {
        server = session.server
        isLinked = session.isLinked
        linkInfo = session.linkInfo
    }

    func reloadServer() {
        refreshLinkState()
        clearData()
        webRevision += 1
        loadCache()
        Task { await refreshAll() }
    }

    func link(_ m: BridgeMessage.Link, from pageURL: URL?) {
        let previous = session.cacheKey
        let previousWorkspace = linkInfo?.workspaceId
        let keptBoard = defaultBoardID
        do { try session.link(m, from: pageURL) } catch { return }
        refreshLinkState()
        if previous != session.cacheKey {
            clearData()
            // "Link again" mints a new token for the same workspace: keep the chosen board
            // (refreshBoards replaces it if this account can't see it).
            defaultBoardID = previousWorkspace == m.workspaceId ? keptBoard : nil
        }
        webRevision += 1
        WidgetCenter.shared.reloadAllTimelines()
        Haptics.success()
        Task {
            await refreshAll()
            await PushRegistrar.shared.registerIfPossible()
            await flushQueue()
        }
    }

    /// Settings switched workspace (or joined one): keep the new token, start over on its data.
    func switchLink(token: String, workspaceId: String, workspaceName: String, userName: String?) throws {
        try session.relink(token: token, workspaceId: workspaceId, workspaceName: workspaceName, userName: userName)
        refreshLinkState()
        defaultBoardID = nil
        clearData()
        removeCache()
        webRevision += 1
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            await refreshAll()
            await PushRegistrar.shared.registerIfPossible()
        }
    }

    /// The web app signed out: forget the token on this device.
    func webSignedOut() async {
        removeCache()
        session.unlinkLocally()
        refreshLinkState()
        clearData()
        webRevision += 1
        afterUnlink()
    }

    /// Sign out everywhere on this device: revoke the device token, clear the web session.
    func signOut() async {
        let revision = dataRevision
        await PushRegistrar.shared.unregister()
        guard revision == dataRevision, await session.revokeAndUnlink() else { return }
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        await store.removeData(ofTypes: types, for: records)
        guard revision == dataRevision else { return }
        refreshLinkState()
        clearData()
        removeCache()
        webRevision += 1
        afterUnlink()
        section = .home
    }

    private func afterUnlink() {
        AccountStore.shared.reset()
        SharedStore.clearSnapshot()
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            #if os(iOS)
            await TimerActivityController.shared.endAll()
            #endif
            await AppBadge.set(0)
        }
    }

    func saveManualToken(_ raw: String) throws {
        try session.saveManualToken(raw)
        refreshLinkState()
        // The token may belong to another account: drop everything read with the old one.
        clearData()
        removeCache()
        webRevision += 1
        WidgetCenter.shared.reloadAllTimelines()
        Task { await refreshAll() }
    }

    private func clearData() {
        dataRevision += 1
        isLoadingHome = false
        home = nil
        pending = []
        pendingOwner = nil
        homeError = nil
        boards = []
        inboxMoreTask?.cancel()
        replaceInbox(nil)
        inboxMoreError = nil
        boardDetailOrder = []
        boardDetails = [:]
        taskDetailCache = [:]
        failedBoardAdds = [:]
        router.taskFocus = [:]
        router.quickAddDraft = nil
        router.quickAddBoardID = nil
        router.showQuickAdd = false
        router.showSearch = false
        router.showAssistant = false
        router.section = .home
        teamPath = []
        people = []
        RecentTasks.clear()
        homePath = []
        boardsPath = []
        inboxPath = []
        searchPath = []
        router.activityPath = []
        MyHomeStore.shared.reset()
        ActivityStore.shared.reset()
        KeniStore.resetCaches()
    }

    // MARK: - loading

    @ObservationIgnored private var lastAutomaticRefresh: Date?

    /// Reloads everything. `automatic` refreshes (the app coming forward, coming back online) are
    /// skipped within 30 seconds of the last one: the scene turns active again after Control
    /// Center, alerts and Face ID, and each refresh is six requests.
    func refreshAll(automatic: Bool = false) async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard isLinked else { return }
        if automatic {
            if let last = lastAutomaticRefresh, Date().timeIntervalSince(last) < 30 { return }
            lastAutomaticRefresh = Date()
        }
        async let h: Void = refreshHome()
        async let b: Void = refreshBoards()
        async let n: Void = refreshInbox()
        async let a: Void = AccountStore.shared.load()
        async let t: Void = TimerStore.shared.refresh()
        async let m: Void = MyHomeStore.shared.load()
        _ = await (h, b, n, a, t, m)
    }

    func refreshHome() async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard let api = session.api() else { return }
        let revision = dataRevision
        isLoadingHome = true
        defer { if revision == dataRevision { isLoadingHome = false } }
        do {
            let h = try await api.home()
            guard revision == dataRevision else { return }
            home = h
            recoverDrafts(for: h)
            Task { await flushQueue() }
            homeError = nil
            // Pictures for assignees, who arrive as names only.
            if people.isEmpty { Task { await loadPeople() } }
            saveCache()
            publishWidgets()
            await AppBadge.set(h.unread)
        } catch {
            guard revision == dataRevision else { return }
            homeError = message(for: error)
            if case APIError.unauthorized = error { await webSignedOut() }
        }
    }

    func refreshBoards() async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard let api = session.api() else { return }
        let revision = dataRevision
        if let r = try? await api.boards(), revision == dataRevision {
            boards = r.boards
            if defaultBoardID == nil || !r.boards.contains(where: { $0.id == defaultBoardID }) {
                defaultBoardID = r.boards.first?.id
            }
        }
    }

    func refreshInbox() async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard let api = session.api() else { return }
        let revision = dataRevision
        // A refresh starts again from the newest, as many rows as were loaded (up to the server's
        // page limit), so the list doesn't shrink under the reader.
        let size = min(200, max(Self.inboxPageSize, inbox?.items.count ?? 0))
        do {
            let response = try await api.notifications(pageSize: size, before: nil)
            guard revision == dataRevision else { return }
            replaceInbox(response)
            inboxError = nil
            inboxMoreError = nil
            saveCache()
        } catch {
            guard revision == dataRevision else { return }
            inboxError = message(for: error)
        }
    }

    /// The next page of the Inbox, added after the rows already loaded (once each, by id). The unread
    /// count and reminders come with it, as on a refresh. A call while a page is loading waits for it.
    func loadMoreInbox() async {
        if let running = inboxMoreTask { await running.value; return }
        guard !isDemoMode, let cursor = inbox?.next, let api = session.api() else { return }
        let task = Task { await self.fetchInboxPage(before: cursor, api: api) }
        inboxMoreTask = task
        await task.value
    }

    private func fetchInboxPage(before cursor: Double, api: TaskeniAPI) async {
        let revision = dataRevision
        isLoadingMoreInbox = true
        inboxMoreError = nil
        defer {
            isLoadingMoreInbox = false
            inboxMoreTask = nil
        }
        do {
            let page = try await api.notifications(pageSize: Self.inboxPageSize, before: cursor)
            // A refresh or a workspace switch while this was loading replaced the list: drop the page.
            guard revision == dataRevision, inbox?.next == cursor else { return }
            if inboxSeen.count != inbox?.items.count { inboxSeen = Set(inbox?.items.map(\.id) ?? []) }
            let fresh = page.items.filter { inboxSeen.insert($0.id).inserted }
            // In place, one change: the loaded rows aren't copied for each page.
            inbox?.appendPage(fresh, from: page)
            inboxMoreError = nil
            // Not saved: the snapshot keeps only the first page (`Cache`).
        } catch {
            // Cancelled (sign-out, a workspace switch) isn't a failure to show. A cancelled request
            // arrives as `CancellationError`, or as a URL error the API maps to offline.
            if error is CancellationError || Task.isCancelled || (error as? URLError)?.code == .cancelled { return }
            guard revision == dataRevision else { return }
            inboxMoreError = message(for: error)
        }
    }

    func boardDetail(_ id: String, refresh: Bool = false) async -> BoardDetail? {
        if !refresh || isDemoMode, let d = boardDetails[id] { touchBoardDetail(id); return d }
        guard let api = session.api() else { return boardDetails[id] }
        let revision = dataRevision
        if var d = try? await api.boardDetail(id), revision == dataRevision {
            // Subtasks live inside their parent (as in Asana), never as cards of their own.
            d.tasks = d.tasks?.filter { $0.parentId == nil }
            keepBoardDetail(d, for: id)
        }
        return boardDetails[id]
    }

    /// Stores a board's detail as the most recent, letting go of the least recently used past 8.
    private func keepBoardDetail(_ d: BoardDetail, for id: String) {
        touchBoardDetail(id)
        var all = boardDetails
        all[id] = d
        while boardDetailOrder.count > Self.boardDetailLimit { all.removeValue(forKey: boardDetailOrder.removeFirst()) }
        boardDetails = all
    }

    private func touchBoardDetail(_ id: String) {
        boardDetailOrder.removeAll { $0 == id }
        boardDetailOrder.append(id)
    }

    struct PersonLook: Equatable { let avatar: String?; let color: String? }
    /// Pictures and colours by name, rebuilt when people, boards or you change (avatars look
    /// themselves up by name in every row).
    private(set) var personLooks: [String: PersonLook] = [:]

    private func rebuildLooks() {
        var looks: [String: PersonLook] = [:]
        for d in boardDetails.values {
            for p in d.people where looks[p.name] == nil { looks[p.name] = PersonLook(avatar: p.avatar, color: p.color) }
        }
        for p in people { looks[p.name] = PersonLook(avatar: p.avatar, color: p.color) }
        if let me = home?.me { looks[me.name] = PersonLook(avatar: me.avatar ?? AccountStore.shared.me?.avatar, color: me.color) }
        if looks != personLooks { personLooks = looks }
    }

    /// A person's picture and colour from their name, for places that only know the name (task
    /// assignees): you, then the workspace's people, then the people on boards already loaded.
    func lookPerson(named name: String) -> (avatar: String?, color: String?)? {
        guard !name.isEmpty, let look = personLooks[name] else { return nil }
        return (look.avatar, look.color)
    }

    /// Lets go of what can be fetched again (memory warning).
    func trimMemory() {
        guard !isDemoMode else { return }
        taskDetailCache = [:]
        boardDetailOrder = []
        if !boardDetails.isEmpty { boardDetails = [:] }
        // The Inbox back to its first page. The cursor for the rows after it isn't known, so the
        // first page is read again (the list keeps showing meanwhile) to page on from there.
        if var box = inbox, box.items.count > Self.inboxPageSize {
            inboxMoreTask?.cancel()
            box.items.removeSubrange(Self.inboxPageSize...)
            box.next = nil
            replaceInbox(box)
            Task { await refreshInbox() }
        }
    }

    func loadPeople() async {
        guard people.isEmpty, let api = session.api() else { return }
        let revision = dataRevision
        let response = (try? await api.people()) ?? []
        if revision == dataRevision { people = response }
    }

    func taskDetail(_ key: String) async throws -> TaskDetail {
        #if DEBUG
        if isDemo, let d = demoDetail(key) { return d }
        #endif
        let revision = dataRevision
        let response = try await session.requireAPI().taskDetail(key)
        guard revision == dataRevision else { throw CancellationError() }
        return response
    }

    func search(_ text: String) async throws -> [TaskSummary] {
        try await session.requireAPI().search(text, limit: 40)
    }

    // MARK: - edits (optimistic on Home, then refreshed from the server)

    private func patchHome(_ id: String, _ change: (inout TaskSummary) -> Void) {
        guard var h = home else { return }
        for path in [\HomeData.overdue, \HomeData.dueToday, \HomeData.upcoming, \HomeData.later] {
            if let i = h[keyPath: path].firstIndex(where: { $0.id == id }) { change(&h[keyPath: path][i]) }
        }
        // An edit the person just made (done, moved, rescheduled) animates the rows that change.
        tkWithAnimation(TK.Motion.normal) { home = h }
    }

    func toggleDone(_ task: TaskSummary) {
        let done = !task.done
        patchHome(task.id) { $0.done = done }
        var undo: (@MainActor () -> Void)?
        if done {
            undo = { [weak self] in
                var t = task
                t.done = true
                self?.toggleDone(t)
            }
        }
        perform(failure: "Couldn't update \(task.key)", success: done ? "Completed \(task.key)" : nil, undo: undo,
                rollback: { [weak self] in self?.patchHome(task.id) { $0.done = !done } },
                work: { api in _ = try await api.setDone(task.key, done) })
    }

    func reschedule(_ task: TaskSummary, to day: String?) {
        let before = task.dueDate
        patchHome(task.id) { $0.dueDate = day }
        var edit = TaskEdit()
        edit.dueDate = day.map { .set($0) } ?? .clear
        let change = edit
        let label = day.map { "Moved to " + DueText.label($0, today: today).lowercasedFirstIfDay() } ?? "Due date removed"
        let undo: @MainActor () -> Void = { [weak self] in
            var t = task
            t.dueDate = day
            self?.reschedule(t, to: before)
        }
        perform(failure: "Couldn't reschedule \(task.key)", success: label, undo: undo,
                rollback: { [weak self] in self?.patchHome(task.id) { $0.dueDate = before } },
                work: { api in try await api.editTask(task.key, change) })
    }

    func setPriority(_ task: TaskSummary, _ priority: String) {
        let before = task.priority
        patchHome(task.id) { $0.priority = priority }
        var edit = TaskEdit()
        edit.priority = .set(priority)
        let change = edit
        perform(failure: "Couldn't change the priority", success: nil, undo: nil,
                rollback: { [weak self] in self?.patchHome(task.id) { $0.priority = before } },
                work: { api in try await api.editTask(task.key, change) })
    }

    /// Runs an API change, shows a toast (with Undo when given), refreshes Home; rolls back on failure.
    func perform(failure: String, success: String?, undo: (@MainActor () -> Void)?, rollback: @escaping @MainActor () -> Void,
                 work: @escaping @Sendable (TaskeniAPI) async throws -> Void) {
        guard let api = session.api() else { rollback(); return }
        if let success { toast = ToastMessage(text: success, undoTitle: undo == nil ? nil : "Undo", undo: undo) }
        Task {
            do {
                try await work(api)
                await refreshHome()
            } catch {
                rollback()
                Haptics.warning()
                toast = ToastMessage(text: "\(failure). \(message(for: error))", isError: true)
            }
        }
    }

    func markRead(_ ids: [String]? = nil, all: Bool = false, read: Bool = true) {
        setInboxFlag(.read, ids: ids, all: all, value: read)
    }

    enum InboxFlag { case read, archived, bookmarked }

    /// Read, archived or bookmarked on my Inbox rows, shown at once and saved to the server.
    /// Archiving marks read too. The unread count is what the Inbox shows: unread and not archived.
    func setInboxFlag(_ flag: InboxFlag, ids: [String]? = nil, all: Bool = false, value: Bool) {
        guard var box = inbox else { return }
        let before = Self.loadedUnread(box)
        let want = Set(ids ?? [])
        for i in box.items.indices where all || want.contains(box.items[i].id) {
            switch flag {
            case .read: box.items[i].read = value
            case .archived:
                box.items[i].archived = value
                if value { box.items[i].read = true }
            case .bookmarked: box.items[i].bookmarked = value
            }
        }
        // `all` reaches rows not loaded yet too (the server marks every row the Inbox shows).
        box.unread = all && value && flag != .bookmarked ? 0 : max(0, box.unread + Self.loadedUnread(box) - before)
        // Archived cards leave the list and read ones change, with motion rather than a jump.
        tkWithAnimation(TK.Motion.normal) { inbox = box }
        let unread = box.unread
        Task {
            if let api = session.api() {
                switch flag {
                case .read:
                    let r = try? await api.markRead(ids: ids, all: all, read: value)
                    if all && value { markedAllRead = r?.ids ?? [] }
                case .archived: _ = try? await api.setInboxFlag("archive", ids: ids, all: all, value: value)
                case .bookmarked: _ = try? await api.setInboxFlag("bookmark", ids: ids, all: all, value: value)
                }
            }
            await AppBadge.set(unread)
        }
    }

    /// The ids the server marked read on the last "Mark all read" (loaded in the app or not), for Undo.
    @ObservationIgnored private var markedAllRead: [String] = []

    /// Several rows' flags back as they were (Undo after Archive all, Mark all read).
    /// `unmarkAllRead`: Undo after "Mark all read" on the whole Inbox also turns back the rows the
    /// server marked that weren't loaded (it returned their ids).
    func restoreInbox(_ rows: [NotificationItem], unmarkAllRead: Bool = false) {
        guard var box = inbox else { return }
        let before = Self.loadedUnread(box)
        let by = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for i in box.items.indices { if let r = by[box.items[i].id] { box.items[i].read = r.read; box.items[i].archived = r.archived; box.items[i].bookmarked = r.bookmarked } }
        let loaded = Set(box.items.map(\.id))
        let unloaded = unmarkAllRead ? markedAllRead.filter { !loaded.contains($0) } : []
        if unmarkAllRead { markedAllRead = [] }
        box.unread = max(0, box.unread + Self.loadedUnread(box) - before) + unloaded.count
        inbox = box
        let groups: [(InboxFlag, Bool)] = [(.read, true), (.read, false), (.archived, true), (.archived, false)]
        Task {
            guard let api = session.api() else { return }
            for (flag, value) in groups {
                let ids = rows.filter { flag == .read ? $0.read == value : $0.isArchived == value }.map(\.id)
                guard !ids.isEmpty else { continue }
                if flag == .read { _ = try? await api.markRead(ids: ids, read: value) } else { _ = try? await api.setInboxFlag("archive", ids: ids, value: value) }
            }
            if !unloaded.isEmpty { _ = try? await api.markRead(ids: unloaded, read: false) }
            await AppBadge.set(inbox?.unread ?? 0)
        }
    }

    /// Unread among the loaded rows. The server's count covers rows not loaded yet, so local changes
    /// move it by the difference rather than recount it.
    private static func loadedUnread(_ box: NotificationsResponse) -> Int {
        box.items.reduce(0) { $0 + (!$1.read && !$1.isArchived ? 1 : 0) }
    }

    /// Like or unlike the comment an Inbox row is about (the thumbs-up, reaction "like").
    func likeComment(_ commentId: String, liked: Bool) {
        guard var box = inbox else { return }
        for i in box.items.indices where box.items[i].comment?.id == commentId {
            let n = box.items[i].comment?.likes ?? 0
            box.items[i].comment?.liked = liked
            box.items[i].comment?.likes = max(0, n + (liked ? 1 : -1))
        }
        inbox = box
        Haptics.tap()
        Task {
            do { _ = try await session.requireAPI().likeComment(commentId, liked: liked) } catch {
                toast = ToastMessage(text: "Couldn't save the like. \(message(for: error))", isError: true)
                await refreshInbox()
            }
        }
    }

    /// Remind me: at `at`, a reminder notification for the task brings it back to the top. nil cancels.
    func setReminder(task: String, at: Date?) {
        Task {
            do {
                let api = try session.requireAPI()
                if let at {
                    let r = try await api.setReminder(task: task, at: at)
                    inbox?.reminders = (inbox?.reminders ?? []).filter { $0.taskId != task } + [r]
                    Haptics.success()
                    toast = ToastMessage(text: "Reminder set for \(at.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))")
                } else if let old = inbox?.reminders?.first(where: { $0.taskId == task }) {
                    inbox?.reminders = inbox?.reminders?.filter { $0.id != old.id }
                    _ = try await api.clearReminder(old.id)
                    toast = ToastMessage(text: "Reminder cancelled")
                }
            } catch {
                Haptics.warning()
                toast = ToastMessage(text: "Couldn't set the reminder. \(message(for: error))", isError: true)
            }
        }
    }

    /// Mark done from an Inbox card (a task assigned to me).
    func markDone(taskKey key: String, taskId: String) {
        func patch(_ done: Bool) {
            guard var box = inbox else { return }
            for i in box.items.indices where box.items[i].task?.id == taskId { box.items[i].task?.done = done }
            inbox = box
        }
        patch(true)
        Haptics.success()
        perform(failure: "Couldn't complete \(key)", success: "Completed \(key)", undo: { [weak self] in
            patch(false)
            Task { _ = try? await self?.session.api()?.setDone(key, false); await self?.refreshHome() }
        }, rollback: { patch(false) }, work: { api in _ = try await api.setDone(key, true) })
    }

    /// A reply from an Inbox card: a comment on the task (@First names mention people), then the card reads.
    func reply(task key: String, body: String, rows: [String]) async -> Bool {
        do {
            _ = try await session.requireAPI().addComment(key, body: body)
            setInboxFlag(.read, ids: rows, value: true)
            Haptics.success()
            toast = ToastMessage(text: "Reply posted")
            await refreshInbox()
            return true
        } catch {
            Haptics.warning()
            toast = ToastMessage(text: "Couldn't post the reply. \(message(for: error))", isError: true)
            return false
        }
    }

    func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    // MARK: - quick add + offline queue

    enum AddResult {
        case created(QuickAddService.Outcome)
        case queued
    }

    private var queueOwner: QueueOwner? {
        guard isLinked, let home else { return nil }
        return QueueOwner(apiBase: server.apiURL, userID: home.me.id, workspaceID: home.workspace.id)
    }

    /// Whose queue `pending` was last read for. Only this app writes the queue (and re-reads it after
    /// each change), so once read for this account it stays current.
    @ObservationIgnored private var pendingOwner: QueueOwner?

    private func refreshPending() async {
        let revision = dataRevision
        guard let owner = queueOwner else {
            pendingOwner = nil
            if !pending.isEmpty { pending = [] }
            return
        }
        let items = await queue.all(for: owner, includeLegacy: true)
        guard revision == dataRevision else { return }
        pendingOwner = owner
        if items != pending { pending = items }
    }

    func add(_ line: String, boardID: String, clientKey key: UUID = UUID()) async throws -> AddResult {
        let api = try session.requireAPI()
        let revision = dataRevision
        let owner = queueOwner
        let boardName = boards.first { $0.id == boardID }?.name
        // One key per task: a timed-out request that reached the server before it was queued,
        // or a retry from Quick Add, returns that task instead of creating a second one.
        do {
            let outcome = try await QuickAddService.create(line, boardID: boardID, api: api, clientKey: key.uuidString)
            guard revision == dataRevision else { throw CancellationError() }
            Task { await refreshHome() }
            return .created(outcome)
        } catch let error as APIError where error.isConnectivity {
            // Without a verified (possibly cached) account, retain the editor draft instead.
            guard let owner else { throw error }
            try await queue.enqueue(line, boardID: boardID, boardName: boardName, owner: owner, id: key)
            guard revision == dataRevision else { throw CancellationError() }
            await refreshPending()
            return .queued
        }
    }

    func flushQueue() async {
        #if DEBUG
        if isDemo { return }
        #endif
        guard let api = session.api(), let owner = queueOwner else { return }
        // Nothing to send: return at once (becoming active runs this twice, from the scene and
        // from Home's refresh).
        if pendingOwner == owner, !pending.contains(where: { $0.owner == owner && $0.failure == nil }) { return }
        let revision = dataRevision
        await refreshPending()
        guard revision == dataRevision, pending.contains(where: { $0.owner == owner && $0.failure == nil }) else { return }
        let result = await queue.flush(using: api, owner: owner)
        guard revision == dataRevision else { return }
        await refreshPending()
        guard revision == dataRevision else { return }
        if !result.created.isEmpty {
            toast = ToastMessage(text: result.created.count == 1 ? "Sent 1 task you added offline" : "Sent \(result.created.count) tasks you added offline", icon: "arrow.up.circle.fill")
            await refreshHome()
        }
    }

    func removePending(_ id: UUID) async {
        guard pending.contains(where: { $0.id == id }) else { return }
        await queue.remove(id)
        await refreshPending()
    }

    func retryPending(_ id: UUID) async {
        guard let owner = queueOwner, pending.contains(where: { $0.id == id && $0.owner == owner }) else { return }
        await queue.retry(id)
        await refreshPending()
        await flushQueue()
    }

    func recoverLegacyPending(_ id: UUID) async {
        guard let owner = queueOwner, pending.contains(where: { $0.id == id && $0.owner == nil }) else { return }
        await queue.recoverLegacy(id, for: owner)
        await refreshPending()
        await flushQueue()
    }

    private func setOnline(_ online: Bool) {
        let cameOnline = online && !isOnline
        isOnline = online
        if cameOnline { Task { await flushQueue(); await refreshAll(automatic: true) } }
    }

    // MARK: - routing

    func open(_ url: URL) {
        // Sign-in callbacks finish inside the system sign-in sheet; a stray copy is ignored.
        if OAuthHandoff.isCallback(url) { return }
        // Integration sign-ins (Slack) finish inside their system sheet; a stray copy is ignored.
        if url.scheme == "taskeni", url.host == "integration-done" { return }
        if url.scheme == DeepLink.scheme, let link = DeepLink(url: url) {
            switch link {
            case .quickAdd: showQuickAdd = true
            case .addTask(let title, _):
                quickAddDraft = title
                showQuickAdd = true
            case .openTask(let key): openTask(key)
            case .openPath(let path): openWebPath(path)
            }
            return
        }
        if server.isAppOrigin(url) { openWebPath(url.path) } else { Platform.open(url) }
    }

    func openWebPath(_ path: String) { router.openWebPath(path) }
    func openTask(_ key: String) { router.openTask(key) }
    func openBoard(_ id: String) { router.openBoard(id) }

    func taskURL(_ boardId: String, _ taskId: String) -> URL { server.taskURL(boardId: boardId, taskId: taskId) }

    // MARK: - widgets

    @ObservationIgnored private var lastWidgetTasks: [TaskSummary]?

    /// Saves what the widgets show and reloads them only when it changed (each reload spends the
    /// widget's refresh budget, and the widget reads this snapshot rather than fetching again).
    ///
    /// The snapshot is written only when its content changed, or to renew its date once it's 5
    /// minutes old: the widget trusts a snapshot for 10 minutes before fetching for itself.
    private func publishWidgets() {
        guard let h = home else { return }
        let tasks = h.overdue + h.dueToday
        let saved = SharedStore.loadSnapshot()
        if let saved, saved.today == h.today, saved.tasks == tasks, saved.appURL == server.appURL,
           Date().timeIntervalSince(saved.updatedAt) < 5 * 60 {
            // Unchanged and recent: nothing to write.
        } else {
            SharedStore.saveSnapshot(WidgetSnapshot(today: h.today, tasks: tasks, appURL: server.appURL))
        }
        guard tasks != lastWidgetTasks else { return }
        lastWidgetTasks = tasks
        WidgetCenter.shared.reloadTimelines(ofKind: "DueToday")
    }

    // MARK: - cache (instant start, offline reading)

    private struct Cache: Codable {
        var home: HomeData?
        var inbox: NotificationsResponse?
        var boards: [Board]?
        var failedBoardAdds: [String: [BoardStore.FailedAdd]]?
        /// The server the snapshot was read from. Missing in caches written before 1.2.05.
        var apiBase: URL?
    }

    private static let cacheDir: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private var cacheURL: URL? {
        guard let key = session.cacheKey else { return nil }
        return Self.cacheDir.appendingPathComponent("\(key).json")
    }
    @ObservationIgnored private var cacheWrite: Task<Void, Never>?

    private func loadCache() {
        guard isLinked, let url = cacheURL, let data = try? Data(contentsOf: url),
              let c = try? JSONDecoder().decode(Cache.self, from: data) else { return }
        home = c.home
        replaceInbox(c.inbox)
        boards = c.boards ?? []
        failedBoardAdds = c.failedBoardAdds ?? [:]
        syncDerived()
        rebuildLooks()
    }

    /// Saves the snapshot in the background, half a second after the last change (refreshes come
    /// in bursts), off the main thread.
    private func saveCache() {
        guard let url = cacheURL else { return }
        let snapshot = Cache(home: home, inbox: Self.firstPage(inbox), boards: boards, failedBoardAdds: failedBoardAdds, apiBase: server.apiURL)
        cacheWrite?.cancel()
        cacheWrite = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Saves the snapshot now, for when the caller must know it's on disk (recovered drafts).
    @discardableResult
    private func saveCacheNow() -> Bool {
        cacheWrite?.cancel()
        guard let url = cacheURL, let data = try? JSONEncoder().encode(Cache(home: home, inbox: Self.firstPage(inbox), boards: boards, failedBoardAdds: failedBoardAdds, apiBase: server.apiURL)) else { return false }
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch { return false }
    }

    /// Unsent board drafts saved in another snapshot file: an older version's workspace-keyed file,
    /// or this account's snapshot under a previous token ("Link again" mints a new one). Returned
    /// only when the server just confirmed the same user, workspace and server.
    static func recoverableDrafts(in data: Data, fileName: String, for verified: HomeData, apiBase: URL) -> [String: [BoardStore.FailedAdd]]? {
        guard let cache = try? JSONDecoder().decode(Cache.self, from: data),
              cache.home?.me.id == verified.me.id, cache.home?.workspace.id == verified.workspace.id else { return nil }
        let legacyName = "\(apiBase.host ?? "server")-\(verified.workspace.id).json"
        guard cache.apiBase == apiBase || (cache.apiBase == nil && fileName == legacyName) else { return nil }
        return cache.failedBoardAdds ?? [:]
    }

    @ObservationIgnored private var draftsRecoveredRevision: Int?

    /// Moves recoverable drafts into this snapshot, then retires the old files once it is written.
    private func recoverDrafts(for verified: HomeData) {
        guard draftsRecoveredRevision != dataRevision, let current = cacheURL else { return }
        draftsRecoveredRevision = dataRevision
        let dir = current.deletingLastPathComponent()
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        var recovered: [URL] = []
        for file in files where file.pathExtension == "json" && file.lastPathComponent != current.lastPathComponent {
            guard let data = try? Data(contentsOf: file),
                  let drafts = Self.recoverableDrafts(in: data, fileName: file.lastPathComponent, for: verified, apiBase: server.apiURL) else { continue }
            for (board, items) in drafts {
                let ids = Set((failedBoardAdds[board] ?? []).map(\.id))
                failedBoardAdds[board, default: []].append(contentsOf: items.filter { !ids.contains($0.id) })
            }
            recovered.append(file)
        }
        guard !recovered.isEmpty, saveCacheNow() else { return }
        for file in recovered { try? FileManager.default.removeItem(at: file) }
    }

    /// The Inbox as the snapshot keeps it: its first page. Past it, the cursor for the rows after
    /// the 60th isn't known, so the snapshot has none (the refresh after launch brings it back).
    private static func firstPage(_ box: NotificationsResponse?) -> NotificationsResponse? {
        guard var box, box.items.count > inboxPageSize else { return box }
        box.items.removeSubrange(inboxPageSize...)
        box.next = nil
        return box
    }

    /// Every snapshot on this device, this account's included (sign-out, unlink, another token). A
    /// write still waiting is dropped, and the folder is made again for the next account's writes.
    private func removeCache() {
        cacheWrite?.cancel()
        cacheWrite = nil
        try? FileManager.default.removeItem(at: Self.cacheDir)
        try? FileManager.default.createDirectory(at: Self.cacheDir, withIntermediateDirectories: true)
    }

    /// At launch: other tokens' snapshots not written for 30 days ("Link again", a server switch, an
    /// older version's files). Their unsent drafts were recovered into the current one when it was
    /// the same account (`recoverDrafts`).
    private static func pruneCaches(keeping current: URL?) {
        let dir = cacheDir
        let keep = current?.lastPathComponent
        Task.detached(priority: .background) {
            let fm = FileManager.default
            let cutoff = Date().addingTimeInterval(-30 * 86_400)
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files where file.pathExtension == "json" && file.lastPathComponent != keep {
                let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                if modified < cutoff { try? fm.removeItem(at: file) }
            }
        }
    }

    // MARK: - demo data (Debug only, for screenshots: --demo-data [--section home|inbox|search|boards])

    #if DEBUG
    /// Debug builds only: `--server local` points at the local dev servers; `--token tk_…` links
    /// with a token minted the way the web app's Allow does (for testing without the sign-in UI).
    private func applyDebugLaunchOptions() {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--server"), i + 1 < args.count, let mode = ServerConfig.Mode(rawValue: args[i + 1]) {
            prefs.serverMode = mode
            refreshLinkState()
        }
        if let i = args.firstIndex(of: "--token"), i + 1 < args.count {
            try? session.saveManualToken(args[i + 1])
            refreshLinkState()
        }
        if let i = args.firstIndex(of: "--section"), i + 1 < args.count {
            switch args[i + 1] {
            case "inbox": section = .inbox
            case "search": section = .search
            case "boards": section = .boards
            case "quickadd": showQuickAdd = true
            default: break
            }
        }
        // `--open /b/<id>` or `--open /b/<id>/t/<task>`: same routing as a tapped link.
        if let i = args.firstIndex(of: "--open"), i + 1 < args.count {
            let path = args[i + 1]
            DispatchQueue.main.async { AppState.shared.openWebPath(path) }
        }
    }

    @ObservationIgnored private(set) var isDemo = false

    private func loadDemoDataIfRequested() -> Bool {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--demo-data") else { return false }
        isDemo = true
        // `--demo-scale N` (with `--demo-data`): about N Inbox rows and N cards on the Marketing
        // board, for profiling search and long lists.
        if let i = args.firstIndex(of: "--demo-scale"), i + 1 < args.count, let n = Int(args[i + 1]) { demoScale = min(max(n, 0), 5000) }
        isLinked = true
        let t = QuickAdd.today()
        let day = { (n: Int) in DueText.add(n, to: t) }
        linkInfo = LinkInfo(apiBase: server.apiURL, workspaceId: "ws_demo", workspaceName: "Taskeni Team", userName: "Priya Shah")
        func task(_ id: String, _ key: String, _ title: String, _ board: String, _ due: String?, _ p: String = "none", _ who: [String] = ["Priya Shah"], _ labels: [(String, String)] = [], time: String? = nil) -> TaskSummary {
            var s = TaskSummary(id: id, key: key, title: title, board: board, boardId: "b_" + board.lowercased(), assignees: who, priority: p, labels: labels.map(\.0), dueDate: due, dueTime: time)
            s.labelTags = labels.map { LabelTag(id: $0.0, name: $0.0, tone: $0.1) }
            return s
        }
        boards = [Board(id: "b_marketing", name: "Marketing", colorHex: "#FFCBAF", icon: "megaphone"), Board(id: "b_website", name: "Website", colorHex: "#C1D9FF", icon: "code"),
                  Board(id: "b_operations", name: "Operations", private: true, colorHex: "#A8EABD", icon: "briefcase")]
        defaultBoardID = "b_marketing"
        home = HomeData(
            today: t,
            workspace: .init(id: "ws_demo", name: "Taskeni Team", role: "owner", plan: "free"),
            me: .init(id: "u_priya", name: "Priya Shah", color: "teal", avatar: nil, email: "priya@example.com"),
            counts: .init(overdue: 2, today: 3, upcoming: 4, later: 2, doneToday: 2),
            overdue: [task("t1", "TSK-9", "Send October invoices", "Operations", day(-2), "high", ["Priya Shah"], [("Finance", "green")]),
                      task("t2", "TSK-11", "Reply to the venue about catering", "Operations", day(-1))],
            dueToday: [task("t3", "TSK-12", "Write the launch brief", "Marketing", t, "urgent", ["Priya Shah", "Marco Ruiz"], [("Launch", "melon")], time: "15:00"),
                       task("t4", "TSK-15", "Review pricing page copy", "Website", t, "medium", ["Priya Shah"], [("Copy", "blue")]),
                       task("t5", "TSK-17", "Approve homepage hero, round two", "Website", t, "none", ["Priya Shah", "Jun Wei"], [("Design", "lavender")])],
            upcoming: [task("t6", "TSK-20", "Record the product tour", "Marketing", day(1), "high", ["Priya Shah", "Amara Cole"]),
                       task("t7", "TSK-21", "Draft September product notes", "Marketing", day(3), "medium"),
                       task("t8", "TSK-24", "Book venue for team offsite", "Operations", day(4)),
                       task("t9", "TSK-26", "Press kit screenshots", "Website", day(6), "low", ["Priya Shah"], [("Design", "lavender")])],
            later: [task("t10", "TSK-30", "Customer story: Northlight", "Marketing", nil), task("t11", "TSK-31", "Audit color contrast", "Website", day(14))],
            boards: [.init(id: "b_marketing", name: "Marketing", icon: "megaphone", starred: true, open: 12, done: 9, overdue: 1, colorHex: "#FFCBAF"),
                     .init(id: "b_website", name: "Website", icon: "code", open: 8, done: 14, overdue: 0, colorHex: "#C1D9FF"),
                     .init(id: "b_operations", name: "Operations", icon: "briefcase", private: true, open: 6, done: 3, overdue: 2, colorHex: "#A8EABD")],
            unread: 3)
        // `--demo-many-boards`: a workspace with a dozen boards, for long lists (sidebar, pickers).
        if args.contains("--demo-many-boards"), var h = home {
            let more = ["Content calendar", "Customer support", "Design studio", "Hiring pipeline", "Product launch", "Partnerships", "Research", "Finance", "Events"]
            h.boards += more.enumerated().map { i, n in
                HomeData.BoardGlance(id: "b_more\(i)", name: n, icon: "columns-3", open: i + 1, done: i, overdue: 0, colorHex: ["#C1D9FF", "#A8EABD", "#FFCBAF", "#E3D3FF"][i % 4])
            }
            home = h
        }
        let now = Date().timeIntervalSince1970 * 1000
        inbox = NotificationsResponse(unread: 3, items: [
            NotificationItem(id: "n1", kind: "mention", text: "mentioned you on", at: now - 9 * 60_000, read: false, actor: Person(id: "u_marco", name: "Marco Ruiz", color: "blue"), task: .init(id: "t3", key: "TSK-12", title: "Write the launch brief", boardId: "b_marketing", board: "Marketing", done: false)),
            NotificationItem(id: "n2", kind: "assigned", text: "assigned you to", at: now - 52 * 60_000, read: false, actor: Person(id: "u_dana", name: "Dana Fisk", color: "orange"), task: .init(id: "t6", key: "TSK-20", title: "Record the product tour", boardId: "b_marketing", board: "Marketing", done: false)),
            NotificationItem(id: "n3", kind: "comment", text: "commented on", at: now - 3 * 3_600_000, read: false, actor: Person(id: "u_jun", name: "Jun Wei", color: "amber"), task: .init(id: "t5", key: "TSK-17", title: "Approve homepage hero, round two", boardId: "b_website", board: "Website", done: false)),
            NotificationItem(id: "n4", kind: "deadline", text: "is due tomorrow", at: now - 26 * 3_600_000, read: true, actor: nil, task: .init(id: "t6", key: "TSK-20", title: "Record the product tour", boardId: "b_marketing", board: "Marketing", done: false)),
        ])
        if demoScale > 4, var box = inbox {
            box.items += Self.demoInboxRows(demoScale - box.items.count, before: now - 27 * 3_600_000)
            box.unread = box.items.count(where: { !$0.read && !$0.isArchived })
            replaceInbox(box)
        }
        people = [Person(id: "u_priya", name: "Priya Shah", color: "teal"), Person(id: "u_marco", name: "Marco Ruiz", color: "blue"),
                  Person(id: "u_dana", name: "Dana Fisk", color: "orange"), Person(id: "u_jun", name: "Jun Wei", color: "amber"), Person(id: "u_amara", name: "Amara Cole", color: "lavender")]
        let boardJSON = #"{"id":"b_marketing","name":"Marketing","description":"","icon":"columns-3","private":false,"completion_list_id":"l3","lists":[{"id":"l1","name":"To do","open":5,"total":5},{"id":"l2","name":"In progress","open":4,"total":4},{"id":"l3","name":"Done","open":0,"total":9}],"labels":[{"id":"lb1","name":"Launch","tone":"melon"},{"id":"lb2","name":"design","tone":"lavender"},{"id":"lb3","name":"Copy","tone":"blue"}],"people":[{"id":"u_priya","name":"Priya Shah","color":"teal","avatar":null},{"id":"u_marco","name":"Marco Ruiz","color":"blue","avatar":null},{"id":"u_jun","name":"Jun Wei","color":"amber","avatar":null}],"open":9,"done":9,"overdue":1,"url":null}"#
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        if let b = try? dec.decode(BoardDetail.self, from: Data(boardJSON.utf8)) {
            for id in ["b_marketing", "b_website", "b_operations"] { boardDetails[id] = b }
        }
        if let i = args.firstIndex(of: "--section"), i + 1 < args.count {
            switch args[i + 1] {
            case "inbox": section = .inbox
            case "search": section = .search
            case "boards": section = .boards
            case "settings": section = .settings
            case "task": homePath = [.task("TSK-12")]
            case "board": section = .board("b_marketing")
            case "team": section = .team
            case "reports": section = .reports
            case "activity": section = .activity
            case "mytasks": section = .myTasks
            case "members": section = .members
            case "analytics": section = .analytics
            case "account": showSettings = true
            case "keni": showAssistant = true
            case "searchsheet": router.showSearch = true
            case "quickadd": showQuickAdd = true; quickAddDraft = "Write brief tomorrow 3pm !high #design @priya"
            default: break
            }
        }
        return true
    }

    /// The demo board's cards (`--demo-data`), so the board view can be checked without a server.
    func demoBoardTasks(_ boardId: String) -> [BoardTask] {
        guard isDemo else { return [] }
        let t = QuickAdd.today()
        let rows: [(String, String, String, String?)] = [
            ("l1", "TSK-30", "Customer story: Northlight", nil), ("l1", "TSK-21", "Draft September product notes", DueText.add(3, to: t)),
            ("l1", "TSK-33", "Collect quotes for the launch page", nil), ("l2", "TSK-12", "Write the launch brief", t),
            ("l2", "TSK-20", "Record the product tour", DueText.add(1, to: t)), ("l3", "TSK-8", "Final pricing decision", DueText.add(-3, to: t)),
        ]
        let base = rows.enumerated().map { i, r in
            BoardTask(id: "\(boardId)-\(r.1)", key: r.1, title: r.2, listId: r.0, order: Double(i), done: r.0 == "l3", dueDate: r.3, assigneeIds: ["u_priya"])
        }
        guard boardId == "b_marketing", demoScale > base.count else { return base }
        return base + Self.demoBoardRows(demoScale - base.count, boardId: boardId, today: t, from: base.count)
    }

    @ObservationIgnored private(set) var demoScale = 0

    private static let demoWords = (
        verbs: ["Draft", "Review", "Plan", "Polish", "Schedule", "Approve", "Research", "Outline", "Test", "Ship", "Update", "Share"],
        things: ["launch email", "pricing page", "webinar deck", "customer survey", "blog post", "press release", "onboarding guide",
                 "social calendar", "case study", "newsletter", "landing page", "product video", "partner brief", "FAQ", "release notes"],
        comments: ["Can you take a look before Friday?", "I left notes in the doc, mostly small wording changes.", "Looks good to me. Ship it.",
                   "We need the final numbers from finance first.", "Moved the review to Thursday afternoon.", "@Priya the draft is ready for you."]
    )

    /// `--demo-scale`: more Inbox rows, about three per task, spread back over the weeks before
    /// the sample rows, with every kind, a quarter unread and a few bookmarked or archived.
    private static func demoInboxRows(_ count: Int, before start: Double) -> [NotificationItem] {
        let w = demoWords
        let actors = [Person(id: "u_marco", name: "Marco Ruiz", color: "blue"), Person(id: "u_dana", name: "Dana Fisk", color: "orange"),
                      Person(id: "u_jun", name: "Jun Wei", color: "amber"), Person(id: "u_amara", name: "Amara Cole", color: "lavender")]
        let boards = [("b_marketing", "Marketing"), ("b_website", "Website"), ("b_operations", "Operations")]
        let kinds: [(String, String)] = [("comment", "commented on"), ("mention", "mentioned you on"), ("assigned", "assigned you to"),
                                         ("deadline", "is due tomorrow"), ("nudge", "nudged you about"), ("reminder", "Reminder"), ("comment", "commented on")]
        let tasks = max(1, count / 3)
        return (0..<max(0, count)).map { i in
            let j = (i * 7) % tasks
            let board = boards[j % boards.count]
            let title = "\(w.verbs[j % w.verbs.count]) the \(w.things[(j / w.verbs.count) % w.things.count])" + (j >= w.verbs.count * w.things.count ? " (\(j))" : "")
            let task = NotificationItem.TaskRef(id: "ts\(j)", key: "TSK-\(200 + j)", title: title, boardId: board.0, board: board.1, done: j % 11 == 0)
            let kind = kinds[i % kinds.count]
            let hasActor = kind.0 != "deadline" && kind.0 != "reminder"
            let comment = kind.0 == "comment" || kind.0 == "mention" ? NotificationItem.CommentRef(id: "cs\(i)", body: w.comments[i % w.comments.count], likes: i % 5 == 0 ? 2 : 0) : nil
            return NotificationItem(id: "ns\(i)", kind: kind.0, text: kind.1, at: start - Double(i) * 47 * 60_000 - Double(i % 13) * 60_000,
                                    read: i % 4 != 0, actor: hasActor ? actors[i % actors.count] : nil, task: task,
                                    archived: i % 19 == 0, bookmarked: i % 23 == 0, comment: comment)
        }
    }

    /// `--demo-scale`: more cards on the sample board, across its three lists, with due dates,
    /// priorities, people, labels and checklists that vary.
    private static func demoBoardRows(_ count: Int, boardId: String, today: String, from offset: Int) -> [BoardTask] {
        let w = demoWords
        let priorities = ["none", "low", "medium", "high", "urgent", "none"]
        let people = ["u_priya", "u_marco", "u_jun"]
        return (0..<count).map { i in
            let list = i % 20 < 8 ? "l1" : (i % 20 < 13 ? "l2" : "l3")
            let title = "\(w.verbs[i % w.verbs.count]) the \(w.things[(i / w.verbs.count) % w.things.count]) #\(i + 1)"
            let due: String? = i % 4 == 3 ? nil : DueText.add((i * 5) % 41 - 10, to: today)
            let total = i % 3 == 0 ? 4 : 0
            return BoardTask(id: "\(boardId)-s\(i)", key: "TSK-\(1000 + i)", title: title, listId: list, order: Double(offset + i), done: list == "l3",
                             priority: priorities[i % priorities.count], dueDate: due, dueTime: i % 9 == 0 ? "10:30" : nil,
                             assigneeIds: i % 5 == 4 ? [] : [people[i % people.count]] + (i % 7 == 0 ? [people[(i + 1) % people.count]] : []),
                             labelIds: i % 3 == 1 ? ["lb\((i / 3) % 3 + 1)"] : (i % 6 == 0 ? ["lb1", "lb2"] : []),
                             checklistDone: total == 0 ? 0 : i % 5, checklistTotal: total == 0 ? 0 : max(4, i % 5),
                             createdAt: Date().timeIntervalSince1970 * 1000 - Double(i) * 3_600_000)
        }
    }

    private func demoDetail(_ key: String) -> TaskDetail? {
        guard let s = (home.map { $0.overdue + $0.dueToday + $0.upcoming + $0.later } ?? []).first(where: { $0.key == key || $0.id == key }) else { return nil }
        let now = Date().timeIntervalSince1970 * 1000
        let json = """
        {"id":"\(s.id)","key":"\(s.key)","title":"\(s.title)","board":"\(s.board)","board_id":"\(s.boardId)","list":"In progress","list_id":"l2","assignees":["Priya Shah","Marco Ruiz"],"priority":"\(s.priority)","labels":["Launch"],"due_date":\(s.dueDate.map { "\"\($0)\"" } ?? "null"),"due_time":\(s.dueTime.map { "\"\($0)\"" } ?? "null"),"done":false,"url":null,
         "description":"One page for the October launch: **who it's for**, the three messages, and the dates.\\n\\n- Audience and problem\\n- Key messages\\n- Channels and dates","start_date":null,"created_at":\(now - 4 * 86_400_000),"created_by":"Dana Fisk",
         "people":[{"id":"u_priya","name":"Priya Shah","color":"teal","avatar":null},{"id":"u_marco","name":"Marco Ruiz","color":"blue","avatar":null}],
         "label_tags":[{"id":"lb","name":"Launch","tone":"melon"}],
         "checklists":[{"id":"cl","title":"Brief","items":[{"id":"c1","text":"Audience and problem","done":true},{"id":"c2","text":"Three key messages","done":true},{"id":"c3","text":"Channels and dates","done":false}]}],
         "subtasks":[{"id":"s1","key":"TSK-13","title":"Pull last launch's numbers","done":true}],"blocked_by":[{"id":"s2","key":"TSK-8","title":"Final pricing decision","done":false}],"parent":null,
         "estimate_minutes":120,"tracked_minutes":75,"timer":null,"files":[{"id":"f1","name":"launch-notes.pdf","mime":"application/pdf","size":182000,"url":null}],
         "comments":[{"id":"cm1","author":{"id":"u_marco","name":"Marco Ruiz","color":"blue","avatar":null},"body":"I added the channel list. @Priya can you check the dates?","at":\(now - 3_600_000),"edited":false,"mine":false},
                     {"id":"cm2","author":{"id":"u_priya","name":"Priya Shah","color":"teal","avatar":null},"body":"Looks right. I'll finish the messages this afternoon.","at":\(now - 1_200_000),"edited":false,"mine":true}],
         "activity":[{"who":"Marco Ruiz","text":"moved this to In progress","at":\(now - 7_200_000)}],"can_edit":true}
        """
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return try? d.decode(TaskDetail.self, from: Data(json.utf8))
    }
    #endif
}

private extension NotificationsResponse {
    /// A page after the loaded rows: its new rows, and the count, reminders and cursor it brought.
    mutating func appendPage(_ fresh: [NotificationItem], from page: NotificationsResponse) {
        items.append(contentsOf: fresh)
        unread = page.unread
        reminders = page.reminders ?? reminders
        next = page.next
    }
}

private extension String {
    /// "Moved to Tomorrow" → "Moved to tomorrow"; dates like "Oct 20" stay as they are.
    func lowercasedFirstIfDay() -> String {
        ["Today", "Tomorrow", "Yesterday"].contains(self) ? lowercased() : self
    }
}
