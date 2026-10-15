import SwiftUI
import UIKit

/// The Pastel palette from the web app (src/styles/skin.css, tokens/tints.css), light and dark.
enum Theme {
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }

    // Surfaces
    static let backgroundUI = dyn(0xF5F4E9, 0x14130F)
    static let cardUI = dyn(0xFFFFFF, 0x1D1C17)
    static let mutedUI = dyn(0xEEECDD, 0x26251F)
    static let columnUI = dyn(0xECEAD9, 0x23221C)

    static let background = Color(uiColor: backgroundUI)
    static let card = Color(uiColor: cardUI)
    static let muted = Color(uiColor: mutedUI)
    static let column = Color(uiColor: columnUI)

    // Text
    static let ink = Color(uiColor: dyn(0x1B1A14, 0xF2F0E4))
    static let ink2 = Color(uiColor: dyn(0x5A5847, 0xC4C2B0))
    static let ink3 = Color(uiColor: dyn(0x6B6957, 0xA6A491))
    static let line = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.95, alpha: 0.09) : UIColor(red: 27 / 255, green: 26 / 255, blue: 20 / 255, alpha: 0.08) })

    /// Ink that stays dark (on yellow fills).
    static let inkFixed = Color(uiColor: UIColor(hex: 0x1B1A14))
    static let creamFixed = Color(uiColor: UIColor(hex: 0xF5F4E9))

    // Accents
    static let yellow = Color(uiColor: UIColor(hex: 0xFBE77C))
    static let yellowUI = UIColor(hex: 0xFBE77C)
    static let yellowSoft = Color(uiColor: dyn(0xFEF6CC, 0x2E2A14))
    static let danger = Color(uiColor: dyn(0xA93A27, 0xF2AE9F))
    static let success = Color(uiColor: dyn(0x5E7A2E, 0xB9D68B))
    static let info = Color(uiColor: dyn(0x2F6B71, 0x9FD0D5))
    static let warning = Color(uiColor: dyn(0x7A6400, 0xEBD56A))

    /// Primary action fill: ink in light mode, yellow in dark mode (keeps contrast both ways).
    static let action = Color(uiColor: dyn(0x1B1A14, 0xFBE77C))
    static let onAction = Color(uiColor: dyn(0xF5F4E9, 0x1B1A14))

    static func priority(_ p: String) -> Color {
        switch p {
        case "urgent": return Color(uiColor: UIColor(hex: 0xC68577))
        case "high": return Color(uiColor: UIColor(hex: 0xE08A4A))
        case "medium": return Color(uiColor: UIColor(hex: 0x7AB5BA))
        case "low": return Color(uiColor: UIColor(hex: 0x92A96B))
        default: return Color(uiColor: UIColor(hex: 0xAEAC96))
        }
    }

    static let priorities: [(value: String, label: String)] = [("urgent", "Urgent"), ("high", "High"), ("medium", "Medium"), ("low", "Low"), ("none", "No priority")]
}

/// Label, avatar, and board tones (src/ds/tints.js): a soft fill, a readable ink, a dot, a solid.
struct Tone: Equatable {
    let bg: Color
    let fg: Color
    let dot: Color
    let solid: Color

    private static let aliases: [String: String] = [
        "gray": "gray", "neutral": "gray", "amber": "yellow", "yellow": "yellow", "melon": "yellow",
        "leaf": "green", "green": "green", "teal": "green", "blue": "blue", "orange": "peach", "peach": "peach",
        "pink": "pink", "lavender": "lavender", "purple": "lavender", "danger": "red", "red": "red",
    ]

    private static func make(_ l: (UInt32, UInt32, UInt32, UInt32), _ d: (UInt32, UInt32, UInt32, UInt32)) -> Tone {
        func c(_ a: UInt32, _ b: UInt32) -> Color { Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: b) : UIColor(hex: a) }) }
        return Tone(bg: c(l.0, d.0), fg: c(l.1, d.1), dot: c(l.2, d.2), solid: c(l.3, d.3))
    }

    private static let table: [String: Tone] = [
        "gray": make((0xEEECDD, 0x5A5847, 0xAEAC96, 0xDDDBC6), (0x2A2923, 0xC9C7B5, 0x6E6C5D, 0xB7B5A2)),
        "yellow": make((0xFEF6CC, 0x6B5800, 0xE3C534, 0xFBE77C), (0x2E2A14, 0xEBD56A, 0xC9AE33, 0xDCCB6C)),
        "green": make((0xEDF4DE, 0x4E6630, 0x92A96B, 0xBEDC8C), (0x1F2818, 0xB9D68B, 0x7E9A55, 0xA9C77C)),
        "blue": make((0xE2F0F1, 0x2F6B71, 0x7AB5BA, 0xAED8DC), (0x172628, 0x9FD0D5, 0x5E9AA0, 0x9CC6CA)),
        "peach": make((0xFDEADB, 0x8A4A1C, 0xE8A06A, 0xF8C59C), (0x2E2017, 0xF0B587, 0xC98552, 0xE3B188)),
        "pink": make((0xFBE6ED, 0x8C3650, 0xE295AA, 0xF4C2CE), (0x2E1A21, 0xEDAFC0, 0xC07A8D, 0xDDA9B6)),
        "lavender": make((0xEDEAF7, 0x4E4582, 0xA99DD6, 0xD2CBEA), (0x221F31, 0xC3BAE8, 0x8C80BE, 0xB9B1D8)),
        "red": make((0xFBEBE6, 0x963B2B, 0xC68577, 0xF2AE9F), (0x2E1B17, 0xF2AE9F, 0xB5705F, 0xE09A8B)),
    ]

    static func of(_ name: String?) -> Tone {
        table[aliases[name ?? ""] ?? "gray"] ?? table["gray"]!
    }

    /// A stable tone for something without one (a board), from its id.
    static func hashed(_ key: String) -> Tone {
        let names = ["yellow", "blue", "green", "peach", "lavender", "pink"]
        let h = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return of(names[h % names.count])
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Font {
    /// The web app's display style: light, tightly tracked large numbers and titles.
    static func display(_ size: CGFloat, weight: Font.Weight = .light) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

/// Card surface used across native screens.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line))
    }
}

extension View {
    func card(radius: CGFloat = 18) -> some View { modifier(CardBackground(radius: radius)) }
}
