import AppKit
import Observation
import SwiftUI
import TaskeniKit

/// What the menu bar item and its panel show, read from `AppState` (Home's overdue, today and
/// upcoming tasks; the Inbox) and `TimerStore` (the running timer). The panel and the status item
/// read this one model, so a refresh or a finished timer updates both.
@MainActor
@Observable
final class MenuBarModel {
    enum Tab: String, CaseIterable, Identifiable {
        case today, upcoming, inbox
        var id: String { rawValue }
        var title: String {
            switch self {
            case .today: String(localized: "Today")
            case .upcoming: String(localized: "Upcoming")
            case .inbox: String(localized: "Inbox")
            }
        }
        /// ⌃⌘1–3 (⌘1–5 are the board views and ⌥⌘1–9 the boards in the main menu).
        var shortcut: KeyEquivalent { KeyEquivalent(Character(String((Tab.allCases.firstIndex(of: self) ?? 0) + 1))) }
    }

    let state: AppState
    var tab: Tab {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: Self.tabKey) }
    }
    /// Bumped to ask the quick-add field for focus (after the popover's window is key).
    private(set) var focusRequest = 0
    private(set) var isRefreshing = false
    #if DEBUG
    /// `--menubar-timer`: a timer as if one ran on TSK-12, for screenshots without a server.
    var demoTimer: TimerStore.Running?
    /// `--menubar-signed-out`: the signed-out panel over sample data.
    var demoSignedOut = false
    #endif

    private static let tabKey = "menuBarTab"

    init(state: AppState) {
        self.state = state
        tab = Tab(rawValue: UserDefaults.standard.string(forKey: Self.tabKey) ?? "") ?? .today
    }

    // MARK: account and timer

    var isSignedIn: Bool {
        #if DEBUG
        if demoSignedOut { return false }
        #endif
        return state.isLinked
    }

    var workspaceName: String? { state.home?.workspace.name ?? state.linkInfo?.workspaceName }

    var timer: TimerStore.Running? {
        #if DEBUG
        if let demoTimer { return demoTimer }
        #endif
        return TimerStore.shared.running
    }

    func stopTimer() async {
        #if DEBUG
        if demoTimer != nil {
            Motion.perform { demoTimer = nil }
            return
        }
        #endif
        guard let running = TimerStore.shared.running else { return }
        do {
            let minutes = try await TimerStore.shared.stop()
            let logged = minutes.map(TimerStore.format) ?? ""
            Notifier.shared.post(.created, title: String(localized: "Timer Stopped"),
                                 body: logged.isEmpty ? running.key : String(localized: "Logged \(logged) on \(running.key)"),
                                 link: DeepLink.openTask(running.key).url)
        } catch {
            Notifier.shared.post(.error, title: String(localized: "Couldn't Stop the Timer"), body: state.message(for: error))
        }
    }

    // MARK: lists

    var today: String { state.today }

    /// Overdue first (oldest first, as Home sends them), then due today.
    var overdue: [TaskSummary] { state.home?.overdue ?? [] }
    var dueToday: [TaskSummary] { state.home?.dueToday ?? [] }

    /// The next 7 days after today, grouped by day.
    var upcomingDays: [(day: String, tasks: [TaskSummary])] {
        Self.upcomingDays(state.home?.upcoming ?? [], today: today)
    }

    /// Recent updates, newest first, not archived.
    var inbox: [NotificationItem] {
        Array((state.inbox?.items ?? []).filter { $0.archived != true }.sorted { $0.at > $1.at }.prefix(40))
    }

    var hasLoaded: Bool { state.home != nil }
    var error: String? { state.homeError }

    func count(_ tab: Tab) -> Int {
        switch tab {
        case .today: Self.openCount(overdue + dueToday)
        case .upcoming: Self.openCount(upcomingDays.flatMap(\.tasks))
        case .inbox: state.unread
        }
    }

    var doneToday: Int { state.home?.counts.doneToday ?? 0 }

    // MARK: actions

    func refresh() async {
        guard isSignedIn, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await state.refreshAll()
    }

    func requestFocus() { focusRequest += 1 }

    /// Opens a task in the front Taskeni window's panel.
    func open(_ key: String, focus: String? = nil) {
        MacAppDelegate.shared?.inFrontWindow { $0.openTask(key, focus: focus) }
    }

    /// Opens an update: marks it read, then opens its task (at the comment), or the Inbox.
    func open(_ n: NotificationItem) {
        if !n.read { state.setInboxFlag(.read, ids: [n.id], value: true) }
        if let task = n.task {
            open(task.key.isEmpty ? task.id : task.key, focus: InboxModel.focus(n))
        } else {
            MacAppDelegate.shared?.inFrontWindow { $0.go(.inbox) }
        }
    }

    func taskLink(_ task: TaskSummary) -> String {
        state.taskURL(task.boardId, task.id).absoluteString
    }

    // MARK: pure helpers (unit-tested)

    static func openCount(_ tasks: [TaskSummary]) -> Int { tasks.filter { !$0.done }.count }

    static func upcomingDays(_ tasks: [TaskSummary], today: String) -> [(day: String, tasks: [TaskSummary])] {
        let limit = MenuDueDay.adding(7, to: today)
        let soon = tasks.filter { ($0.dueDate ?? "") > today && ($0.dueDate ?? "") <= limit }
        let byDay = Dictionary(grouping: soon) { $0.dueDate ?? "" }
        return byDay.keys.sorted().map { ($0, byDay[$0] ?? []) }
    }

    /// The status item's title while a timer runs: "TSK-12 0:42", "TSK-12 1:02:03".
    static func timerTitle(key: String, elapsed: TimeInterval) -> String {
        let s = max(0, Int(elapsed))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        let clock = h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
        return key.isEmpty ? clock : "\(key) \(clock)"
    }

    /// The line an update reads as: "Marco mentioned you", "Reminder for you", or the server's text.
    static func line(_ n: NotificationItem) -> String {
        let actor = n.actor?.name ?? ""
        guard n.task != nil else { return actor.isEmpty ? n.text : "\(actor) \(n.text)" }
        switch n.kind {
        case "comment": return String(localized: "\(actor) commented")
        case "mention": return String(localized: "\(actor) mentioned you")
        case "assigned": return String(localized: "\(actor) assigned you")
        case "nudge": return String(localized: "\(actor) nudged you about this")
        case "reminder": return String(localized: "Reminder for you")
        case "deadline": return n.text.prefix(1).uppercased() + n.text.dropFirst()
        default: return actor.isEmpty ? n.text : "\(actor) \(n.text)"
        }
    }
}

/// Due dates as the API sends them ("yyyy-MM-dd", local days): moving them and naming them.
enum MenuDueDay {
    private static let iso: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(_ day: String) -> Date? { iso.date(from: day) }
    static func string(_ date: Date) -> String { iso.string(from: date) }

    static func adding(_ days: Int, to day: String) -> String {
        guard let d = date(day), let next = Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: d) else { return day }
        return string(next)
    }

    /// The Monday after `day` (a week on when `day` is a Monday).
    static func nextWeek(from day: String) -> String {
        guard let d = date(day) else { return day }
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: d) // 1 = Sunday
        let ahead = (9 - weekday) % 7
        return adding(ahead == 0 ? 7 : ahead, to: day)
    }

    /// "Tomorrow", "Friday" within the week, else "Mon 10 Nov".
    static func name(_ day: String, today: String) -> String {
        guard let d = date(day), let t = date(today) else { return day }
        let diff = Calendar(identifier: .gregorian).dateComponents([.day], from: t, to: d).day ?? 0
        switch diff {
        case 0: return String(localized: "Today")
        case 1: return String(localized: "Tomorrow")
        case -1: return String(localized: "Yesterday")
        case 2...6: return d.formatted(.dateTime.weekday(.wide))
        default: return short(day)
        }
    }

    /// "Mon 10 Nov" for menus.
    static func short(_ day: String) -> String {
        date(day)?.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) ?? day
    }
}

#if DEBUG
extension MenuBarModel {
    /// Debug launch arguments for screenshots and UI tests (with `--demo-data`).
    func applyDebugArguments() {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--menubar-tab"), i + 1 < args.count, let t = Tab(rawValue: args[i + 1]) { tab = t }
        if args.contains("--menubar-timer") {
            demoTimer = TimerStore.Running(taskId: "t12", key: "TSK-12", title: "Write the launch brief", board: "Marketing",
                                           startedAt: Date().addingTimeInterval(-(42 * 60 + 17)))
        }
        if args.contains("--menubar-signed-out") { demoSignedOut = true }
    }

    /// `--type-size xxxLarge` (Debug), as the main windows read it.
    static var debugTypeSize: DynamicTypeSize? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--type-size"), i + 1 < args.count else { return nil }
        let sizes: [String: DynamicTypeSize] = ["large": .large, "xLarge": .xLarge, "xxLarge": .xxLarge, "xxxLarge": .xxxLarge,
                                                "accessibility1": .accessibility1, "accessibility3": .accessibility3, "accessibility5": .accessibility5]
        return sizes[args[i + 1]]
    }
}
#endif

extension View {
    /// The Debug `--type-size` for views hosted outside the main windows (the menu bar panel, the
    /// quick-add bar).
    @ViewBuilder
    func menuBarDebugTypeSize() -> some View {
        #if DEBUG
        if let size = MenuBarModel.debugTypeSize { dynamicTypeSize(size) } else { self }
        #else
        self
        #endif
    }
}
