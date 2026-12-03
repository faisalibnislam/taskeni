import SwiftUI
import UIKit

/// The web app's colour tokens, light and dark, from src/styles/skin.css (the "Summit / sage" skin,
/// which overrides src/styles/tokens/colors.css) and src/styles/tokens/tints.css. Names follow the
/// CSS variables (`--text-primary` → `TK.textPrimary`).
enum TK {
    // MARK: Text
    static let textPrimary = Color(light: 0x1E2120, dark: 0xEEF2EF)
    static let textSecondary = Color(light: 0x4F5652, dark: 0xBFC6C1)
    static let textTertiary = Color(light: 0x5B635E, dark: 0xA3ABA6)
    static let textPlaceholder = Color(light: 0x6F7772, dark: 0x8E9691)
    static let textDisabled = Color(light: 0xA3ABA6, dark: 0x5E6662)
    static let textAccent = Color(light: 0x1E2120, dark: 0xE3A58C)
    static let textSuccess = Color(light: 0x4F6A2E, dark: 0xB5D38C)
    static let textInfo = Color(light: 0x36707A, dark: 0x9FD0D5)
    static let textWarning = Color(light: 0x7A5A12, dark: 0xE3C987)
    static let textDanger = Color(light: 0xA23F28, dark: 0xF2AE97)
    static let textInverse = Color(light: 0xFFFFFF, dark: 0x121514)

    // MARK: Surfaces
    static let surfacePage = Color(light: 0xEEF0EE, dark: 0x121514)
    static let surfaceDefault = Color(light: 0xFFFFFF, dark: 0x1A1E1C)
    static let surfaceSubtle = Color(light: 0xF6F7F6, dark: 0x161A18)
    static let surfaceMuted = Color(light: 0xE3E7E4, dark: 0x222725)
    static let surfaceSunken = Color(light: 0xE3E7E4, dark: 0x0E100F)
    static let surfaceHover = Color(light: 0xE3E7E4, dark: 0x262B29)
    static let surfaceActive = Color(light: 0xD8DDD9, dark: 0x2F3532)
    static let surfaceInverse = Color(light: 0x1E2120, dark: 0xEEF2EF)
    static let surfaceInverseHover = Color(light: 0x2C3630, dark: 0xDAE0DC)
    static let surfaceSuccessSubtle = Color(light: 0xEEF4E6, dark: 0x1D2519)
    static let surfaceInfoSubtle = Color(light: 0xEAF3F4, dark: 0x162527)
    static let surfaceWarningSubtle = Color(light: 0xF8F1DF, dark: 0x2A2414)
    static let surfaceDangerSubtle = Color(light: 0xFBEDE8, dark: 0x2E1D17)
    static let surfaceDanger = Color(light: 0xCF7656, dark: 0xE09A80)
    static let surfaceAccentSubtle = Color(light: 0xF7E6DE, dark: 0x2E1F19)
    static let scrim = Color(lightRGBA: (29, 37, 32, 0.22), darkRGBA: (4, 6, 5, 0.4))
    /// Rows inside white cards (--tk-row).
    static let row = Color(light: 0xF7F8F7, dark: 0x161A18)
    /// Board columns (--tk-column).
    static let column = Color(light: 0xE3E7E4, dark: 0x0E100F)
    /// The Home hero card (--tk-hero).
    static let hero = Color(light: 0xC3CBC5, dark: 0x2B3330)

    // MARK: Accent (ink, not a colour)
    static let accent = Color(light: 0x1E2120, dark: 0xEEF2EF)
    static let accentHover = Color(light: 0x353A37, dark: 0xDAE0DC)
    static let accentActive = Color(light: 0x0F1110, dark: 0xBFC6C1)
    static let focusRing = Color(lightRGBA: (207, 118, 86, 0.45), darkRGBA: (227, 165, 140, 0.45))

    // MARK: Borders
    static let borderSubtle = Color(lightRGBA: (30, 33, 32, 0.08), darkRGBA: (238, 242, 239, 0.08))
    static let borderDefault = Color(lightRGBA: (30, 33, 32, 0.17), darkRGBA: (238, 242, 239, 0.15))
    static let borderStrong = Color(lightRGBA: (30, 33, 32, 0.28), darkRGBA: (238, 242, 239, 0.26))
    static let borderDanger = Color(light: 0xCF7656, dark: 0xE09A80)

    // MARK: Sidebar (light mode only differs; skin.css:230-250)
    static let sidebar = Color(light: 0xD6DBD7, dark: 0x121514)
    static let sidebarScroll = Color(light: 0xDEE2DF, dark: 0x212623)
    static let sidebarTextSecondary = Color(light: 0x2E3330, dark: 0xBFC6C1)
    static let sidebarTextTertiary = Color(light: 0x3D4440, dark: 0xA3ABA6)
    static let sidebarHover = Color(lightRGBA: (30, 33, 32, 0.09), darkRGBA: (38, 43, 41, 1))

    // MARK: State
    static let stateSuccess = Color(light: 0xB4D18E, dark: 0xA3C27E)
    static let stateInfo = Color(light: 0xA9D0D4, dark: 0x97C3C7)
    static let stateWarning = Color(light: 0xE2C680, dark: 0xD9BE78)
    static let stateDanger = Color(light: 0xE8A38B, dark: 0xE09A80)
    static let stateNeutral = Color(light: 0xB4BCB6, dark: 0x5E6662)
    /// The unread count in the sidebar (#A23F28 with white text in both themes).
    static let unread = Color(hex: 0xA23F28)

    // MARK: Keni AI (same in both themes, always ink text)
    static let keni = Color(hex: 0xF8E77F)
    static let keniHover = Color(hex: 0xF2DC5A)
    static let keniBorder = Color(red: 30 / 255, green: 33 / 255, blue: 32 / 255, opacity: 0.12)
    static let ink = Color(hex: 0x1E2120)

    // MARK: Ramps used directly by components
    static let red50 = Color(light: 0xFBEDE8, dark: 0x2E1D17)
    static let red600 = Color(light: 0xA23F28, dark: 0xEFAA92)
    static let melon50 = Color(light: 0xF7E6DE, dark: 0x2E1F19)
    static let melon700 = Color(light: 0x0F1110, dark: 0xFFFFFF)
    static let amber50 = Color(light: 0xF8F1DF, dark: 0x2A2414)
    static let amber600 = Color(light: 0x7A5A12, dark: 0xE3C987)
    static let leaf50 = Color(light: 0xEEF4E6, dark: 0x1D2519)
    static let leaf700 = Color(light: 0x4F6A2E, dark: 0xB5D38C)
    static let sage150 = Color(light: 0xD8DDD9, dark: 0x272C2A)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    /// A colour that follows the light or dark appearance, like the web's two token sets.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    init(lightRGBA l: (Int, Int, Int, Double), darkRGBA d: (Int, Int, Int, Double)) {
        self.init(uiColor: UIColor { trait in
            let c = trait.userInterfaceStyle == .dark ? d : l
            return UIColor(red: CGFloat(c.0) / 255, green: CGFloat(c.1) / 255, blue: CGFloat(c.2) / 255, alpha: c.3)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}
