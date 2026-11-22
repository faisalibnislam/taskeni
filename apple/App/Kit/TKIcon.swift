import SwiftUI
import TaskeniKit

/// The web's icon set (DS.Icon), drawn from TKIcons.json (`node apple/scripts/export-icons.mjs`).
/// Strokes use the current foreground style; parts with their own colours (Keni AI's mark) keep them.
///
/// Icons grow with the text size (up to 1.6×, as the text beside them grows far more), unless
/// `fixed` (an icon drawn into a fixed tile). They're decorative unless given a `label`.
struct TKIcon: View {
    let name: String
    var size: CGFloat = 16
    /// Stroke width in the icon's 24-unit space, like DS.Icon's `strokeWidth` (default 1.5;
    /// controls with medium-weight labels set 1.75 through `tkIconWeight`).
    var weight: CGFloat? = nil
    var fixed = false
    var label: String? = nil
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @Environment(\.tkIconWeight) private var contextWeight

    init(_ name: String, size: CGFloat = 16, weight: CGFloat? = nil, fixed: Bool = false, label: String? = nil) {
        self.name = name
        self.size = size * TypeScale.icon
        self.weight = weight
        self.fixed = fixed
        self.label = label
    }

    var body: some View {
        let size = fixed ? self.size : self.size * min(max(textScale, 1), 1.6)
        if let icon = TKIconLibrary.icon(name) {
            let lineWeight = weight ?? contextWeight ?? TKIconLibrary.defaultWeight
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
            .accessibilityHidden(label == nil)
            .accessibilityLabel(label ?? "")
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

extension EnvironmentValues {
    /// The stroke weight for icons inside a control, matched to its label's weight.
    @Entry var tkIconWeight: CGFloat? = nil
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
        for (name, svg) in markup.merging(nativeOnly, uniquingKeysWith: { web, _ in web }) {
            do { out[name] = try SVGIcon(markup: svg) } catch {
                #if DEBUG
                print("TKIcon: couldn't parse \"\(name)\": \(error)")
                #endif
            }
        }
        return out
    }()

    /// Icons only the apps use, drawn in the same 24-unit, 1.5-stroke style as the web set.
    private static let nativeOnly: [String: String] = [
        // A keyboard with a chevron under it: put the keyboard away.
        "keyboard-hide": #"<rect width="18" height="12" x="3" y="3" rx="2.5"></rect><path d="M7 7h.01"></path><path d="M10.33 7h.01"></path><path d="M13.67 7h.01"></path><path d="M17 7h.01"></path><path d="M8.5 11h7"></path><path d="m9 18.5 3 2.5 3-2.5"></path>"#,
    ]

    static func icon(_ name: String) -> SVGIcon? {
        let icon = icons[name]
        #if DEBUG
        if icon == nil { print("TKIcon: unknown icon \"\(name)\"") }
        #endif
        return icon
    }

    static var names: [String] { icons.keys.sorted() }

    /// SF Symbol names older call sites pass, and their web icons (built once).
    private static let symbolMap: [String: String] = [
        "checkmark.circle": "circle-check", "checkmark": "check", "checkmark.seal": "circle-check",
        "wifi.exclamationmark": "cloud-off", "exclamationmark.triangle": "triangle-alert", "exclamationmark.circle": "circle-alert",
        "tray": "inbox", "tray.and.arrow.down": "inbox", "tray.full": "inbox", "archivebox": "inbox",
        "square.grid.2x2": "layout-grid", "rectangle.3.group": "columns-3", "tablecells": "table-2",
        "chart.bar": "chart-column", "chart.bar.xaxis": "chart-column", "list.bullet": "list", "list.bullet.indent": "list",
        "person": "user", "person.2": "users", "person.3": "users", "person.crop.circle": "user", "person.crop.circle.badge.checkmark": "user",
        "person.text.rectangle": "user", "person.badge.plus": "users", "building.2": "briefcase",
        "magnifyingglass": "search", "gearshape": "settings", "slider.horizontal.3": "sliders-horizontal",
        "envelope": "mail", "paperplane": "mail", "doc.text": "file-text", "doc.on.doc": "copy", "doc": "file-text",
        "bell.badge": "bell", "lock": "lock", "calendar.badge.clock": "calendar-days", "timer": "clock",
        "bolt": "zap", "sparkles": "sparkles", "hand.raised": "circle-alert", "questionmark.circle": "info",
        "plus.circle": "plus", "arrow.up.circle": "upload", "square.and.arrow.down": "download", "square.and.arrow.up": "share-2",
        "arrow.uturn.backward": "repeat", "arrow.up.left": "arrow-up-right", "shippingbox": "inbox",
        "puzzlepiece.extension": "zap", "square.stack.3d.up": "layout-grid", "circle.lefthalf.filled": "palette",
        "chevron.left.forwardslash.chevron.right": "code", "trash": "trash", "xmark": "x", "star": "star",
        "flag": "flag", "tag": "tag", "link": "link", "pencil": "pencil", "clock": "clock", "calendar": "calendar",
    ]

    /// The web icon for a name that may still be an SF Symbol (older call sites pass those).
    static func lucide(_ name: String, fallback: String = "info") -> String {
        if icons[name] != nil { return name }
        let base = name.replacingOccurrences(of: ".fill", with: "")
        return symbolMap[base] ?? symbolMap[name] ?? fallback
    }
}

#Preview {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 16) {
            ForEach(TKIconLibrary.names, id: \.self) { name in
                VStack(spacing: 8) {
                    TKIcon(name, size: 24)
                    Text(name).font(.caption2).lineLimit(1)
                }
            }
        }
        .padding()
    }
    .foregroundStyle(.primary)
}

/// A label with a web icon (SF Symbol names map to the web set), for buttons and rows.
struct TKLabel: View {
    let title: String
    let icon: String
    var size: CGFloat = 15

    init(_ title: String, icon: String, size: CGFloat = 15) {
        self.title = title
        self.icon = icon
        self.size = size
    }

    var body: some View {
        HStack(spacing: 8) {
            TKIcon(TKIconLibrary.lucide(icon, fallback: "circle"), size: size)
            Text(title)
        }
        .accessibilityElement(children: .combine)
    }
}
