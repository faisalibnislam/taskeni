import SwiftUI
import TaskeniKit

/// One of the web app's icons (Lucide, src/ds/icon/Icon.jsx), drawn like `<Icon>`: a 24-unit
/// viewBox scaled to `size`, stroked in the current foreground colour with round caps and joins.
/// Parts with their own colours (the Keni AI mark) keep them.
struct TKIcon: View {
    let name: String
    var size: CGFloat = 16
    var strokeWidth: CGFloat = 1.5

    @ScaledMetric private var scale: CGFloat = 1

    init(_ name: String, size: CGFloat = 16, strokeWidth: CGFloat = 1.5) {
        self.name = name
        self.size = size
        self.strokeWidth = strokeWidth
    }

    var body: some View {
        let side = size * scale
        let icon = TKIconCache.icon(name)
        Canvas { context, canvasSize in
            guard let icon else { return }
            let k = canvasSize.width / 24
            context.scaleBy(x: k, y: k)
            for element in icon.elements {
                let path = Path(element.path)
                if let fill = element.fill {
                    context.fill(path, with: shading(fill), style: FillStyle(eoFill: element.evenOdd))
                }
                let stroke = element.stroke ?? (element.fill == nil ? .current : nil)
                if let stroke {
                    context.stroke(path, with: shading(stroke),
                                   style: StrokeStyle(lineWidth: element.lineWidth(weight: strokeWidth), lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private func shading(_ paint: SVGIcon.Paint) -> GraphicsContext.Shading {
        switch paint {
        case .current: .foreground
        case .color(let r, let g, let b, let a): .color(Color(.sRGB, red: r, green: g, blue: b, opacity: a))
        }
    }
}

/// Parsed icons, parsed once on first use.
enum TKIconCache {
    nonisolated(unsafe) private static var cache: [String: SVGIcon] = [:]
    private static let lock = NSLock()

    static func icon(_ name: String) -> SVGIcon? {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[name] { return hit }
        let markup: String? = switch name {
        case "brand-google": BrandLogos.google
        case "brand-apple": BrandLogos.apple
        default: LucideIcons.markup[name]
        }
        guard let markup, let icon = try? SVGIcon(markup: markup) else { return nil }
        cache[name] = icon
        return icon
    }
}
