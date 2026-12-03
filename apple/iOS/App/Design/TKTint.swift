import SwiftUI

/// A tone family (src/styles/tokens/tints.css): labels, avatars and calendar events.
struct TKTint: Hashable, Sendable {
    let bg: Color
    let fg: Color
    let dot: Color
    let solid: Color

    static let gray = TKTint(bg: (0xE3E7E4, 0x2A2923), fg: (0x4A514D, 0xC9C7B5), dot: (0x98A19B, 0x6E6C5D), solid: (0xC9D0CB, 0xB7B5A2))
    static let yellow = TKTint(bg: (0xFEF6CC, 0x2E2A14), fg: (0x6B5800, 0xEBD56A), dot: (0xE3C534, 0xC9AE33), solid: (0xFBE77C, 0xDCCB6C))
    static let green = TKTint(bg: (0xEDF4DE, 0x1F2818), fg: (0x4E6630, 0xB9D68B), dot: (0x92A96B, 0x7E9A55), solid: (0xBEDC8C, 0xA9C77C))
    static let blue = TKTint(bg: (0xE2F0F1, 0x172628), fg: (0x2F6B71, 0x9FD0D5), dot: (0x7AB5BA, 0x5E9AA0), solid: (0xAED8DC, 0x9CC6CA))
    static let peach = TKTint(bg: (0xFDEADB, 0x2E2017), fg: (0x8A4A1C, 0xF0B587), dot: (0xE8A06A, 0xC98552), solid: (0xF8C59C, 0xE3B188))
    static let pink = TKTint(bg: (0xFBE6ED, 0x2E1A21), fg: (0x8C3650, 0xEDAFC0), dot: (0xE295AA, 0xC07A8D), solid: (0xF4C2CE, 0xDDA9B6))
    static let lavender = TKTint(bg: (0xEDEAF7, 0x221F31), fg: (0x4E4582, 0xC3BAE8), dot: (0xA99DD6, 0x8C80BE), solid: (0xD2CBEA, 0xB9B1D8))
    static let red = TKTint(bg: (0xFBEBE6, 0x2E1B17), fg: (0x963B2B, 0xF2AE9F), dot: (0xC68577, 0xB5705F), solid: (0xF2AE9F, 0xE09A8B))
    /// Initials on an avatar's solid fill.
    static let ink = Color(light: 0x3A392D, dark: 0x1E2120)

    /// Tone names used in Taskeni data, with the design prototype's older aliases (src/ds/tints.js).
    static func named(_ tone: String?) -> TKTint {
        switch (tone ?? "gray").lowercased() {
        case "amber", "yellow", "melon": .yellow
        case "leaf", "green", "teal": .green
        case "blue": .blue
        case "orange", "peach": .peach
        case "pink": .pink
        case "lavender", "purple": .lavender
        case "danger", "red": .red
        default: .gray
        }
    }

    static let all: [(String, TKTint)] = [("gray", .gray), ("yellow", .yellow), ("green", .green), ("blue", .blue),
                                          ("peach", .peach), ("pink", .pink), ("lavender", .lavender), ("red", .red)]

    private init(bg: (UInt32, UInt32), fg: (UInt32, UInt32), dot: (UInt32, UInt32), solid: (UInt32, UInt32)) {
        self.bg = Color(light: bg.0, dark: bg.1)
        self.fg = Color(light: fg.0, dark: fg.1)
        self.dot = Color(light: dot.0, dark: dot.1)
        self.solid = Color(light: solid.0, dark: solid.1)
    }
}

/// Task priority (src/styles/skin.css --priority-*).
enum TKPriority: String, CaseIterable, Sendable {
    case urgent, high, medium, low, none

    init(_ raw: String?) { self = TKPriority(rawValue: (raw ?? "none").lowercased()) ?? .none }

    var label: String {
        switch self {
        case .urgent: "Urgent"
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        case .none: "None"
        }
    }

    var color: Color {
        switch self {
        case .urgent: Color(light: 0xB4553B, dark: 0xE5876C)
        case .high: Color(light: 0xC8692A, dark: 0xEC9C5F)
        case .medium: Color(light: 0x4A8C93, dark: 0x7FBDC3)
        case .low: Color(light: 0x6A8642, dark: 0xA3C27A)
        case .none: Color(light: 0x7D857F, dark: 0x7F8782)
        }
    }

    /// Label ink, deep enough for small text on the priority's tint.
    var ink: Color {
        switch self {
        case .urgent: Color(light: 0x96391F, dark: 0xF4AA95)
        case .high: Color(light: 0x8A4512, dark: 0xF2B585)
        case .medium: Color(light: 0x2D676D, dark: 0x9FD0D5)
        case .low: Color(light: 0x4A622C, dark: 0xB9D68B)
        case .none: Color(light: 0x4F5652, dark: 0xBFC6C1)
        }
    }
}

/// Board tile colours (src/shared/boardColors.ts): pastels, the same in both themes, ink icons.
enum TKBoardColor {
    static let palette: [(String, UInt32)] = [
        ("pistachio", 0xB9E7AE), ("mint", 0xA8EABD), ("seafoam", 0x9AEBCE), ("aqua", 0x90EBDF), ("lagoon", 0x8CEAEE),
        ("sky", 0x8EE7FC), ("glacier", 0xA6E1FE), ("cornflower", 0xB6DDFE), ("periwinkle", 0xC1D9FF), ("iris", 0xCBD5FF),
        ("lavender", 0xD6D1FF), ("lilac", 0xE2CCFF), ("orchid", 0xF2C5FD), ("bubblegum", 0xFDC2F0), ("rose", 0xFEC4DF),
        ("blush", 0xFFC6D2), ("coral", 0xFEC8C7), ("salmon", 0xFFC9BC), ("peach", 0xFFCBAF), ("apricot", 0xFFCD9D),
    ]

    /// The board's colour: its stored palette key, else one picked from its id (FNV-1a), like
    /// `boardColorOf` in src/shared/boardColors.ts.
    static func color(stored: String?, id: String) -> Color {
        if let stored, let hit = palette.first(where: { $0.0 == stored }) { return Color(hex: hit.1) }
        return Color(hex: palette[Int(fnv1a(id) % UInt32(palette.count))].1)
    }

    static func fnv1a(_ s: String) -> UInt32 {
        var h: UInt32 = 0x811C9DC5
        for u in s.utf16 { h ^= UInt32(u); h = h &* 0x01000193 }
        return h
    }
}
