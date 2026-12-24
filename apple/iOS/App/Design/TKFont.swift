import SwiftUI
import UIKit

/// The web app's type roles (src/styles/skin.css and src/styles/tokens/typography.css), in Geist.
/// Sizes are the web's CSS px (= points) and scale with Dynamic Type relative to a system style.
struct TKType: Sendable {
    var size: CGFloat
    var weight: Weight
    /// CSS line-height as a multiple of the size.
    var lineHeight: CGFloat
    /// CSS letter-spacing in em.
    var tracking: CGFloat = 0
    var relativeTo: Font.TextStyle = .body
    /// A control's text: Geist's own line, so an icon and its label centre together in a fixed height.
    var plain = false

    enum Weight: Sendable {
        case light, regular, medium, semibold
        var postScript: String {
            switch self {
            case .light: "Geist-Light"
            case .regular: "Geist-Regular"
            case .medium: "Geist-Medium"
            case .semibold: "Geist-SemiBold"
            }
        }
    }

    // Page and section titles (phone sizes where the web clamps: title-lg is 18px under ~430px).
    static let display = TKType(size: 44, weight: .light, lineHeight: 1, tracking: -0.055, relativeTo: .largeTitle)
    static let titleXL = TKType(size: 36, weight: .light, lineHeight: 1.02, tracking: -0.055, relativeTo: .largeTitle)
    static let titleLgPhone = TKType(size: 18, weight: .light, lineHeight: 1.1, tracking: -0.02, relativeTo: .title3)
    static let titleLg = TKType(size: 30, weight: .light, lineHeight: 1.1, tracking: -0.02, relativeTo: .title)
    static let h1 = TKType(size: 32, weight: .light, lineHeight: 1.1, tracking: -0.02, relativeTo: .title)
    static let h2 = TKType(size: 26, weight: .light, lineHeight: 1.2, tracking: -0.02, relativeTo: .title2)
    static let h3 = TKType(size: 20, weight: .regular, lineHeight: 1.34, relativeTo: .title3)
    static let h4 = TKType(size: 17, weight: .medium, lineHeight: 1.38, relativeTo: .headline)
    static let metric = TKType(size: 44, weight: .light, lineHeight: 1, tracking: -0.02, relativeTo: .largeTitle)
    static let metricSm = TKType(size: 32, weight: .light, lineHeight: 1, tracking: -0.02, relativeTo: .title)
    static let cardTitle = TKType(size: 15, weight: .medium, lineHeight: 1.4, relativeTo: .headline)
    static let body = TKType(size: 14, weight: .regular, lineHeight: 1.55, relativeTo: .body)
    static let bodySm = TKType(size: 13, weight: .regular, lineHeight: 1.5, relativeTo: .subheadline)
    static let label = TKType(size: 12, weight: .medium, lineHeight: 1.34, relativeTo: .footnote)
    static let labelSm = TKType(size: 11.5, weight: .medium, lineHeight: 1.3, relativeTo: .caption)
    static let meta = TKType(size: 12, weight: .regular, lineHeight: 1.4, relativeTo: .footnote)
    static let eyebrow = TKType(size: 11, weight: .medium, lineHeight: 1.3, tracking: 0.03, relativeTo: .caption2)
    static let section = TKType(size: 12.5, weight: .medium, lineHeight: 1.3, tracking: 0.02, relativeTo: .caption)
    static let chip = TKType(size: 10.5, weight: .medium, lineHeight: 1, relativeTo: .caption2)
    static let mono = TKType(size: 12, weight: .regular, lineHeight: 1.4, relativeTo: .footnote)

    /// A control's text: `medium` at a size (buttons 13/14/15, nav items 13).
    static func control(_ size: CGFloat, _ weight: Weight = .medium) -> TKType {
        TKType(size: size, weight: weight, lineHeight: 1, relativeTo: size >= 15 ? .body : .subheadline, plain: true)
    }

    func with(size: CGFloat? = nil, weight: Weight? = nil, tracking: CGFloat? = nil) -> TKType {
        var t = self
        if let size { t.size = size }
        if let weight { t.weight = weight }
        if let tracking { t.tracking = tracking }
        return t
    }

    var font: Font { .custom(weight.postScript, size: size, relativeTo: relativeTo) }

    /// Extra space between lines so the line box matches the web's line-height.
    var lineSpacing: CGFloat {
        let natural = UIFont(name: weight.postScript, size: size)?.lineHeight ?? size * 1.2
        return max(0, size * lineHeight - natural)
    }
}

/// Text as CSS sets it: the exact size (`Font.custom(relativeTo:)` rounds 10.5, 11.5 and 12.5), the
/// line-height with its half-leading above the first line and below the last, tracking in em, all
/// scaling with Dynamic Type.
private struct TKTypeModifier: ViewModifier {
    let type: TKType
    @ScaledMetric private var hundred: CGFloat

    init(type: TKType) {
        self.type = type
        _hundred = ScaledMetric(wrappedValue: 100, relativeTo: type.relativeTo)
    }

    func body(content: Content) -> some View {
        let size = type.size * hundred / 100
        let text = content.font(.custom(type.weight.postScript, fixedSize: size)).tracking(type.tracking * size)
        if type.plain { text } else {
            // `lineHeight` changes the line above the baseline only; CSS shares it above and below.
            text.lineHeight(.multiple(factor: type.lineHeight)).offset(y: size * (type.lineHeight - 1.3) / 2)
        }
    }
}

extension View {
    /// The web's `font: var(--type-…)` with its tracking and line height.
    func tkFont(_ type: TKType) -> some View { modifier(TKTypeModifier(type: type)) }

    /// The same with another line-height.
    func tkFont(_ type: TKType, line: CGFloat) -> some View {
        var t = type
        t.lineHeight = line
        t.plain = false
        return tkFont(t)
    }
}
