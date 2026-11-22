import SwiftUI
import UIKit

/// One action revealed by swiping a row: a tinted rounded tile with an icon and a short label.
struct TKSwipeAction: Identifiable {
    var id: String { title }
    let title: String
    let icon: String
    var fill: Color = TK.muted
    var ink: Color = TK.ink
    let run: () -> Void
}

extension View {
    /// Swipe a row sideways to reveal actions (iOS's swipe actions, drawn in the kit's colours, and
    /// working in any stack, not only in a List). A full swipe runs the first action on that side,
    /// unless `fullTrailing` is off: then a long swipe left only opens the actions, to be tapped.
    func tkSwipe(leading: [TKSwipeAction] = [], trailing: [TKSwipeAction] = [], fullTrailing: Bool = true, radius: CGFloat = 0) -> some View {
        modifier(TKSwipeModifier(leading: leading, trailing: trailing, fullTrailing: fullTrailing, radius: radius))
    }
}

/// Which swiped row is open. Only one is at a time, and leaving the page, switching tabs or
/// scrolling closes it (`closeAll()`), so a row never stays open behind your back.
///
/// Not observed itself: each row watches only its own `TKSwipeRow`, and opening one row asks just
/// the row that was open to close, so only those two rows redraw (not every row on the page).
@MainActor final class TKSwipeState {
    static let shared = TKSwipeState()
    private weak var open: TKSwipeRow?

    /// Closes the open row, if any. Cheap when none is (it runs on every scroll step).
    func closeAll() {
        guard let row = open else { return }
        open = nil
        row.requestClose()
    }

    /// `row` is being swiped: the row that was open, if another, closes.
    fileprivate func opening(_ row: TKSwipeRow) {
        guard open !== row else { return }
        let previous = open
        open = row
        previous?.requestClose()
    }

    /// `row` is closed (or gone).
    fileprivate func closed(_ row: TKSwipeRow) {
        if open === row { open = nil }
    }
}

/// One swipeable row's handle in `TKSwipeState`: the coordinator bumps `closeRequests` to close it,
/// and only that row's body reads it.
@MainActor @Observable fileprivate final class TKSwipeRow {
    private(set) var closeRequests = 0
    func requestClose() { closeRequests &+= 1 }
}

private struct TKSwipeModifier: ViewModifier {
    let leading: [TKSwipeAction]
    let trailing: [TKSwipeAction]
    let fullTrailing: Bool
    let radius: CGFloat
    @State private var offset: CGFloat = 0
    @State private var settled: CGFloat = 0
    @State private var armed = false
    @State private var width: CGFloat = 0
    @State private var row = TKSwipeRow()
    @Environment(\.accessibilityReduceMotion) private var reduce

    private let slot: CGFloat = 76

    @ViewBuilder
    func body(content: Content) -> some View {
        if leading.isEmpty && trailing.isEmpty { content } else { swipeable(content) }
    }

    private func swipeable(_ content: Content) -> some View {
        content
            // While a row is open, a tap on it closes it instead of opening the task.
            .overlay {
                if settled != 0 {
                    Color.clear.contentShape(Rectangle()).onTapGesture { close() }
                }
            }
            .offset(x: offset)
            .background(alignment: .leading) { side(leading, leading: true) }
            .background(alignment: .trailing) { side(trailing, leading: false) }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // A UIKit pan, so that once a sideways swipe starts it cancels the row's own tap: a
            // swipe never opens the task, only a tap does.
            .gesture(TKSwipePan(hasLeading: !leading.isEmpty, hasTrailing: !trailing.isEmpty, isOpen: settled != 0,
                                changed: changed, ended: ended, cancelled: { armed = false; close() }))
            .accessibilityActions {
                ForEach(leading + trailing) { a in Button(a.title, action: a.run) }
            }
            // Another row opened, or the page scrolled or changed.
            .onChange(of: row.closeRequests) {
                if offset != 0 { close() }
            }
            .onDisappear {
                settled = 0
                offset = 0
                armed = false
                TKSwipeState.shared.closed(row)
            }
    }

    @ViewBuilder
    private func side(_ actions: [TKSwipeAction], leading: Bool) -> some View {
        let shown = leading ? max(0, offset) : max(0, -offset)
        if !actions.isEmpty && shown > 0 {
            // Rounded tiles with a 4pt gap around them, so they sit in any row or card.
            HStack(spacing: 4) {
                ForEach(leading ? actions : actions.reversed()) { a in
                    Button {
                        close()
                        a.run()
                    } label: {
                        VStack(spacing: 4) {
                            TKIcon(a.icon, size: 18, weight: 1.75)
                            Text(a.title).font(TK.Font.labelSm).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(a.ink)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        // Concentric with the card they sit in, 4pt inside it (a 7pt card gets 3pt tiles).
                        .background(a.fill, in: RoundedRectangle(cornerRadius: radius > 0 ? max(TK.R.xs, radius - 4) : TK.R.xl, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .frame(width: armed ? shown : min(shown, slot * CGFloat(actions.count)))
            .frame(maxWidth: shown, alignment: leading ? .leading : .trailing)
        }
    }

    private func changed(_ dx: CGFloat) {
        TKSwipeState.shared.opening(row)
        var x = settled + dx
        if leading.isEmpty { x = min(x, 0) }
        if trailing.isEmpty { x = max(x, 0) }
        // Past the actions it drags with resistance.
        let limit = slot * CGFloat(x > 0 ? leading.count : trailing.count)
        if abs(x) > limit { x = (x > 0 ? 1 : -1) * (limit + (abs(x) - limit) * 0.55) }
        offset = x
        let full = width > 0 && abs(x) > width * 0.55 && (x > 0 || fullTrailing)
        if full != armed {
            armed = full
            Haptics.select()
        }
    }

    private func ended(_ velocity: CGFloat) {
        if armed {
            let action = offset > 0 ? leading.first : trailing.first
            armed = false
            close(velocity: velocity)
            action?.run()
            return
        }
        // Where the flick would come to rest, as a scroll view decelerates.
        let x = offset + TK.Motion.project(velocity: velocity)
        let open: CGFloat
        if x > slot * 0.5, !leading.isEmpty { open = slot * CGFloat(leading.count) }
        else if x < -slot * 0.5, !trailing.isEmpty { open = -slot * CGFloat(trailing.count) }
        else { open = 0 }
        settled = open
        if open == 0 { TKSwipeState.shared.closed(row) }
        settle(to: open, velocity: velocity)
    }

    private func close(velocity: CGFloat = 0) {
        TKSwipeState.shared.closed(row)
        settled = 0
        settle(to: 0, velocity: velocity)
    }

    /// The row springs to `target`, starting at the finger's speed so a flick carries on rather
    /// than stalling. Reduce Motion: a short settle, no spring.
    private func settle(to target: CGFloat, velocity: CGFloat) {
        let spring = TK.Motion.release(velocity: velocity, distance: target - offset)
        withAnimation(reduce ? TK.Motion.reduced : spring) { offset = target }
    }
}

/// The swipe's pan. It only begins on a clearly sideways drag (steeper ones stay with the scroll
/// view), and when it begins it cancels the touches in the row, so the row's tap doesn't fire.
struct TKSwipePan: UIGestureRecognizerRepresentable {
    var hasLeading = true
    var hasTrailing = true
    var isOpen = false
    let changed: (CGFloat) -> Void
    let ended: (CGFloat) -> Void
    let cancelled: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var hasLeading = true, hasTrailing = true, isOpen = false

        /// Only a sideways drag toward a side that has actions (or closing an open row), and never
        /// one that starts at the screen's leading edge: that is the system's back swipe. A back
        /// swipe over a task row used to mark the task done instead.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer, let view = pan.view else { return false }
            let v = pan.velocity(in: view)
            guard abs(v.x) > abs(v.y) * 2 else { return false }
            if isOpen { return true }
            let rtl = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let start = pan.location(in: nil).x - pan.translation(in: nil).x
            let width = view.window?.bounds.width ?? 0
            let fromLeadingEdge = rtl ? start > width - 24 : start < 24
            if fromLeadingEdge { return false }
            let towardTrailing = rtl ? v.x < 0 : v.x > 0   // reveals the leading actions
            return towardTrailing ? hasLeading : hasTrailing
        }

        /// The page-wide back swipe waits for a row's swipe to fail, so a rightward swipe on a row
        /// with leading actions shows them (as in Mail), while elsewhere it goes back.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            var r: UIResponder? = other.view
            while let cur = r {
                if let nav = cur as? UINavigationController { return other === nav.interactiveContentPopGestureRecognizer }
                r = cur.next
            }
            return false
        }
        // Keeps the row's long-press menu working; the scroll view's own pan is held back while
        // a swipe is under way because this one began first.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            other is UILongPressGestureRecognizer
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.hasLeading = hasLeading
        context.coordinator.hasTrailing = hasTrailing
        context.coordinator.isOpen = isOpen
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.cancelsTouchesInView = true
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: changed(pan.translation(in: pan.view).x)
        case .ended: ended(pan.velocity(in: pan.view).x)
        case .cancelled, .failed: cancelled()
        default: break
        }
    }
}
