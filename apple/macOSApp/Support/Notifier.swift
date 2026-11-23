import AppKit
import TaskeniKit
@preconcurrency import UserNotifications

/// Local notifications: download finished, task created from the share extension, morning summary.
///
/// The web app's Web Push needs a service worker, which WKWebView doesn't run, so push
/// notifications from the web app don't arrive in this app. These local notifications are the
/// native replacement for the bits the Mac app can see itself.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    enum Kind: String { case download, created, summary, error }

    /// Called when someone clicks a notification: a deep link or a file to reveal.
    var onOpenLink: ((DeepLinkTarget) -> Void)?

    enum DeepLinkTarget {
        case url(URL)
        case file(URL)
    }

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    func activate() {
        center.delegate = self
        // Server pushes use category TASK with a "Mark done" action.
        let done = UNNotificationAction(identifier: PushPayload.doneAction, title: "Mark done", options: [.authenticationRequired])
        center.setNotificationCategories([UNNotificationCategory(identifier: PushPayload.taskCategory, actions: [done], intentIdentifiers: [])])
    }

    /// Asks once; later calls return the current answer without a prompt.
    func requestAuthorization() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional: return true
        case .denied: return false
        default:
            // Sample data (tests, screenshots) never puts the system prompt over the window.
            if ProcessInfo.processInfo.arguments.contains("--demo-data") { return false }
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    func post(_ kind: Kind, title: String, body: String, link: URL? = nil, file: URL? = nil, identifier: String = UUID().uuidString) {
        Task {
            guard await requestAuthorization() else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.threadIdentifier = kind.rawValue
            var info: [String: String] = ["kind": kind.rawValue]
            if let link { info["link"] = link.absoluteString }
            if let file { info["file"] = file.path }
            content.userInfo = info
            if kind != .summary { content.sound = nil } else { content.sound = .default }
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            try? await center.add(request)
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let link = (info["link"] as? String).flatMap(URL.init(string:))
        let file = (info["file"] as? String).map { URL(fileURLWithPath: $0) }
        let path = PushPayload.path(from: info)
        let taskKey = PushPayload.taskKey(from: info)
        let action = response.actionIdentifier
        if action == PushPayload.doneAction, let taskKey {
            _ = try? await TaskeniSession().requireAPI().setDone(taskKey, true)
            return
        }
        await MainActor.run {
            if let file { self.onOpenLink?(.file(file)) }
            else if let path { self.onOpenLink?(.url(DeepLink.openPath(path).url)) }
            else if let link { self.onOpenLink?(.url(link)) }
        }
    }
}

/// Posts "N tasks due today" once a day at the configured time, using GET /tasks?mine=1&due=today.
/// Runs while the app is running (it lives in the menu bar); if the Mac was asleep at that time,
/// it catches up on wake the same day.
@MainActor
final class DailySummaryScheduler {
    private var timer: Timer?
    private let state: AppState
    private var wakeObserver: NSObjectProtocol?

    init(state: AppState = .shared) {
        self.state = state
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reschedule() }
        }
    }

    func reschedule() {
        timer?.invalidate()
        timer = nil
        let prefs = state.prefs
        guard prefs.summaryEnabled else { return }
        let now = Date()
        let today = QuickAdd.today(now: now)
        let fireToday = Self.fireDate(on: now, minutes: prefs.summaryMinutes)
        if fireToday <= now && prefs.summaryLastSent != today {
            // Missed today's time (asleep or app just launched) — send now, if still the same day.
            Task { await self.send() }
        }
        let next = fireToday > now ? fireToday : Self.fireDate(on: now.addingTimeInterval(86_400), minutes: prefs.summaryMinutes)
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                Task { await self?.send() }
                self?.reschedule()
            }
        }
        t.tolerance = 30
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    static func fireDate(on day: Date, minutes: Int) -> Date {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        return cal.date(byAdding: .minute, value: minutes, to: start) ?? start
    }

    func send(force: Bool = false) async {
        let prefs = state.prefs
        let today = QuickAdd.today()
        guard force || (prefs.summaryEnabled && prefs.summaryLastSent != today) else { return }
        guard let api = state.session.api() else { return }
        let account = state.linkInfo?.workspaceId
        do {
            let response = try await api.myTasks(due: .today)
            guard account == state.linkInfo?.workspaceId else { return }
            prefs.summaryLastSent = today
            let open = response.tasks.filter { !$0.done }
            let overdue = open.filter { ($0.dueDate ?? today) < (response.today ?? today) }.count
            let title: String
            let body: String
            if open.isEmpty {
                title = "Nothing due today"
                body = "Your Taskeni list is clear."
            } else {
                title = open.count == 1 ? "1 task due today" : "\(open.count) tasks due today"
                var lines = open.prefix(3).map { "• \($0.title)" }
                if open.count > 3 { lines.append("and \(open.count - 3) more") }
                if overdue > 0 { lines.insert("\(overdue) overdue", at: 0) }
                body = lines.joined(separator: "\n")
            }
            Notifier.shared.post(.summary, title: title, body: body, link: DeepLink.openPath("/my").url, identifier: "daily-summary-\(today)")
            await state.refreshHome()
        } catch {
            // Try again at the next wake / launch; don't nag with an error notification.
        }
    }
}
