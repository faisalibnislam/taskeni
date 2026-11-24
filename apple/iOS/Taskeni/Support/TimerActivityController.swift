import ActivityKit
import Foundation
import OSLog
import TaskeniKit

/// Starts and ends the time-tracking Live Activity from the web app's `timer` bridge messages.
@MainActor
final class TimerActivityController {
    static let shared = TimerActivityController()
    private static let log = Logger(subsystem: "app.taskeni.ios", category: "timer")

    func start(_ info: TimerInfo) async {
        await endAll(except: info.taskKey)
        if Activity<TimerActivityAttributes>.activities.contains(where: { $0.attributes.taskKey == info.taskKey }) {
            Self.log.notice("Timer Live Activity already running for \(info.taskKey, privacy: .public)")
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            Self.log.notice("Live Activities are off for Taskeni")
            return
        }
        let attributes = TimerActivityAttributes(taskKey: info.taskKey, taskTitle: info.taskTitle, boardName: info.boardName)
        let content = ActivityContent(state: TimerActivityAttributes.ContentState(startedAt: info.startedAt), staleDate: nil)
        do {
            let activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            Self.log.notice("Timer Live Activity started: \(activity.id, privacy: .public) state \(String(describing: activity.activityState), privacy: .public)")
        } catch {
            Self.log.error("Couldn't start the timer Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    func stop(taskKey: String?) async {
        for activity in Activity<TimerActivityAttributes>.activities where taskKey == nil || activity.attributes.taskKey == taskKey {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    func endAll(except key: String? = nil) async {
        for activity in Activity<TimerActivityAttributes>.activities where activity.attributes.taskKey != key {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
