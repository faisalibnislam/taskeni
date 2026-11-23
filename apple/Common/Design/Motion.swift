import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The app's motion: Apple's own springs, nothing hand-tuned.
///
/// - `standard` (`.smooth`): something appearing, folding open, changing state.
/// - `move`: something changing place (a card reordering, a row moving between lists). Critically
///   damped, so it never overshoots, and it keeps its velocity when retargeted.
/// - `snappy`: small, frequent changes (a checkbox, a count).
/// - `press(_:)` with `pressScale`: a card pressed under the finger.
/// - `pulse`: one beat of a waiting indicator (with `.phaseAnimator`; never under Reduce Motion).
/// - `highlightFade`: a found row's highlight fading out (a colour change, so it stays with Reduce
///   Motion).
///
/// With Reduce Motion on, every animation becomes a short ease (`reduced`), and transitions that
/// travel (a slide, a push, a scale) become a cross-fade (`reduce ? .opacity : …` at the
/// transition), so a change still shows without movement. Use `Motion.perform` for explicit
/// changes, `.motion(_:value:)` for implicit ones and `Binding.motion(_:)` for bindings; all three
/// read the setting.
enum Motion {
    static let standard: Animation = .smooth(duration: 0.35)
    static let move: Animation = .smooth(duration: 0.4)
    static let snappy: Animation = .snappy(duration: 0.25)
    static let reduced: Animation = .easeOut(duration: 0.15)
    /// A waiting indicator's beat (dot or caret), run by `.phaseAnimator`.
    static let pulse: Animation = .easeInOut(duration: 0.9)
    /// A found row's highlight fading back to the row's colour.
    static let highlightFade: Animation = .easeOut(duration: 2)

    /// How far a pressed card sinks.
    static let pressScale: CGFloat = 0.97

    /// A press: in quickly on touch-down (no bounce, nothing was thrown), out a little slower on
    /// release. Nil (instant) on touch-down with Reduce Motion; the release then eases back.
    @MainActor static func press(_ down: Bool) -> Animation? {
        if down { return reduceMotion ? nil : .smooth(duration: 0.12) }
        return .smooth(duration: 0.3)
    }

    @MainActor static var reduceMotion: Bool {
        #if os(iOS)
        UIAccessibility.isReduceMotionEnabled
        #else
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #endif
    }

    /// `withAnimation`, with the Reduce Motion stand-in when that setting is on.
    @MainActor static func perform(_ animation: Animation = standard, _ body: () -> Void) {
        withAnimation(reduceMotion ? reduced : animation, body)
    }
}

extension View {
    /// `.animation(_:value:)` that turns into a short fade with Reduce Motion.
    func motion<V: Equatable>(_ animation: Animation? = Motion.standard, value: V) -> some View {
        modifier(ReducedMotionAnimation(animation: animation, value: value))
    }
}

extension Binding where Value: Sendable {
    /// `Binding.animation(_:)` with the Reduce Motion stand-in: the change runs through
    /// `Motion.perform`, which reads the setting when the value is set.
    @MainActor func motion(_ animation: Animation = Motion.standard) -> Binding<Value> {
        Binding(get: { wrappedValue }, set: { newValue in
            Motion.perform(animation) { wrappedValue = newValue }
        })
    }
}

private struct ReducedMotionAnimation<V: Equatable>: ViewModifier {
    let animation: Animation?
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content.animation(animation.map { reduce ? Motion.reduced : $0 }, value: value)
    }
}
