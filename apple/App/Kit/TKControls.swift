import SwiftUI

// The web's controls (src/ds/buttons, src/ds/forms), drawn by hand. Pressed states stand in for the
// web's hover; every control keeps at least a 44pt hit area even when it draws smaller.

enum TKVariant { case primary, secondary, subtle, destructive, destructiveSubtle, keni }
enum TKSize { case sm, md, lg }

/// A button in the system's styles with the web's corners (not iOS 26's capsules): primary is
/// prominent in Taskeni ink, secondary bordered, subtle borderless, Keni AI in Keni yellow,
/// destructive in red. Sizes map to control sizes and to the web's radii (4, 5, 6). The icon stays a
/// Lucide glyph (content); the label is the system font.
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

    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if loading { ProgressView().controlSize(.small) } else if let icon { TKIcon(icon, size: iconSize) }
                // Fixed-width digits, so counts in titles ("Archive all (3)") don't jiggle.
                if !title.isEmpty { Text(title).lineLimit(1).monospacedDigit() }
                if let iconRight, !loading { TKIcon(iconRight, size: iconSize) }
            }
            .font(size == .sm ? .subheadline.weight(.medium) : .body.weight(.medium))
            // Icons beside medium-weight labels draw a touch heavier, to match them.
            .environment(\.tkIconWeight, 1.75)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            // At least 44pt to touch, also where the system draws the bezel shorter (iPad).
            .tkTouchTarget()
        }
        .modifier(TKSystemButton(variant: variant))
        .buttonBorderShape(.roundedRectangle(radius: TK.R.button(size)))
        // iPhone keeps touch-sized buttons: small ones use the regular size there.
        .controlSize(size == .lg ? .large : size == .sm && hSize != .compact ? .small : .regular)
        .disabled(loading)
        .accessibilityLabel(title)
    }

    private var iconSize: CGFloat { size == .sm ? 13 : size == .lg ? 17 : 15 }
}

/// The system button style and tint for a variant.
struct TKSystemButton: ViewModifier {
    let variant: TKVariant

    func body(content: Content) -> some View {
        switch variant {
        case .primary:
            // The label is the web's --text-inverse: the system's white label vanishes on the light
            // ink fill in dark mode.
            content.buttonStyle(.borderedProminent).tint(TK.accent).foregroundStyle(TK.onAccent)
        case .secondary:
            content.buttonStyle(.bordered).tint(TK.ink)
        case .subtle:
            content.buttonStyle(.borderless).tint(TK.ink2)
        case .destructive:
            // Dark ink on terracotta (white on it fails contrast).
            content.buttonStyle(.borderedProminent).tint(TK.stateDanger).foregroundStyle(TK.inkFixed)
        case .destructiveSubtle:
            content.buttonStyle(.bordered).tint(TK.danger)
        case .keni:
            content.buttonStyle(.borderedProminent).tint(TK.keniYellow).foregroundStyle(TK.inkFixed)
        }
    }
}

/// The system styles for a custom label, with the web's corner (5 by default).
struct TKButtonStyle: PrimitiveButtonStyle {
    var variant: TKVariant = .secondary
    var radius: CGFloat = TK.R.lg

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) { configuration.label }
            .modifier(TKSystemButton(variant: variant))
            .buttonBorderShape(.roundedRectangle(radius: radius))
    }
}

/// An icon button in the system's styles with the web's corners (4, 5, 6 by size, as the web's
/// IconButton), with an optional count badge.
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

    var body: some View {
        Button(action: action) {
            TKIcon(icon, size: size == .sm ? 14 : size == .lg ? 18 : 16)
                .frame(width: size == .sm ? 18 : 22, height: size == .sm ? 18 : 22)
                // The whole 44pt frame below belongs to the button, not only its bezel.
                .tkTouchTarget()
        }
        .modifier(style)
        .buttonBorderShape(.roundedRectangle(radius: TK.R.button(size)))
        .controlSize(size == .sm ? .small : .regular)
        .overlay(alignment: .topTrailing) {
            if let badge, badge > 0 {
                Text(badge > 99 ? "99+" : "\(badge)")
                    .font(.caption2.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(TK.onAccent)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 17, minHeight: 17)
                    .background(TK.accent, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                    .offset(x: 4, y: -4)
                    .accessibilityHidden(true)
            }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityLabel(label)
        .accessibilityValue(badge.map { "\($0)" } ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var style: TKSystemButton {
        if selected { return TKSystemButton(variant: .primary) }
        switch variant {
        case .secondary: return TKSystemButton(variant: .secondary)
        case .subtle: return TKSystemButton(variant: .subtle)
        case .primary, .inverse: return TKSystemButton(variant: .primary)
        case .destructive: return TKSystemButton(variant: .destructiveSubtle)
        case .keni: return TKSystemButton(variant: .keni)
        }
    }
}

/// DS.SegmentedControl, drawn so its corners are the web's (the track 5, the thumb 4; 3 small):
/// the system's segmented control is a capsule on iOS 26. On iPhone it's 44pt tall and spans its row;
/// elsewhere it hugs its labels unless `fullWidth`.
struct TKSegmented<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var size: TKSize = .md
    var fullWidth = false
    /// Optional icon names, one per option, drawn before the label (Home's Cards / List).
    var icons: [String] = []
    @Namespace private var thumb
    /// Where the thumb sits. Only the thumb animates; `selection` changes without animation, so the
    /// content that depends on it (often a whole card or page) swaps in one frame instead of
    /// re-laying out under the animation, which dropped frames.
    @State private var thumbAt: Value?
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        let phone = hSize == .compact
        let sm = size == .sm && !phone
        let shown = thumbAt ?? selection
        TKSegmentRow(fill: fullWidth || phone) {
            // Keyed by each option's value, not its position.
            ForEach(Array(options.enumerated()), id: \.element.value) { i, o in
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
                    .environment(\.tkIconWeight, 1.75)
                    .padding(.horizontal, phone ? 6 : sm ? 8 : 12)
                    .frame(maxWidth: fullWidth || phone ? .infinity : nil, minHeight: phone ? 40 : sm ? 28 : 32)
                    .background {
                        if on {
                            Color.clear
                                .tkShadow(.sm, fill: TK.surface, radius: TK.R.segmentThumb(sm ? .sm : .md))
                                .matchedGeometryEffect(id: "thumb", in: thumb)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(o.label)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(2)
        .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.segmentTrack(sm ? .sm : .md), style: .continuous))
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
        let shown = height.map { hSize == .compact ? max($0, 44) : $0 }
        // The web's Input corner for the height it's drawn at (5 at 36pt, 6 at 44pt).
        let shape = RoundedRectangle(cornerRadius: shown.map { TK.R.field(height: $0) } ?? radius, style: .continuous)
        content
            .frame(minHeight: shown)
            .background(TK.surface, in: shape)
            .overlay { shape.strokeBorder(focused ? TK.focus : TK.border) }
            .background { shape.stroke(TK.focusRing, lineWidth: focused ? 6 : 0).padding(-1) }
            .animation(TK.Motion.fast, value: focused)
    }
}

/// A search field in the system's look (filled, magnifier, a clear button once there's text) with
/// the web's SearchField corner, 6 at this height, rather than a capsule.
struct TKSearchField: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: TK.R.field(height: 40), style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: TK.R.field(height: 40), style: .continuous))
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

/// DS.Checkbox: a rounded square with the web's corner (3), outlined when off, filled ink with a
/// check when on.
struct TKCheckbox: View {
    let on: Bool
    @ScaledMetric(relativeTo: .body) private var box: CGFloat = 20
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: TK.R.checkbox, style: .continuous)
        ZStack {
            shape.fill(on ? TK.accent : TK.surface)
            shape.strokeBorder(on ? TK.accent : TK.ink3, lineWidth: 1.5)
            if on {
                Image(systemName: "checkmark")
                    .font(.system(size: box * 0.6, weight: .bold))
                    .foregroundStyle(TK.onAccent)
                    .transition(.tkIconSwap)
            }
        }
        .frame(width: box, height: box)
        .frame(width: 24, height: 24)
        .animation(TK.Motion.fast, value: on)
        .accessibilityHidden(true)
    }
}


/// The message box pinned at the bottom of a screen (task comments, Keni AI): a field with the web's
/// comment-box corner (5) and a send button of the same height and corner, muted until there's
/// something to send. Put it on a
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
                .background(fill, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(focus.wrappedValue ? TK.focus : (fill == TK.page ? TK.borderSubtle : TK.border)) }
                .tkAnimation(TK.Motion.fast, value: focus.wrappedValue)
            Button(action: send) {
                Group {
                    if busy { TKSpinner(size: 16) } else { TKIcon("arrow-left", size: 18, weight: 2).rotationEffect(.degrees(90)) }
                }
                .foregroundStyle(empty && !busy ? TK.ink3 : TK.onAccent)
                .frame(width: 46, height: 46)
                .background(empty && !busy ? TK.muted : TK.accent, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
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
                .background { TK.surface.ignoresSafeArea() }
                .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        }
    }
}

extension AnyTransition {
    /// An icon changing state: in from a quarter size, faded and blurred (out the same way).
    static var tkIconSwap: AnyTransition {
        .modifier(active: TKIconSwapEffect(on: false), identity: TKIconSwapEffect(on: true))
    }
}

private struct TKIconSwapEffect: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(on || reduceMotion ? 1 : 0.25)
            .opacity(on ? 1 : 0)
            .blur(radius: on || reduceMotion ? 0 : 4)
    }
}
