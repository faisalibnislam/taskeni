import SwiftUI
import TaskeniKit

// The small parts tasks are drawn from: the completion button, due badge, priority flag, label
// chips, board tile and Keni AI's mark. Rows, cards and pages combine these.

/// The round completion button: an empty ring, or ink filled with a check (Mac-sized: an 18pt ring
/// in a 24pt hit area, like Reminders).
struct CompletionButton: View {
    let done: Bool
    var title: String = ""
    var size: CGFloat = 18
    /// In a table cell: no 24 pt frame (it would make the row taller than the table's own rows);
    /// the hit area still reaches 5 pt past the circle.
    var compact = false
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        // No haptic here: `sensoryFeedback` below plays it once, when `done` changes.
        Button(action: action) {
            let side = size * min(max(scale, 1), 1.6)
            ZStack {
                Circle().strokeBorder(done ? Color.clear : Palette.tertiary, lineWidth: 1.5)
                if done {
                    Circle().fill(Palette.accent)
                    Image(lucide: "check", size: side * 0.62, weight: 2.6)
                        .foregroundStyle(Palette.onAccent)
                        .transition(reduce ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .frame(width: side, height: side)
            .frame(minWidth: compact ? nil : 24, minHeight: compact ? nil : 24)
            .contentShape(Rectangle().inset(by: compact ? -5 : 0))
            .motion(Motion.snappy, value: done)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"))
        .accessibilityValue(title)
        // One haptic per change: success when the task becomes done, a light tick when reopened.
        .sensoryFeedback(trigger: done) { _, new in new ? .success : .selection }
    }
}

/// How a due date reads and what colour it takes: overdue in danger, today in terracotta's
/// text-safe partner (warning), soon and later in secondary.
struct DueStatus {
    enum Kind { case none, done, overdue, today, tomorrow, soon, later }
    let kind: Kind
    let text: String
    /// A longer phrase for VoiceOver ("Overdue by 2 days").
    let spoken: String

    init(due: String?, time: String? = nil, done: Bool = false, today: String) {
        guard let due else { kind = .none; text = ""; spoken = String(localized: "No due date"); return }
        let label = DueText.label(due, today: today)
        let withTime = DueText.time(time).map { "\(label), \($0)" } ?? label
        let days = DueText.days(from: today, to: due) ?? 0
        if done { kind = .done; text = withTime; spoken = String(localized: "Was due \(withTime)"); return }
        switch days {
        case ..<0:
            kind = .overdue
            text = withTime
            spoken = String(localized: "Overdue, was due \(withTime)")
        case 0: kind = .today; text = withTime; spoken = String(localized: "Due today\(time.flatMap(DueText.time).map { ", \($0)" } ?? "")")
        case 1: kind = .tomorrow; text = withTime; spoken = String(localized: "Due tomorrow")
        case 2...7: kind = .soon; text = withTime; spoken = String(localized: "Due \(withTime)")
        default: kind = .later; text = withTime; spoken = String(localized: "Due \(withTime)")
        }
    }

    var color: Color {
        switch kind {
        case .overdue: Palette.danger
        case .today: Palette.warning
        default: Palette.secondary
        }
    }
}

/// A due date with a calendar glyph, coloured by status.
struct DueBadge: View {
    let status: DueStatus
    var font: Font = .subheadline

    var body: some View {
        if status.kind != .none {
            HStack(spacing: 3) {
                Icon(status.kind == .overdue ? "triangle-alert" : "calendar", size: 11, relativeTo: .subheadline)
                Text(status.text)
            }
            .font(font)
            .foregroundStyle(status.color)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status.spoken)
        }
    }
}

/// A priority's glyph (chevrons up for urgent, up for high, a dash for medium, down for low), so
/// the level reads without its colour. Hidden for "none".
struct PriorityFlag: View {
    let priority: String
    var showsLabel = false
    /// Differentiate Without Colour: the flag's colour alone can't tell the priorities apart, so
    /// the label shows too (HIG, accessibility.md: never rely on colour alone).
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor

    var body: some View {
        if priority != "none", !priority.isEmpty {
            let look = Palette.priority(priority)
            HStack(spacing: 3) {
                Icon(look.icon, size: 11, weight: 2.25, relativeTo: .subheadline)
                if showsLabel || withoutColor { Text(look.label) }
            }
            .font(.subheadline)
            .foregroundStyle(look.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(look.label) priority"))
        }
    }
}

/// A label as a small capsule on its tone.
struct LabelChip: View {
    let name: String
    var tone: String? = nil

    var body: some View {
        let t = tone.map(Tone.of) ?? Tone.hashed(name)
        Text(name)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(t.ink)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(t.fill, in: Capsule())
    }
}

/// A board's tile: its pastel with its Lucide icon in dark ink (the same in both modes), in a
/// rounded square like an app icon.
struct BoardTile: View {
    let id: String
    var icon: String? = nil
    var color: String? = nil
    var size: CGFloat = 28

    var body: some View {
        let name = Lucide.icon(icon ?? "") != nil ? icon! : "columns-3"
        Image(lucide: name, size: size * 0.6, weight: size < 24 ? 2 : 1.75)
            .foregroundStyle(Palette.inkFixed)
            .frame(width: size, height: size)
            .background(Palette.board(color, id: id), in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Keni AI's mark (its own colours), for buttons and the assistant's header.
struct KeniMark: View {
    var size: CGFloat = 17
    var body: some View {
        Image(lucide: "keni-ai", size: size)
            .accessibilityHidden(true)
    }
}

/// A small "2/5" with a checklist glyph.
struct ProgressTag: View {
    let done: Int
    let total: Int
    var icon = "list-checks"

    var body: some View {
        if total > 0 {
            HStack(spacing: 3) {
                Icon(icon, size: 11, relativeTo: .subheadline)
                Text("\(done)/\(total)").monospacedDigit()
            }
            .font(.subheadline)
            .foregroundStyle(done == total ? Palette.success : Palette.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(done) of \(total) done"))
        }
    }
}
