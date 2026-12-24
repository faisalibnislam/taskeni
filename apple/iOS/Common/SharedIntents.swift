import AppIntents
import Foundation
import TaskeniKit
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

// Intents used by widgets, Controls and the Live Activity. Compiled into both the app and the
// widget extension; `perform()` runs in the app process (openAppWhenRun / LiveActivityIntent).

/// Opens the app on the native quick-add sheet (Quick Add widget and Control Center control).
struct OpenQuickAddIntent: AppIntent {
    static let title: LocalizedStringResource = "Quick Add Task"
    static let description = IntentDescription("Opens Taskeni's quick-add sheet.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .taskeniShowQuickAdd, object: nil) }
        return .result()
    }
}

/// What stops the timer in the app (`TaskTimerStop` sets it at launch). The widget extension compiles
/// this file too, but never runs the intent.
@MainActor
enum TimerStopHandler {
    static var run: (@MainActor @Sendable (String) async -> Void)?
}

/// The Live Activity's Stop button. Runs in the app's process (a `LiveActivityIntent`): ends the
/// activity right away, then stops the timer in the app's store, which logs the time.
struct StopTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Timer"
    static let description = IntentDescription("Stops the Taskeni time-tracking timer.")
    static let isDiscoverable = false

    @Parameter(title: "Task Key")
    var taskKey: String

    init() {}
    init(taskKey: String) { self.taskKey = taskKey }

    func perform() async throws -> some IntentResult {
        let key = taskKey
        #if canImport(ActivityKit)
        for activity in Activity<TimerActivityAttributes>.activities where activity.attributes.taskKey == key {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        #endif
        await TimerStopHandler.run?(key)
        return .result()
    }
}

/// Interactive widgets: tick a task done right on the Home Screen. Runs in the widget's process
/// with the shared token (App Group keychain), then refreshes every Taskeni widget.
struct WidgetCompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete Task"
    static let isDiscoverable = false

    @Parameter(title: "Task Key")
    var key: String

    init() {}
    init(key: String) { self.key = key }

    func perform() async throws -> some IntentResult {
        // Show it done straight away, then confirm with the server.
        if var snap = SharedStore.loadSnapshot(), let i = snap.tasks.firstIndex(where: { $0.key == key }) {
            snap.tasks[i].done = true
            SharedStore.saveSnapshot(snap)
        }
        _ = try await TaskeniSession().requireAPI().setDone(key, true)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
