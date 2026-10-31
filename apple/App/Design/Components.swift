import SwiftUI
import TaskeniKit
import UserNotifications

// MARK: - Haptics

/// Taps and buzzes on iPhone; nothing on the Mac (and iPad without a Taptic Engine).
@MainActor
enum Haptics {
    #if os(iOS)
    // Kept and prepared, so a haptic doesn't spin up a new generator (and lag) on every tap.
    private static let notice = UINotificationFeedbackGenerator()
    private static let impact = UIImpactFeedbackGenerator(style: .light)
    private static let selection = UISelectionFeedbackGenerator()
    static func success() { notice.notificationOccurred(.success); notice.prepare() }
    static func warning() { notice.notificationOccurred(.warning); notice.prepare() }
    static func tap() { impact.impactOccurred(); impact.prepare() }
    static func select() { selection.selectionChanged(); selection.prepare() }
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
    /// The calendar day of `d` on this device ("today" here, not in UTC).
    static func local(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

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
    /// A rounded square instead of a circle (the top bar's account button).
    var square = false

    private var initials: String { Self.initialsOf(name) }

    /// "Priya Raman" → "PR".
    static func initialsOf(_ name: String) -> String {
        let s = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return s.isEmpty ? "?" : s.uppercased()
    }

    var body: some View {
        let tone = Tone.of(color)
        let shape = square ? AnyShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)) : AnyShape(Circle())
        ZStack {
            shape.fill(tone.solid)
            if let image, let ui = Self.decode(image) {
                Image(platformImage: ui).resizable().scaledToFill().clipShape(shape)
            } else {
                // Sized to the circle, not to the text scale, so initials always fit.
                Text(initials)
                    .font(.custom(Geist.name(.medium), fixedSize: size * 0.38))
                    .foregroundStyle(Theme.inkFixed)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(name)
    }

    /// Photos arrive as data URLs; each is decoded (and on iPhone/iPad shrunk) once, then reused.
    private static func decode(_ dataURL: String) -> PlatformImage? {
        let key = dataURL as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard dataURL.hasPrefix("data:"), let comma = dataURL.firstIndex(of: ","),
              let data = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])),
              var image = PlatformImage(data: data) else { return nil }
        #if os(iOS)
        let k = 128 / max(image.size.width, image.size.height, 1)
        if k < 1, let small = image.preparingThumbnail(of: CGSize(width: image.size.width * k, height: image.size.height * k)) { image = small }
        #endif
        cache.setObject(image, forKey: key)
        return image
    }
    nonisolated(unsafe) private static let cache: NSCache<NSString, PlatformImage> = {
        let c = NSCache<NSString, PlatformImage>()
        c.countLimit = 300
        return c
    }()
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
                    .font(TK.Font.of(size * 0.4, .medium, .caption2))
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
        // DS.Tag size sm: 18pt, 11pt medium, 3pt corners.
        let t = Tone.of(tone)
        Text(name)
            .font(TK.Font.of(11, .medium, .caption2))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .frame(minHeight: 18)
            .background(t.bg, in: RoundedRectangle(cornerRadius: TK.R.sm, style: .continuous))
            .foregroundStyle(t.fg)
    }
}

/// DS.DueDateBadge size sm, with the time when there is one.
struct DueChip: View {
    let due: String
    var time: String? = nil
    let today: String
    var done = false

    var body: some View {
        let d = DueText.days(from: today, to: due) ?? 99
        let status = done ? "done" : d < 0 ? "overdue" : d == 0 ? "today" : d <= 7 ? "soon" : "later"
        let (bg, fg): (Color, Color) = {
            switch status {
            case "overdue": return (TK.dangerSubtle, TK.danger)
            case "today": return (TK.accentSubtle, TK.ink)
            case "soon": return (TK.warningSubtle, TK.warning)
            case "done": return (TK.successSubtle, TK.success)
            default: return (TK.muted, TK.ink2)
            }
        }()
        HStack(spacing: 4) {
            TKIcon(done ? "circle-check" : "calendar", size: 12)
            Text(DueText.label(due, today: today) + (DueText.time(time).map { " " + $0 } ?? ""))
        }
        .font(TK.Font.of(11, .medium, .caption))
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .frame(minHeight: 18)
        .background(bg, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
        .lineLimit(1)
        .fixedSize()
        .accessibilityLabel((status == "overdue" ? "Overdue, due " : "Due ") + DueText.label(due, today: today))
    }
}

/// DS.PriorityBadge variant flag, no label: the flag in the priority colour on its tint.
struct PriorityFlag: View {
    let priority: String
    var body: some View {
        if priority != "none" {
            TKIcon("flag", size: 12, weight: 1.75)
                .foregroundStyle(TK.priority(priority).dot)
                .padding(.horizontal, 4)
                .frame(height: 18)
                .background(Self.tint(priority), in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                .accessibilityElement()
                .accessibilityLabel("\(priority.capitalized) priority")
        }
    }

    static func tint(_ p: String) -> Color {
        switch p {
        case "urgent": return TK.dangerSubtle
        case "high": return Tone.of("peach").bg
        case "medium": return TK.infoSubtle
        case "low": return TK.successSubtle
        default: return TK.muted
        }
    }
}

// MARK: - Checkbox

/// DS.Checkbox as a tap target: an 18pt square that fills ink with a check (kept the old name).
struct CheckCircle: View {
    let done: Bool
    var size: CGFloat = 24
    let action: () -> Void
    @State private var pop = false

    var body: some View {
        Button {
            Haptics.success()
            tkWithAnimation(TK.Motion.fast) { pop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { tkWithAnimation(TK.Motion.normal) { pop = false } }
            action()
        } label: {
            TKCheckbox(on: done)
                .scaleEffect(pop ? 1.12 : 1)
                .frame(width: max(size, 24), height: max(size, 24))
                .contentShape(Rectangle().inset(by: -10))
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
                .font(TK.Font.of(size * 0.3, .medium, .caption2).monospacedDigit())
                .foregroundStyle(Theme.ink2)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(Int((value * 100).rounded())) percent done")
    }
}

// MARK: - Empty states

/// The old empty state, drawn as DS.EmptyState (SF Symbol names map to the web's icons).
struct EmptyState: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        TKEmptyState(icon: TKIconLibrary.lucide(icon), title: title, message: message, actionTitle: actionTitle, action: action)
    }
}

// MARK: - Buttons

/// DS.Button primary, size lg (full-width sheet and sign-in actions).
struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TK.Font.of(15, .medium, .body))
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(configuration.isPressed ? TK.accentPressed : TK.accent, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
            .foregroundStyle(TK.onAccent)
            .scaleEffect(configuration.isPressed ? TK.Motion.pressScale : 1)
            .animation(TK.Motion.press(configuration.isPressed), value: configuration.isPressed)
    }
}

/// DS.Button secondary, size lg.
struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TK.Font.of(15, .medium, .body))
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(configuration.isPressed ? TK.subtle : TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(configuration.isPressed ? TK.borderStrong : TK.border))
            .foregroundStyle(TK.ink)
            .scaleEffect(configuration.isPressed ? TK.Motion.pressScale : 1)
            .animation(TK.Motion.press(configuration.isPressed), value: configuration.isPressed)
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

/// DS.Toast: a white sheet with a hairline and the popover shadow, never a coloured fill.
struct ToastView: View {
    let toast: ToastMessage
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            TKIcon(toast.isError ? "circle-alert" : TKIconLibrary.lucide(toast.icon, fallback: "circle-check"), size: 17)
                .foregroundStyle(toast.isError ? TK.danger : TK.success)
            Text(toast.text)
                .font(TK.Font.of(13, .medium, .subheadline))
                .foregroundStyle(TK.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let title = toast.undoTitle, let undo = toast.undo {
                TKButton(title, variant: .secondary, size: .sm) { undo(); dismiss() }
            }
            Button(action: dismiss) {
                TKIcon("x", size: 14).foregroundStyle(TK.ink3).frame(width: 32, height: 32).contentShape(Rectangle())
            }
            .buttonStyle(TKRowPressStyle(radius: TK.R.md))
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(TK.borderSubtle))
        .tkShadow(.popover, fill: TK.surface, radius: TK.R.xl)
        .frame(maxWidth: 420)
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

/// Lays its content out at exactly the width it's offered and reports that width, so a row that
/// can't fit (very large text) can't widen and shift the whole page; the rest keeps its margins.
struct ClampWidth: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width
        let h = subviews.map { $0.sizeThatFits(ProposedViewSize(width: w, height: proposal.height)).height }.max() ?? 0
        return CGSize(width: w ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for s in subviews {
            s.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: proposal.height))
        }
    }
}

extension View {
    /// See `ClampWidth`.
    func clampWidth() -> some View { ClampWidth { self } }
}
