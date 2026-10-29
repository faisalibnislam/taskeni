import CoreGraphics
import Foundation

/// A web icon (inner SVG markup in a 24×24 viewBox) parsed into CoreGraphics paths.
/// Covers the subset the design system uses: path, circle, ellipse, rect, line, polyline, polygon
/// and g, with transform and inherited fill / stroke / stroke-width / fill-rule.
public struct SVGIcon: @unchecked Sendable {
    /// How a part is painted: the icon's current colour, or a fixed sRGB colour from the markup.
    public enum Paint: Sendable, Equatable {
        case current
        case color(red: Double, green: Double, blue: Double, alpha: Double)
    }

    /// One drawable shape, already transformed into the 24-unit icon space.
    public struct Element: @unchecked Sendable {
        public var tag: String
        public var path: CGPath
        public var fill: Paint?
        public var stroke: Paint?
        /// Stroke width from the markup in the shape's own units; nil uses the icon's weight.
        public var strokeWidth: CGFloat?
        /// How much the shape's transforms scale its stroke (1 when untransformed).
        public var strokeScale: CGFloat
        public var evenOdd: Bool

        /// The stroke width in icon units for a given default weight.
        public func lineWidth(weight: CGFloat) -> CGFloat { (strokeWidth ?? weight) * strokeScale }
    }

    public struct ParseError: Error, CustomStringConvertible, Sendable {
        public var description: String
    }

    public var elements: [Element]

    /// Parses inner SVG markup. Unknown tags (title, desc, defs…) are skipped; bad geometry throws.
    public init(markup: String) throws {
        var reader = MarkupReader(markup)
        elements = try reader.read()
    }

    /// The union of every part, in icon units.
    public var path: CGPath {
        let p = CGMutablePath()
        for e in elements { p.addPath(e.path) }
        return p
    }
}

// MARK: - Markup

private struct Style {
    var fill: SVGIcon.Paint? = nil
    var stroke: SVGIcon.Paint? = .current
    var strokeWidth: CGFloat? = nil
    var evenOdd = false
    var transform = CGAffineTransform.identity
}

private struct MarkupReader {
    let s: [UInt8]
    var i = 0

    init(_ markup: String) { s = Array(markup.utf8) }

    mutating func read() throws -> [SVGIcon.Element] {
        var out: [SVGIcon.Element] = []
        var stack: [(tag: String, style: Style)] = [("", Style())]
        var skipDepth = 0 // inside a non-drawing container such as <defs> or <title>
        while i < s.count {
            guard s[i] == UInt8(ascii: "<") else { i += 1; continue }
            if hasPrefix("<!--") { skip(past: "-->"); continue }
            if hasPrefix("<?") || hasPrefix("<!") { skip(past: ">"); continue }
            i += 1
            if s[i] == UInt8(ascii: "/") {
                i += 1
                let name = readName()
                skip(past: ">")
                if skipDepth > 0 { skipDepth -= 1; continue }
                if stack.count > 1, stack.last?.tag == name { stack.removeLast() }
                continue
            }
            let name = readName()
            let (attrs, selfClosing) = try readAttributes()
            if skipDepth > 0 { if !selfClosing { skipDepth += 1 }; continue }
            var style = stack.last!.style
            try apply(attrs, to: &style)
            switch name {
            case "g", "svg", "a":
                if !selfClosing { stack.append((name, style)) }
            case "path", "circle", "ellipse", "rect", "line", "polyline", "polygon":
                if let path = try Self.shape(name, attrs) {
                    out.append(Self.element(name, path, style))
                }
                if !selfClosing { stack.append((name, style)) }
            default:
                if !selfClosing { skipDepth = 1 }
            }
        }
        return out
    }

    static func element(_ tag: String, _ path: CGPath, _ style: Style) -> SVGIcon.Element {
        var t = style.transform
        let transformed = t.isIdentity ? path : (path.copy(using: &t) ?? path)
        let det = abs(t.a * t.d - t.b * t.c)
        return SVGIcon.Element(tag: tag, path: transformed, fill: style.fill, stroke: style.stroke,
                               strokeWidth: style.strokeWidth, strokeScale: det.squareRoot(), evenOdd: style.evenOdd)
    }

    func apply(_ attrs: [String: String], to style: inout Style) throws {
        var attrs = attrs
        if let css = attrs["style"] {
            for decl in css.split(separator: ";") {
                let kv = decl.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                if kv.count == 2 { attrs[kv[0]] = kv[1] }
            }
        }
        if let v = attrs["fill"] { style.fill = try Self.paint(v) }
        if let v = attrs["stroke"] { style.stroke = try Self.paint(v) }
        if let v = attrs["stroke-width"] { style.strokeWidth = try Self.number(v.replacingOccurrences(of: "px", with: "")) }
        if let v = attrs["fill-rule"] { style.evenOdd = v == "evenodd" }
        if let v = attrs["transform"] { style.transform = try Self.transform(v).concatenating(style.transform) }
    }

    // MARK: Shapes

    static func shape(_ tag: String, _ a: [String: String]) throws -> CGPath? {
        func n(_ key: String, _ fallback: CGFloat = 0) throws -> CGFloat {
            guard let v = a[key] else { return fallback }
            return try number(v)
        }
        switch tag {
        case "path":
            return try SVGIcon.path(a["d"] ?? "")
        case "circle":
            let r = try n("r")
            guard r > 0 else { return nil }
            return CGPath(ellipseIn: CGRect(x: try n("cx") - r, y: try n("cy") - r, width: 2 * r, height: 2 * r), transform: nil)
        case "ellipse":
            let rx = try n("rx"), ry = try n("ry")
            guard rx > 0, ry > 0 else { return nil }
            return CGPath(ellipseIn: CGRect(x: try n("cx") - rx, y: try n("cy") - ry, width: 2 * rx, height: 2 * ry), transform: nil)
        case "rect":
            let w = try n("width"), h = try n("height")
            guard w > 0, h > 0 else { return nil }
            let rect = CGRect(x: try n("x"), y: try n("y"), width: w, height: h)
            var rx = a["rx"].flatMap { Double($0) }.map { CGFloat($0) }
            var ry = a["ry"].flatMap { Double($0) }.map { CGFloat($0) }
            if rx == nil { rx = ry }
            if ry == nil { ry = rx }
            let cw = min(max(rx ?? 0, 0), w / 2), ch = min(max(ry ?? 0, 0), h / 2)
            if cw <= 0 || ch <= 0 { return CGPath(rect: rect, transform: nil) }
            return CGPath(roundedRect: rect, cornerWidth: cw, cornerHeight: ch, transform: nil)
        case "line":
            let p = CGMutablePath()
            p.move(to: CGPoint(x: try n("x1"), y: try n("y1")))
            p.addLine(to: CGPoint(x: try n("x2"), y: try n("y2")))
            return p
        case "polyline", "polygon":
            var sc = NumberScanner(a["points"] ?? "")
            var pts: [CGPoint] = []
            while let x = try sc.number() {
                guard let y = try sc.number() else { break }
                pts.append(CGPoint(x: x, y: y))
            }
            guard let first = pts.first else { return nil }
            let p = CGMutablePath()
            p.move(to: first)
            for q in pts.dropFirst() { p.addLine(to: q) }
            if tag == "polygon" { p.closeSubpath() }
            return p
        default:
            return nil
        }
    }

    // MARK: Values

    static func number(_ v: String) throws -> CGFloat {
        var sc = NumberScanner(v)
        guard let x = try sc.number() else { throw SVGIcon.ParseError(description: "Expected a number in \"\(v)\"") }
        return x
    }

    static func paint(_ v: String) throws -> SVGIcon.Paint? {
        let v = v.trimmingCharacters(in: .whitespaces).lowercased()
        switch v {
        case "none", "transparent": return nil
        case "currentcolor", "inherit": return .current
        case "black": return .color(red: 0, green: 0, blue: 0, alpha: 1)
        case "white": return .color(red: 1, green: 1, blue: 1, alpha: 1)
        default: break
        }
        guard v.hasPrefix("#") else { throw SVGIcon.ParseError(description: "Unsupported colour \"\(v)\"") }
        var hex = String(v.dropFirst())
        if hex.count == 3 || hex.count == 4 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6 || hex.count == 8, let raw = UInt64(hex, radix: 16) else {
            throw SVGIcon.ParseError(description: "Bad colour \"\(v)\"")
        }
        let value = hex.count == 6 ? (raw << 8) | 0xFF : raw
        func c(_ shift: UInt64) -> Double { Double((value >> shift) & 0xFF) / 255 }
        return .color(red: c(24), green: c(16), blue: c(8), alpha: c(0))
    }

    /// A transform list such as `translate(2 3) scale(0.5)`, applied right to left as in SVG.
    static func transform(_ v: String) throws -> CGAffineTransform {
        var result = CGAffineTransform.identity
        var rest = Substring(v)
        while let open = rest.firstIndex(of: "(") {
            guard let close = rest[open...].firstIndex(of: ")") else { break }
            let name = rest[..<open].trimmingCharacters(in: CharacterSet(charactersIn: " ,\t\n"))
            var sc = NumberScanner(String(rest[rest.index(after: open)..<close]))
            var a: [CGFloat] = []
            while let x = try sc.number() { a.append(x) }
            let t: CGAffineTransform
            switch (name, a.count) {
            case ("matrix", 6): t = CGAffineTransform(a: a[0], b: a[1], c: a[2], d: a[3], tx: a[4], ty: a[5])
            case ("translate", 1): t = CGAffineTransform(translationX: a[0], y: 0)
            case ("translate", 2): t = CGAffineTransform(translationX: a[0], y: a[1])
            case ("scale", 1): t = CGAffineTransform(scaleX: a[0], y: a[0])
            case ("scale", 2): t = CGAffineTransform(scaleX: a[0], y: a[1])
            case ("rotate", 1): t = CGAffineTransform(rotationAngle: a[0] * .pi / 180)
            case ("rotate", 3):
                t = CGAffineTransform(translationX: -a[1], y: -a[2])
                    .concatenating(CGAffineTransform(rotationAngle: a[0] * .pi / 180))
                    .concatenating(CGAffineTransform(translationX: a[1], y: a[2]))
            case ("skewX", 1): t = CGAffineTransform(a: 1, b: 0, c: tan(a[0] * .pi / 180), d: 1, tx: 0, ty: 0)
            case ("skewY", 1): t = CGAffineTransform(a: 1, b: tan(a[0] * .pi / 180), c: 0, d: 1, tx: 0, ty: 0)
            default: throw SVGIcon.ParseError(description: "Unsupported transform \"\(name)\" in \"\(v)\"")
            }
            // In "A B", B applies to the point first, then A.
            result = t.concatenating(result)
            rest = rest[rest.index(after: close)...]
        }
        return result
    }

    // MARK: Tokens

    func hasPrefix(_ p: String) -> Bool {
        let b = Array(p.utf8)
        return i + b.count <= s.count && Array(s[i..<(i + b.count)]) == b
    }

    mutating func skip(past p: String) {
        let b = Array(p.utf8)
        while i < s.count {
            if hasPrefix(p) { i += b.count; return }
            i += 1
        }
    }

    mutating func skipSpace() {
        while i < s.count, s[i] == 0x20 || s[i] == 0x09 || s[i] == 0x0A || s[i] == 0x0D { i += 1 }
    }

    mutating func readName() -> String {
        let start = i
        while i < s.count {
            let c = s[i]
            if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == UInt8(ascii: ">") || c == UInt8(ascii: "/") || c == UInt8(ascii: "=") { break }
            i += 1
        }
        return String(decoding: s[start..<i], as: UTF8.self)
    }

    mutating func readAttributes() throws -> ([String: String], Bool) {
        var attrs: [String: String] = [:]
        while true {
            skipSpace()
            guard i < s.count else { throw SVGIcon.ParseError(description: "Unterminated tag") }
            if s[i] == UInt8(ascii: ">") { i += 1; return (attrs, false) }
            if s[i] == UInt8(ascii: "/") { skip(past: ">"); return (attrs, true) }
            let key = readName()
            if key.isEmpty { i += 1; continue }
            skipSpace()
            guard i < s.count, s[i] == UInt8(ascii: "=") else { attrs[key] = ""; continue }
            i += 1
            skipSpace()
            guard i < s.count else { break }
            let q = s[i]
            if q == UInt8(ascii: "\"") || q == UInt8(ascii: "'") {
                i += 1
                let start = i
                while i < s.count, s[i] != q { i += 1 }
                attrs[key] = String(decoding: s[start..<min(i, s.count)], as: UTF8.self)
                i += 1
            } else {
                let start = i
                while i < s.count, s[i] != 0x20, s[i] != UInt8(ascii: ">") { i += 1 }
                attrs[key] = String(decoding: s[start..<i], as: UTF8.self)
            }
        }
        throw SVGIcon.ParseError(description: "Unterminated tag")
    }
}

// MARK: - Path data

/// Reads SVG numbers: signs, exponents, and compact runs such as `.5.5` or `1-2`.
private struct NumberScanner {
    let s: [UInt8]
    var i = 0

    init(_ text: String) { s = Array(text.utf8) }

    var atEnd: Bool { mutating get { skipSeparators(); return i >= s.count } }

    mutating func skipSeparators() {
        while i < s.count, s[i] == 0x20 || s[i] == 0x09 || s[i] == 0x0A || s[i] == 0x0D || s[i] == UInt8(ascii: ",") { i += 1 }
    }

    func isDigit(_ c: UInt8) -> Bool { c >= 0x30 && c <= 0x39 }

    /// True when the next token starts a number (so a command letter can repeat implicitly).
    mutating func startsNumber() -> Bool {
        skipSeparators()
        guard i < s.count else { return false }
        let c = s[i]
        return isDigit(c) || c == UInt8(ascii: "-") || c == UInt8(ascii: "+") || c == UInt8(ascii: ".")
    }

    /// The next number, or nil at the end or before a non-number token.
    mutating func number() throws -> CGFloat? {
        guard startsNumber() else { return nil }
        let start = i
        if s[i] == UInt8(ascii: "-") || s[i] == UInt8(ascii: "+") { i += 1 }
        var digits = false, dot = false
        while i < s.count {
            let c = s[i]
            if isDigit(c) { digits = true; i += 1 }
            else if c == UInt8(ascii: "."), !dot { dot = true; i += 1 }
            else { break }
        }
        if digits, i < s.count, s[i] == UInt8(ascii: "e") || s[i] == UInt8(ascii: "E") {
            var j = i + 1
            if j < s.count, s[j] == UInt8(ascii: "-") || s[j] == UInt8(ascii: "+") { j += 1 }
            if j < s.count, isDigit(s[j]) {
                i = j
                while i < s.count, isDigit(s[i]) { i += 1 }
            }
        }
        guard digits, let v = Double(String(decoding: s[start..<i], as: UTF8.self)) else {
            throw SVGIcon.ParseError(description: "Bad number at offset \(start)")
        }
        return CGFloat(v)
    }

    /// An arc flag: a single 0 or 1, which may run straight into the next value.
    mutating func flag() throws -> Bool {
        skipSeparators()
        guard i < s.count, s[i] == UInt8(ascii: "0") || s[i] == UInt8(ascii: "1") else {
            throw SVGIcon.ParseError(description: "Expected an arc flag at offset \(i)")
        }
        defer { i += 1 }
        return s[i] == UInt8(ascii: "1")
    }

    mutating func require() throws -> CGFloat {
        guard let v = try number() else { throw SVGIcon.ParseError(description: "Expected a number at offset \(i)") }
        return v
    }

    mutating func command() -> UInt8? {
        skipSeparators()
        guard i < s.count else { return nil }
        defer { i += 1 }
        return s[i]
    }
}

extension SVGIcon {
    /// Parses SVG path data (`d`), with every command, its relative form and implicit repeats.
    /// Arcs become cubic Béziers.
    public static func path(_ d: String) throws -> CGPath {
        let p = CGMutablePath()
        var sc = NumberScanner(d)
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCubic: CGPoint? = nil, lastQuad: CGPoint? = nil
        var hasCurrent = false

        while !sc.atEnd {
            guard let raw = sc.command() else { break }
            let cmd = Character(UnicodeScalar(raw))
            guard "MmLlHhVvCcSsQqTtAaZz".contains(cmd) else {
                throw ParseError(description: "Unknown path command \"\(cmd)\" in \"\(d)\"")
            }
            let rel = cmd.isLowercase
            let upper = Character(cmd.uppercased())
            if upper == "Z" {
                if hasCurrent { p.closeSubpath() }
                cur = start
                lastCubic = nil; lastQuad = nil
                continue
            }
            if upper != "M", !hasCurrent { p.move(to: cur); start = cur; hasCurrent = true }
            var first = true
            repeat {
                func pt() throws -> CGPoint {
                    let x = try sc.require(), y = try sc.require()
                    return rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                }
                var cubic: CGPoint? = nil, quad: CGPoint? = nil
                switch upper {
                case "M":
                    let q = try pt()
                    if first { p.move(to: q); start = q; hasCurrent = true } else { p.addLine(to: q) }
                    cur = q
                case "L":
                    cur = try pt(); p.addLine(to: cur)
                case "H":
                    let x = try sc.require()
                    cur.x = rel ? cur.x + x : x; p.addLine(to: cur)
                case "V":
                    let y = try sc.require()
                    cur.y = rel ? cur.y + y : y; p.addLine(to: cur)
                case "C":
                    let c1 = try pt(), c2 = try pt(), e = try pt()
                    p.addCurve(to: e, control1: c1, control2: c2)
                    cubic = c2; cur = e
                case "S":
                    let c1 = lastCubic.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                    let c2 = try pt(), e = try pt()
                    p.addCurve(to: e, control1: c1, control2: c2)
                    cubic = c2; cur = e
                case "Q":
                    let c = try pt(), e = try pt()
                    p.addQuadCurve(to: e, control: c)
                    quad = c; cur = e
                case "T":
                    let c = lastQuad.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                    let e = try pt()
                    p.addQuadCurve(to: e, control: c)
                    quad = c; cur = e
                case "A":
                    let rx = try sc.require(), ry = try sc.require(), rot = try sc.require()
                    let large = try sc.flag(), sweep = try sc.flag()
                    let e = try pt()
                    addArc(to: p, from: cur, to: e, rx: rx, ry: ry, rotation: rot, largeArc: large, sweep: sweep)
                    cur = e
                default:
                    break
                }
                lastCubic = cubic; lastQuad = quad
                first = false
            } while sc.startsNumber()
        }
        return p
    }

    /// Endpoint-parameterised elliptical arc (SVG 1.1 F.6.5) as cubic Béziers of at most 90° each.
    static func addArc(to p: CGMutablePath, from p0: CGPoint, to p1: CGPoint, rx: CGFloat, ry: CGFloat,
                       rotation: CGFloat, largeArc: Bool, sweep: Bool) {
        if p0 == p1 { return }
        var rx = abs(rx), ry = abs(ry)
        if rx == 0 || ry == 0 { p.addLine(to: p1); return }
        let phi = rotation * .pi / 180
        let cosP = cos(phi), sinP = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosP * dx + sinP * dy
        let y1 = -sinP * dx + cosP * dy
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { let k = lambda.squareRoot(); rx *= k; ry *= k }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var coef = den == 0 ? 0 : (max(num, 0) / den).squareRoot()
        if largeArc == sweep { coef = -coef }
        let cxp = coef * rx * y1 / ry
        let cyp = -coef * ry * x1 / rx
        let cx = cosP * cxp - sinP * cyp + (p0.x + p1.x) / 2
        let cy = sinP * cxp + cosP * cyp + (p0.y + p1.y) / 2

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let ux = (x1 - cxp) / rx, uy = (y1 - cyp) / ry
        let vx = (-x1 - cxp) / rx, vy = (-y1 - cyp) / ry
        let theta1 = angle(1, 0, ux, uy)
        var delta = angle(ux, uy, vx, vy)
        if !sweep, delta > 0 { delta -= 2 * .pi }
        if sweep, delta < 0 { delta += 2 * .pi }

        let segments = max(1, Int((abs(delta) / (.pi / 2) - 1e-6).rounded(.up)))
        let step = delta / CGFloat(segments)
        let k = 4 / 3 * tan(step / 4)
        func point(_ t: CGFloat) -> CGPoint {
            let x = rx * cos(t), y = ry * sin(t)
            return CGPoint(x: cx + cosP * x - sinP * y, y: cy + sinP * x + cosP * y)
        }
        func derivative(_ t: CGFloat) -> CGPoint {
            let x = -rx * sin(t), y = ry * cos(t)
            return CGPoint(x: cosP * x - sinP * y, y: sinP * x + cosP * y)
        }
        var t0 = theta1
        for n in 0..<segments {
            let t1 = theta1 + step * CGFloat(n + 1)
            let a = point(t0), da = derivative(t0)
            let b = n == segments - 1 ? p1 : point(t1), db = derivative(t1)
            p.addCurve(to: b,
                       control1: CGPoint(x: a.x + k * da.x, y: a.y + k * da.y),
                       control2: CGPoint(x: b.x - k * db.x, y: b.y - k * db.y))
            t0 = t1
        }
    }
}
