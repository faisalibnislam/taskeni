import SwiftUI
import TaskeniKit

/// A lifted card or list, and where it would land (controller.jsx `drag`).
struct BoardDrag: Equatable {
    var id: String
    /// A task; otherwise a list.
    var isTask: Bool
    var size: CGSize
    /// From the finger to the lifted view's top left.
    var grab: CGSize
    var list: String?
    var lane: String?
    var index: Int?
    var date: String?
    /// Let go, flying into its gap.
    var settling = false
}

/// Where draggable things and drop targets are on screen, in window coordinates. Views keep it up to
/// date as they move; nothing on screen reads it, so it never causes a redraw.
@MainActor
final class BoardDrops {
    struct Item { var id: String; var isTask: Bool; var list: String?; var lane: String?; var frame: CGRect }
    enum Zone: Hashable { case list(String, lane: String?), day(String) }

    var items: [String: Item] = [:]
    var zones: [Zone: CGRect] = [:]
    /// The cards of each list (and lane) in order, whether or not they're on screen.
    var order: [Zone: [String]] = [:]
    /// The gap the lifted card would fill.
    var slot: CGRect?

    func note(_ zone: Zone, _ ids: [String]) { order[zone] = ids }

    func item(at p: CGPoint) -> Item? {
        items.values.filter { $0.frame.contains(p) }.first { i in
            // A card scrolled out of its list isn't under the finger.
            guard i.isTask, let l = i.list, let z = zones[.list(l, lane: i.lane)] else { return true }
            return z.contains(p)
        }
    }

    /// What's under the finger: a day, or a list (and lane) with the spot among its cards.
    func target(at p: CGPoint, dragging d: BoardDrag) -> BoardDrag {
        var d = d
        if d.isTask, let day = zones.first(where: { if case .day = $0.key { $0.value.contains(p) } else { false } }), case .day(let iso) = day.key {
            d.date = iso
            return d
        }
        d.date = nil
        guard let hit = zones.first(where: { if case .list = $0.key { $0.value.contains(p) } else { false } }), case .list(let list, let lane) = hit.key else { return d }
        d.list = list
        guard d.isTask else { return d }
        d.lane = lane
        let ids = (order[hit.key] ?? []).filter { $0 != d.id }
        let frames = Dictionary(items.values.filter { $0.isTask && $0.list == list && $0.lane == lane }.map { ($0.id, $0.frame) }, uniquingKeysWith: { a, _ in a })
        d.index = Self.index(ids: ids, midY: { frames[$0]?.midY }, y: p.y)
        return d
    }

    /// The spot in a list for a finger at `y`: before the first card whose middle is below it. Cards
    /// that aren't on screen have no middle and are skipped.
    static func index(ids: [String], midY: (String) -> CGFloat?, y: CGFloat) -> Int {
        var last = -1
        for (i, id) in ids.enumerated() {
            guard let m = midY(id) else { continue }
            if y < m { return i }
            last = i
        }
        return last < 0 ? ids.count : last + 1
    }
}

extension View {
    /// Marks something that can be lifted by holding it.
    func boardDraggable(_ key: String, _ drops: BoardDrops, id: String, isTask: Bool = true, list: String? = nil, lane: String? = nil) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            drops.items[key] = .init(id: id, isTask: isTask, list: list, lane: lane, frame: $0)
        }
        .onDisappear { drops.items[key] = nil }
    }

    /// Marks a place cards can be dropped.
    func boardZone(_ zone: BoardDrops.Zone, _ drops: BoardDrops) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { drops.zones[zone] = $0 }
            .onDisappear { drops.zones[zone] = nil }
    }
}

/// Runs a drag: hold 240 ms to lift (so a flick still scrolls), move, let go. Scrolls the board at the
/// edges, and drops into the gap (controller.jsx pressStart … dragEnd).
@MainActor
final class BoardDragController {
    let model: BoardModel
    /// Set by the screen: what letting go does, and a slow tap.
    var drop: (BoardDrag) -> Void = { _ in }
    var open: (String) -> Void = { _ in }
    private var finger = CGPoint.zero, start = CGPoint.zero
    private var startedAt = Date(), movedAt = Date(), moved = false
    private var link: CADisplayLink?
    private weak var root: UIView?

    init(model: BoardModel) { self.model = model }

    func began(at p: CGPoint, in view: UIView?) {
        guard model.drag == nil, let i = model.drops.item(at: p) else { return }
        finger = p; start = p; startedAt = Date(); movedAt = Date(); moved = false
        root = view?.window
        model.dragPoint = i.frame.origin
        withAnimation(TKMotion.fast) {
            model.drag = BoardDrag(id: i.id, isTask: i.isTask, size: i.frame.size, grab: CGSize(width: p.x - i.frame.minX, height: p.y - i.frame.minY),
                                   list: i.list, lane: i.lane, index: i.isTask ? index(of: i) : nil)
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        link = CADisplayLink(target: self, selector: #selector(frame))
        link?.add(to: .main, forMode: .common)
    }

    private func index(of i: BoardDrops.Item) -> Int? {
        i.list.flatMap { model.drops.order[.list($0, lane: i.lane)]?.firstIndex(of: i.id) }
    }

    func moved(to p: CGPoint) {
        guard model.drag != nil else { return }
        finger = p
        movedAt = Date()
        if hypot(p.x - start.x, p.y - start.y) > 10 { moved = true }
        update()
    }

    private func update() {
        guard let d = model.drag, !d.settling else { return }
        model.dragPoint = CGPoint(x: finger.x - d.grab.width, y: finger.y - d.grab.height)
        guard moved else { return }
        let next = model.drops.target(at: finger, dragging: d)
        if next != d {
            withAnimation(TKMotion.normal) { model.drag = next }
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    func ended() {
        stop()
        guard var d = model.drag else { return }
        // Held a moment without moving is a slow tap: it opens the task like a quick one.
        if !moved {
            model.drag = nil
            if d.isTask && Date().timeIntervalSince(startedAt) < 0.7 { open(d.id) }
            return
        }
        let still = UIAccessibility.isReduceMotionEnabled
        guard d.isTask, d.date == nil, let slot = model.drops.slot, !still else { finish(d); return }
        d.settling = true
        withAnimation(.easeOut(duration: 0.19)) { model.drag = d; model.dragPoint = slot.origin }
        Task { try? await Task.sleep(for: .milliseconds(190)); finish(d) }
    }

    private func finish(_ d: BoardDrag) {
        model.drag = nil
        drop(d)
    }

    func cancelled() { stop(); withAnimation(TKMotion.fast) { model.drag = nil } }

    private func stop() { link?.invalidate(); link = nil }

    /// Near an edge, the scroll view under the finger scrolls: sideways for the board, up and down for a list or the page.
    @objc private func frame(_ link: CADisplayLink) {
        guard let root, model.drag != nil, moved, Date().timeIntervalSince(movedAt) < 1.4 else { return }
        let step = 960 * CGFloat(link.targetTimestamp - link.timestamp), edge: CGFloat = 76
        var across: UIScrollView?, down: UIScrollView?
        func walk(_ v: UIView) {
            guard !v.isHidden, v.alpha > 0.01 else { return }
            if let s = v as? UIScrollView, s.convert(s.bounds, to: nil).contains(finger) {
                if s.contentSize.width + s.adjustedContentInset.left + s.adjustedContentInset.right > s.bounds.width + 1 { across = s }
                if s.contentSize.height + s.adjustedContentInset.top + s.adjustedContentInset.bottom > s.bounds.height + 1 { down = s }
            }
            v.subviews.forEach(walk)
        }
        walk(root)
        var scrolled = false
        func scroll(_ s: UIScrollView?, _ axis: NSLayoutConstraint.Axis) {
            guard let s else { return }
            let r = s.convert(s.bounds, to: nil), inset = s.adjustedContentInset
            if axis == .horizontal {
                // Narrower on a phone, where 76 would cover a whole day of the calendar.
                let edge = min(edge, r.width * 0.09), v = finger.x > r.maxX - edge ? step : finger.x < r.minX + edge ? -step : 0
                let x = max(-inset.left, min(s.contentOffset.x + v, s.contentSize.width + inset.right - s.bounds.width))
                if v != 0, abs(x - s.contentOffset.x) > 0.1 { s.contentOffset.x = x; scrolled = true }
            } else {
                let v = finger.y > r.maxY - edge ? step : finger.y < r.minY + edge ? -step : 0
                let y = max(-inset.top, min(s.contentOffset.y + v, s.contentSize.height + inset.bottom - s.bounds.height))
                if v != 0, abs(y - s.contentOffset.y) > 0.1 { s.contentOffset.y = y; scrolled = true }
            }
        }
        scroll(across, .horizontal)
        scroll(down, .vertical)
        if scrolled { update() }
    }
}

/// The hold-to-lift gesture for the whole board: it only takes touches that start on something
/// draggable, so everything else scrolls and taps as usual.
struct BoardDragGesture: UIGestureRecognizerRepresentable {
    let controller: BoardDragController

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var controller: BoardDragController
        init(_ c: BoardDragController) { controller = c }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            controller.model.drops.item(at: touch.location(in: nil)) != nil
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(controller) }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let g = UILongPressGestureRecognizer()
        g.minimumPressDuration = 0.24
        g.allowableMovement = 10
        g.delegate = context.coordinator
        return g
    }

    func updateUIGestureRecognizer(_ g: UILongPressGestureRecognizer, context: Context) { context.coordinator.controller = controller }

    func handleUIGestureRecognizerAction(_ g: UILongPressGestureRecognizer, context: Context) {
        let p = g.location(in: nil)
        switch g.state {
        case .began: controller.began(at: p, in: g.view)
        case .changed: controller.moved(to: p)
        case .ended: controller.ended()
        case .cancelled, .failed: controller.cancelled()
        default: break
        }
    }
}

/// The lifted card or list, tilted under the finger, and what letting go would do (LiftOn.jsx).
struct BoardLift: View {
    let model: BoardModel
    let data: BoardData

    var body: some View {
        if let d = model.drag {
            GeometryReader { geo in
                let origin = geo.frame(in: .global).origin
                Group {
                    if d.isTask, let t = data.state.tasks[d.id] {
                        BoardCardView(card: BoardCard(t, data), lifted: true)
                    } else if let l = data.state.lists[d.id] {
                        HStack(spacing: 8) {
                            Circle().fill(TK.accent).frame(width: 7, height: 7)
                            Text(l.string("name")).tkFont(.control(13)).foregroundStyle(TK.textPrimary).lineLimit(1)
                            Text("\(data.columns.first { $0.id == d.id }?.totalIn ?? 0)").tkFont(.labelSm).foregroundStyle(TK.textTertiary)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .tkCard(radius: 7, shadow: .drag, border: TK.accent)
                    }
                }
                .frame(width: d.isTask ? min(d.size.width, 296) : TKSize.boardColumn)
                .rotationEffect(.degrees(d.settling ? 0 : -2)).scaleEffect(d.settling ? 1 : 1.03)
                .offset(x: model.dragPoint.x - origin.x, y: model.dragPoint.y - origin.y)
                .accessibilityHidden(true)
                if let hint, !d.settling {
                    Text(hint).tkFont(.label).foregroundStyle(TK.textInverse).lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(TK.surfaceInverse, in: .rect(cornerRadius: 8)).tkShadow(.popover)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 22)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private var hint: String? {
        guard let d = model.drag else { return nil }
        if let iso = d.date { return "Reschedule to " + T.fmtWeekdayLong(iso) }
        guard let list = d.list.flatMap({ data.state.lists[$0] }) else { return nil }
        if d.isTask { return "Drop in " + list.string("name") + (data.board.str("completionListId") == list.id ? " to complete this task" : "") }
        guard list.id != d.id else { return nil }
        let order = data.board.strings("listOrder"), right = (order.firstIndex(of: d.id) ?? 0) < (order.firstIndex(of: list.id) ?? 0)
        return (right ? "Move after " : "Move before ") + list.string("name")
    }
}
