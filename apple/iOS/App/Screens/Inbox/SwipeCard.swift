import SwiftUI
import UIKit

/// Swipe actions for a card in a scrolling page (SwiftUI's `swipeActions` need a List): drag it
/// sideways past the mark and let go. Vertical drags stay with the page. VoiceOver gets the same
/// two actions by name.
struct SwipeCard: ViewModifier {
    typealias Act = (icon: String, label: String, run: () -> Void)
    let leading: Act
    let trailing: Act
    @State private var x: CGFloat = 0
    private let mark: CGFloat = 88

    func body(content: Content) -> some View {
        content
            .offset(x: x)
            .background {
                if x != 0 {
                    let act = x > 0 ? leading : trailing, armed = abs(x) >= mark
                    HStack(spacing: 8) { TKIcon(act.icon, size: 16); Text(act.label).workFont(.control(13)) }
                        .foregroundStyle(armed ? TK.textInverse : TK.textSecondary)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: x > 0 ? .leading : .trailing)
                        .background(armed ? TK.surfaceInverse : TK.surfaceMuted, in: .rect(cornerRadius: 8))
                        .animation(TKMotion.fast, value: armed)
                        .accessibilityHidden(true)
                }
            }
            .gesture(SidewaysPan { dx in x = dx } ended: { dx in
                withAnimation(TKMotion.normal) { x = 0 }
                if dx >= mark { leading.run() } else if dx <= -mark { trailing.run() }
            })
            .sensoryFeedback(.impact(weight: .light), trigger: abs(x) >= mark) { _, now in now }
            .accessibilityAction(named: Text(leading.label), leading.run)
            .accessibilityAction(named: Text(trailing.label), trailing.run)
    }
}

/// A pan that starts only when the finger moves sideways.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        let dx = g.translation(in: g.view).x
        switch g.state {
        case .changed: changed(dx)
        case .ended: ended(dx)
        case .cancelled, .failed: ended(0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let v = (g as? UIPanGestureRecognizer)?.velocity(in: g.view) else { return false }
            return abs(v.x) > abs(v.y) * 1.5
        }
    }
}
