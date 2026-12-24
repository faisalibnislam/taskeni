import SwiftUI

/// Spacing, radii, sizes and shadows from src/styles/tokens/* and the skin overrides.
enum TKSpace {
    static let s2: CGFloat = 2, s4: CGFloat = 4, s8: CGFloat = 8, s12: CGFloat = 12, s16: CGFloat = 16
    static let s20: CGFloat = 20, s24: CGFloat = 24, s28: CGFloat = 28, s32: CGFloat = 32, s40: CGFloat = 40
    static let s48: CGFloat = 48
    static let padCardCompact: CGFloat = 12, padCard: CGFloat = 16, padCardRoomy: CGFloat = 24
    static let padPageY: CGFloat = 28
    static let gapInline: CGFloat = 8, gapStack: CGFloat = 12, gapSection: CGFloat = 32
    static let gapBoardColumn: CGFloat = 16, gapBoardCard: CGFloat = 12

    /// --pad-page-x: 16 under 600 pt, 24 to 1023, 32 above (src/styles/responsive.css).
    static func pagePadX(width: CGFloat) -> CGFloat { width < 600 ? 16 : width < 1024 ? 24 : 32 }
}

enum TKRadius {
    static let xs: CGFloat = 2, sm: CGFloat = 3, md: CGFloat = 4, lg: CGFloat = 5, xl: CGFloat = 6
    static let xxl: CGFloat = 7, card: CGFloat = 8, panel: CGFloat = 8, sheet: CGFloat = 8, pill: CGFloat = 8
    static let control: CGFloat = 5, navItem: CGFloat = 5
}

enum TKSize {
    static let controlXS: CGFloat = 24, controlSM: CGFloat = 28, controlMD: CGFloat = 32, controlLG: CGFloat = 36
    static let controlXL: CGFloat = 44, control2XL: CGFloat = 48
    static let sidebar: CGFloat = 248, sidebarCollapsed: CGFloat = 64, boardColumn: CGFloat = 296
    static let detailPane: CGFloat = 420, drawer: CGFloat = 520
    /// Size classes (src/shared/layout.ts): compact < 600, medium 600–1023, expanded ≥ 1024.
    static let compactMax: CGFloat = 600, expandedMin: CGFloat = 1024
    /// Minimum hit target on touch screens (the web's touch rule and Apple's guidance).
    static let hit: CGFloat = 44
    /// Pressed controls scale to 98.5% (src/styles/tokens/motion.css --press-scale).
    static let press: CGFloat = 0.985
}

/// The web's box-shadow tokens as stacked SwiftUI shadows.
enum TKShadow: Sendable {
    case xs, sm, card, md, lg, popover, dialog, drag, navFloat

    fileprivate var layers: [(Double, CGFloat, CGFloat)] {
        // (opacity of ink, blur, y). CSS blur radius ≈ 2 × SwiftUI radius.
        switch self {
        case .xs: [(0.05, 2, 1)]
        case .sm: [(0.07, 14, 4)]
        case .card: [(0.07, 30, 10)]
        case .md: [(0.04, 6, 2), (0.05, 20, 8)]
        case .lg: [(0.04, 10, 4), (0.07, 36, 16)]
        case .popover: [(0.05, 6, 2), (0.10, 34, 14)]
        case .dialog: [(0.12, 24, 10), (0.24, 80, 36)]
        case .drag: [(0.07, 14, 6), (0.12, 44, 20)]
        case .navFloat: [(0.06, 12, 4), (0.12, 40, 16)]
        }
    }
}

private struct TKShadowModifier: ViewModifier {
    let shadow: TKShadow
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let layers = shadow.layers
        let dark = scheme == .dark
        // Dark mode: black shadows, stronger (skin.css:171-180).
        let color: (Double) -> Color = { o in dark ? Color.black.opacity(min(0.65, o * 5)) : Color(hex: 0x1E2120, opacity: o) }
        return content
            .shadow(color: color(layers[0].0), radius: layers[0].1 / 2, y: layers[0].2)
            .shadow(color: layers.count > 1 ? color(layers[1].0) : .clear, radius: layers.count > 1 ? layers[1].1 / 2 : 0,
                    y: layers.count > 1 ? layers[1].2 : 0)
    }
}

extension View {
    /// The shadow of the view as one shape. (SwiftUI's `.shadow` on a stack shades every child on its
    /// own, so text and fields inside would each cast one; the group makes it one layer, like CSS.)
    func tkShadow(_ shadow: TKShadow) -> some View { compositingGroup().modifier(TKShadowModifier(shadow: shadow)) }

    /// A web "card": surface, 1 px subtle border, radius and shadow.
    func tkCard(radius: CGFloat = TKRadius.card, fill: Color = TK.surfaceDefault, shadow: TKShadow? = .card,
                border: Color = TK.borderSubtle) -> some View {
        // The shadow sits on the card's own shape, so nothing inside it casts one.
        self
            .background { RoundedRectangle(cornerRadius: radius).fill(fill).modifier(OptionalShadow(shadow: shadow)) }
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(border, lineWidth: 1).allowsHitTesting(false))
    }
}

private struct OptionalShadow: ViewModifier {
    let shadow: TKShadow?
    func body(content: Content) -> some View {
        if let shadow { content.tkShadow(shadow) } else { content }
    }
}


extension View {
    /// Grows the touch area to at least 44 × 44 pt around a smaller control without changing its
    /// layout, so controls keep the web's sizes and stay easy to tap.
    func tkHitSlop(_ minimum: CGFloat = TKSize.hit) -> some View { modifier(HitSlop(minimum: minimum)) }
}

private struct HitSlop: ViewModifier {
    let minimum: CGFloat
    @State private var size: CGSize = .zero

    func body(content: Content) -> some View {
        let dx = max(0, (minimum - size.width) / 2), dy = max(0, (minimum - size.height) / 2)
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .padding(.horizontal, dx).padding(.vertical, dy)
            .contentShape(.rect)
            .padding(.horizontal, -dx).padding(.vertical, -dy)
    }
}
