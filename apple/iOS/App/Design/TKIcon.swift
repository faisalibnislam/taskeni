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
        ZStack {
            ForEach(TKIconCache.layers(name)) { layer in
                let shape = TKIconShape(path: layer.path)
                switch layer.kind {
                case .fill(let paint, let evenOdd): shape.fill(style(paint), style: FillStyle(eoFill: evenOdd))
                case .stroke(let paint, let width):
                    shape.stroke(style(paint), style: StrokeStyle(lineWidth: (width ?? strokeWidth) * side / 24, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private func style(_ paint: SVGIcon.Paint) -> AnyShapeStyle {
        switch paint {
        case .current: AnyShapeStyle(.foreground)
        case .color(let r, let g, let b, let a): AnyShapeStyle(Color(.sRGB, red: r, green: g, blue: b, opacity: a))
        }
    }
}

/// One paint of an icon: every neighbouring part drawn the same way, as a single path in the
/// 24-unit viewBox. Most icons are one stroke layer.
struct TKIconLayer: Identifiable {
    enum Kind { case fill(SVGIcon.Paint, evenOdd: Bool), stroke(SVGIcon.Paint, width: CGFloat?) }
    let id: Int
    var path: Path
    let kind: Kind
}

private struct TKIconShape: Shape {
    let path: Path
    func path(in rect: CGRect) -> Path { path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24)) }
}

/// Parsed icons, parsed once on first use.
enum TKIconCache {
    nonisolated(unsafe) private static var cache: [String: SVGIcon] = [:]
    private static let lock = NSLock()

    nonisolated(unsafe) private static var layered: [String: [TKIconLayer]] = [:]

    static func layers(_ name: String) -> [TKIconLayer] {
        lock.lock()
        let hit = layered[name]
        lock.unlock()
        if let hit { return hit }
        var out: [TKIconLayer] = []
        for e in icon(name)?.elements ?? [] {
            if let fill = e.fill { add(Path(e.path), .fill(fill, evenOdd: e.evenOdd), to: &out) }
            // A stroke of its own keeps its width; the rest take the icon's `strokeWidth`.
            let fixed = e.lineWidth(weight: 1) == e.lineWidth(weight: 2) ? e.lineWidth(weight: 1) : nil
            if let stroke = e.stroke ?? (e.fill == nil ? .current : nil) { add(Path(e.path), .stroke(stroke, width: fixed), to: &out) }
        }
        lock.lock()
        layered[name] = out
        lock.unlock()
        return out
    }

    private static func add(_ path: Path, _ kind: TKIconLayer.Kind, to out: inout [TKIconLayer]) {
        if case .stroke(let paint, let width) = kind, let last = out.indices.last, case .stroke(let p, let w) = out[last].kind, p == paint, w == width {
            out[last].path.addPath(path)
        } else {
            out.append(TKIconLayer(id: out.count, path: path, kind: kind))
        }
    }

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
