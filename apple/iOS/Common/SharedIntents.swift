import AppIntents
import Foundation
import TaskeniKit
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

/// The Live Activity's Stop button. Ends the activity right away and asks the web app to stop the
/// timer. If the web view is suspended, the stop event is delivered when the app is next active.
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
        await MainActor.run { NotificationCenter.default.post(name: .taskeniStopTimer, object: key) }
        #if canImport(ActivityKit)
        for activity in Activity<TimerActivityAttributes>.activities where activity.attributes.taskKey == key {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        #endif
        return .result()
    }
}
