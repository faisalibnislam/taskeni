import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The app's motion, on iPhone, iPad and the Mac (tokens/motion.css): quick, damped, never bouncy.
/// `TK.Motion` (iOS) and `MacTheme.Motion` (Mac) are this.
///
/// Which one to use:
/// - **Moves** (a selection thumb, a swiped row, cards reordering, a deck card): `spring`. Taps
///   retarget it mid-flight and keep its velocity, so rapid taps never stutter.
/// - **A finger letting go**: `release(velocity:distance:)`, the same spring starting at the
///   gesture's speed.
/// - **Something appearing or folding open**: `normal`; colour and focus changes `fast`; something
///   leaving `fadeOut`; full-screen swaps `crossfade`.
/// - **Icon swaps** (checkbox, star, copy → check): `glyph` with the `.tkIconSwap` transition.
/// - **Presses**: `press(_:)` (in at once, out on the spring).
/// - **Reduce Motion**: `reduced` replaces any of these (see `tkWithAnimation`).
enum TKMotion {
    static let instant = Animation.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.08)
    static let fast = Animation.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.14)
    static let normal = Animation.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.2)
    static let slowOut = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.28)
    static let fadeOut = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.14)
    /// A whole screen giving way to another (welcome ↔ signed in, the sign-in overlay).
    static let crossfade = Animation.easeInOut(duration: 0.25)
    /// Moves: a critically damped spring (no overshoot).
    static let spring = Animation.spring(response: 0.32, dampingFraction: 1)
    /// An icon giving way to another: quick, no bounce.
    static let glyph = Animation.spring(duration: 0.3, bounce: 0)
    /// What every animation becomes with Reduce Motion: short, no bounce, so a change still shows.
    static let reduced = Animation.easeOut(duration: 0.12)

    static let pressScale: CGFloat = 0.96
    /// Press feedback: in at once on touch-down, back out on the damped spring on release.
    static func press(_ down: Bool) -> Animation {
        down ? .timingCurve(0.2, 0.8, 0.3, 1, duration: 0.05) : spring
    }
    /// A pressed row's highlight: on at once, fading out on release (as iOS rows do).
    static func highlight(_ down: Bool) -> Animation? { down ? nil : fadeOut }

    /// A finger letting go of something that settles `distance` points away while moving at
    /// `velocity` points per second: the spring, starting at the finger's speed so a flick doesn't
    /// stall. Still no bounce.
    static func release(velocity: CGFloat, distance: CGFloat) -> Animation {
        guard abs(distance) > 0.5 else { return spring }
        // The spring's velocity is relative to the distance it covers; cap it so a wild flick
        // over a short distance can't overshoot visibly.
        let relative = max(-12, min(12, velocity / distance))
        return .interpolatingSpring(duration: 0.32, bounce: 0, initialVelocity: Double(relative))
    }

    /// Where a flick would come to rest: exponential decay, as UIScrollView's deceleration
    /// (`rate` 0.998 is its normal rate), rather than a straight line.
    static func project(velocity: CGFloat, rate: CGFloat = 0.998) -> CGFloat {
        velocity / 1000 * rate / (1 - rate)
    }

    @MainActor static var reduceMotion: Bool {
        #if canImport(UIKit)
        UIAccessibility.isReduceMotionEnabled
        #else
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #endif
    }

    /// `animation`, or its Reduce Motion stand-in.
    static func resolved(_ animation: Animation?, reduce: Bool) -> Animation? {
        guard animation != nil else { return nil }
        return reduce ? reduced : animation
    }
}

/// `withAnimation` that respects Reduce Motion: with it on, the change still animates, briefly and
/// without movement-heavy curves (`TKMotion.reduced`).
@MainActor func tkWithAnimation(_ animation: Animation = TKMotion.normal, _ body: () -> Void) {
    withAnimation(TKMotion.resolved(animation, reduce: TKMotion.reduceMotion), body)
}

extension View {
    /// `.animation(_:value:)` that respects Reduce Motion (as `tkWithAnimation`).
    func tkAnimation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        modifier(TKReducedMotion(animation: animation, value: value))
    }

    /// Press feedback for a custom button style: the label shrinks to 0.96 on touch-down and comes
    /// back on the damped spring, with the style's pressed fills. With Reduce Motion the label dims
    /// instead of shrinking, so a press still shows. `scales: false` keeps the size (full-width
    /// rows, which have their own pressed fill).
    func tkPressEffect(_ pressed: Bool, scales: Bool = true) -> some View {
        modifier(TKPressEffect(pressed: pressed, scales: scales))
    }

    /// Comes in from (and goes back past) `edge` by its own size while fading: drawn by the
    /// renderer, so no layout runs per frame. With Reduce Motion it only fades.
    func tkSlideEffect(_ edge: Edge, shown: Bool) -> some View {
        modifier(TKSlideEffect(edge: edge, shown: shown))
    }
}

extension AnyTransition {
    /// Slides in from `edge` by the view's own size and fades; only fades with Reduce Motion.
    static func tkSlide(_ edge: Edge) -> AnyTransition {
        .modifier(active: TKSlideEffect(edge: edge, shown: false), identity: TKSlideEffect(edge: edge, shown: true))
    }

    /// An icon changing state: in from a quarter size, faded and blurred (out the same way). Only
    /// the cross-fade with Reduce Motion. Animate it with `TKMotion.glyph`.
    static var tkIconSwap: AnyTransition {
        .modifier(active: TKIconSwapEffect(on: false), identity: TKIconSwapEffect(on: true))
    }
}

private struct TKReducedMotion<V: Equatable>: ViewModifier {
    let animation: Animation?
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content.animation(TKMotion.resolved(animation, reduce: reduce), value: value)
    }
}

private struct TKPressEffect: ViewModifier {
    let pressed: Bool
    let scales: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .scaleEffect(scales && pressed && !reduce ? TKMotion.pressScale : 1)
            .opacity(scales && pressed && reduce ? 0.7 : 1)
            .animation(TKMotion.press(pressed), value: pressed)
    }
}

private struct TKSlideEffect: ViewModifier {
    let edge: Edge
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .visualEffect { [edge, shown, reduce] view, proxy in
                view.offset(shown || reduce ? .zero : Self.away(edge, proxy.size))
            }
            .opacity(shown ? 1 : 0)
    }

    nonisolated private static func away(_ edge: Edge, _ s: CGSize) -> CGSize {
        switch edge {
        case .top: CGSize(width: 0, height: -s.height)
        case .bottom: CGSize(width: 0, height: s.height)
        case .leading: CGSize(width: -s.width, height: 0)
        case .trailing: CGSize(width: s.width, height: 0)
        }
    }
}

private struct TKIconSwapEffect: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(on || reduceMotion ? 1 : 0.25)
            .opacity(on ? 1 : 0)
            .blur(radius: on || reduceMotion ? 0 : 4)
    }
}
