import Foundation
import Observation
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
    /// A short message shown over the page (a shared task was added, a link couldn't open).
    var notice: String?

    @ObservationIgnored private(set) lazy var web = WebController(model: self)
    @ObservationIgnored private var lastWidgetTasks: [TaskSummary]?

    private init() {
        server = session.server
        linkInfo = session.linkInfo
    }

    var isLinked: Bool { session.isLinked }

    // MARK: - bridge

    func handle(_ msg: BridgeMessage, from pageURL: URL) {
        switch msg {
        case .link(let link):
            web.endSignIn()
            do { try session.link(link, from: pageURL) } catch { return }
            refreshLinkState()
            web.installUserScripts()
            WidgetCenter.shared.reloadAllTimelines()
            Task {
                await askForNotificationsOnce()
                await PushRegistrar.shared.registerIfPossible()
                await refreshWidgets()
            }
        case .unlinked:
            Task { await signedOut() }
        case .timerStarted(let info):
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
    }

    /// The web app signed out: forget this device's token, empty the widgets, end the timer.
    private func signedOut() async {
        await PushRegistrar.shared.unregister()
        session.unlinkLocally()
        refreshLinkState()
        web.installUserScripts()
        SharedStore.clearSnapshot()
        lastWidgetTasks = nil
        WidgetCenter.shared.reloadAllTimelines()
        await TimerActivityController.shared.endAll()
        await Self.setBadge(0)
    }

    /// Asks for notification permission once, right after the first sign-in on this device: the
    /// moment the person has just chosen to use Taskeni here. Later changes go through Settings.
    private func askForNotificationsOnce() async {
        let key = "askedForNotifications"
        guard !UserDefaults.standard.bool(forKey: key), !ShellLaunch.isUITest else { return }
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
            if server.isAppOrigin(url) { web.show(path: Self.pathAndQuery(of: url)) } else { web.safariURL = url }
            return
        }
        guard let link = DeepLink(url: url) else { return }
        switch link {
        case .quickAdd: newTask()
        case .openPath(let path): web.show(path: path)
        case .openTask(let key): Task { await openTask(key) }
        case .addTask(let title, let description): Task { await addSharedTask(title: title, description: description) }
        }
    }

    func openTask(_ key: String) async {
        guard let api = session.api() else { web.show(path: "/home"); return }
        do {
            let task = try await api.task(key)
            web.show(path: Self.pathAndQuery(of: server.taskURL(boardId: task.boardId, taskId: task.id)))
        } catch {
            notice = String(localized: "Couldn't open \(key). \(error.localizedDescription)")
        }
    }

    /// The web app's own new-task dialog (Quick Add widget, Control Center, home-screen action).
    func newTask() { web.newTask() }

    /// A task from the share extension's "Open in Taskeni" hand-off: added through the API on the
    /// default board, then opened.
    private func addSharedTask(title: String, description: String?) async {
        do {
            let api = try session.requireAPI()
            var board = session.prefs.defaultBoardID
            if board == nil { board = try await api.boards().boards.first?.id }
            guard let board else { notice = String(localized: "Make a board first, then share again."); return }
            let task = try await api.createTask(NewTask(board: board, title: title, description: description))
            web.show(path: Self.pathAndQuery(of: server.taskURL(boardId: task.boardId, taskId: task.id)))
            await refreshWidgets()
        } catch {
            notice = String(localized: "Couldn't add the shared task. \(error.localizedDescription)")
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
    func refreshWidgets() async {
        guard let api = session.api(), !ShellLaunch.isUITest else { return }
        guard let home = try? await api.home() else { return }
        let tasks = home.overdue + home.dueToday
        SharedStore.saveSnapshot(WidgetSnapshot(today: home.today, tasks: tasks, appURL: server.appURL))
        guard tasks != lastWidgetTasks else { return }
        lastWidgetTasks = tasks
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The app icon badge, only when notifications are allowed (never triggers a permission prompt).
    static func setBadge(_ count: Int) async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        try? await UNUserNotificationCenter.current().setBadgeCount(count)
    }
}

/// Launch arguments for tests and screenshots (Debug and UI tests only change where the shell points).
enum ShellLaunch {
    static let arguments = ProcessInfo.processInfo.arguments
    static var isUITest: Bool { arguments.contains("--ui-test") }

    /// `--start-url <url>`: load this page instead of the server's app URL (tests, screenshots).
    static var startURL: URL? {
        guard let i = arguments.firstIndex(of: "--start-url"), i + 1 < arguments.count else { return nil }
        return URL(string: arguments[i + 1])
    }
}
