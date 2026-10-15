import AppKit
import SwiftUI

/// The Pastel palette from the web app: cream, yellow, ink; dark background.
enum Theme {
    static let cream = NSColor(srgbRed: 0xF5 / 255, green: 0xF4 / 255, blue: 0xE9 / 255, alpha: 1)
    static let yellow = NSColor(srgbRed: 0xFB / 255, green: 0xE7 / 255, blue: 0x7C / 255, alpha: 1)
    static let ink = NSColor(srgbRed: 0x1B / 255, green: 0x1A / 255, blue: 0x14 / 255, alpha: 1)
    static let night = NSColor(srgbRed: 0x14 / 255, green: 0x13 / 255, blue: 0x0F / 255, alpha: 1)

    /// Window / title bar background: cream in light mode, near-black in dark mode.
    static let background = NSColor(name: "TaskeniBackground") { appearance in
        appearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua]) == .aqua ? cream : night
    }

    /// Text on `background`.
    static let foreground = NSColor(name: "TaskeniForeground") { appearance in
        appearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua]) == .aqua ? ink : cream
    }

    static var backgroundColor: Color { Color(nsColor: background) }
    static var yellowColor: Color { Color(nsColor: yellow) }
    static var inkColor: Color { Color(nsColor: ink) }
}
