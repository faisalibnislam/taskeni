import SwiftUI
import UIKit

/// The app's motion: Apple's own springs, nothing hand-tuned.
///
/// - `standard` (`.smooth`): something appearing, folding open, changing state.
/// - `move`: something changing place (a card reordering, a row moving between lists). Critically
///   damped, so it never overshoots, and it keeps its velocity when retargeted.
/// - `snappy`: small, frequent changes (a checkbox, a count).
/// - `flick`: only after a gesture that carried momentum (a swipe or a throw): a little bounce.
///
/// With Reduce Motion on, every one becomes a short cross-fade (`reduced`), so a change still shows
/// without movement. Use `Motion.perform` for explicit changes and `.motion(_:value:)` for implicit
/// ones; both read the setting.
enum Motion {
    static let standard: Animation = .smooth(duration: 0.35)
    static let move: Animation = .smooth(duration: 0.4)
    static let snappy: Animation = .snappy(duration: 0.25)
    static let flick: Animation = .spring(response: 0.35, dampingFraction: 0.8)
    static let reduced: Animation = .easeOut(duration: 0.15)

    @MainActor static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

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

private struct ReducedMotionAnimation<V: Equatable>: ViewModifier {
    let animation: Animation?
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content.animation(animation.map { reduce ? Motion.reduced : $0 }, value: value)
    }
}
