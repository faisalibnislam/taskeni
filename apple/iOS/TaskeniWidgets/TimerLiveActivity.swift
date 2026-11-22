import ActivityKit
import AppIntents
import SwiftUI
import TaskeniKit
import WidgetKit

/// The time-tracking timer on the Lock Screen, in the Dynamic Island, and in the small
/// presentations (Apple Watch Smart Stack, CarPlay). The time counts up on its own with
/// `Text(timerInterval:)`; Stop runs `StopTimerIntent` in the app, which stops the timer on the
/// server and ends the activity.
struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            LiveActivityLockScreen(attributes: context.attributes, startedAt: context.state.startedAt)
                .widgetURL(DeepLink.openTask(context.attributes.taskKey).url)
        } dynamicIsland: { context in
            let a = context.attributes
            let startedAt = context.state.startedAt
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        WidgetIcon("timer", size: 18, weight: 2)
                            .foregroundStyle(Palette.keni)
                        Text(a.taskKey)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.keni)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                    .accessibilityElement(children: .combine)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveActivityElapsed(startedAt: startedAt)
                        .font(.title2.weight(.semibold))
                        .frame(maxWidth: 120, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.taskTitle)
                                .font(.taskNameEmphasized)
                                .lineLimit(2)
                            if let board = a.boardName, !board.isEmpty {
                                Text(board)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        LiveActivityStopButton(taskKey: a.taskKey, style: .capsule)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                }
            } compactLeading: {
                WidgetIcon("timer", size: 18, weight: 2)
                    .foregroundStyle(Palette.keni)
                    .accessibilityLabel(Text("Timer"))
            } compactTrailing: {
                if #available(iOS 27.0, *) {
                    LiveActivityCompactTrailing(startedAt: startedAt)
                } else {
                    LiveActivityCompactElapsed(startedAt: startedAt)
                }
            } minimal: {
                LiveActivityRing(startedAt: startedAt)
                    .accessibilityLabel(Text("Timer for \(a.taskTitle)"))
            }
            .widgetURL(DeepLink.openTask(a.taskKey).url)
            .keylineTint(Palette.keni)
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

/// The Lock Screen banner, and the medium / small supplemental presentations.
private struct LiveActivityLockScreen: View {
    @Environment(\.activityFamily) private var activityFamily
    @Environment(\.colorScheme) private var colorScheme
    let attributes: TimerActivityAttributes
    let startedAt: Date

    var body: some View {
        Group {
            switch activityFamily {
            case .small: small
            default: banner
            }
        }
        // The system resolves the tint outside this view's light/dark environment, so it gets the
        // palette's surface for the scheme the content is drawn in (Palette.surface's values).
        .activityBackgroundTint(colorScheme == .dark ? Color(hex: 0x1A1E1C) : Color(hex: 0xFFFFFF))
        .activitySystemActionForegroundColor(colorScheme == .dark ? Color(hex: 0xEEF2EF) : Color(hex: 0x1E2120))
    }

    private var meta: String {
        [attributes.taskKey, attributes.boardName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var banner: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    WidgetIcon("timer", size: 14, weight: 2)
                        .foregroundStyle(Palette.highlight)
                    Text(meta)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                Text(attributes.taskTitle)
                    .font(.taskNameEmphasized)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                LiveActivityElapsed(startedAt: startedAt, alignment: .leading)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Palette.ink)
            }
            Spacer(minLength: 0)
            LiveActivityStopButton(taskKey: attributes.taskKey, style: .circle)
        }
        .padding(16)
    }

    /// Apple Watch Smart Stack and CarPlay: the time and the task, nothing else.
    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                WidgetIcon("timer", size: 13, weight: 2)
                    .foregroundStyle(Palette.highlight)
                LiveActivityElapsed(startedAt: startedAt, alignment: .leading)
                    .font(.headline)
            }
            Text(attributes.taskTitle)
                .font(.geist(.footnote, weight: .medium))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }
}

/// Stop: a 44pt ink circle on the Lock Screen, a yellow capsule in the Dynamic Island.
private struct LiveActivityStopButton: View {
    enum Style { case circle, capsule }
    let taskKey: String
    let style: Style

    var body: some View {
        Button(intent: StopTimerIntent(taskKey: taskKey)) {
            switch style {
            case .circle:
                WidgetIcon("square-stop", size: 22, weight: 2)
                    .foregroundStyle(Palette.onAccent)
                    .frame(width: 48, height: 48)
                    .background(Palette.accent, in: Circle())
            case .capsule:
                Label {
                    Text("Stop")
                } icon: {
                    WidgetIcon("square-stop", size: 16, weight: 2)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.inkFixed)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Palette.keni, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Stop Timer"))
    }
}

/// The running time, counting up by itself.
private struct LiveActivityElapsed: View {
    let startedAt: Date
    var alignment: TextAlignment = .trailing

    var body: some View {
        // A timer text takes the width of its longest value; align it where it sits.
        Text(timerInterval: min(startedAt, .now)...Date.distantFuture, countsDown: false)
            .monospacedDigit()
            .multilineTextAlignment(alignment)
            .lineLimit(1)
    }
}

/// Elapsed time for the compact trailing slot: room for "1:02:03" without truncating.
private struct LiveActivityCompactElapsed: View {
    let startedAt: Date

    var body: some View {
        LiveActivityElapsed(startedAt: startedAt)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.keni)
            .frame(maxWidth: 60, alignment: .trailing)
    }
}

/// When the Dynamic Island is limited in width, the trailing view must fit a 28pt circle: show the
/// ring instead of the elapsed text.
@available(iOS 27.0, *)
private struct LiveActivityCompactTrailing: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimitedInWidth
    let startedAt: Date

    var body: some View {
        if isLimitedInWidth {
            LiveActivityRing(startedAt: startedAt)
        } else {
            LiveActivityCompactElapsed(startedAt: startedAt)
        }
    }
}

/// A ring that fills over the current hour of tracked time, with the timer glyph inside: live
/// information that fits the minimal presentation's 28pt circle.
private struct LiveActivityRing: View {
    let startedAt: Date

    var body: some View {
        let elapsed = max(0, Date().timeIntervalSince(startedAt))
        let hourStart = startedAt.addingTimeInterval((elapsed / 3600).rounded(.down) * 3600)
        ProgressView(timerInterval: hourStart...hourStart.addingTimeInterval(3600), countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            WidgetIcon("timer", size: 12, weight: 2.25)
                .foregroundStyle(Palette.keni)
        }
        .progressViewStyle(.circular)
        .tint(Palette.keni)
        .frame(maxWidth: 24, maxHeight: 24)
    }
}
