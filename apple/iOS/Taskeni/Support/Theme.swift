import SwiftUI
import UIKit

/// The Pastel palette: cream, yellow, ink; near-black background in dark mode.
enum Theme {
    static let creamUI = UIColor(red: 0xF5 / 255, green: 0xF4 / 255, blue: 0xE9 / 255, alpha: 1)
    static let yellowUI = UIColor(red: 0xFB / 255, green: 0xE7 / 255, blue: 0x7C / 255, alpha: 1)
    static let inkUI = UIColor(red: 0x1B / 255, green: 0x1A / 255, blue: 0x14 / 255, alpha: 1)
    static let nightUI = UIColor(red: 0x14 / 255, green: 0x13 / 255, blue: 0x0F / 255, alpha: 1)

    /// Cream in light mode, near-black in dark mode.
    static let backgroundUI = UIColor { $0.userInterfaceStyle == .dark ? nightUI : creamUI }
    /// Ink in light mode, cream in dark mode.
    static let foregroundUI = UIColor { $0.userInterfaceStyle == .dark ? creamUI : inkUI }

    static let background = Color(uiColor: backgroundUI)
    static let yellow = Color(uiColor: yellowUI)
    static let ink = Color(uiColor: foregroundUI)
    static let inkFixed = Color(uiColor: inkUI)
}
