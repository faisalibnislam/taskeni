import SwiftUI
import Synchronization
import TaskeniKit
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The web app's Lucide icon set (DS.Icon, exported to TKIcons.json by
/// `node apple/scripts/export-icons.mjs`), drawn as template images so they work wherever the system
/// takes an image: tab bars and the sidebar, toolbars, menus, context menus, swipe actions, labels,
/// widgets and the Live Activity.
///
/// - In system controls (tabs, toolbars, menus): `Label("Inbox", lucide: "inbox")` or
///   `Image(lucide:)`. The system sizes and tints them.
/// - In content, beside text: `Icon("calendar")`, which grows with Dynamic Type.
///
/// Icons are templates (they take the foreground style), except ones with their own colours
/// (Keni AI's mark), which keep them.
enum Lucide {
    /// Stroke weight in the icon's 24-unit space. 1.75 matches SF Symbols' regular weight beside
    /// 17pt text; the web uses 1.5 at its smaller sizes.
    static let defaultWeight: CGFloat = 1.75

    /// The icon box that pairs with body text: 22 beside iOS's 17pt, 17 beside the Mac's 13pt.
    #if os(macOS)
    static let barSize: CGFloat = 17
    static let contentSize: CGFloat = 16
    #else
    static let barSize: CGFloat = 22
    static let contentSize: CGFloat = 20
    #endif

    /// Parsed icons, loaded from the bundle once.
    static let icons: [String: SVGIcon] = {
        guard let url = Bundle.main.url(forResource: "TKIcons", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let markup = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        var out: [String: SVGIcon] = [:]
        for (name, svg) in markup.merging(nativeOnly, uniquingKeysWith: { web, _ in web }).merging(extraIcons, uniquingKeysWith: { have, _ in have }) {
            if let icon = try? SVGIcon(markup: svg) { out[name] = icon }
        }
        return out
    }()

    /// Lucide icons (ISC licence) the native app needs that the web set doesn't carry, drawn in the
    /// same 24-unit style.
    private static let nativeOnly: [String: String] = [
        "keyboard-hide": #"<rect width="18" height="12" x="3" y="3" rx="2.5"></rect><path d="M7 7h.01"></path><path d="M10.33 7h.01"></path><path d="M13.67 7h.01"></path><path d="M17 7h.01"></path><path d="M8.5 11h7"></path><path d="m9 18.5 3 2.5 3-2.5"></path>"#,
        "activity": #"<path d="M22 12h-2.48a2 2 0 0 0-1.93 1.46l-2.35 8.36a.25.25 0 0 1-.48 0L9.24 2.18a.25.25 0 0 0-.48 0l-2.35 8.36A2 2 0 0 1 4.49 12H2"></path>"#,
        "history": #"<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"></path><path d="M3 3v5h5"></path><path d="M12 7v5l4 2"></path>"#,
        "chart-pie": #"<path d="M21 12c.552 0 1.005-.449.95-.998a10 10 0 0 0-8.953-8.951c-.55-.055-.998.398-.998.95v8a1 1 0 0 0 1 1z"></path><path d="M21.21 15.89A10 10 0 1 1 8 2.83"></path>"#,
        "timer": #"<line x1="10" x2="14" y1="2" y2="2"></line><line x1="12" x2="15" y1="14" y2="11"></line><circle cx="12" cy="14" r="8"></circle>"#,
        "list-checks": #"<path d="m3 17 2 2 4-4"></path><path d="m3 7 2 2 4-4"></path><path d="M13 6h8"></path><path d="M13 12h8"></path><path d="M13 18h8"></path>"#,
        "square-check": #"<rect width="18" height="18" x="3" y="3" rx="2"></rect><path d="m9 12 2 2 4-4"></path>"#,
        "square": #"<rect width="18" height="18" x="3" y="3" rx="2"></rect>"#,
        "log-out": #"<path d="m16 17 5-5-5-5"></path><path d="M21 12H9"></path><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"></path>"#,
        "shield": #"<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"></path>"#,
        "credit-card": #"<rect width="20" height="14" x="2" y="5" rx="2"></rect><line x1="2" x2="22" y1="10" y2="10"></line>"#,
        "database": #"<ellipse cx="12" cy="5" rx="9" ry="3"></ellipse><path d="M3 5V19A9 3 0 0 0 21 19V5"></path><path d="M3 12A9 3 0 0 0 21 12"></path>"#,
        "send": #"<path d="M14.536 21.686a.5.5 0 0 0 .937-.024l6.5-19a.496.496 0 0 0-.635-.635l-19 6.5a.5.5 0 0 0-.024.937l7.93 3.18a2 2 0 0 1 1.112 1.11z"></path><path d="m21.854 2.147-10.94 10.939"></path>"#,
        "arrow-up": #"<path d="m5 12 7-7 7 7"></path><path d="M12 19V5"></path>"#,
        "rotate-ccw": #"<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"></path><path d="M3 3v5h5"></path>"#,
        "smartphone": #"<rect width="14" height="20" x="5" y="2" rx="2" ry="2"></rect><path d="M12 18h.01"></path>"#,
        "key-round": #"<path d="M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z"></path><circle cx="16.5" cy="7.5" r=".5" fill="currentColor"></circle>"#,
        "play": #"<polygon points="6 3 20 12 6 21 6 3"></polygon>"#,
        "pause": #"<rect x="14" y="4" width="4" height="16" rx="1"></rect><rect x="6" y="4" width="4" height="16" rx="1"></rect>"#,
        "square-stop": #"<rect width="18" height="18" x="3" y="3" rx="2"></rect><rect x="9" y="9" width="6" height="6" rx="1"></rect>"#,
        "git-branch": #"<line x1="6" x2="6" y1="3" y2="15"></line><circle cx="18" cy="6" r="3"></circle><circle cx="6" cy="18" r="3"></circle><path d="M18 9a9 9 0 0 1-9 9"></path>"#,
        "file-up": #"<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"></path><path d="M14 2v4a2 2 0 0 0 2 2h4"></path><path d="M12 12v6"></path><path d="m15 15-3-3-3 3"></path>"#,
        "globe": #"<circle cx="12" cy="12" r="10"></circle><path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"></path><path d="M2 12h20"></path>"#,
        "webhook": #"<path d="M18 16.98h-5.99c-1.1 0-1.95.94-2.48 1.9A4 4 0 0 1 2 17c.01-.7.2-1.4.57-2"></path><path d="m6 17 3.13-5.78c.53-.97.1-2.18-.5-3.1a4 4 0 1 1 6.89-4.06"></path><path d="m12 6 3.13 5.73C15.66 12.7 16.9 13 18 13a4 4 0 0 1 0 8"></path>"#,
        "file-down": #"<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"></path><path d="M14 2v4a2 2 0 0 0 2 2h4"></path><path d="M12 18v-6"></path><path d="m9 15 3 3 3-3"></path>"#,
        "panel-right": #"<rect width="18" height="18" x="3" y="3" rx="2"></rect><path d="M15 3v18"></path>"#,
        "list-filter": #"<path d="M3 6h18"></path><path d="M7 12h10"></path><path d="M10 18h4"></path>"#,
        "arrow-up-down": #"<path d="m21 16-4 4-4-4"></path><path d="M17 20V4"></path><path d="m3 8 4-4 4 4"></path><path d="M7 4v16"></path>"#,
        "gauge": #"<path d="m12 14 4-4"></path><path d="M3.34 19a10 10 0 1 1 17.32 0"></path>"#,
        "notebook-pen": #"<path d="M13.4 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-7.4"></path><path d="M2 6h4"></path><path d="M2 10h4"></path><path d="M2 14h4"></path><path d="M2 18h4"></path><path d="M21.378 5.626a1 1 0 1 0-3.004-3.004l-5.01 5.012a2 2 0 0 0-.506.854l-.837 2.87a.5.5 0 0 0 .62.62l2.87-.837a2 2 0 0 0 .854-.506z"></path>"#,
        "chevrons-up": #"<path d="m17 11-5-5-5 5"></path><path d="m17 18-5-5-5 5"></path>"#,
        "minus": #"<path d="M5 12h14"></path>"#,
        "mail-open": #"<path d="M21.2 8.4c.5.38.8.97.8 1.6v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V10a2 2 0 0 1 .8-1.6l8-6a2 2 0 0 1 2.4 0l8 6Z"></path><path d="m22 10-8.97 5.7a1.94 1.94 0 0 1-2.06 0L2 10"></path>"#,
        "circle-dashed": #"<path d="M10.1 2.182a10 10 0 0 1 3.8 0"></path><path d="M13.9 21.818a10 10 0 0 1-3.8 0"></path><path d="M17.609 3.721a10 10 0 0 1 2.69 2.7"></path><path d="M2.182 13.9a10 10 0 0 1 0-3.8"></path><path d="M20.279 17.609a10 10 0 0 1-2.7 2.69"></path><path d="M21.818 10.1a10 10 0 0 1 0 3.8"></path><path d="M3.721 6.391a10 10 0 0 1 2.7-2.69"></path><path d="M6.391 20.279a10 10 0 0 1-2.69-2.7"></path>"#,
    ]

    static func icon(_ name: String) -> SVGIcon? { icons[name] }
    static var names: [String] { icons.keys.sorted() }

    /// Whether the icon carries its own colours (drawn as is, not as a template).
    static func isColored(_ name: String) -> Bool {
        icons[name]?.elements.contains { e in
            if case .color = e.fill { return true }
            if case .color = e.stroke { return true }
            return false
        } ?? false
    }

    #if canImport(UIKit)
    private struct Key: Hashable { let name: String; let size: CGFloat; let weight: CGFloat; let filled: Bool }
    private static let cache = Mutex<[Key: UIImage]>([:])

    /// The icon drawn into a `size`-point square (the 24-unit box), as a template unless it has
    /// its own colours. Cached.
    ///
    /// `filled` draws the "on" state of a toggle icon (a starred star, a set bookmark or alarm):
    /// closed shapes are filled as well as stroked, and open strokes that sit inside a filled shape
    /// (an alarm clock's hands) are cut out of it so they still read.
    static func uiImage(_ name: String, size: CGFloat = 22, weight: CGFloat = defaultWeight, filled: Bool = false) -> UIImage? {
        let size = (size * 2).rounded() / 2
        let key = Key(name: name, size: size, weight: weight, filled: filled)
        if let hit = cache.withLock({ $0[key] }) { return hit }
        guard let icon = icons[name] else { return nil }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 3
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            draw(icon, in: ctx.cgContext, size: size, weight: weight, filled: filled)
        }
        let out = isColored(name) ? image.withRenderingMode(.alwaysOriginal) : image.withRenderingMode(.alwaysTemplate)
        cache.withLock {
            if $0.count >= 600 { $0.removeAll(keepingCapacity: true) }
            $0[key] = out
        }
        return out
    }

    private static func color(_ paint: SVGIcon.Paint) -> CGColor {
        switch paint {
        case .current: UIColor.black.cgColor
        case let .color(r, g, b, a): UIColor(red: r, green: g, blue: b, alpha: a).cgColor
        }
    }
    #else
    private struct Key: Hashable { let name: String; let size: CGFloat; let weight: CGFloat; let filled: Bool }
    private static let cache = Mutex<[Key: NSImage]>([:])

    /// The icon as a vector-drawn `NSImage` in a `size`-point square (drawn again at each backing
    /// scale, so it stays sharp on any display), a template unless it has its own colours. Cached.
    /// `filled` draws a toggle icon's "on" state (see `draw`).
    static func nsImage(_ name: String, size: CGFloat = barSize, weight: CGFloat = defaultWeight, filled: Bool = false) -> NSImage? {
        let size = (size * 2).rounded() / 2
        let key = Key(name: name, size: size, weight: weight, filled: filled)
        if let hit = cache.withLock({ $0[key] }) { return hit }
        guard let icon = icons[name] else { return nil }
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            draw(icon, in: cg, size: size, weight: weight, filled: filled)
            return true
        }
        image.isTemplate = !isColored(name)
        image.accessibilityDescription = nil
        cache.withLock {
            if $0.count >= 600 { $0.removeAll(keepingCapacity: true) }
            $0[key] = image
        }
        return image
    }

    private static func color(_ paint: SVGIcon.Paint) -> CGColor {
        switch paint {
        case .current: NSColor.black.cgColor
        case let .color(r, g, b, a): NSColor(srgbRed: r, green: g, blue: b, alpha: a).cgColor
        }
    }
    #endif

    /// Draws an icon's elements into a `size`-point square of `cg`.
    ///
    /// `filled` draws the "on" state of a toggle icon (a starred star, a set bookmark or alarm):
    /// closed shapes are filled as well as stroked, and open strokes that sit inside a filled shape
    /// (an alarm clock's hands) are cut out of it so they still read.
    private static func draw(_ icon: SVGIcon, in cg: CGContext, size: CGFloat, weight: CGFloat, filled: Bool) {
        cg.scaleBy(x: size / 24, y: size / 24)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        let solids = filled ? icon.elements.filter { $0.fill == nil && $0.stroke != nil && isClosed($0.path) } : []
        for e in icon.elements {
            if filled, let stroke = e.stroke, e.fill == nil {
                if isClosed(e.path) {
                    cg.addPath(e.path)
                    cg.setFillColor(color(stroke))
                    cg.fillPath(using: e.evenOdd ? .evenOdd : .winding)
                } else if solids.contains(where: { $0.path.contains(CGPoint(x: e.path.boundingBoxOfPath.midX, y: e.path.boundingBoxOfPath.midY)) }) {
                    cg.addPath(e.path)
                    cg.setBlendMode(.clear)
                    cg.setLineWidth(e.lineWidth(weight: weight))
                    cg.strokePath()
                    cg.setBlendMode(.normal)
                    continue
                }
            }
            if let fill = e.fill {
                cg.addPath(e.path)
                cg.setFillColor(color(fill))
                cg.fillPath(using: e.evenOdd ? .evenOdd : .winding)
            }
            if let stroke = e.stroke {
                cg.addPath(e.path)
                cg.setStrokeColor(color(stroke))
                cg.setLineWidth(e.lineWidth(weight: weight))
                cg.strokePath()
            }
        }
    }

    /// Whether a path is a closed shape (a circle, a rect, a path ending in `z`).
    private static func isClosed(_ path: CGPath) -> Bool {
        var closed = false
        path.applyWithBlock { element in
            if element.pointee.type == .closeSubpath { closed = true }
        }
        return closed
    }

    /// SF Symbol names older call sites (and the engine's icon fields) pass, mapped to the web set.
    private static let symbolMap: [String: String] = [
        "checkmark.circle": "circle-check", "checkmark": "check", "checkmark.circle.fill": "circle-check",
        "wifi.exclamationmark": "cloud-off", "exclamationmark.triangle": "triangle-alert", "exclamationmark.circle": "circle-alert",
        "tray": "inbox", "archivebox": "archive", "square.grid.2x2": "layout-grid", "rectangle.3.group": "columns-3",
        "tablecells": "table-2", "chart.bar": "chart-column", "list.bullet": "list", "person": "user", "person.2": "users",
        "magnifyingglass": "search", "gearshape": "settings", "slider.horizontal.3": "sliders-horizontal", "envelope": "mail",
        "doc.text": "file-text", "doc.on.doc": "copy", "bell.badge": "bell", "lock": "lock", "timer": "timer", "bolt": "zap",
        "sparkles": "sparkles", "plus.circle": "plus", "square.and.arrow.down": "download", "square.and.arrow.up": "share-2",
        "trash": "trash", "xmark": "x", "star": "star", "flag": "flag", "tag": "tag", "link": "link", "pencil": "pencil",
        "clock": "clock", "calendar": "calendar", "arrow.uturn.backward": "rotate-ccw",
    ]

    /// The web icon for a name that may be an SF Symbol name.
    static func resolve(_ name: String, fallback: String = "circle") -> String {
        if icons[name] != nil { return name }
        return symbolMap[name] ?? symbolMap[name.replacingOccurrences(of: ".fill", with: "")] ?? fallback
    }
}

extension Image {
    /// A Lucide icon as a template image (for tabs, toolbars, menus and labels). `size` is the
    /// icon's 24-unit box in points: `Lucide.barSize` pairs with body text (22 on iOS, 17 on the Mac).
    /// `filled` draws a toggle icon's "on" state (see `Lucide.draw`).
    init(lucide name: String, size: CGFloat = Lucide.barSize, weight: CGFloat = Lucide.defaultWeight, filled: Bool = false) {
        #if canImport(UIKit)
        if let image = Lucide.uiImage(Lucide.resolve(name), size: size, weight: weight, filled: filled) {
            self.init(uiImage: image)
        } else {
            self.init(systemName: "circle")
        }
        #else
        if let image = Lucide.nsImage(Lucide.resolve(name), size: size, weight: weight, filled: filled) {
            self.init(nsImage: image)
        } else {
            self.init(systemName: "circle")
        }
        #endif
    }
}

extension Label where Title == Text, Icon == Image {
    /// A label with a Lucide icon, for tabs, toolbar buttons, menus, swipe actions and list rows.
    init(_ title: LocalizedStringKey, lucide name: String, filled: Bool = false) {
        self.init { Text(title) } icon: { Image(lucide: name, filled: filled) }
    }

    init<S: StringProtocol>(_ title: S, lucide name: String, filled: Bool = false) {
        self.init { Text(title) } icon: { Image(lucide: name, filled: filled) }
    }
}

/// A Lucide icon in content, beside text: it grows with Dynamic Type (relative to `style`, capped
/// at twice its size), takes the foreground style, and is decorative unless given a `label`.
struct Icon: View {
    let name: String
    var size: CGFloat
    var weight: CGFloat
    var label: String?
    var filled: Bool
    @ScaledMetric private var scale: CGFloat = 1

    init(_ name: String, size: CGFloat = Lucide.contentSize, weight: CGFloat = Lucide.defaultWeight, relativeTo style: Font.TextStyle = .body, label: String? = nil, filled: Bool = false) {
        self.name = name
        self.size = size
        self.weight = weight
        self.label = label
        self.filled = filled
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: style)
    }

    var body: some View {
        let side = size * min(max(scale, 0.8), 2)
        Image(lucide: name, size: side, weight: weight, filled: filled)
            .frame(width: side, height: side)
            .accessibilityHidden(label == nil)
            .accessibilityLabel(label.map { Text($0) } ?? Text(""))
    }
}
