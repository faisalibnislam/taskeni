import SwiftUI

/// Colours and images under one name for UIKit (iPhone/iPad, widgets, extensions) and AppKit (Mac).
#if os(iOS)
import UIKit
typealias PlatformColor = UIColor
typealias PlatformImage = UIImage
#else
import AppKit
typealias PlatformColor = NSColor
typealias PlatformImage = NSImage
#endif
extension PlatformColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// A colour that follows light and dark mode, with optional stronger values for Increase
    /// Contrast and lifted dark values for elevated content (sheets, popovers and the iPad's
    /// form sheets, where the system's own grouped backgrounds lift too).
    static func dynamic(light: PlatformColor, dark: PlatformColor, lightHC: PlatformColor? = nil, darkHC: PlatformColor? = nil,
                        darkElevated: PlatformColor? = nil, darkElevatedHC: PlatformColor? = nil) -> PlatformColor {
        #if os(iOS)
        UIColor { t in
            let high = t.accessibilityContrast == .high
            if t.userInterfaceStyle == .dark {
                if t.userInterfaceLevel == .elevated, let darkElevated {
                    return high ? (darkElevatedHC ?? darkHC ?? darkElevated) : darkElevated
                }
                return high ? (darkHC ?? dark) : dark
            }
            return high ? (lightHC ?? light) : light
        }
        #else
        NSColor(name: nil) { a in
            switch a.bestMatch(from: [.darkAqua, .aqua, .accessibilityHighContrastDarkAqua, .accessibilityHighContrastAqua]) {
            case .accessibilityHighContrastDarkAqua: darkHC ?? dark
            case .accessibilityHighContrastAqua: lightHC ?? light
            case .darkAqua: dark
            default: light
            }
        }
        #endif
    }
}

extension Color {
    init(platform color: PlatformColor) {
        #if os(iOS)
        self.init(uiColor: color)
        #else
        self.init(nsColor: color)
        #endif
    }

    init(hex: UInt32) { self.init(platform: PlatformColor(hex: hex)) }
}

extension Image {
    init(platformImage image: PlatformImage) {
        #if os(iOS)
        self.init(uiImage: image)
        #else
        self.init(nsImage: image)
        #endif
    }
}

