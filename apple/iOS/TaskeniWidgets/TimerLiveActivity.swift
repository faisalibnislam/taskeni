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
                        Image("Mark").resizable().frame(width: 18, height: 18).accessibilityHidden(true)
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
                    .font(.system(size: 30, weight: .semibold).monospacedDigit())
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
                if #available(iOS 27.0, *) {
                    TimerCompactTrailing(startedAt: context.state.startedAt)
                } else {
                    TimerElapsedText(startedAt: context.state.startedAt)
                }
            } minimal: {
                TimerRing(startedAt: context.state.startedAt)
                    .accessibilityLabel("Timer for \(context.attributes.taskTitle)")
            }
            .widgetURL(DeepLink.openTask(context.attributes.taskKey).url)
            .keylineTint(Theme.yellow)
        }
    }
}

/// Elapsed time for the compact trailing slot: room for "1:02:03" without truncating.
private struct TimerElapsedText: View {
    let startedAt: Date

    var body: some View {
        Text(timerInterval: startedAt...Date.distantFuture, countsDown: false)
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 64, alignment: .trailing)
    }
}

/// When the Dynamic Island is limited in width, the trailing view must fit a 28pt circle: show the
/// ring instead of the elapsed text.
@available(iOS 27.0, *)
private struct TimerCompactTrailing: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimitedInWidth
    let startedAt: Date

    var body: some View {
        if isLimitedInWidth {
            TimerRing(startedAt: startedAt)
                .frame(maxWidth: 24, maxHeight: 24)
        } else {
            TimerElapsedText(startedAt: startedAt)
        }
    }
}

/// A ring that fills over the current hour of tracked time, with the timer glyph inside: live
/// information that fits the minimal presentation and a 28pt circle.
private struct TimerRing: View {
    let startedAt: Date

    var body: some View {
        let elapsed = max(0, Date().timeIntervalSince(startedAt))
        let hourStart = startedAt.addingTimeInterval((elapsed / 3600).rounded(.down) * 3600)
        ProgressView(timerInterval: hourStart...hourStart.addingTimeInterval(3600), countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            Image(systemName: "timer")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.yellow)
        }
        .progressViewStyle(.circular)
        .tint(Theme.yellow)
    }
}
