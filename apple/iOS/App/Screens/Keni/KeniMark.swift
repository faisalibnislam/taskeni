import Observation
import SwiftUI

/// Keni AI's mark comes alive (features/assistant/motion.jsx, styles/keni.css): it breathes, thinks
/// while a request runs, and reacts once: a hop when it's done, a head shake when it can't, a wave
/// when the panel opens.
@MainActor
@Observable
final class KeniMotion {
    static let shared = KeniMotion()
    enum Reaction { case ok, no, hi }

    private(set) var running = 0
    private(set) var reaction: (kind: Reaction, at: Date)?

    func react(_ kind: Reaction) { reaction = (kind, Date()) }

    /// Runs a Keni AI request with the mark thinking. Errors still throw.
    func run<T: Sendable>(_ work: @MainActor () async throws -> T) async throws -> T {
        running += 1
        defer { running -= 1 }
        do {
            let r = try await work()
            react(.ok)
            return r
        } catch {
            if !(error is CancellationError) { react(.no) }
            throw error
        }
    }
}

struct KeniMark: View {
    var size: CGFloat = 22
    @Environment(\.accessibilityReduceMotion) private var still

    private struct Part { var x: CGFloat; var y: CGFloat; var side: CGFloat; var think: [CGFloat] }
    private static let squares = [Part(x: 251.2, y: 162.2, side: 64, think: [1, 0.45, 0.7]), Part(x: 334.4, y: 111, side: 41.6, think: [0.7, 1.5, 0.45]),
                                  Part(x: 347.2, y: 213.4, side: 28.8, think: [0.45, 1.2, 2])]

    var body: some View {
        let motion = KeniMotion.shared
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { ctx in
            Canvas { g, box in
                g.scaleBy(x: box.width / 512, y: box.height / 512)
                draw(&g, ctx.date, thinking: motion.running > 0, motion.reaction)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func draw(_ g: inout GraphicsContext, _ now: Date, thinking: Bool, _ reaction: (kind: KeniMotion.Reaction, at: Date)?) {
        let t = now.timeIntervalSinceReferenceDate
        let since = reaction.map { now.timeIntervalSince($0.at) } ?? 99
        let kind = still || since > 1.1 ? nil : reaction?.kind
        if kind == .no, since < 0.45 { g.translateBy(x: 22 * sin(since / 0.45 * .pi * 4), y: 0) }
        g.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 512, height: 512), cornerRadius: 117), with: .color(.black))
        let ink = GraphicsContext.Shading.color(TK.keni)
        var stair = Path()
        stair.addLines([CGPoint(x: 315.2, y: 255.4), CGPoint(x: 315.2, y: 311.4), CGPoint(x: 262.4, y: 311.4), CGPoint(x: 262.4, y: 401.8), CGPoint(x: 136, y: 401.8),
                        CGPoint(x: 136, y: 345.8), CGPoint(x: 206.4, y: 345.8), CGPoint(x: 206.4, y: 255.4)])
        stair.closeSubpath()
        g.fill(stair, with: ink)
        for (i, q) in Self.squares.enumerated() {
            var scale: CGFloat = 1, dy: CGFloat = 0, angle = 0.0
            if thinking && !still {
                scale = q.think[Int((t / 0.4).rounded(.down)) % 3]
            } else if kind == .ok {
                let p = (since - Double(i) * 0.08) / 0.6
                if (0...1).contains(p) { let up = p < 0.4 ? p / 0.4 : (1 - p) / 0.6; dy = -50 * up; angle = 90 * up }
            } else if kind == .hi {
                let p = (since - [0.1, 0, 0.2][i]) / 0.9
                if (0...1).contains(p) { let up = sin(p * .pi); dy = -30 * up; scale = 1 + 0.15 * up }
            } else if !still {
                scale = 1 - 0.22 * (0.5 - 0.5 * cos(2 * .pi * (t - Double(i) * 0.3) / 3.2))
            }
            var c = g
            c.translateBy(x: q.x + q.side / 2, y: q.y + q.side / 2 + dy)
            c.rotate(by: .degrees(angle))
            c.scaleBy(x: scale, y: scale)
            c.fill(Path(CGRect(x: -q.side / 2, y: -q.side / 2, width: q.side, height: q.side)), with: ink)
        }
    }
}
