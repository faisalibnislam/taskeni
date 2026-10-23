import SwiftUI
import TaskeniKit
import UserNotifications

// MARK: - Haptics

/// Taps and buzzes on iPhone; nothing on the Mac (and iPad without a Taptic Engine).
@MainActor
enum Haptics {
    #if os(iOS)
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    #else
    static func success() {}
    static func warning() {}
    static func tap() {}
    static func select() {}
    #endif
}

// MARK: - Dates

/// Due dates arrive as "YYYY-MM-DD" in the workspace's zone; "today" comes from the server.
enum DueText {
    private static let iso: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(_ s: String?) -> Date? { s.flatMap { iso.date(from: $0) } }
    static func string(_ d: Date) -> String { iso.string(from: d) }

    static func days(from today: String, to due: String) -> Int? {
        guard let a = date(today), let b = date(due) else { return nil }
        return Int((b.timeIntervalSince(a) / 86_400).rounded())
    }

    static func label(_ due: String, today: String) -> String {
        guard let d = days(from: today, to: due), let date = date(due) else { return due }
        switch d {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case 2...6: return date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_US")))
        default:
            let sameYear = due.prefix(4) == today.prefix(4)
            var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
            if !sameYear { style = style.year() }
            return date.formatted(style.locale(Locale(identifier: "en_US")))
        }
    }

    /// "15:00" → "3:00 PM" in the person's locale.
    static func time(_ hhmm: String?) -> String? {
        guard let hhmm, hhmm.count == 5, let h = Int(hhmm.prefix(2)), let m = Int(hhmm.suffix(2)) else { return nil }
        var c = DateComponents()
        c.hour = h
        c.minute = m
        guard let d = Calendar.current.date(from: c) else { return hhmm }
        return d.formatted(date: .omitted, time: .shortened)
    }

    static func add(_ days: Int, to day: String) -> String {
        guard let d = date(day) else { return day }
        return string(d.addingTimeInterval(Double(days) * 86_400))
    }

    /// The Monday after `today` (or a week from today if today is Sunday).
    static func nextWeek(from today: String) -> String {
        guard let d = date(today) else { return today }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let weekday = cal.component(.weekday, from: d) // 1 = Sunday
        let ahead = (9 - weekday) % 7
        return add(ahead == 0 ? 7 : ahead, to: today)
    }
}

// MARK: - Avatars

struct Avatar: View {
    let name: String
    var color: String = "gray"
    var image: String? = nil
    var size: CGFloat = 28

    private var initials: String { Self.initialsOf(name) }

    /// "Priya Raman" → "PR".
    static func initialsOf(_ name: String) -> String {
        let s = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return s.isEmpty ? "?" : s.uppercased()
    }

    var body: some View {
        let tone = Tone.of(color)
        ZStack {
            Circle().fill(tone.solid)
            if let image, let ui = Self.decode(image) {
                Image(platformImage: ui).resizable().scaledToFill().clipShape(Circle())
            } else {
                Text(initials)
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(Theme.inkFixed)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(name)
    }

    private static func decode(_ dataURL: String) -> PlatformImage? {
        guard dataURL.hasPrefix("data:"), let comma = dataURL.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])).flatMap(PlatformImage.init(data:))
    }
}

struct AvatarStack: View {
    let names: [String]
    var people: [Person] = []
    var size: CGFloat = 22

    var body: some View {
        HStack(spacing: -size * 0.3) {
            ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { _, name in
                let p = people.first { $0.name == name }
                Avatar(name: name, color: p?.color ?? toneFor(name), image: p?.avatar, size: size)
                    .overlay(Circle().strokeBorder(Theme.card, lineWidth: 1.5))
            }
            if names.count > 3 {
                Text("+\(names.count - 3)")
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: size, height: size)
                    .background(Circle().fill(Theme.muted))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names.isEmpty ? "Unassigned" : "Assigned to " + names.joined(separator: ", "))
    }

    /// Stable across launches (String.hashValue is randomized per process).
    private func toneFor(_ name: String) -> String {
        let h = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return ["orange", "teal", "blue", "lavender", "amber", "pink"][h % 6]
    }
}

// MARK: - Chips

struct LabelChip: View {
    let name: String
    var tone: String = "gray"
    var body: some View {
        let t = Tone.of(tone)
        Text(name)
            .font(.geist(.caption2).weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(t.bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .foregroundStyle(t.fg)
    }
}

struct DueChip: View {
    let due: String
    var time: String? = nil
    let today: String
    var done = false

    var body: some View {
        let d = DueText.days(from: today, to: due) ?? 99
        let overdue = d < 0 && !done
        let soon = d == 0 && !done
        // The web's DueDateBadge: a small tinted chip, red when overdue, yellow when due today.
        let tone = overdue ? Tone.of("red") : soon ? Tone.of("yellow") : Tone.of("gray")
        HStack(spacing: 4) {
            Image(systemName: "calendar").font(.system(size: 10, weight: .medium))
            Text(DueText.label(due, today: today) + (DueText.time(time).map { " " + $0 } ?? ""))
        }
        .font(.geist(size: 11.5, weight: .medium, relativeTo: .caption))
        .foregroundStyle(done ? Theme.ink3 : tone.fg)
        .padding(.horizontal, 6)
        .frame(minHeight: 20)
        .background(done ? Theme.muted : tone.bg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .lineLimit(1)
        .fixedSize()
        .accessibilityLabel((overdue ? "Overdue, due " : "Due ") + DueText.label(due, today: today))
    }
}

struct PriorityFlag: View {
    let priority: String
    var body: some View {
        if priority != "none" {
            Image(systemName: priority == "urgent" ? "flag.fill" : "flag")
                .font(.geist(.caption).weight(.semibold))
                .foregroundStyle(Theme.priority(priority))
                .accessibilityLabel("\(priority.capitalized) priority")
        }
    }
}

// MARK: - Checkbox

struct CheckCircle: View {
    let done: Bool
    var size: CGFloat = 24
    let action: () -> Void
    @State private var pop = false

    var body: some View {
        Button {
            Haptics.success()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) { pop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { pop = false }
            action()
        } label: {
            ZStack {
                Circle().strokeBorder(done ? Color.clear : Theme.ink3.opacity(0.55), lineWidth: 1.6)
                if done {
                    Circle().fill(Theme.success)
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.46, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(pop ? 1.18 : 1)
            .contentShape(Circle().inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Mark not done" : "Mark done")
    }
}

// MARK: - Task row

/// One task in a native list: checkbox, title, board and key, due chip, labels, people.
struct TaskRow: View {
    let task: TaskSummary
    let today: String
    var showBoard = true
    var onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CheckCircle(done: task.done, action: onToggle)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(task.title)
                        .font(.geist(.body))
                        .foregroundStyle(task.done ? Theme.ink3 : Theme.ink)
                        .strikethrough(task.done, color: Theme.ink3)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    PriorityFlag(priority: task.priority)
                }
                HStack(spacing: 8) {
                    if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: today, done: task.done) }
                    if showBoard {
                        Text(task.board)
                            .font(.geist(.caption))
                            .foregroundStyle(Theme.ink3)
                            .lineLimit(1)
                    }
                    Text(task.key)
                        .font(.geist(.caption).monospacedDigit())
                        .foregroundStyle(Theme.ink3.opacity(0.8))
                        .lineLimit(1)
                        .fixedSize()
                    Spacer(minLength: 0)
                    if !task.assignees.isEmpty { AvatarStack(names: task.assignees, size: 20) }
                }
                let tags = task.labelTags ?? task.labels.map { LabelTag(id: $0, name: $0, tone: "gray") }
                if !tags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(tags.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) }
                        if tags.count > 3 { Text("+\(tags.count - 3)").font(.geist(.caption2)).foregroundStyle(Theme.ink3) }
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: task.done ? "Mark not done" : "Mark done", onToggle)
    }
}

// MARK: - Progress

struct ProgressRing: View {
    let value: Double
    var size: CGFloat = 34
    var line: CGFloat = 4
    var tint: Color = Theme.success

    var body: some View {
        ZStack {
            Circle().stroke(Theme.muted, lineWidth: line)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: size * 0.3, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.ink2)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(Int((value * 100).rounded())) percent done")
    }
}

// MARK: - Empty states

struct EmptyState: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.yellowSoft).frame(width: 76, height: 76)
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Theme.ink)
            }
            Text(title)
                .font(.geist(.title3).weight(.semibold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.geist(.subheadline))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 4)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.geist(.body).weight(.semibold))
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Theme.action, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(Theme.onAction)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.geist(.body).weight(.semibold))
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            .foregroundStyle(Theme.ink)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

// MARK: - Toast

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var icon: String = "checkmark.circle.fill"
    var isError = false
    var undoTitle: String? = nil
    var undo: (@MainActor () -> Void)? = nil

    static func == (a: ToastMessage, b: ToastMessage) -> Bool { a.id == b.id }
}

struct ToastView: View {
    let toast: ToastMessage
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : toast.icon)
                .foregroundStyle(toast.isError ? Theme.danger : Theme.success)
            Text(toast.text)
                .font(.geist(.subheadline).weight(.medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
            Spacer(minLength: 8)
            if let title = toast.undoTitle, let undo = toast.undo {
                Button(title) { undo(); dismiss() }
                    .font(.geist(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.ink)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Flow layout

/// Lays children out left to right, wrapping to new lines (chips, tags).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += lineHeight + lineSpacing; lineHeight = 0 }
            x += s.width + spacing
            maxX = max(maxX, x - spacing)
            lineHeight = max(lineHeight, s.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += lineHeight + lineSpacing; lineHeight = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            lineHeight = max(lineHeight, s.height)
        }
    }
}

// MARK: - App badge

/// The app icon badge, only when notifications are allowed (never triggers a permission prompt).
enum AppBadge {
    static func set(_ count: Int) async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        #if os(iOS)
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        #else
        guard status == .authorized || status == .provisional else { return }
        #endif
        try? await UNUserNotificationCenter.current().setBadgeCount(count)
    }
}
