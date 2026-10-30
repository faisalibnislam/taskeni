import SwiftUI

// The web's display pieces (src/ds/feedback, metadata, people): spinner, skeleton, empty state,
// tags, due-date badge, section titles.

/// DS.Spinner: the Lucide loader-circle, turning once every 400ms.
struct TKSpinner: View {
    var size: CGFloat = 16
    @State private var turning = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TKIcon("loader-circle", size: size, weight: 1.75)
            .rotationEffect(.degrees(turning ? 360 : 0))
            .onAppear {
                guard !reduce else { return }
                withAnimation(.linear(duration: 0.4).repeatForever(autoreverses: false)) { turning = true }
            }
            .accessibilityLabel("Loading")
    }
}

/// DS.Skeleton: a muted block that pulses.
struct TKSkeleton: View {
    var width: CGFloat? = nil
    var height: CGFloat = 12
    var radius: CGFloat = TK.R.xs
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(TK.muted)
            .frame(width: width, height: height)
            .opacity(dim ? 0.55 : 1)
            .onAppear {
                guard !reduce else { return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever()) { dim = true }
            }
            .accessibilityHidden(true)
    }
}

/// DS.EmptyState: a thin glyph in a muted tile, a light heading, a line, an optional action.
struct TKEmptyState: View {
    var icon = "inbox"
    let title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 4) {
            TKIcon(icon, size: 22, weight: 1.25)
                .foregroundStyle(TK.sage500)
                .frame(width: 48, height: 48)
                .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
                .padding(.bottom, 12)
            Text(title).font(TK.Font.h4).foregroundStyle(TK.ink).multilineTextAlignment(.center)
            if let message {
                Text(message).font(TK.Font.bodySm).foregroundStyle(TK.ink2).multilineTextAlignment(.center).frame(maxWidth: 320)
            }
            if let actionTitle, let action {
                TKButton(actionTitle, variant: .primary, action: action).padding(.top, 14)
            }
        }
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Uppercase panel titles ("PEOPLE", "STANDUP"): --type-section.
struct TKSectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(TK.Font.section)
            .textCase(.uppercase)
            .tracking(0.25)
            .foregroundStyle(TK.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A card's head: title, a note under it, and controls on the right (wrapping under on narrow screens).
struct TKCardHead<Trailing: View>: View {
    let title: String
    var note: String? = nil
    /// A longer explanation behind an ⓘ beside the title (the web's DS.InfoTip).
    var info: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        Group {
            // iPhone: controls get their own full-width row under the title.
            if hSize == .compact {
                VStack(alignment: .leading, spacing: 10) { text; trailing() }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 10) { text; Spacer(minLength: 8); trailing() }
                    VStack(alignment: .leading, spacing: 10) { text; trailing() }
                }
            }
        }
        .padding(.bottom, 12)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                TKSectionTitle(text: title)
                if let info { TKInfoTip(text: info) }
            }
            if let note { Text(note).font(TK.Font.meta).foregroundStyle(TK.ink3).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

extension TKCardHead where Trailing == EmptyView {
    init(title: String, note: String? = nil, info: String? = nil) { self.init(title: title, note: note, info: info) { EmptyView() } }
}

/// A quiet ⓘ that shows a short explanation in a dark bubble when tapped.
struct TKInfoTip: View {
    let text: String
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            TKIcon("info", size: 14)
                .foregroundStyle(TK.ink3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: 18, height: 18)
        .accessibilityLabel("More info")
        .accessibilityHint(text)
        .popover(isPresented: $open, arrowEdge: .top) {
            Text(text)
                .font(TK.Font.bodySm)
                .foregroundStyle(TK.page)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 260, alignment: .leading)
                .padding(12)
                .presentationBackground(TK.inverse)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// DS.Tag: a small tinted chip.
struct TKTag: View {
    let text: String
    var fill: Color = TK.muted
    var ink: Color = TK.ink
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon { TKIcon(icon, size: 12) }
            Text(text).lineLimit(1)
        }
        .font(TK.Font.labelSm)
        .foregroundStyle(ink)
        .padding(.horizontal, 7)
        .frame(minHeight: 20)
        .background(fill, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
    }
}

/// DS.DueDateBadge: overdue (danger), today (accent), soon (amber), later and done (quiet).
struct TKDueBadge: View {
    let due: String
    let today: String
    var done = false
    var small = true

    var body: some View {
        let d = DueText.days(from: today, to: due) ?? 0
        let (status, label): (String, String) = {
            if done { return ("done", AClock.short(due)) }
            if d < 0 { return ("overdue", -d == 1 ? "1 day late" : "\(-d) days late") }
            if d == 0 { return ("today", "Today") }
            if d == 1 { return ("soon", "Tomorrow") }
            if d <= 7 { return ("soon", "In \(d) days") }
            return ("later", AClock.short(due))
        }()
        let (bg, fg): (Color, Color) = {
            switch status {
            case "overdue": return (TK.dangerSubtle, TK.danger)
            case "today": return (TK.accentSubtle, TK.ink)
            case "soon": return (TK.warningSubtle, TK.warning)
            case "done": return (TK.successSubtle, TK.success)
            default: return (.clear, TK.ink3)
            }
        }()
        HStack(spacing: 5) {
            TKIcon(status == "done" ? "circle-check" : "calendar", size: small ? 12 : 13)
            Text(label).lineLimit(1)
        }
        .font(TK.Font.of(small ? 11 : 12, .medium, .caption))
        .foregroundStyle(fg)
        .padding(.horizontal, status == "later" ? 0 : 7)
        .frame(minHeight: small ? 18 : 22)
        .background(bg, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
        .fixedSize()
        .accessibilityLabel("Due \(label)")
    }
}

/// A thin horizontal bar (By board, time vs estimate): track in the page colour, fill in `color`.
struct TKBar: View {
    let fraction: Double
    var color: Color = TK.data[1]
    var marker: Double? = nil

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(TK.page)
                Capsule().fill(color).frame(width: max(0, min(1, fraction)) * g.size.width)
                if let marker {
                    RoundedRectangle(cornerRadius: 1).fill(TK.ink).frame(width: 2, height: 14).offset(x: marker * g.size.width - 1)
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
