import ActivityKit
import Foundation
import TaskeniKit

/// Starts and ends the time-tracking Live Activity from the web app's `timer` bridge messages.
@MainActor
final class TimerActivityController {
    static let shared = TimerActivityController()

    func start(_ info: TimerInfo) async {
        await endAll(except: info.taskKey)
        if Activity<TimerActivityAttributes>.activities.contains(where: { $0.attributes.taskKey == info.taskKey }) { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = TimerActivityAttributes(taskKey: info.taskKey, taskTitle: info.taskTitle, boardName: info.boardName)
        let content = ActivityContent(state: TimerActivityAttributes.ContentState(startedAt: info.startedAt), staleDate: nil)
        _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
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
