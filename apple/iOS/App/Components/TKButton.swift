import SwiftUI

/// The web's `DS.Button` (src/ds/buttons/Button.jsx): sm 28 / md 36 / lg 44 tall, 1 px border,
/// pressed scale 0.985, disabled at 45% opacity. Touch targets grow to 44 pt without changing the look.
struct TKButton: View {
    enum Variant: Sendable { case primary, secondary, subtle, destructive, destructiveSubtle, keni }
    enum Size: Sendable { case sm, md, lg }

    let title: String
    var icon: String?
    var iconRight: String?
    var variant: Variant = .secondary
    var size: Size = .md
    var fullWidth = false
    var loading = false
    /// Icon-only at narrow widths (the web's compact top bar); the title stays the accessibility label.
    var iconOnly = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, icon: String? = nil, iconRight: String? = nil, variant: Variant = .secondary, size: Size = .md,
         fullWidth: Bool = false, loading: Bool = false, iconOnly: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.iconRight = iconRight
        self.variant = variant
        self.size = size
        self.fullWidth = fullWidth
        self.loading = loading
        self.iconOnly = iconOnly
        self.action = action
    }

    @ScaledMetric private var textScale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: metrics.gap) {
                if loading {
                    ProgressView().controlSize(.mini).tint(style.fg)
                } else if let icon {
                    TKIcon(icon, size: variant == .keni && size != .sm ? 20 : metrics.icon)
                }
                if !iconOnly {
                    // At the accessibility text sizes a long label takes two lines.
                    Text(title).lineLimit(textSize.isAccessibilitySize ? 2 : 1).multilineTextAlignment(.leading).opacity(loading ? 0.7 : 1)
                }
                if let iconRight, !loading { TKIcon(iconRight, size: metrics.icon) }
            }
            .tkFont(.control(metrics.font))
            .padding(.horizontal, (iconOnly ? 10 : metrics.padX) + 1) // the web's border sits outside its padding
            .frame(minHeight: metrics.height * max(1, textScale))
            .frame(maxWidth: fullWidth ? .infinity : nil)
        }
        .buttonStyle(TKButtonStyle(variant: variant, radius: metrics.radius))
        .disabled(loading)
        .accessibilityLabel(Text(title))
    }

    private var metrics: (height: CGFloat, padX: CGFloat, font: CGFloat, radius: CGFloat, icon: CGFloat, gap: CGFloat) {
        switch size {
        case .sm: (28, 12, 13, 4, 14, 4)
        case .md: (36, 16, 14, 5, 16, 8)
        case .lg: (44, 20, 15, 6, 18, 8)
        }
    }

    private var style: TKButtonStyle.Colors { TKButtonStyle.colors(variant, pressed: false) }
}

struct TKButtonStyle: ButtonStyle {
    let variant: TKButton.Variant
    var radius: CGFloat = 5

    struct Colors { var bg: Color; var fg: Color; var border: Color; var shadow: Bool }

    static func colors(_ v: TKButton.Variant, pressed: Bool) -> Colors {
        switch v {
        case .primary: Colors(bg: pressed ? TK.accentHover : TK.accent, fg: TK.textInverse, border: .clear, shadow: true)
        case .secondary: Colors(bg: pressed ? TK.surfaceSubtle : TK.surfaceDefault, fg: TK.textPrimary,
                                border: pressed ? TK.borderStrong : TK.borderDefault, shadow: true)
        case .subtle: Colors(bg: pressed ? TK.surfaceHover : .clear, fg: pressed ? TK.textPrimary : TK.textSecondary, border: .clear, shadow: false)
        case .destructive: Colors(bg: pressed ? TK.red600 : TK.stateDanger, fg: TK.textInverse, border: .clear, shadow: false)
        case .destructiveSubtle: Colors(bg: pressed ? TKTint.red.bg : TK.surfaceDangerSubtle, fg: TK.textDanger, border: .clear, shadow: false)
        case .keni: Colors(bg: pressed ? TK.keniHover : TK.keni, fg: TK.ink,
                           border: Color(hex: 0x1E2120, opacity: pressed ? 0.2 : 0.12), shadow: true)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        TKButtonBody(configuration: configuration, variant: variant, radius: radius)
    }
}

private struct TKButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let variant: TKButton.Variant
    let radius: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let c = TKButtonStyle.colors(variant, pressed: configuration.isPressed)
        configuration.label
            .foregroundStyle(c.fg)
            .background(c.bg, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(c.border, lineWidth: 1))
            .modifier(ButtonShadow(on: c.shadow))
            .tkHitSlop()
            .scaleEffect(configuration.isPressed ? TKSize.press : 1)
            .compositingGroup() // fades as one picture, so the label keeps its contrast with the fill
            .opacity(isEnabled ? 1 : 0.45)
            .animation(TKMotion.fast, value: configuration.isPressed)
    }
}

private struct ButtonShadow: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.tkShadow(.xs) } else { content }
    }
}

/// The web's `DS.IconButton`: square sm 28 / md 32 / lg 36 / xl 44, with an optional badge.
struct TKIconButton: View {
    enum Variant: Sendable { case subtle, secondary, primary, inverse, keni, destructive }
    enum Size: Sendable { case sm, md, lg, xl }

    let icon: String
    let label: String
    var variant: Variant = .subtle
    var size: Size = .md
    var selected = false
    var badge: Int?
    let action: () -> Void

    init(_ icon: String, label: String, variant: Variant = .subtle, size: Size = .md, selected: Bool = false,
         badge: Int? = nil, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.variant = variant
        self.size = size
        self.selected = selected
        self.badge = badge
        self.action = action
    }

    @ScaledMetric private var textScale: CGFloat = 1

    var body: some View {
        // The button grows with larger text, up to a point, and its icon with it.
        let box = m.box * min(1.35, max(1, textScale))
        Button(action: action) {
            TKIcon(icon, size: variant == .keni ? m.icon + 2 : m.icon)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: box, height: box)
        }
        .buttonStyle(TKIconButtonStyle(variant: variant, radius: m.radius, selected: selected))
        .overlay(alignment: .topTrailing) {
            if let badge, badge > 0 {
                Text(badge > 99 ? "99+" : "\(badge)")
                    .tkFont(.control(10))
                    .foregroundStyle(TK.textInverse)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 17, minHeight: 17)
                    .background(TK.accent, in: .rect(cornerRadius: 8.5))
                    .overlay(RoundedRectangle(cornerRadius: 8.5).strokeBorder(TK.surfaceDefault, lineWidth: 1.5))
                    .offset(x: 4, y: -4)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(badge.map { Text("\($0)") } ?? Text(""))
    }

    private var m: (box: CGFloat, icon: CGFloat, radius: CGFloat) {
        switch size {
        case .sm: (28, 14, 4)
        case .md: (32, 16, 5)
        case .lg: (36, 18, 6)
        case .xl: (44, 20, 6)
        }
    }
}

struct TKIconButtonStyle: ButtonStyle {
    let variant: TKIconButton.Variant
    let radius: CGFloat
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        let p = configuration.isPressed
        let (bg, fg, border): (Color, Color, Color) = {
            if selected { return (TK.surfaceInverse, TK.textInverse, .clear) }
            switch variant {
            case .subtle: return (p ? TK.surfaceHover : .clear, p ? TK.textPrimary : TK.textTertiary, .clear)
            case .secondary: return (p ? TK.surfaceSubtle : TK.surfaceDefault, TK.textSecondary, p ? TK.borderStrong : TK.borderDefault)
            case .primary: return (p ? TK.accentHover : TK.accent, TK.textInverse, .clear)
            case .inverse: return (p ? TK.surfaceInverseHover : TK.surfaceInverse, TK.textInverse, .clear)
            case .keni: return (p ? TK.keniHover : TK.keni, TK.ink, Color(hex: 0x1E2120, opacity: p ? 0.2 : 0.12))
            case .destructive: return (p ? TK.surfaceDangerSubtle : .clear, TK.textDanger, .clear)
            }
        }()
        return configuration.label
            .foregroundStyle(fg)
            .background(bg, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(border, lineWidth: 1))
            .tkHitSlop()
            .scaleEffect(p ? TKSize.press : 1)
            .animation(TKMotion.fast, value: p)
    }
}
