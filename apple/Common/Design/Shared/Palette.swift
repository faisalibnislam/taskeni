import SwiftUI
import TaskeniKit

/// Taskeni's colours: the web app's sage palette (src/styles/skin.css, tokens/tints.css), light and
/// dark, with stronger values under Increase Contrast. Shared by the app, widgets, the Live Activity
/// and the share extension.
///
/// Only colour comes from the brand. Shapes, spacing, controls, materials and motion are Apple's.
///
/// Roles:
/// - `background` / `surface`: grouped page and the cells or cards on it (the system's grouped
///   backgrounds, in sage).
/// - `ink`, `secondary`, `tertiary`: text and glyphs, in place of `.primary` / `.secondary`.
/// - `accent`: the app's tint (ink: near-black in light mode, near-white in dark mode), as the web's
///   primary buttons and selection.
/// - `highlight`: terracotta, Taskeni's signature warm accent, for "today" and the one thing that
///   needs attention on a screen. Never carries text in light mode.
/// - `danger`, `success`, `warning`, `info` (text-safe) and their `…Fill` washes.
enum Palette {
    private static func c(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light), dark: PlatformColor(hex: dark)))
    }
    private static func c(_ light: UInt32, _ dark: UInt32, hc lightHC: UInt32, _ darkHC: UInt32) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light), dark: PlatformColor(hex: dark),
                                 lightHC: PlatformColor(hex: lightHC), darkHC: PlatformColor(hex: darkHC)))
    }
    /// A surface colour with a lifted dark value for elevated content (sheets, popovers).
    private static func c(_ light: UInt32, _ dark: UInt32, hc lightHC: UInt32, _ darkHC: UInt32, elevated darkElevated: UInt32, _ darkElevatedHC: UInt32) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light), dark: PlatformColor(hex: dark),
                                 lightHC: PlatformColor(hex: lightHC), darkHC: PlatformColor(hex: darkHC),
                                 darkElevated: PlatformColor(hex: darkElevated), darkElevatedHC: PlatformColor(hex: darkElevatedHC)))
    }
    private static func ca(_ light: UInt32, _ la: CGFloat, _ dark: UInt32, _ da: CGFloat, hc lha: CGFloat, _ dha: CGFloat) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light, alpha: la), dark: PlatformColor(hex: dark, alpha: da),
                                 lightHC: PlatformColor(hex: light, alpha: lha), darkHC: PlatformColor(hex: dark, alpha: dha)))
    }

    // MARK: surfaces
    /// The grouped page behind lists, forms and cards.
    /// In dark mode it lifts on elevated content (a sheet), as the system's grouped background does,
    /// so a sheet separates from the page under it.
    static let background = c(0xEEF0EE, 0x121514, hc: 0xE6E9E6, 0x0B0D0C, elevated: 0x1A1E1C, 0x141716)
    /// Cells, cards and sheets on the page.
    static let surface = c(0xFFFFFF, 0x1A1E1C, hc: 0xFFFFFF, 0x202523, elevated: 0x232826, 0x2A302D)
    /// A second level inside a surface (a well, a row inside a card).
    static let raised = c(0xF6F7F6, 0x222725, hc: 0xEEF0EE, 0x2A302D, elevated: 0x2B312E, 0x343B38)
    /// Board columns and other recessed areas.
    #if os(macOS)
    /// On the Mac's larger dark windows the columns sit a step above the page (0x0E100F was 1.04:1
    /// against it, so the lanes vanished); cards on them use `card`.
    static let sunken = c(0xE3E7E4, 0x1C201E, hc: 0xD8DDD9, 0x060707)
    /// A board card on a column: white in light mode, a step above the column in dark mode.
    static let card = c(0xFFFFFF, 0x2A2F2D, hc: 0xFFFFFF, 0x343B38)
    #else
    static let sunken = c(0xE3E7E4, 0x0E100F, hc: 0xD8DDD9, 0x060707)
    #endif
    /// Plain page (ungrouped screens, the board canvas).
    static let page = c(0xEEF0EE, 0x121514)

    // MARK: text
    static let ink = c(0x1E2120, 0xEEF2EF, hc: 0x000000, 0xFFFFFF)
    #if os(macOS)
    // Three visible text levels on the Mac (light secondary and tertiary were 1.22:1 apart, dark
    // secondary 1.54:1 from ink); all still pass AA on cards and the page.
    static let secondary = c(0x4F5652, 0xA9B0AB, hc: 0x343937, 0xD8DEDA)
    static let tertiary = c(0x666D69, 0x8E9691, hc: 0x444A46, 0xC4CBC6)
    #else
    static let secondary = c(0x4F5652, 0xBFC6C1, hc: 0x343937, 0xD8DEDA)
    static let tertiary = c(0x5B635E, 0xA3ABA6, hc: 0x444A46, 0xC4CBC6)
    #endif
    static let placeholder = c(0x6F7772, 0x8E9691, hc: 0x4F5652, 0xB4BBB6)
    /// Hairlines between rows and around cards.
    static let separator = ca(0x1E2120, 0.12, 0xEEF2EF, 0.12, hc: 0.35, 0.35)

    // MARK: accents
    /// The tint: toggles, selection, links, prominent buttons.
    static let accent = c(0x1E2120, 0xEEF2EF, hc: 0x000000, 0xFFFFFF)
    /// A switch's "on" track: the brand olive in both modes (owner, 2026-11-24).
    /// Light: 6.1:1 on a card, and the white knob 6.1:1 on it. Dark: lifted to 3.5:1 on a card and
    /// 3.2:1 on a sheet's cell, knob 4.8:1. Increase Contrast: a deeper olive in light (9:1), the
    /// lighter one in dark (3.5:1 on a card, knob 4.5:1).
    static let toggle = c(0x4F6A2E, 0x5E7C38, hc: 0x3A4F20, 0x62803A)
    /// Text and glyphs on `accent`.
    static let onAccent = c(0xFFFFFF, 0x121514)
    /// Terracotta. Fills, bars and dots; dark ink on it is 4.9:1, never white text.
    static let highlight = c(0xCF7656, 0xE3A58C)
    static let highlightFill = c(0xF7E6DE, 0x2E1F19, hc: 0xF5E0D6, 0x452F26)
    /// Keni AI's yellow (its tile and Catch me up). Ink text only.
    static let keni = Color(platform: PlatformColor(hex: 0xF8E77F))
    /// Ink that stays dark in both modes (on pastel tiles and the Keni yellow).
    static let inkFixed = Color(platform: PlatformColor(hex: 0x1E2120))

    // MARK: status (text-safe in both modes, 4.5:1 and up on surface)
    static let danger = c(0xA23F28, 0xF2AE97, hc: 0x7E2C19, 0xFFC9B8)
    static let success = c(0x4F6A2E, 0xB5D38C, hc: 0x3A4F20, 0xCDEAA6)
    static let warning = c(0x7A5A12, 0xE3C987, hc: 0x5C430A, 0xF4DEA6)
    static let info = c(0x36707A, 0x9FD0D5, hc: 0x24525A, 0xBFE6EA)
    /// Washes; stronger under Increase Contrast (their text stays 6.8:1 and up).
    static let dangerFill = c(0xFBEDE8, 0x2E1D17, hc: 0xF8DFD7, 0x492E25)
    static let successFill = c(0xEEF4E6, 0x1D2519, hc: 0xDDE9CD, 0x2E3A27)
    static let warningFill = c(0xF8F1DF, 0x2A2414, hc: 0xF2E4C2, 0x3F361E)
    static let infoFill = c(0xEAF3F4, 0x162527, hc: 0xD6E8E9, 0x21383B)
    /// Unread badges and dots.
    static let unread = c(0xA23F28, 0xF2AE97)
    /// Filled swipe actions (white labels on them pass AA in both modes).
    static let swipeDone = Color(platform: PlatformColor(hex: 0x4F6A2E))
    static let swipeLater = Color(platform: PlatformColor(hex: 0x7A5A12))
    static let swipeInfo = Color(platform: PlatformColor(hex: 0x36707A))
    static let swipeDestructive = Color(platform: PlatformColor(hex: 0xA23F28))
    /// A neutral action beside a coloured one (Settings beside Archive).
    static let swipeNeutral = Color(platform: PlatformColor(hex: 0x5B635E))

    /// Chart series (the web's data palette). Under Increase Contrast the light values darken to
    /// 3:1 on a card (dark values are 7.5:1 already).
    static let data: [Color] = [c(0xE3A58C, 0xDDA088, hc: 0xD67B57, 0xDDA088), c(0xA9D0D4, 0x97C3C7, hc: 0x539EA6, 0x97C3C7),
                                c(0xB4D18E, 0xA3C27E, hc: 0x769F41, 0xA3C27E), c(0xE2C680, 0xD9BE78, hc: 0xB48D29, 0xD9BE78),
                                c(0xE6B8C4, 0xD9A9B6, hc: 0xCF788F, 0xD9A9B6), c(0xC9C3E3, 0xB4AED6, hc: 0x978BC9, 0xB4AED6)]
    /// Stronger series for charts whose parts sit side by side (stacked bars): the tone dots, in
    /// the order of `data` (peach, blue, green, yellow, pink, lavender). 3:1 on a card under
    /// Increase Contrast.
    static let series: [Color] = [c(0xE8A06A, 0xC98552, hc: 0xDE792C, 0xC98552), c(0x7AB5BA, 0x5E9AA0, hc: 0x56A0A6, 0x5E9AA0),
                                  c(0x92A96B, 0x7E9A55, hc: 0x839B5A, 0x7E9A55), c(0xE3C534, 0xC9AE33, hc: 0xA99017, 0xC9AE33),
                                  c(0xE295AA, 0xC07A8D, hc: 0xD97590, 0xC07A8D), c(0xA99DD6, 0x8C80BE, hc: 0x998BCE, 0x8C80BE)]
    /// Neutral chart remainder (a gauge's track).
    static let track = ca(0x1E2120, 0.10, 0xEEF2EF, 0.12, hc: 0.25, 0.3)

    // MARK: priority
    struct PriorityLook { let dot: Color; let ink: Color; let label: String; let icon: String }

    static func priority(_ p: String) -> PriorityLook {
        switch p {
        case "urgent": return PriorityLook(dot: c(0xB4553B, 0xE5876C), ink: c(0x96391F, 0xF4AA95), label: String(localized: "Urgent"), icon: "chevrons-up")
        case "high": return PriorityLook(dot: c(0xC8692A, 0xEC9C5F), ink: c(0x8A4512, 0xF2B585), label: String(localized: "High"), icon: "chevron-up")
        case "medium": return PriorityLook(dot: c(0x4A8C93, 0x7FBDC3), ink: c(0x2D676D, 0x9FD0D5), label: String(localized: "Medium"), icon: "minus")
        case "low": return PriorityLook(dot: c(0x6A8642, 0xA3C27A), ink: c(0x4A622C, 0xB9D68B), label: String(localized: "Low"), icon: "chevron-down")
        default: return PriorityLook(dot: c(0x7D857F, 0x7F8782), ink: c(0x4F5652, 0xBFC6C1), label: String(localized: "No priority"), icon: "flag")
        }
    }

    /// The priorities in the web's order, for pickers.
    static let priorities: [String] = ["urgent", "high", "medium", "low", "none"]
}

/// Label, avatar and board tones (src/ds/tints.js): a soft fill, a readable ink, a dot, a solid.
struct Tone: Equatable {
    let fill: Color
    let ink: Color
    let dot: Color
    let solid: Color

    private static let aliases: [String: String] = [
        "gray": "gray", "neutral": "gray", "amber": "yellow", "yellow": "yellow", "melon": "yellow",
        "leaf": "green", "green": "green", "teal": "green", "blue": "blue", "orange": "peach", "peach": "peach",
        "pink": "pink", "lavender": "lavender", "purple": "lavender", "danger": "red", "red": "red",
    ]

    /// `hcDot`: the dot under Increase Contrast (light, dark), 3:1 and up on a card.
    private static func make(_ l: (UInt32, UInt32, UInt32, UInt32), _ d: (UInt32, UInt32, UInt32, UInt32), hcDot: (UInt32, UInt32)) -> Tone {
        func c(_ a: UInt32, _ b: UInt32) -> Color { Color(platform: .dynamic(light: PlatformColor(hex: a), dark: PlatformColor(hex: b))) }
        let dot = Color(platform: .dynamic(light: PlatformColor(hex: l.2), dark: PlatformColor(hex: d.2),
                                           lightHC: PlatformColor(hex: hcDot.0), darkHC: PlatformColor(hex: hcDot.1)))
        return Tone(fill: c(l.0, d.0), ink: c(l.1, d.1), dot: dot, solid: c(l.3, d.3))
    }

    private static let table: [String: Tone] = [
        "gray": make((0xE3E7E4, 0x4A514D, 0x98A19B, 0xC9D0CB), (0x262B29, 0xBFC6C1, 0x5E6662, 0xA3ABA6), hcDot: (0x8D9791, 0x636B67)),
        "yellow": make((0xFEF6CC, 0x6B5800, 0xE3C534, 0xFBE77C), (0x2E2A14, 0xEBD56A, 0xC9AE33, 0xDCCB6C), hcDot: (0xA99017, 0xC9AE33)),
        "green": make((0xEDF4DE, 0x4E6630, 0x92A96B, 0xBEDC8C), (0x1F2818, 0xB9D68B, 0x7E9A55, 0xA9C77C), hcDot: (0x839B5A, 0x7E9A55)),
        "blue": make((0xE2F0F1, 0x2F6B71, 0x7AB5BA, 0xAED8DC), (0x172628, 0x9FD0D5, 0x5E9AA0, 0x9CC6CA), hcDot: (0x56A0A6, 0x5E9AA0)),
        "peach": make((0xFDEADB, 0x8A4A1C, 0xE8A06A, 0xF8C59C), (0x2E2017, 0xF0B587, 0xC98552, 0xE3B188), hcDot: (0xDE792C, 0xC98552)),
        "pink": make((0xFBE6ED, 0x8C3650, 0xE295AA, 0xF4C2CE), (0x2E1A21, 0xEDAFC0, 0xC07A8D, 0xDDA9B6), hcDot: (0xD97590, 0xC07A8D)),
        "lavender": make((0xEDEAF7, 0x4E4582, 0xA99DD6, 0xD2CBEA), (0x221F31, 0xC3BAE8, 0x8C80BE, 0xB9B1D8), hcDot: (0x998BCE, 0x8C80BE)),
        "red": make((0xFBEBE6, 0x963B2B, 0xC68577, 0xF2AE9F), (0x2E1B17, 0xF2AE9F, 0xB5705F, 0xE09A8B), hcDot: (0xC48273, 0xB5705F)),
    ]

    static func of(_ name: String?) -> Tone {
        table[aliases[name ?? ""] ?? "gray"] ?? table["gray"]!
    }

    /// A stable tone for something without one, from its id.
    static func hashed(_ key: String) -> Tone {
        let names = ["yellow", "blue", "green", "peach", "lavender", "pink"]
        let h = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return of(names[h % names.count])
    }
}

extension Palette {
    /// A board's tile colour: its pastel (same in both modes; dark ink on every tile is 10:1+).
    static func board(_ hex: String?, id: String) -> Color {
        Color(platform: PlatformColor(hex: UInt32(BoardStyle.hex(hex, id: id).dropFirst(), radix: 16) ?? 0xC1D9FF))
    }

    /// The pastel for the `index`th list of a board (Timeline bars, list markers).
    static func list(_ index: Int) -> Color {
        let palette = BoardStyle.palette
        return Color(platform: PlatformColor(hex: UInt32(palette[(index * 5 + 2) % palette.count].hex.dropFirst(), radix: 16) ?? 0xC1D9FF))
    }
}
