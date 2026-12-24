import Foundation
import TaskeniKit
import UIKit
import UserNotifications
import WidgetKit

/// Everything around the screens: links, notifications, the badge, widgets and the timer's Live
/// Activity. What the app does with its account outside its own window.
extension AppModel {
    /// Something to open once the signed-in app is on screen (AppShell takes it from `pending`).
    enum Pending: Equatable {
        case path(String)
        /// A task by its key (TSK-42) or id.
        case task(String)
        case newTask
        /// A task handed over by the share extension.
        case share(title: String, description: String?)
    }

    /// `taskeni://…`, or an app.taskeni.app link (universal link, notification, widget, Shortcuts).
    func open(_ url: URL) {
        if url.scheme == "http" || url.scheme == "https" {
            if server.isAppOrigin(url), let token = InviteLink.token(in: url.path) { InviteLink.shared.open(token); return }
            if server.isAppOrigin(url) { pending = .path(Self.pathAndQuery(of: url)) } else { UIApplication.shared.open(url) }
            return
        }
        guard let link = DeepLink(url: url) else { return }
        switch link {
        case .quickAdd: pending = .newTask
        case .openPath(let path):
            if let token = InviteLink.token(in: path) { InviteLink.shared.open(token) } else { pending = .path(path) }
        case .openTask(let key): pending = .task(key)
        case .addTask(let title, let description): pending = .share(title: title, description: description)
        }
    }

    static func pathAndQuery(of url: URL) -> String {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return "/" }
        var p = c.percentEncodedPath.isEmpty ? "/" : c.percentEncodedPath
        if let q = c.percentEncodedQuery, !q.isEmpty { p += "?" + q }
        // "#c-<comment>": where in the task to land.
        if let f = c.percentEncodedFragment, !f.isEmpty { p += "#" + f }
        return p
    }

    /// The app came to the front: reconnect, and bring the widgets and push registration up to date.
    func becameActive() async {
        guard let engine, !engine.isDemo else { return }
        engine.resume()
        await refreshWidgets()
        await PushRegistrar.shared.registerIfPossible()
    }

    /// Asks for notification permission once, right after the first sign-in on this device.
    /// Later changes go through Settings › Notifications.
    func askForNotificationsOnce() async {
        let key = "askedForNotifications"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .notDetermined else { return }
        await PushRegistrar.shared.enable()
    }

    /// Saves what the widgets show (my tasks due today and overdue) and reloads them only when that
    /// changed, so their refresh budget isn't spent for nothing.
    func refreshWidgets(force: Bool = false) async {
        if !force, let last = lastWidgetRefresh, Date().timeIntervalSince(last) < 120 { return }
        guard let api = session.api(), let home = try? await api.home() else { return }
        lastWidgetRefresh = Date()
        let tasks = home.overdue + home.dueToday
        SharedStore.saveSnapshot(WidgetSnapshot(today: home.today, tasks: tasks, appURL: server.appURL))
        guard force || tasks != lastWidgetTasks else { return }
        lastWidgetTasks = tasks
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// What this device keeps for the signed-in account outside the app, gone at sign-out.
    func clearSystemState() async {
        await PushRegistrar.shared.unregister()
        SharedStore.clearSnapshot()
        lastWidgetTasks = nil
        lastWidgetRefresh = nil
        WidgetCenter.shared.reloadAllTimelines()
        await TimerActivityController.shared.endAll()
        await Self.setBadge(0)
    }

    /// The app icon badge, only when notifications are allowed (never triggers a permission prompt).
    static func setBadge(_ count: Int) async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        try? await UNUserNotificationCenter.current().setBadgeCount(count)
    }

    /// My running timer (`task.timer = { userId, startedAt }`), as the Live Activity shows it.
    static func runningTimer(_ s: AppState) -> TimerInfo? {
        guard let t = s.tasks.values.first(where: { $0.doc("timer").str("userId") == s.userId && !s.userId.isEmpty }),
              let start = t.doc("timer").num("startedAt") else { return nil }
        return TimerInfo(taskKey: t.string("key"), taskTitle: t.string("title"), boardName: s.boards[t.string("boardId")]?.str("name"),
                         startedAt: Date(timeIntervalSince1970: start / 1000))
    }

    /// Starts, moves or ends the Lock Screen timer to match the store.
    func syncTimer(_ timer: TimerInfo?) {
        Task {
            if let timer { await TimerActivityController.shared.start(timer) } else { await TimerActivityController.shared.endAll() }
        }
    }
}
