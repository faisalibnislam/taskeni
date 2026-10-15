import ActivityKit
import AppIntents
import SwiftUI
import TaskeniKit
import WidgetKit

/// Time-tracking timer on the Lock Screen and in the Dynamic Island.
struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Image("Mark").resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.taskTitle).font(.headline).lineLimit(1)
                    Text([context.attributes.taskKey, context.attributes.boardName].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                    .font(.title2.monospacedDigit().bold())
                    .frame(maxWidth: 96, alignment: .trailing)
                Button(intent: StopTimerIntent(taskKey: context.attributes.taskKey)) {
                    Image(systemName: "stop.fill")
                }
                .tint(.red)
                .accessibilityLabel("Stop timer")
            }
            .padding()
            .activityBackgroundTint(Color(red: 0xF5 / 255, green: 0xF4 / 255, blue: 0xE9 / 255))
            .activitySystemActionForegroundColor(Color(red: 0x1B / 255, green: 0x1A / 255, blue: 0x14 / 255))
            .widgetURL(DeepLink.openTask(context.attributes.taskKey).url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.taskKey, systemImage: "timer").font(.caption.bold())
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                        .monospacedDigit().font(.headline).frame(maxWidth: 80, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.attributes.taskTitle).lineLimit(1)
                        Spacer()
                        Button(intent: StopTimerIntent(taskKey: context.attributes.taskKey)) {
                            Label("Stop", systemImage: "stop.fill")
                        }
                        .tint(.red)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer").accessibilityLabel("Timer")
            } compactTrailing: {
                Text(timerInterval: context.state.startedAt...Date.distantFuture, countsDown: false)
                    .monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer")
            }
            .widgetURL(DeepLink.openTask(context.attributes.taskKey).url)
            .keylineTint(Color(red: 0xFB / 255, green: 0xE7 / 255, blue: 0x7C / 255))
        }
    }
}
