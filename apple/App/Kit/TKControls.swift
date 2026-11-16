import SwiftUI

// The web's controls (src/ds/buttons, src/ds/forms), drawn by hand. Pressed states stand in for the
// web's hover; every control keeps at least a 44pt hit area even when it draws smaller.

enum TKVariant { case primary, secondary, subtle, destructive, destructiveSubtle, keni }
enum TKSize { case sm, md, lg }

/// DS.Button: sm 28pt, md 36pt, lg 44pt tall.
struct TKButton: View {
    let title: String
    var icon: String? = nil
    var iconRight: String? = nil
    var variant: TKVariant = .secondary
    var size: TKSize = .md
    var loading = false
    var fullWidth = false
    let action: () -> Void

    init(_ title: String, icon: String? = nil, iconRight: String? = nil, variant: TKVariant = .secondary, size: TKSize = .md,
         loading: Bool = false, fullWidth: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.iconRight = iconRight
        self.variant = variant
        self.size = size
        self.loading = loading
        self.fullWidth = fullWidth
        self.action = action
    }

    @Environment(\.isEnabled) private var enabled
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: dims.gap) {
                if loading { TKSpinner(size: dims.icon) } else if let icon { TKIcon(icon, size: dims.icon) }
                if !title.isEmpty { Text(title).lineLimit(1).opacity(loading ? 0.7 : 1) }
                if let iconRight, !loading { TKIcon(iconRight, size: dims.icon) }
            }
            .font(dims.font)
            .padding(.horizontal, dims.pad)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: dims.height)
        }
        .buttonStyle(TKButtonStyle(variant: variant, radius: dims.radius))
        .disabled(loading)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(title)
    }

    private var dims: (height: CGFloat, pad: CGFloat, font: Font, radius: CGFloat, icon: CGFloat, gap: CGFloat) {
        // iPhone: every button is 44pt tall, like the segmented controls, fields and chips beside it.
        if hSize == .compact {
            return size == .lg ? (TK.Phone.control, 18, TK.Font.headline, TK.R.control, 18, 8)
                               : (TK.Phone.control, 14, TK.Font.bodyMedium, TK.R.control, 16, 6)
        }
        switch size {
        case .sm: return (28, 10, TK.Font.secondaryMedium, TK.R.md, 14, 5)
        case .md: return (36, 14, TK.Font.bodyMedium, TK.R.lg, 16, 6)
        case .lg: return (44, 18, TK.Font.headline, TK.R.xl, 18, 8)
        }
    }
}

/// The fills of DS.Button's variants; usable on any label (`.buttonStyle(TKButtonStyle(...))`).
struct TKButtonStyle: ButtonStyle {
    var variant: TKVariant = .secondary
    var radius: CGFloat = TK.R.lg

    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in body(configuration, hovered: hovered) }
    }

    /// Hover shows the pressed fill (the web's :hover); only a press scales.
    private func body(_ configuration: Configuration, hovered: Bool) -> some View {
        let p = configuration.isPressed
        let lit = p || hovered
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return configuration.label
            .foregroundStyle(ink(lit))
            .overlay(shape.strokeBorder(stroke(lit)))
            // The shadow is cast by the shape alone, and only where there is one: a clear shadow on
            // the label still cost an off-screen pass for every button on screen.
            .background {
                if hasShadow { shape.fill(fill(lit)).shadow(color: TK.inkFixed.opacity(0.05), radius: 1, y: 1) } else { shape.fill(fill(lit)) }
            }
            .contentShape(shape.inset(by: -4))
            .scaleEffect(p ? TK.Motion.pressScale : 1)
            .animation(TK.Motion.press(p), value: p)
    }

    private var hasShadow: Bool { [.primary, .secondary, .destructive, .keni].contains(variant) }

    private func fill(_ p: Bool) -> Color {
        switch variant {
        case .primary: return p ? TK.accentPressed : TK.accent
        case .secondary: return p ? TK.subtle : TK.surface
        case .subtle: return p ? TK.hover : .clear
        case .destructive: return TK.stateDanger.opacity(p ? 0.85 : 1)
        case .destructiveSubtle: return p ? TK.dangerSubtlePressed : TK.dangerSubtle
        case .keni: return p ? TK.keniYellowPressed : TK.keniYellow
        }
    }

    private func ink(_ p: Bool) -> Color {
        switch variant {
        case .primary: return TK.onAccent
        case .secondary: return TK.ink
        case .subtle: return p ? TK.ink : TK.ink2
        case .destructive: return TK.inkFixed // dark ink on terracotta (4.9:1); white would fail AA
        case .destructiveSubtle: return TK.danger
        case .keni: return TK.inkFixed
        }
    }

    private func stroke(_ p: Bool) -> Color {
        switch variant {
        case .secondary: return p ? TK.borderStrong : TK.border
        case .keni: return TK.inkFixed.opacity(p ? 0.2 : 0.12)
        default: return .clear
        }
    }
}

/// DS.IconButton: a square button with one icon (and an optional count badge).
struct TKIconButton: View {
    enum Variant { case secondary, subtle, primary, inverse, destructive, keni }
    let icon: String
    let label: String
    var variant: Variant = .subtle
    var size: TKSize = .md
    var selected = false
    var badge: Int? = nil
    var tint: Color? = nil
    let action: () -> Void

    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            TKIcon(icon, size: dims.icon)
                .frame(width: dims.box, height: dims.box)
        }
        .buttonStyle(IconStyle(variant: variant, selected: selected, radius: dims.radius, tint: tint, badge: badge))
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(label)
        .accessibilityValue(badge.map { "\($0)" } ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dims: (box: CGFloat, icon: CGFloat, radius: CGFloat) {
        // iPhone: bordered icon buttons are full 44pt squares; quiet ones draw 36pt (44pt to touch).
        if hSize == .compact {
            return variant == .subtle ? (TK.Phone.quietIcon, 18, TK.R.control) : (TK.Phone.control, 18, TK.R.control)
        }
        switch size {
        case .sm: return (28, 14, TK.R.md)
        case .md: return (32, 16, TK.R.lg)
        case .lg: return (36, 18, TK.R.xl)
        }
    }

    private struct IconStyle: ButtonStyle {
        let variant: Variant
        let selected: Bool
        let radius: CGFloat
        let tint: Color?
        let badge: Int?
        func makeBody(configuration: Configuration) -> some View {
            TKHover { hovered in body(configuration, hovered: hovered) }
        }

        private func body(_ configuration: Configuration, hovered: Bool) -> some View {
            let pressed = configuration.isPressed
            let p = pressed || hovered
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            let (bg, fg, line): (Color, Color, Color) = {
                if selected { return (TK.inverse, TK.onAccent, .clear) }
                switch variant {
                case .secondary: return (p ? TK.subtle : TK.surface, p ? TK.ink : TK.ink2, p ? TK.borderStrong : TK.border)
                case .subtle: return (p ? TK.hover : .clear, p ? TK.ink : (tint ?? TK.ink3), .clear)
                case .primary: return (p ? TK.accentPressed : TK.accent, TK.onAccent, .clear)
                case .inverse: return (TK.inverse.opacity(p ? 0.85 : 1), TK.onAccent, .clear)
                case .destructive: return (p ? TK.dangerSubtle : .clear, TK.danger, .clear)
                case .keni: return (p ? TK.keniYellowPressed : TK.keniYellow, TK.inkFixed, TK.inkFixed.opacity(p ? 0.2 : 0.12))
                }
            }()
            // The drawn box stays small; the 44pt square around it is part of the button, so taps
            // just outside the box still land.
            return configuration.label
                .foregroundStyle(fg)
                .background(bg, in: shape)
                .overlay(shape.strokeBorder(line))
                .overlay(alignment: .topTrailing) {
                    if let badge, badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(TK.Font.caption).monospacedDigit()
                            .foregroundStyle(TK.onAccent)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 17, minHeight: 17)
                            .background(TK.accent, in: Capsule())
                            .overlay(Capsule().strokeBorder(TK.surface, lineWidth: 1.5))
                            .offset(x: 4, y: -4)
                            .accessibilityHidden(true)
                    }
                }
                // Small targets dip further than wide buttons so the press reads.
                .scaleEffect(pressed ? 0.92 : 1)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .animation(TK.Motion.press(p), value: p)
        }
    }
}

/// DS.SegmentedControl: a muted track with a white, lifted thumb that slides between options.
struct TKSegmented<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var size: TKSize = .md
    var fullWidth = false
    /// Optional icon names, one per option, drawn before the label (Home's Cards / List).
    var icons: [String] = []
    @Namespace private var thumb
    /// Where the thumb sits. Only the thumb animates; `selection` changes without animation, so the
    /// content that depends on it (often a whole card or page) swaps in one frame instead of re-laying
    /// out under the animation, which dropped frames.
    @State private var thumbAt: Value?
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        // On iPhone every segmented control is 44pt tall and spans the row, segments sharing it.
        let phone = hSize == .compact
        let sm = size == .sm && !phone
        let shown = thumbAt ?? selection
        TKSegmentRow(fill: fullWidth || phone) {
            ForEach(options.indices, id: \.self) { i in
                let o = options[i]
                let on = o.value == shown
                Button {
                    guard o.value != selection else { return }
                    tkWithAnimation(TK.Motion.normal) { thumbAt = o.value }
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { selection = o.value }
                } label: {
                    HStack(spacing: 8) {
                        if i < icons.count { TKIcon(icons[i], size: 13) }
                        Text(o.label)
                            .font(sm ? TK.Font.label : TK.Font.secondaryMedium)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                        .foregroundStyle(on ? TK.ink : TK.ink2)
                        .padding(.horizontal, phone ? 6 : sm ? 8 : 12)
                        .frame(maxWidth: fullWidth || phone ? .infinity : nil, minHeight: phone ? 40 : sm ? 28 : 32)
                        .background {
                            if on {
                                Color.clear
                                    .tkShadow(.sm, fill: TK.surface, radius: phone ? TK.R.control - 2 : sm ? TK.R.sm : TK.R.md)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(2)
        .background(TK.muted, in: RoundedRectangle(cornerRadius: phone ? TK.R.control : TK.R.lg, style: .continuous))
        .accessibilityElement(children: .contain)
        .onChange(of: selection) { _, v in
            if thumbAt != v { tkWithAnimation(TK.Motion.normal) { thumbAt = v } }
        }
    }
}

/// Lays segments side by side. Filling a row, each gets its natural width plus an equal share of
/// the spare room (shrinking evenly when there is none), so no label is squeezed for another's sake.
private struct TKSegmentRow: Layout {
    var fill: Bool
    var spacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let natural = ideal.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, subviews.count - 1))
        let h = ideal.map(\.height).max() ?? 0
        let w = fill ? (proposal.width ?? natural) : min(natural, proposal.width ?? natural)
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let gaps = spacing * CGFloat(subviews.count - 1)
        let extra = (bounds.width - gaps - ideal.reduce(0, +)) / CGFloat(subviews.count)
        var x = bounds.minX
        for (i, v) in subviews.enumerated() {
            let w = max(0, ideal[i] + extra)
            v.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: w, height: bounds.height))
            x += w + spacing
        }
    }
}

/// The web's field shell (Input, SearchField): white, hairline, focus ring in terracotta.
private struct TKFieldShell: ViewModifier {
    let focused: Bool
    var height: CGFloat? = 36
    var radius: CGFloat = TK.R.lg
    @Environment(\.horizontalSizeClass) private var hSize
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: hSize == .compact && height != nil ? TK.R.control : radius, style: .continuous)
        content
            .frame(minHeight: height.map { hSize == .compact ? max($0, 44) : $0 })
            .background(TK.surface, in: shape)
            .overlay(shape.strokeBorder(focused ? TK.focus : TK.border))
            .background(shape.stroke(TK.focusRing, lineWidth: focused ? 6 : 0).padding(-1))
            .animation(TK.Motion.fast, value: focused)
    }
}

/// DS.SearchField: magnifier, text, and a clear button once there's text.
struct TKSearchField: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TKIcon("search", size: 15).foregroundStyle(TK.ink3)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(TK.placeholder))
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { TKIcon("x", size: 14).frame(width: 28, height: 28).tkHitArea(8) }
                    .buttonStyle(.plain)
                    .foregroundStyle(TK.ink3)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, text.isEmpty ? 10 : 4)
        .modifier(TKFieldShell(focused: focused))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

/// DS.Textarea: grows with its text, with a character count when there's a limit.
struct TKTextArea: View {
    let placeholder: String
    @Binding var text: String
    var maxLength: Int? = nil
    var minLines = 3
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(TK.placeholder), axis: .vertical)
                .lineLimit(minLines...12)
                .font(TK.Font.bodySm)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .modifier(TKFieldShell(focused: focused, height: nil, radius: TK.R.xl))
                .onChange(of: text) { _, new in
                    if let maxLength, new.count > maxLength { text = String(new.prefix(maxLength)) }
                }
            if let maxLength, text.count > maxLength * 8 / 10 {
                Text("\(text.count)/\(maxLength)").font(TK.Font.meta).foregroundStyle(TK.ink3).monospacedDigit()
            }
        }
    }
}

/// DS.Checkbox: a 16pt rounded square; checked is an ink fill with a white check.
struct TKCheckbox: View {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        RoundedRectangle(cornerRadius: TK.R.md, style: .continuous)
            .fill(on ? TK.accent : TK.surface)
            .overlay(RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(on ? .clear : TK.borderStrong, lineWidth: 1.5))
            .overlay {
                if on {
                    TKIcon("check", size: 12, weight: 2.25).foregroundStyle(TK.onAccent)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .frame(width: 18, height: 18)
            // Ticking: the box dips, then springs a touch past full size and settles.
            .keyframeAnimator(initialValue: CGFloat(1), trigger: on) { box, scale in
                box.scaleEffect(scale)
            } keyframes: { _ in
                if on && !reduceMotion {
                    SpringKeyframe(0.8, duration: 0.08, spring: .snappy)
                    SpringKeyframe(1.12, duration: 0.16, spring: .snappy)
                    SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                } else {
                    LinearKeyframe(1, duration: 0.01)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.7), value: on)
            .accessibilityHidden(true)
    }
}


/// The message box pinned at the bottom of a screen (task comments, Keni AI): a soft rounded field
/// and a round send button of the same height, muted until there's something to send. Put it on a
/// `TKComposerBar` (white, hairline above, running under the home indicator).
/// Whether a bottom composer (comments, Keni AI) has the keyboard. It has its own hide button
/// then, so the app's floating one stays away from its Send button.
@MainActor @Observable final class TKComposerFocus {
    static let shared = TKComposerFocus()
    var on = false
}

struct TKComposerField: View {
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var busy = false
    var sendLabel = "Send"
    /// The field's fill: the page grey on the phone's white bar, white when it floats on the page.
    var fill: Color = TK.page
    let send: () -> Void

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            // While typing: put the keyboard away from the bar itself (left, clear of Send).
            if focus.wrappedValue {
                Button { focus.wrappedValue = false } label: {
                    TKIcon("keyboard-hide", size: 22)
                        .foregroundStyle(TK.ink2)
                        .frame(width: 40, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TKPressStyle())
                .accessibilityLabel("Hide keyboard")
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(TK.placeholder), axis: .vertical)
                .lineLimit(1...6)
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .focused(focus)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 46)
                .background(fill, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(focus.wrappedValue ? TK.focus : (fill == TK.page ? TK.borderSubtle : TK.border)))
                .tkAnimation(TK.Motion.fast, value: focus.wrappedValue)
            Button(action: send) {
                Group {
                    if busy { TKSpinner(size: 16) } else { TKIcon("arrow-left", size: 18, weight: 2).rotationEffect(.degrees(90)) }
                }
                .foregroundStyle(empty && !busy ? TK.ink3 : TK.onAccent)
                .frame(width: 46, height: 46)
                .background(empty && !busy ? TK.muted : TK.accent, in: Circle())
                .tkAnimation(TK.Motion.fast, value: empty)
            }
            .buttonStyle(TKPressStyle())
            .disabled(empty || busy)
            .accessibilityLabel(busy ? "Working" : sendLabel)
            .padding(.leading, 4)
        }
        .tkAnimation(TK.Motion.normal, value: focus.wrappedValue)
        .onChange(of: focus.wrappedValue, initial: true) { _, on in TKComposerFocus.shared.on = on }
        .onDisappear { TKComposerFocus.shared.on = false }
    }
}

extension View {
    /// The white bar a `TKComposerField` sits on.
    /// iPad (`wide`): no full-width white slab. The field floats on the page in the content
    /// column (the task card's width, 860pt with 32pt margins), over a fade of the page colour, so
    /// it reads as part of the page rather than a bar that starts at the sidebar.
    @ViewBuilder
    func tkComposerBar(wide: Bool = false) -> some View {
        if wide {
            self
                .padding(.horizontal, 32)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
                .background {
                    LinearGradient(stops: [.init(color: TK.page.opacity(0), location: 0), .init(color: TK.page, location: 0.45)],
                                   startPoint: .top, endPoint: .bottom)
                        .padding(.top, -20)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
        } else {
            self
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(TK.surface.ignoresSafeArea())
                .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        }
    }
}
