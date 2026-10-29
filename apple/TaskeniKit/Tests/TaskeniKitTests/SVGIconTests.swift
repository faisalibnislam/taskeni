import CoreGraphics
import Foundation
import Testing
@testable import TaskeniKit

@Suite("SVG icons")
struct SVGIconTests {
    private enum Seg: Equatable {
        case move(CGPoint), line(CGPoint), quad(CGPoint, CGPoint), cubic(CGPoint, CGPoint, CGPoint), close
    }

    private func segments(_ path: CGPath) -> [Seg] {
        var out: [Seg] = []
        path.applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: out.append(.move(p[0]))
            case .addLineToPoint: out.append(.line(p[0]))
            case .addQuadCurveToPoint: out.append(.quad(p[0], p[1]))
            case .addCurveToPoint: out.append(.cubic(p[0], p[1], p[2]))
            case .closeSubpath: out.append(.close)
            @unknown default: break
            }
        }
        return out
    }

    private func near(_ a: CGPoint, _ b: CGPoint, _ tol: CGFloat = 1e-6) -> Bool {
        abs(a.x - b.x) < tol && abs(a.y - b.y) < tol
    }

    private func near(_ a: CGRect, _ b: CGRect, _ tol: CGFloat = 1e-3) -> Bool {
        abs(a.minX - b.minX) < tol && abs(a.minY - b.minY) < tol && abs(a.width - b.width) < tol && abs(a.height - b.height) < tol
    }

    /// Every cubic's points at t = ¼, ½, ¾ lie on the circle (a 90° cubic strays up to 0.027% of r).
    private func onCircle(_ path: CGPath, center: CGPoint, radius: CGFloat) -> Bool {
        let tol = radius * 3e-4
        var last = CGPoint.zero
        var ok = true
        for s in segments(path) {
            switch s {
            case .move(let p): last = p
            case .cubic(let c1, let c2, let e):
                for t in [0.25, 0.5, 0.75] as [CGFloat] {
                    let u = 1 - t
                    let x = u * u * u * last.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * e.x
                    let y = u * u * u * last.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * e.y
                    if abs(hypot(x - center.x, y - center.y) - radius) > tol { ok = false }
                }
                last = e
            case .line(let p): last = p
            default: break
            }
        }
        return ok
    }

    // MARK: Path grammar

    @Test func relativeCommandsAndClose() throws {
        let p = try SVGIcon.path("m1 1 l2 0 h1 v2 z m5 5 l1 1")
        #expect(segments(p) == [
            .move(CGPoint(x: 1, y: 1)), .line(CGPoint(x: 3, y: 1)), .line(CGPoint(x: 4, y: 1)), .line(CGPoint(x: 4, y: 3)), .close,
            .move(CGPoint(x: 6, y: 6)), .line(CGPoint(x: 7, y: 7)),
        ])
    }

    @Test func implicitRepeatsAndCompactNumbers() throws {
        let p = try SVGIcon.path("M0 0 1 1 2 0l.5.5-25e-1-.5e1M1e-3,2")
        #expect(segments(p) == [
            .move(CGPoint(x: 0, y: 0)), .line(CGPoint(x: 1, y: 1)), .line(CGPoint(x: 2, y: 0)),
            .line(CGPoint(x: 2.5, y: 0.5)), .line(CGPoint(x: 0, y: -4.5)), .move(CGPoint(x: 0.001, y: 2)),
        ])
    }

    @Test func smoothCurvesReflectControlPoints() throws {
        let p = try SVGIcon.path("M0 0C0 1 1 1 1 0S2-1 2 0 M0 0Q1 1 2 0t2 0")
        let s = segments(p)
        #expect(s[2] == .cubic(CGPoint(x: 1, y: -1), CGPoint(x: 2, y: -1), CGPoint(x: 2, y: 0)))
        #expect(s[4] == .quad(CGPoint(x: 1, y: 1), CGPoint(x: 2, y: 0)))
        #expect(s[5] == .quad(CGPoint(x: 3, y: -1), CGPoint(x: 4, y: 0)))
        // S after a non-curve uses the current point as its first control.
        let q = segments(try SVGIcon.path("M0 0L1 0s1 1 2 0"))
        #expect(q[2] == .cubic(CGPoint(x: 1, y: 0), CGPoint(x: 2, y: 1), CGPoint(x: 3, y: 0)))
    }

    @Test func rejectsUnknownCommands() {
        #expect(throws: SVGIcon.ParseError.self) { try SVGIcon.path("M0 0 X1 1") }
        #expect(throws: SVGIcon.ParseError.self) { try SVGIcon.path("M0 0 L1") }
    }

    // MARK: Arcs

    @Test func arcSweepPicksTheSide() throws {
        let down = try SVGIcon.path("M2 12A10 10 0 0 0 22 12")
        #expect(near(down.boundingBoxOfPath, CGRect(x: 2, y: 12, width: 20, height: 10)))
        #expect(onCircle(down, center: CGPoint(x: 12, y: 12), radius: 10))
        let up = try SVGIcon.path("M2 12A10 10 0 0 1 22 12")
        #expect(near(up.boundingBoxOfPath, CGRect(x: 2, y: 2, width: 20, height: 10)))
        #expect(onCircle(up, center: CGPoint(x: 12, y: 12), radius: 10))
    }

    @Test func largeArcLoaderCircle() throws {
        // lucide loader-circle: 3/4 of a circle of radius 9 around (12,12).
        let p = try SVGIcon.path("M21 12a9 9 0 1 1-6.219-8.56")
        #expect(onCircle(p, center: CGPoint(x: 12, y: 12), radius: 9))
        #expect(near(p.currentPoint, CGPoint(x: 14.781, y: 3.44), 1e-9))
        #expect(near(p.boundingBoxOfPath, CGRect(x: 3, y: 3, width: 18, height: 18), 0.01))
        #expect(segments(p).count == 1 + 4) // ~288° → four ≤90° cubics
    }

    @Test func compactArcFlagsAndRadiusScaling() throws {
        // Flags run into the x coordinate ("1012" = large 1, sweep 0, x 12); radii scale up to 6.
        let p = try SVGIcon.path("M0 0a5 5 0 1012 0")
        #expect(near(p.currentPoint, CGPoint(x: 12, y: 0)))
        #expect(onCircle(p, center: CGPoint(x: 6, y: 0), radius: 6))
        #expect(near(p.boundingBoxOfPath, CGRect(x: 0, y: 0, width: 12, height: 6)))
    }

    @Test func rotatedEllipticalArc() throws {
        // Quarter of a 4×2 ellipse rotated 90° is the quarter of a 2×4 ellipse.
        let p = try SVGIcon.path("M0 0A4 2 90 0 1 -2 4")
        #expect(near(p.currentPoint, CGPoint(x: -2, y: 4)))
        #expect(near(p.boundingBoxOfPath, CGRect(x: -2, y: 0, width: 2, height: 4)))
    }

    @Test func degenerateArcs() throws {
        #expect(segments(try SVGIcon.path("M1 1A0 3 0 0 1 5 5")) == [.move(CGPoint(x: 1, y: 1)), .line(CGPoint(x: 5, y: 5))])
        #expect(segments(try SVGIcon.path("M1 1A3 3 0 0 1 1 1")) == [.move(CGPoint(x: 1, y: 1))])
    }

    // MARK: Shapes and styles

    @Test func roundedRect() throws {
        let icon = try SVGIcon(markup: #"<rect width="18" height="18" x="3" y="3" rx="2"></rect>"#)
        let e = try #require(icon.elements.first)
        #expect(e.tag == "rect")
        #expect(near(e.path.boundingBoxOfPath, CGRect(x: 3, y: 3, width: 18, height: 18)))
        #expect(!e.path.contains(CGPoint(x: 3.3, y: 3.3)))   // outside the rounded corner
        #expect(e.path.contains(CGPoint(x: 3.3, y: 12)))
        #expect(e.stroke == .current && e.fill == nil)
        #expect(segments(e.path).contains { if case .cubic = $0 { true } else { false } })
        // ry alone also sets rx; oversized radii clamp to half the side.
        let pill = try SVGIcon(markup: #"<rect width="10" height="4" ry="9"/>"#)
        #expect(!pill.elements[0].path.contains(CGPoint(x: 0.2, y: 0.2)))
        #expect(pill.elements[0].path.contains(CGPoint(x: 5, y: 0.2)))
    }

    @Test func primitives() throws {
        let icon = try SVGIcon(markup: """
        <circle cx="12" cy="12" r="10"></circle> <line x1="8" x2="16" y1="21" y2="21"></line>
        <polyline points="22 12 16 12 14 15"></polyline> <polygon points="1,1 3,1 2,3"/>
        <ellipse cx="5" cy="6" rx="4" ry="2"/>
        """)
        #expect(icon.elements.map(\.tag) == ["circle", "line", "polyline", "polygon", "ellipse"])
        #expect(near(icon.elements[0].path.boundingBoxOfPath, CGRect(x: 2, y: 2, width: 20, height: 20)))
        #expect(segments(icon.elements[1].path) == [.move(CGPoint(x: 8, y: 21)), .line(CGPoint(x: 16, y: 21))])
        #expect(segments(icon.elements[2].path).count == 3)
        #expect(segments(icon.elements[3].path).last == .close)
        #expect(near(icon.elements[4].path.boundingBoxOfPath, CGRect(x: 1, y: 4, width: 8, height: 4)))
    }

    @Test func fillCurrentColorKeepsInheritedStroke() throws {
        let icon = try SVGIcon(markup: #"<path d="M0 0h4"></path> <circle cx="7.5" cy="7.5" r=".5" fill="currentColor"></circle>"#)
        #expect(icon.elements[0].fill == nil && icon.elements[0].stroke == .current)
        #expect(icon.elements[1].fill == .current && icon.elements[1].stroke == .current)
    }

    @Test func groupTransformsAndInheritance() throws {
        let icon = try SVGIcon(markup: """
        <g transform="translate(2 3) scale(2)" stroke-width="3" fill="#ff000080"><path d="M1 1h1"/>\
        <g stroke="none" transform="matrix(1 0 0 1 1 0)"><rect width="1" height="1"/></g></g><path d="M0 0"/>
        """)
        let a = icon.elements[0], b = icon.elements[1], c = icon.elements[2]
        #expect(segments(a.path) == [.move(CGPoint(x: 4, y: 5)), .line(CGPoint(x: 6, y: 5))])
        #expect(a.strokeWidth == 3 && abs(a.strokeScale - 2) < 1e-9 && a.lineWidth(weight: 1.5) == 6)
        #expect(a.fill == .color(red: 1, green: 0, blue: 0, alpha: 128.0 / 255))
        #expect(near(b.path.boundingBoxOfPath, CGRect(x: 4, y: 3, width: 2, height: 2)))
        #expect(b.stroke == nil)
        #expect(c.fill == nil && c.stroke == .current && c.strokeWidth == nil && c.strokeScale == 1)
    }

    @Test func keniAIGroup() throws {
        let markup = ##"<g transform="scale(0.046875)" stroke="none"><rect class="kn-t" width="512" height="512" rx="117" fill="#000000"></rect><g fill="#F8E77F"><path class="kn-st" d="M315.2 255.4V311.4H262.4V401.801H136V345.801H206.4V255.4H315.2Z"></path><rect class="kn-q kn-q1" x="251.2" y="162.2" width="64" height="64"></rect><rect class="kn-q kn-q2" x="334.399" y="111" width="41.6" height="41.6"></rect><rect class="kn-q kn-q3" x="347.2" y="213.4" width="28.8" height="28.8"></rect></g></g>"##
        let icon = try SVGIcon(markup: markup)
        #expect(icon.elements.map(\.tag) == ["rect", "path", "rect", "rect", "rect"])
        #expect(icon.elements.allSatisfy { $0.stroke == nil })
        let tile = icon.elements[0]
        #expect(tile.fill == .color(red: 0, green: 0, blue: 0, alpha: 1))
        #expect(near(tile.path.boundingBoxOfPath, CGRect(x: 0, y: 0, width: 24, height: 24)))
        #expect(!tile.path.contains(CGPoint(x: 0.3, y: 0.3)))
        let yellow = SVGIcon.Paint.color(red: 248.0 / 255, green: 231.0 / 255, blue: 127.0 / 255, alpha: 1)
        #expect(icon.elements.dropFirst().allSatisfy { $0.fill == yellow })
        #expect(near(icon.elements[2].path.boundingBoxOfPath, CGRect(x: 251.2 * 0.046875, y: 162.2 * 0.046875, width: 3, height: 3)))
    }

    @Test func skipsNonDrawingTags() throws {
        let icon = try SVGIcon(markup: "<title>Hi <b>there</b></title><!-- note --><defs><path d=\"M0 0h1\"/></defs><path d=\"M0 0h2\"/>")
        #expect(icon.elements.count == 1)
    }

    /// Every icon the export script wrote parses and stays inside the 24-unit box.
    @Test func exportedIconsParse() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/Resources/TKIcons.json")
        let map = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        #expect(map.count > 50)
        for (name, markup) in map {
            let icon = try SVGIcon(markup: markup)
            #expect(!icon.elements.isEmpty, "\(name) has no shapes")
            let box = icon.path.boundingBoxOfPath
            #expect(box.minX >= -0.5 && box.minY >= -0.5 && box.maxX <= 24.5 && box.maxY <= 24.5, "\(name) is out of bounds: \(box)")
        }
    }
}
