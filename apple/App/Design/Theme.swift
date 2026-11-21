import Observation
import SwiftUI
import Synchronization
import TaskeniKit
#if canImport(UIKit)
import UIKit
#endif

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
        .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.inkFixed.opacity(0.1)) }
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

    /// Geist, the content typeface, at a size given in points at the default text size. It scales
    /// with Dynamic Type relative to `style`. Extensions don't bundle the font and fall back to the
    /// system font.
    /// With Bold Text on, it draws one face heavier (see `TypeSettings`); a view whose body asks for
    /// it is redrawn when that setting changes.
    static func geist(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        // Read through the observable every time (the view tracks Bold Text), then look up the face.
        GeistMemo.font(GeistMemo.Key(size: size, weight: weight, style: style, bold: TypeSettings.shared.bold))
    }
}

/// `Font.geist`'s fonts, made once per size, weight, text style and Bold Text: token fonts are
/// asked for by every text view on every body pass. Locked: widgets may make fonts off the main
/// thread. The token set is small; the bound only guards against unexpected sizes.
private enum GeistMemo {
    struct Key: Hashable, Sendable {
        let size: CGFloat
        let weight: Font.Weight
        let style: Font.TextStyle
        let bold: Bool
    }

    private static let table = Mutex<[Key: Font]>([:])

    static func font(_ key: Key) -> Font {
        if let font = table.withLock({ $0[key] }) { return font }
        let font = Font.custom(Geist.name(TypeScale.weight(key.weight, at: key.size, bold: key.bold)), size: key.size, relativeTo: key.style)
        table.withLock {
            if $0.count >= 512 { $0.removeAll(keepingCapacity: true) }
            $0[key] = font
        }
        return font
    }
}

/// Bold Text for Geist. SwiftUI applies the setting only to the system font, so Geist reads it here:
/// `bold` follows the system setting, and reading it (through `Font.geist` in a view's body) makes
/// that view depend on it, and on nothing else in here. Thread-safe: fonts may be made off the main
/// thread (widgets).
final class TypeSettings: Observable, Sendable {
    static let shared = TypeSettings()

    private let registrar = ObservationRegistrar()
    private let storage: Mutex<Bool>

    /// Whether Bold Text is on.
    var bold: Bool {
        get {
            registrar.access(self, keyPath: \.bold)
            return storage.withLock { $0 }
        }
        set {
            guard newValue != storage.withLock({ $0 }) else { return }
            registrar.withMutation(of: self, keyPath: \.bold) { storage.withLock { $0 = newValue } }
        }
    }

    private init() {
        #if canImport(UIKit)
        storage = Mutex(Thread.isMainThread ? MainActor.assumeIsolated { UIAccessibility.isBoldTextEnabled } : false)
        if !Thread.isMainThread {
            Task { @MainActor in TypeSettings.shared.bold = UIAccessibility.isBoldTextEnabled }
        }
        // One observer for the life of the app (the object is never released).
        _ = NotificationCenter.default.addObserver(forName: UIAccessibility.boldTextStatusDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { TypeSettings.shared.bold = UIAccessibility.isBoldTextEnabled }
        }
        #else
        storage = Mutex(false)
        #endif
    }
}

enum TypeScale {
    /// Lucide icons sit beside text at Apple's sizes (17pt body), a step up from the web's 14–15pt,
    /// so they're drawn 10% over their web size. Icons inside fixed-size buttons stay in proportion.
    static let icon: CGFloat = 1.1

    /// Geist's weights: two for text, regular and medium (semibold and heavier become medium),
    /// and light only for titles and big numbers (20pt and up). With Bold Text (`bold`), one face
    /// heavier than that.
    static func weight(_ w: Font.Weight, at size: CGFloat, bold: Bool = false) -> Font.Weight {
        let capped: Font.Weight
        switch w {
        case .semibold, .bold, .heavy, .black: capped = .medium
        case .ultraLight, .thin, .light: capped = size >= 20 ? .light : .regular
        default: capped = w
        }
        return bold ? Geist.heavier(capped) : capped
    }
}

/// The bundled Geist faces (Light to SemiBold: the web never goes heavier than 600).
enum Geist {
    /// The face for `weight`, one heavier when Bold Text is on. For fonts made outside `Font.geist`.
    static func face(_ weight: Font.Weight) -> String {
        name(TypeSettings.shared.bold ? heavier(weight) : weight)
    }

    /// Bold Text's step up through the bundled faces: light to regular, regular to medium, medium to
    /// semibold. Semibold stays (it is the heaviest).
    static func heavier(_ weight: Font.Weight) -> Font.Weight {
        switch weight {
        case .ultraLight, .thin, .light: return .regular
        case .medium: return .semibold
        case .semibold, .bold, .heavy, .black: return .semibold
        default: return .medium
        }
    }

    /// The face's PostScript name, looked up once per weight.
    static func name(_ weight: Font.Weight) -> String { names[weight] ?? resolve(weight) }

    private static let names: [Font.Weight: String] = Dictionary(uniqueKeysWithValues:
        [Font.Weight.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black].map { ($0, resolve($0)) })

    private static func resolve(_ weight: Font.Weight) -> String {
        switch weight {
        case .ultraLight, .thin, .light: return "Geist-Light"
        case .medium: return "Geist-Medium"
        case .semibold, .bold, .heavy, .black: return "Geist-SemiBold"
        default: return "Geist-Regular"
        }
    }
}

/// Card surface used across native screens.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 8
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line) }
    }
}

extension View {
    func card(radius: CGFloat = 8) -> some View { modifier(CardBackground(radius: radius)) }
}
