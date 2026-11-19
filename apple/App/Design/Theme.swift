import SwiftUI
import TaskeniKit

/// The sage palette from the web app (src/styles/skin.css, tokens/tints.css), light and dark.
enum Theme {
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> PlatformColor {
        .dynamic(light: PlatformColor(hex: light), dark: PlatformColor(hex: dark))
    }

    // Surfaces
    static let backgroundUI = dyn(0xEEF0EE, 0x121514)
    static let cardUI = dyn(0xFFFFFF, 0x1A1E1C)
    static let mutedUI = dyn(0xE3E7E4, 0x222725)
    static let columnUI = dyn(0xE3E7E4, 0x0E100F)

    static let background = Color(platform: backgroundUI)
    static let card = Color(platform: cardUI)
    static let muted = Color(platform: mutedUI)
    static let column = Color(platform: columnUI)

    // Text
    static let ink = Color(platform: dyn(0x1E2120, 0xEEF2EF))
    static let ink2 = Color(platform: dyn(0x4F5652, 0xBFC6C1))
    static let ink3 = Color(platform: dyn(0x5B635E, 0xA3ABA6))
    static let line = Color(platform: .dynamic(light: PlatformColor(red: 30 / 255, green: 33 / 255, blue: 32 / 255, alpha: 0.08), dark: PlatformColor(white: 0.95, alpha: 0.09)))

    /// Ink that stays dark (on accent fills).
    static let inkFixed = Color(platform: PlatformColor(hex: 0x1E2120))
    static let creamFixed = Color(platform: PlatformColor(hex: 0xEEF0EE))

    // Accents. `yellow` is the highlight accent: soft terracotta since the 2026-10 palette (dark ink
    // on it is 4.9:1; never white text). The logo tile keeps the brand yellow (`brandYellow`).
    static let yellow = Color(platform: PlatformColor(hex: 0xCF7656))
    static let yellowUI = PlatformColor(hex: 0xCF7656)
    static let yellowSoft = Color(platform: dyn(0xF7E6DE, 0x2E1F19))
    static let brandYellow = Color(platform: PlatformColor(hex: 0xFBE77C))
    static let danger = Color(platform: dyn(0xA23F28, 0xF2AE97))
    static let success = Color(platform: dyn(0x4F6A2E, 0xB5D38C))
    static let info = Color(platform: dyn(0x36707A, 0x9FD0D5))
    static let warning = Color(platform: dyn(0x7A5A12, 0xE3C987))

    /// Primary action fill: ink with white text in light mode, light with dark text in dark mode.
    /// Swipe-to-delete and similar filled destructive buttons: white text passes AA on it in both themes.
    static let destructiveFill = Color(platform: PlatformColor(hex: 0xA23F28))
    static let action = Color(platform: dyn(0x1E2120, 0xEEF2EF))
    static let onAction = Color(platform: dyn(0xFFFFFF, 0x121514))

    static func priority(_ p: String) -> Color {
        switch p {
        case "urgent": return Color(platform: PlatformColor(hex: 0xC68577))
        case "high": return Color(platform: PlatformColor(hex: 0xE08A4A))
        case "medium": return Color(platform: PlatformColor(hex: 0x7AB5BA))
        case "low": return Color(platform: PlatformColor(hex: 0x92A96B))
        default: return Color(platform: PlatformColor(hex: 0x98A19B))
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
        func c(_ a: UInt32, _ b: UInt32) -> Color { Color(platform: .dynamic(light: PlatformColor(hex: a), dark: PlatformColor(hex: b))) }
        return Tone(bg: c(l.0, d.0), fg: c(l.1, d.1), dot: c(l.2, d.2), solid: c(l.3, d.3))
    }

    private static let table: [String: Tone] = [
        "gray": make((0xE3E7E4, 0x4A514D, 0x98A19B, 0xC9D0CB), (0x262B29, 0xBFC6C1, 0x5E6662, 0xA3ABA6)),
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

/// A board's tile, as in the web app: its pastel colour with its icon in near-black ink, the same in
/// light and dark mode (every tile clears 10:1 with the ink).
struct BoardTile: View {
    let id: String
    var icon: String?
    var colorHex: String?
    var size: CGFloat = 30

    var body: some View {
        // DS.BoardIcon: the Lucide icon in tile ink on the pastel, a faint inset ring, the web's corner.
        let radius: CGFloat = size <= 16 ? 4 : size <= 20 ? 5 : size <= 24 ? 6 : size <= 32 ? 7 : 8
        Group {
            if TKIconLibrary.icon(icon ?? "columns-3") != nil {
                TKIcon(icon ?? "columns-3", size: (size * 0.53).rounded(), weight: size <= 20 ? 1.75 : 1.6)
            } else {
                Image(systemName: BoardStyle.symbol(icon)).font(.system(size: size * 0.45, weight: .semibold))
            }
        }
        .foregroundStyle(Theme.inkFixed)
        .frame(width: size, height: size)
        .background(BoardTile.color(colorHex, id: id), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.inkFixed.opacity(0.1)))
        .accessibilityHidden(true)
    }

    /// The tile colour for a board (also used for small swatches).
    static func color(_ hex: String?, id: String) -> Color {
        Color(platform: PlatformColor(hex: UInt32(BoardStyle.hex(hex, id: id).dropFirst(), radix: 16) ?? 0xC1D9FF))
    }
}


extension Font {
    /// The web app's display style: light, tightly tracked large numbers and titles.
    static func display(_ size: CGFloat, weight: Font.Weight = .light) -> Font {
        geist(size: size, weight: weight, relativeTo: .largeTitle)
    }

    /// Geist, the web app's typeface, at the web's sizes for each text style (src/styles/skin.css:
    /// 15px card titles, 14px body, 12–13px meta, light 24–30px titles). Scales with Dynamic Type.
    /// Extensions don't bundle the font and fall back to the system font.
    static func geist(_ style: Font.TextStyle) -> Font {
        switch style {
        case .largeTitle: return geist(size: 30, weight: .light, relativeTo: style)
        case .title: return geist(size: 28, weight: .light, relativeTo: style)
        case .title2: return geist(size: 24, weight: .light, relativeTo: style)
        case .title3: return geist(size: 20, relativeTo: style)
        case .headline: return geist(size: 15, weight: .medium, relativeTo: style)
        case .body: return geist(size: 15, relativeTo: style)
        case .callout: return geist(size: 14, relativeTo: style)
        case .subheadline: return geist(size: 14, relativeTo: style)
        case .footnote: return geist(size: 13, relativeTo: style)
        case .caption: return geist(size: 12, relativeTo: style)
        case .caption2: return geist(size: 11, relativeTo: style)
        @unknown default: return geist(size: 15, relativeTo: style)
        }
    }

    static func geist(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let size = TypeScale.scaled(size)
        return .custom(Geist.name(TypeScale.weight(weight, at: size)), size: size, relativeTo: style)
    }
}

/// A size multiplier on top of Dynamic Type: 1.2 on iPhone (set at launch), 1 on iPad and in extensions.
/// Icons grow half as much, so they stay in proportion inside their fixed-size buttons.
enum TypeScale {
    nonisolated(unsafe) static var factor: CGFloat = 1
    static var icon: CGFloat { 1 + (factor - 1) / 2 }

    /// On iPhone every text snaps to one fixed scale (by the size it was designed at, the web's):
    /// page title 28 · heading 22 · card title 17 · body 16 · row title 15 · meta 13 · caption 12.
    /// Display sizes (26pt and up, like the gauge's percentage) stay as they are. iPad: unchanged.
    /// Two weights for text: semibold and heavier become medium, and light is kept for titles
    /// and big numbers only (20pt and up).
    static func weight(_ w: Font.Weight, at size: CGFloat) -> Font.Weight {
        switch w {
        case .semibold, .bold, .heavy, .black: return .medium
        case .ultraLight, .thin, .light: return size >= 20 ? .light : .regular
        default: return w
        }
    }

    static func scaled(_ size: CGFloat) -> CGFloat {
        // iPad and extensions: the web's sizes, snapped to its scale.
        guard factor > 1 else {
            switch size {
            case 26...: return size      // display
            case 22..<26: return 24      // page titles
            case 18..<22: return 20      // headings
            case 15..<18: return 15      // card titles
            case 14..<15: return 14      // body
            case 12.5..<14: return 13    // secondary
            case 11.5..<12.5: return 12  // labels, meta
            default: return 11           // captions, badges
            }
        }
        // One step per role, as the system's text styles (Title 1, Title 2, Headline, Callout,
        // Subheadline, Footnote, Caption): meta and labels used to share 15pt with row titles,
        // one point under body, so a task's details read as loud as its title.
        switch size {
        case 26...: return size          // display
        case 22..<26: return 28          // page titles
        case 18..<22: return 22          // headings (sheet and section titles)
        case 15..<18: return 17          // card titles, emphasised lines
        case 14..<15: return 16          // body
        case 12.5..<14: return 15        // row titles, secondary text
        case 11.5..<12.5: return 13      // meta, labels, chips
        default: return 12               // captions, badges
        }
    }
}

/// The bundled Geist faces (Light to SemiBold: the web never goes heavier than 600).
enum Geist {
    static func name(_ weight: Font.Weight) -> String {
        switch weight {
        case .ultraLight, .thin, .light: return "Geist-Light"
        case .medium: return "Geist-Medium"
        case .semibold, .bold, .heavy, .black: return "Geist-SemiBold"
        default: return "Geist-Regular"
        }
    }

    #if os(iOS)
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: UIFont.TextStyle = .body) -> UIFont {
        let sized = TypeScale.scaled(size)
        let base = UIFont(name: name(TypeScale.weight(weight, at: sized)), size: sized) ?? .systemFont(ofSize: sized)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
    #endif
}

/// Card surface used across native screens.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 8
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line))
    }
}

extension View {
    func card(radius: CGFloat = 8) -> some View { modifier(CardBackground(radius: radius)) }
}
