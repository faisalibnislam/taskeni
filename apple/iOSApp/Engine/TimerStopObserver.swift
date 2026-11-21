import Foundation
import TaskeniKit
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Stops the time-tracking timer when the Live Activity's Stop button runs `StopTimerIntent`.
///
/// The intent is a `LiveActivityIntent`, so it runs in the app's process (launching it in the
/// background if needed) and posts `.taskeniStopTimer` with the task key. This stops the running
/// timer through `TimerStore` (which logs the time and ends the activity), unless the timer has
/// moved to another task since.
///
/// Call `TimerStopObserver.install()` once, as early as possible at launch (the app's `init`), so
/// a background launch from the Lock Screen still sees the notification.
@MainActor
enum TimerStopObserver {
    private static var observer: (any NSObjectProtocol)?

    static func install() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .taskeniStopTimer, object: nil, queue: .main) { note in
            let key = note.object as? String
            MainActor.assumeIsolated { stop(key) }
        }
    }

    /// Stops the timer running on `key` (or whatever runs, when no key is given).
    static func stop(_ key: String?) {
        Task {
            let store = TimerStore.shared
            if store.running == nil { await store.refresh() }
            guard let running = store.running else { return }
            if let key, !key.isEmpty, running.key != key { return }
            do {
                if let minutes = try await store.stop() {
                    AppState.shared.toast = ToastMessage(text: String(localized: "Timer stopped. \(TimerStore.format(minutes)) logged."), icon: "timer")
                }
            } catch {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't stop the timer. Open the task and try again."), icon: "triangle-alert", isError: true)
            }
        }
    }

    #if DEBUG
    /// Screenshot and test helpers for the extensions (Debug, `--demo-data --section <name>`):
    /// - `live-activity`: starts the timer Live Activity on a sample task.
    /// - `widgets`, `widgets-empty`, `widgets-stale`, `widgets-signed-out`: writes a sample "due
    ///   today" snapshot for the widgets (or an empty one, a two-hour-old one the widgets can't
    ///   refresh, or clears it) and reloads them.
    /// - `share-demo`, `share-signed-out`: the share extension shows sample boards (and adds
    ///   nothing), or its real signed-out state.
    static func applyDemoSection(_ name: String) {
        switch name {
        case "live-activity":
            Task {
                await TimerActivityController.shared.start(TimerInfo(
                    taskKey: "TSK-42", taskTitle: String(localized: "Draft the onboarding email series"),
                    boardName: "Marketing", startedAt: Date().addingTimeInterval(-(23 * 60 + 17))))
            }
        case "share-demo": SharedStore.defaults.set(true, forKey: "debug.shareDemo")
        case "share-signed-out": SharedStore.defaults.removeObject(forKey: "debug.shareDemo")
        case "widgets-empty": writeDemoSnapshot("empty")
        case "widgets-stale": writeDemoSnapshot("stale")
        case "widgets-signed-out": writeDemoSnapshot("signed-out")
        default: writeDemoSnapshot("full")
        }
    }

    private static func writeDemoSnapshot(_ mode: String) {
        let today = QuickAdd.today()
        let yesterday: String = {
            let d = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
            let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
            return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }()
        switch mode {
        case "signed-out":
            SharedStore.clearSnapshot()
        case "empty":
            SharedStore.saveSnapshot(WidgetSnapshot(today: today, tasks: [], appURL: ServerConfig.production.appURL))
        default:
            let tasks = [
                TaskSummary(id: "d1", key: "TSK-9", title: String(localized: "Send the March invoices"), board: "Operations", boardId: "b1", priority: "high", dueDate: yesterday),
                TaskSummary(id: "d2", key: "TSK-12", title: String(localized: "Write the launch brief"), board: "Marketing", boardId: "b2", dueDate: today, dueTime: "10:00"),
                TaskSummary(id: "d3", key: "TSK-15", title: String(localized: "Review the pricing page copy"), board: "Website", boardId: "b3", dueDate: today, dueTime: "14:30"),
                TaskSummary(id: "d4", key: "TSK-18", title: String(localized: "Book the venue for the team offsite"), board: "Operations", boardId: "b1", dueDate: today),
                TaskSummary(id: "d5", key: "TSK-21", title: String(localized: "Reply to the design feedback"), board: "Website", boardId: "b3", dueDate: today),
                TaskSummary(id: "d6", key: "TSK-23", title: String(localized: "Plan next week's sprint"), board: "Engineering", boardId: "b4", dueDate: today),
            ]
            let age: TimeInterval = mode == "stale" ? 2 * 3600 : 0
            SharedStore.saveSnapshot(WidgetSnapshot(updatedAt: Date().addingTimeInterval(-age), today: today, tasks: tasks, appURL: ServerConfig.production.appURL))
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
    #endif
}
