import SwiftUI

/// One action revealed by swiping a row: a tinted square with an icon and a short label.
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
    /// working in any stack, not only in a List). A full swipe runs the first action on that side.
    func tkSwipe(leading: [TKSwipeAction] = [], trailing: [TKSwipeAction] = [], radius: CGFloat = 0) -> some View {
        modifier(TKSwipeModifier(leading: leading, trailing: trailing, radius: radius))
    }
}

private struct TKSwipeModifier: ViewModifier {
    let leading: [TKSwipeAction]
    let trailing: [TKSwipeAction]
    let radius: CGFloat
    @State private var offset: CGFloat = 0
    @State private var settled: CGFloat = 0
    @State private var horizontal: Bool?
    @State private var armed = false
    @State private var width: CGFloat = 0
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
            .simultaneousGesture(drag)
            .accessibilityActions {
                ForEach(leading + trailing) { a in Button(a.title, action: a.run) }
            }
    }

    @ViewBuilder
    private func side(_ actions: [TKSwipeAction], leading: Bool) -> some View {
        let shown = leading ? max(0, offset) : max(0, -offset)
        if !actions.isEmpty && shown > 0 {
            HStack(spacing: 0) {
                ForEach(leading ? actions : actions.reversed()) { a in
                    Button {
                        close()
                        a.run()
                    } label: {
                        VStack(spacing: 4) {
                            TKIcon(a.icon, size: 18, weight: 1.75)
                            Text(a.title).font(TK.Font.labelSm).lineLimit(1)
                        }
                        .foregroundStyle(a.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(a.fill)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(width: armed ? shown : min(shown, slot * CGFloat(actions.count)))
            .frame(maxWidth: shown, alignment: leading ? .leading : .trailing)
        }
    }

    private var drag: some Gesture {
        // Only a clearly sideways drag opens the row; anything steeper is left to the scroll view.
        DragGesture(minimumDistance: 18)
            .onChanged { v in
                if horizontal == nil { horizontal = abs(v.translation.width) > abs(v.translation.height) * 2 }
                guard horizontal == true else { return }
                var x = settled + v.translation.width
                if leading.isEmpty { x = min(x, 0) }
                if trailing.isEmpty { x = max(x, 0) }
                // Past the actions it drags with resistance.
                let limit = slot * CGFloat(x > 0 ? leading.count : trailing.count)
                if abs(x) > limit { x = (x > 0 ? 1 : -1) * (limit + (abs(x) - limit) * 0.55) }
                offset = x
                let full = width > 0 && abs(x) > width * 0.55
                if full != armed {
                    armed = full
                    Haptics.select()
                }
            }
            .onEnded { v in
                defer { horizontal = nil }
                guard horizontal == true else { return }
                if armed {
                    let action = offset > 0 ? leading.first : trailing.first
                    armed = false
                    close()
                    action?.run()
                    return
                }
                let x = offset + (v.predictedEndTranslation.width - v.translation.width) * 0.25
                let open: CGFloat
                if x > slot * 0.5, !leading.isEmpty { open = slot * CGFloat(leading.count) }
                else if x < -slot * 0.5, !trailing.isEmpty { open = -slot * CGFloat(trailing.count) }
                else { open = 0 }
                settled = open
                withAnimation(reduce ? nil : TK.Motion.spring) { offset = open }
            }
    }

    private func close() {
        settled = 0
        withAnimation(reduce ? nil : TK.Motion.spring) { offset = 0 }
    }
}
