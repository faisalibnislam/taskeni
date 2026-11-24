import Observation
import SwiftUI
import Synchronization
#if canImport(UIKit)
import UIKit
#endif

/// Type: San Francisco (the system text styles) everywhere, with full Dynamic Type. Geist, the web
/// app's typeface, only for big titles and task names, so a task reads as Taskeni content.
///
/// - Every control, label, row detail, caption and number in a control: `.body`, `.subheadline`,
///   `.footnote`, … (system).
/// - A task's name in a row: `.taskName`; on the task page: `.taskTitle`.
/// - A screen's large title: Geist, through the navigation bar's appearance (see `GeistTitles`).
/// - Home's big numbers and hero titles: `.bigTitle`, `.bigNumber`.
///
/// Geist scales with Dynamic Type relative to the matching system style, and draws one face heavier
/// with Bold Text on (`TypeSettings`), as the system font does.
extension Font {
    /// A task's name in a row or card (Geist, body size).
    static var taskName: Font { geist(.body) }
    /// A task's name where it leads (a card's title, a selected row).
    static var taskNameEmphasized: Font { geist(.body, weight: .medium) }
    /// A compact task name (calendar cells, timeline bars, widgets' small rows).
    static var taskNameSmall: Font { geist(.subheadline) }
    /// The task page's title.
    static var taskTitle: Font { geist(.title2, weight: .medium) }
    /// A hero title inside a page (Home's greeting, an empty board's name).
    static var bigTitle: Font { geist(.largeTitle, weight: .medium) }
    /// A big figure (Home's gauge percentage, a report's headline number). Light, as the web's.
    static func bigNumber(_ style: Font.TextStyle = .largeTitle) -> Font { geist(style, weight: .light) }

    /// Geist at the system text style's size, scaling with Dynamic Type relative to that style.
    static func geist(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        geist(size: GeistTitles.pointSize(style), weight: weight, relativeTo: style)
    }

    /// Geist at `size` points (at the default text size), scaling relative to `style`. Extensions
    /// that don't bundle the font fall back to the system font.
    static func geist(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        // Reading `bold` here makes the calling view depend on Bold Text (and nothing else).
        GeistMemo.font(GeistMemo.Key(size: size, weight: weight, style: style, bold: TypeSettings.shared.bold))
    }
}

/// Geist fonts, made once per size, weight, style and Bold Text. Locked: widgets may make fonts off
/// the main thread.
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
        let font = Font.custom(Geist.name(Geist.weight(key.weight, bold: key.bold)), size: key.size, relativeTo: key.style)
        table.withLock {
            if $0.count >= 256 { $0.removeAll(keepingCapacity: true) }
            $0[key] = font
        }
        return font
    }
}

/// Bold Text for Geist. SwiftUI applies the setting only to the system font, so Geist reads it here.
/// Reading `bold` in a view's body makes that view redraw when the setting changes.
final class TypeSettings: Observable, Sendable {
    static let shared = TypeSettings()

    private let registrar = ObservationRegistrar()
    private let storage: Mutex<Bool>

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

/// The bundled Geist faces: Light, Regular, Medium and SemiBold.
enum Geist {
    /// The face to draw `weight` with: bold and heavier become SemiBold (the heaviest bundled);
    /// with Bold Text, one face heavier.
    static func weight(_ w: Font.Weight, bold: Bool) -> Font.Weight {
        let capped: Font.Weight
        switch w {
        case .semibold, .bold, .heavy, .black: capped = .semibold
        case .ultraLight, .thin, .light: capped = .light
        default: capped = w
        }
        return bold ? heavier(capped) : capped
    }

    static func heavier(_ weight: Font.Weight) -> Font.Weight {
        switch weight {
        case .ultraLight, .thin, .light: return .regular
        case .medium, .semibold, .bold, .heavy, .black: return .semibold
        default: return .medium
        }
    }

    static func name(_ weight: Font.Weight) -> String {
        switch weight {
        case .ultraLight, .thin, .light: return "Geist-Light"
        case .medium: return "Geist-Medium"
        case .semibold, .bold, .heavy, .black: return "Geist-SemiBold"
        default: return "Geist-Regular"
        }
    }

    #if canImport(UIKit)
    /// A UIKit Geist font for a text style, scaled for the current Dynamic Type size and Bold Text
    /// (navigation bar titles). Falls back to the system font where Geist isn't bundled.
    @MainActor static func uiFont(_ style: UIFont.TextStyle, weight: Font.Weight, traits: UITraitCollection? = nil) -> UIFont {
        let bold = UIAccessibility.isBoldTextEnabled
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits)
        let size = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
        guard let font = UIFont(name: name(self.weight(weight, bold: bold)), size: size) else { return base }
        return UIFontMetrics(forTextStyle: style).scaledFont(for: font, compatibleWith: traits)
    }
    #endif
}

/// Default point sizes of the system text styles at the default Dynamic Type size (Large).
enum GeistTitles {
    static func pointSize(_ style: Font.TextStyle) -> CGFloat {
        #if os(macOS)
        // The Mac's text styles (AppKit's preferred fonts at the default size).
        switch style {
        case .largeTitle: return 26
        case .title: return 22
        case .title2: return 17
        case .title3: return 15
        case .headline, .body: return 13
        case .callout: return 12
        case .subheadline: return 11
        case .footnote, .caption, .caption2: return 10
        default: return 13
        }
        #else
        return switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
        #endif
    }
}
