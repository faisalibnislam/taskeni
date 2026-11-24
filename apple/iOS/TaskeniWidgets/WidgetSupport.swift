import SwiftUI
import TaskeniKit
import WidgetKit

// Small pieces the widgets and the Live Activity share: deep links, the Taskeni mark, a task's due
// status and the round completion button. Colours come from `Palette`, task names are Geist
// (bundled in this extension), icons are Lucide (TKIcons.json).

enum WidgetLinks {
    /// A task's page in the app.
    static func task(_ t: TaskSummary) -> URL { DeepLink.openPath("/b/\(t.boardId)/t/\(t.id)").url }
    static let home = DeepLink.openPath("/home").url
}

/// The Taskeni mark (a template glyph). Desaturated in the accented (tinted / clear) rendering mode.
struct WidgetMark: View {
    var size: CGFloat = 18

    var body: some View {
        Image("Mark")
            .resizable()
            .widgetAccentedRenderingMode(.accentedDesaturated)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A Lucide icon sized for widget content (widgets render once, so a fixed size is fine; Dynamic
/// Type still scales the text around it).
struct WidgetIcon: View {
    let name: String
    var size: CGFloat = 16
    var weight: CGFloat = Lucide.defaultWeight

    init(_ name: String, size: CGFloat = 16, weight: CGFloat = Lucide.defaultWeight) {
        self.name = name
        self.size = size
        self.weight = weight
    }

    var body: some View {
        Image(lucide: name, size: size, weight: weight)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// How a task's due date reads in a widget row: overdue in danger, a time today, or nothing.
struct WidgetDueStatus {
    enum Kind { case overdue, today, none }
    let kind: Kind
    let text: String
    let spoken: String

    init(_ task: TaskSummary, today: String) {
        let due = task.dueDate ?? today
        if due < today {
            kind = .overdue
            text = String(localized: "Overdue")
            spoken = String(localized: "Overdue")
        } else if let time = task.dueTime.flatMap(Self.time) {
            kind = .today
            text = time
            spoken = String(localized: "Due at \(time)")
        } else {
            kind = .none
            text = ""
            spoken = String(localized: "Due today")
        }
    }

    var color: Color { kind == .overdue ? Palette.danger : Palette.secondary }

    /// "15:30" → the user's short time ("3:30 PM").
    static func time(_ hhmm: String) -> String? {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, let date = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date()) else { return nil }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// The interactive completion ring: ticks the task off through `WidgetCompleteTaskIntent`
/// (optimistic in the shared snapshot, then the server). A 32 x 30pt hit area around a 20pt ring (rows are 30pt).
struct WidgetCompleteButton: View {
    let task: TaskSummary

    var body: some View {
        Button(intent: WidgetCompleteTaskIntent(key: task.key)) {
            Circle()
                .strokeBorder(Palette.tertiary, lineWidth: 1.5)
                .frame(width: 20, height: 20)
                .frame(width: 32, height: 30)
                .contentShape(Rectangle())
                .widgetAccentable()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Mark \(task.title) as Done"))
    }
}

/// "Updated 2 hr ago" for a snapshot the widget couldn't refresh (offline or signed out elsewhere).
struct WidgetStaleNote: View {
    let updatedAt: Date

    var body: some View {
        HStack(spacing: 4) {
            WidgetIcon("cloud-off", size: 12)
            Text("Updated \(updatedAt.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))")
                .lineLimit(1)
        }
        .font(.caption2)
        .foregroundStyle(Palette.tertiary)
        .accessibilityElement(children: .combine)
    }
}
