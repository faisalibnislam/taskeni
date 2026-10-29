import SwiftUI
import TaskeniKit

/// The web's icon set (DS.Icon), drawn from TKIcons.json (`node apple/scripts/export-icons.mjs`).
/// Strokes use the current foreground style; parts with their own colours (Keni AI's mark) keep them.
struct TKIcon: View {
    let name: String
    var size: CGFloat = 16
    /// Stroke width in the icon's 24-unit space, like DS.Icon's `strokeWidth` (default 1.5).
    var weight: CGFloat? = nil

    init(_ name: String, size: CGFloat = 16, weight: CGFloat? = nil) {
        self.name = name
        self.size = size
        self.weight = weight
    }

    var body: some View {
        if let icon = TKIconLibrary.icon(name) {
            let lineWeight = weight ?? TKIconLibrary.defaultWeight
            Canvas { ctx, canvas in
                let scale = min(canvas.width, canvas.height) / 24
                ctx.scaleBy(x: scale, y: scale)
                for e in icon.elements {
                    let path = Path(e.path)
                    if let fill = e.fill {
                        ctx.fill(path, with: Self.shading(fill), style: FillStyle(eoFill: e.evenOdd))
                    }
                    if let stroke = e.stroke {
                        ctx.stroke(path, with: Self.shading(stroke),
                                   style: StrokeStyle(lineWidth: e.lineWidth(weight: lineWeight), lineCap: .round, lineJoin: .round))
                    }
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        } else {
            Color.clear
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    private static func shading(_ paint: SVGIcon.Paint) -> GraphicsContext.Shading {
        switch paint {
        case .current: .foreground
        case let .color(r, g, b, a): .color(Color(.sRGB, red: r, green: g, blue: b, opacity: a))
        }
    }
}

/// Parsed icons, loaded from the bundle once on first use.
enum TKIconLibrary {
    /// DS.Icon's default `strokeWidth`, in viewBox units (1px at 16pt, 1.5px at 24pt).
    static let defaultWeight: CGFloat = 1.5

    static let icons: [String: SVGIcon] = {
        guard let url = Bundle.main.url(forResource: "TKIcons", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let markup = try? JSONDecoder().decode([String: String].self, from: data) else {
            #if DEBUG
            print("TKIcon: TKIcons.json is missing from the app bundle")
            #endif
            return [:]
        }
        var out: [String: SVGIcon] = [:]
        for (name, svg) in markup {
            do { out[name] = try SVGIcon(markup: svg) } catch {
                #if DEBUG
                print("TKIcon: couldn't parse \"\(name)\": \(error)")
                #endif
            }
        }
        return out
    }()

    static func icon(_ name: String) -> SVGIcon? {
        let icon = icons[name]
        #if DEBUG
        if icon == nil { print("TKIcon: unknown icon \"\(name)\"") }
        #endif
        return icon
    }

    static var names: [String] { icons.keys.sorted() }
}

#Preview {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 16) {
            ForEach(TKIconLibrary.names, id: \.self) { name in
                VStack(spacing: 6) {
                    TKIcon(name, size: 24)
                    Text(name).font(.caption2).lineLimit(1)
                }
            }
        }
        .padding()
    }
    .foregroundStyle(.primary)
}
