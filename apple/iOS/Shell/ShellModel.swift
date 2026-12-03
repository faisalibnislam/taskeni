import Foundation
import Observation
import OSLog
import TaskeniKit
import UIKit
import UserNotifications
import WebKit
import WidgetKit

/// The iPhone/iPad shell's state: the account link the web app hands over (`link`), and
/// everything the shell does with it without the web view (widgets, the timer Live Activity,
/// push, the badge, Shortcuts, shared tasks). The web app at taskeni.app is the whole UI
/// (docs/CROSS_PLATFORM.md); this only adds what a page can't do.
@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    @ObservationIgnored let session = TaskeniSession()
    private(set) var server: ServerConfig
    private(set) var linkInfo: LinkInfo?
    /// A short alert over the page (a link couldn't open, a shared task couldn't be added).
    struct Notice: Equatable { var title: String; var message: String }
    var notice: Notice?

    @ObservationIgnored private(set) lazy var web = WebController(model: self)
    /// The native screens' line to the page's engine, and where they are.
    let engine = Engine()
    let nav = Navigator()
    /// The native New Task sheet.
    var quickAddOpen = false
    @ObservationIgnored private var lastWidgetTasks: [TaskSummary]?
    @ObservationIgnored private var lastWidgetRefresh: Date?

    private init() {
        server = session.server
        linkInfo = session.linkInfo
        engine.isTrusted = { [unowned self] url in self.isPageOrigin(url) }
        engine.onNavigate = { [unowned self] path in self.nav.open(path) }
        engine.onHome = { [unowned self] home in self.widgetsFromEngine(home) }
        // iPhone: the last lists show at once on the next launch, while the page starts.
        if usesNativeFrame {
            engine.snapshotDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
                .appendingPathComponent("EngineSnapshot", isDirectory: true)
            if session.isLinked && !ShellLaunch.isUITest && ShellLaunch.startURL == nil { engine.restoreSnapshot() } else { engine.clearSnapshot() }
        }
    }

    /// iPhone: the native frame (tabs, native lists, web pages under native bars). iPad: the web
    /// app's own tablet layout, its sidebar and top bar included (owner, 2026-12-03).
    let usesNativeFrame = UIDevice.current.userInterfaceIdiom == .phone

    // MARK: - where pages come from

    /// The web app's pages: the copy bundled in the app (production; docs/IOS_HYBRID_PLAN.md), or
    /// the server's (local dev, a custom server, or a build without the bundle).
    var pageBase: URL {
        if server.mode == .production && AppScheme.isAvailable && !ShellLaunch.serverPages { return AppScheme.base }
        return server.appURL
    }

    var usesBundle: Bool { pageBase == AppScheme.base }

    func pageURL(path: String) -> URL {
        ServerConfig(mode: server.mode, appURL: pageBase, apiURL: server.apiURL).appURL(path: path)
    }

    /// The page's own origin: where bridge and engine messages may come from.
    func isPageOrigin(_ url: URL) -> Bool {
        ServerConfig.origin(of: url) == ServerConfig.origin(of: pageBase)
    }

    /// Shows a page of the app: a native screen or a web page in the native frame once the app is
    /// signed in, otherwise the web view's own page (sign-in, onboarding).
    func show(path: String) {
        if engine.isReady { nav.open(path) } else { web.show(path: path) }
    }

    var isLinked: Bool { session.isLinked }

    // MARK: - bridge

    func handle(_ msg: BridgeMessage, from pageURL: URL) {
        switch msg {
        case .link(let link):
            web.endSignIn()
            do { try session.link(link, from: pageURL) } catch {
                ShellLog.shell.error("Link refused: \(error.localizedDescription, privacy: .public)")
                return
            }
            ShellLog.shell.notice("Linked to workspace \(link.workspaceId, privacy: .public)")
            refreshLinkState()
            web.installUserScripts()
            WidgetCenter.shared.reloadAllTimelines()
            // Widgets first: the notification prompt below waits for the person's answer.
            Task { await refreshWidgets(force: true) }
            Task {
                await askForNotificationsOnce()
                await PushRegistrar.shared.registerIfPossible()
            }
        case .unlinked:
            engine.signedOut()
            Task { await signedOut() }
        case .timerStarted(let info):
            ShellLog.shell.notice("Timer started on \(info.taskKey, privacy: .public)")
            Task { await TimerActivityController.shared.start(info) }
        case .timerStopped(let key):
            Task { await TimerActivityController.shared.stop(taskKey: key) }
        case .badge(let count):
            Task { await Self.setBadge(count) }
        case .authError(let message):
            web.endSignIn(error: message)
        case .appleSignIn(let nonce):
            web.beginSignIn()
            AppleSignIn.shared.start(nonce: nonce, in: web.webView.window) { [weak self] event in
                guard let self else { return }
                if case .appleCredential = event { self.web.markFinishing() } else { self.web.endSignIn() }
                self.web.send(event)
            }
        case .boards, .shell, .windowDrag, .titlebarDoubleClick:
            break // Mac window chrome.
        }
    }

    private func refreshLinkState() {
        server = session.server
        linkInfo = session.linkInfo
        CrashReporter.setWorkspace(linkInfo?.workspaceId)
    }

    /// The web app signed out: forget this device's token, empty the widgets, end the timer.
    private func signedOut() async {
        await PushRegistrar.shared.unregister()
        session.unlinkLocally()
        refreshLinkState()
        web.installUserScripts()
        SharedStore.clearSnapshot()
        lastWidgetTasks = nil
        lastWidgetRefresh = nil
        WidgetCenter.shared.reloadAllTimelines()
        await TimerActivityController.shared.endAll()
        await Self.setBadge(0)
    }

    /// Asks for notification permission once, right after the first sign-in on this device: the
    /// moment the person has just chosen to use Taskeni here. Later changes go through Settings.
    private func askForNotificationsOnce() async {
        let key = "askedForNotifications"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .notDetermined else { return }
        await PushRegistrar.shared.enable()
    }

    // MARK: - opening things

    /// `taskeni://…`, a taskeni.app link (universal link, notification, Handoff), or the sign-in callback.
    func open(_ url: URL) {
        if OAuthSignIn.shared.handleCallback(url) { return }
        if url.scheme == "http" || url.scheme == "https" {
            if server.isAppOrigin(url) { show(path: Self.pathAndQuery(of: url)) } else { web.safariURL = url }
            return
        }
        guard let link = DeepLink(url: url) else { return }
        switch link {
        case .quickAdd: newTask()
        case .openPath(let path): show(path: path)
        case .openTask(let key): Task { await openTask(key) }
        case .addTask(let title, let description): Task { await addSharedTask(title: title, description: description) }
        }
    }

    func openTask(_ key: String) async {
        guard let api = session.api() else { show(path: "/home"); return }
        do {
            let task = try await api.task(key)
            show(path: Self.pathAndQuery(of: server.taskURL(boardId: task.boardId, taskId: task.id)))
        } catch {
            notice = Notice(title: String(localized: "Couldn't Open \(key)"), message: error.localizedDescription)
        }
    }

    /// New Task (Quick Add widget, Control Center, home-screen action, the + buttons): the native
    /// sheet once signed in, otherwise the web app's own dialog.
    func newTask() {
        if engine.isReady { quickAddOpen = true } else { web.newTask() }
    }

    /// A task from the share extension's "Open in Taskeni" hand-off: added through the API on the
    /// default board, then opened.
    private func addSharedTask(title: String, description: String?) async {
        do {
            let api = try session.requireAPI()
            var board = session.prefs.defaultBoardID
            if board == nil { board = try await api.boards().boards.first?.id }
            guard let board else {
                notice = Notice(title: String(localized: "No Board Yet"), message: String(localized: "Make a board in Taskeni first, then share again."))
                return
            }
            let task = try await api.createTask(NewTask(board: board, title: title, description: description))
            show(path: Self.pathAndQuery(of: server.taskURL(boardId: task.boardId, taskId: task.id)))
            await refreshWidgets(force: true)
        } catch {
            notice = Notice(title: String(localized: "Couldn't Add the Shared Task"), message: error.localizedDescription)
        }
    }

    static func pathAndQuery(of url: URL) -> String {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return "/" }
        var p = c.percentEncodedPath.isEmpty ? "/" : c.percentEncodedPath
        if let q = c.percentEncodedQuery, !q.isEmpty { p += "?" + q }
        if let f = c.percentEncodedFragment, !f.isEmpty { p += "#" + f }
        return p
    }

    // MARK: - widgets and badge

    /// Saves what the widgets show (tasks due today and overdue) from the API, and reloads them
    /// only when that changed, so the widgets' refresh budget isn't spent for nothing.
    func refreshWidgets(force: Bool = false) async {
        // Coming back to the app often shouldn't mean a request each time; the widgets trust a
        // snapshot for 10 minutes and fetch for themselves after that.
        if !force, let last = lastWidgetRefresh, Date().timeIntervalSince(last) < 120 { return }
        guard let api = session.api() else {
            ShellLog.shell.notice("Widget refresh skipped: not linked (linkInfo \(self.session.linkInfo != nil, privacy: .public))")
            return
        }
        let home: HomeData
        do { home = try await api.home() } catch {
            ShellLog.shell.error("Widget refresh failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        lastWidgetRefresh = Date()
        let tasks = home.overdue + home.dueToday
        SharedStore.saveSnapshot(WidgetSnapshot(today: home.today, tasks: tasks, appURL: server.appURL))
        guard tasks != lastWidgetTasks else { return }
        lastWidgetTasks = tasks
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The widgets' snapshot from the page's own Home data (iPhone, while the app runs): overdue and
    /// due today, the same tasks the REST refresh picks. Reloads the widgets only when that changed.
    private func widgetsFromEngine(_ home: HomeFeed) {
        guard isLinked else { return }
        let tasks = (home.overdue + home.dueToday).filter { !$0.done }.map { row in
            TaskSummary(id: row.id, key: row.key ?? "", title: row.title, board: row.boardName, boardId: row.boardId,
                        list: row.listName ?? "", assignees: row.assignees.map(\.name), priority: row.priority ?? "none",
                        dueDate: row.due, done: row.done, url: server.appURL(path: row.path).absoluteString)
        }
        lastWidgetRefresh = Date()
        guard tasks != lastWidgetTasks else { return }
        lastWidgetTasks = tasks
        SharedStore.saveSnapshot(WidgetSnapshot(today: home.date, tasks: tasks, appURL: server.appURL))
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The app icon badge, only when notifications are allowed (never triggers a permission prompt).
    static func setBadge(_ count: Int) async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        try? await UNUserNotificationCenter.current().setBadgeCount(count)
    }
}

enum ShellLog {
    static let shell = Logger(subsystem: "app.taskeni.ios", category: "shell")
}

/// Launch arguments for tests and screenshots (Debug and UI tests only change where the shell points).
enum ShellLaunch {
    static let arguments = ProcessInfo.processInfo.arguments
    static var isUITest: Bool { arguments.contains("--ui-test") }

    /// `--server-pages`: load the web app from the server even when the build bundles it (debugging).
    static var serverPages: Bool { arguments.contains("--server-pages") }

    /// `--start-url <url>`: load this page instead of the server's app URL (tests, screenshots).
    static var startURL: URL? {
        guard let i = arguments.firstIndex(of: "--start-url"), i + 1 < arguments.count else { return nil }
        return URL(string: arguments[i + 1])
    }
}
