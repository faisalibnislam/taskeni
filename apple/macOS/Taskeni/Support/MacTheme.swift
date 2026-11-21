import AppKit
import SwiftUI

/// The web app's palette (src/styles/skin.css): sage-grey page, ink text and buttons, soft
/// terracotta for highlights only. Light and dark follow the Mac's appearance, like the web app's
/// default "System" theme.
enum MacTheme {
    /// The web's corner radii (skin.css overrides tokens/radii.css), so the menu bar's native views
    /// match the web app inside the window: menu items 4, segmented track 5, inputs 6, banners and
    /// toasts 6, cards 8. The thumb is 3: the track's 5 less its 2pt padding, so the corners are
    /// concentric.
    enum R {
        static let menuItem: CGFloat = 4, segmentTrack: CGFloat = 5, segmentThumb: CGFloat = 3
        static let field: CGFloat = 6, banner: CGFloat = 6, card: CGFloat = 8, boardDot: CGFloat = 2
    }

    /// The app's motion, shared with iPhone and iPad (Shared/TKMotion.swift).
    typealias Motion = TKMotion

    /// --surface-page, light / dark.
    static let pageLight = NSColor(srgbRed: 0xEE / 255, green: 0xF0 / 255, blue: 0xEE / 255, alpha: 1)
    static let pageDark = NSColor(srgbRed: 0x12 / 255, green: 0x15 / 255, blue: 0x14 / 255, alpha: 1)
    /// --text-primary / buttons in light mode.
    static let ink = NSColor(srgbRed: 0x1E / 255, green: 0x21 / 255, blue: 0x20 / 255, alpha: 1)
    /// --text-primary / buttons in dark mode.
    static let onDark = NSColor(srgbRed: 0xEE / 255, green: 0xF2 / 255, blue: 0xEF / 255, alpha: 1)
    /// Soft terracotta: chips and highlights. Never carries white text (3.3:1); ink on it is 5:1.
    static let accent = NSColor(srgbRed: 0xCF / 255, green: 0x76 / 255, blue: 0x56 / 255, alpha: 1)

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantDark]) != .aqua
    }

    /// Window and under-page background: matches the web page in both modes, so nothing shows a
    /// seam behind the transparent title bar.
    static let background = NSColor(name: "TaskeniBackground") { isDark($0) ? pageDark : pageLight }

    /// Text on `background`.
    static let foreground = NSColor(name: "TaskeniForeground") { isDark($0) ? onDark : ink }

    /// Primary buttons: ink in light mode, near-white in dark mode (the web app's "black buttons").
    static let button = NSColor(name: "TaskeniButton") { isDark($0) ? onDark : ink }
    /// Text on `button`.
    static let onButton = NSColor(name: "TaskeniOnButton") { isDark($0) ? pageDark : NSColor.white }

    static var backgroundColor: Color { Color(nsColor: background) }
    static var buttonColor: Color { Color(nsColor: button) }
    static var onButtonColor: Color { Color(nsColor: onButton) }
    static var accentColor: Color { Color(nsColor: accent) }
    static var inkColor: Color { Color(nsColor: ink) }
}
