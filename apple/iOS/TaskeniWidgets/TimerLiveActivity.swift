import ActivityKit
import AppIntents
import SwiftUI
import TaskeniKit
import WidgetKit

/// Time-tracking timer on the Lock Screen and in the Dynamic Island.
struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image("Mark").resizable().frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityHidden(true)
                        Text([context.attributes.taskKey, context.attributes.boardName].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.ink2)
                    }
                    Text(context.attributes.taskTitle)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                    .font(.system(size: 30, weight: .light).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 110, alignment: .trailing)
                Button(intent: StopTimerIntent(taskKey: context.attributes.taskKey)) {
                    Image(systemName: "stop.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Theme.onAction)
                        .frame(width: 44, height: 44)
                        .background(Theme.action, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop timer")
            }
            .padding(16)
            .activityBackgroundTint(Theme.background)
            .activitySystemActionForegroundColor(Theme.ink)
            .widgetURL(DeepLink.openTask(context.attributes.taskKey).url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.taskKey, systemImage: "timer").font(.caption.bold()).foregroundStyle(Theme.yellow)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                        .monospacedDigit().font(.headline).frame(maxWidth: 80, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.attributes.taskTitle).font(.subheadline.weight(.medium)).lineLimit(1)
                        Spacer()
                        Button(intent: StopTimerIntent(taskKey: context.attributes.taskKey)) {
                            Label("Stop", systemImage: "stop.fill").font(.subheadline.weight(.semibold))
                        }
                        .tint(Theme.yellow)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(Theme.yellow).accessibilityLabel("Timer")
            } compactTrailing: {
                Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                    .monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer")
            }
            .widgetURL(DeepLink.openTask(context.attributes.taskKey).url)
            .keylineTint(Theme.yellow)
        }
    }
}
