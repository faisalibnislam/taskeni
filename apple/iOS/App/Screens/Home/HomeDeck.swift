import SwiftUI

/// The deck of Your tasks: the front card in its due colour, two behind it, and the next two below.
/// It goes round. Next flips the front card to the back of the stack, Previous brings the last one
/// back (.tk-deck-* in hover.css); a sideways swipe does the same.
struct HomeDeck: View {
    let tasks: [Doc]
    @Binding var index: Int
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var textSize
    /// How far the front card is through a flip.
    @State private var pose = Pose.rest
    @State private var flipping = false

    private struct Pose: Equatable {
        var angle: Double = 0, tilt: Double = 0, y: CGFloat = 0, scale: CGFloat = 1, opacity: Double = 1
        static let rest = Pose()
        /// Folded over the top edge of the stack.
        static let over = Pose(angle: 90, tilt: -2, y: -24, scale: 0.92, opacity: 0)
        static let rising = Pose(y: -12, scale: 0.95, opacity: 0.4)
        static let sinking = Pose(y: 14, scale: 0.96, opacity: 0)
        static let faded = Pose(opacity: 0)
    }

    var body: some View {
        let n = tasks.count
        let idx = max(0, min(index, n - 1))
        let at = { (k: Int) in tasks[(idx + k) % n] }
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if n > 2 { sheet(at(2)).opacity(0.7).padding(.horizontal, 28) }
                if n > 1 { sheet(at(1)).padding(.horizontal, 14).padding(.top, 12) }
                front(tasks[idx], pos: "\(idx + 1) OF \(n)", n: n)
                    .frame(minHeight: 204, maxHeight: textSize > .xLarge ? nil : 204)
                    .rotation3DEffect(.degrees(pose.angle), axis: (1, 0, 0), anchor: .bottom, perspective: 0.35)
                    .rotationEffect(.degrees(pose.tilt))
                    .scaleEffect(pose.scale).offset(y: pose.y).opacity(pose.opacity)
                    .padding(.top, 24)
                    .simultaneousGesture(swipe)
                    .workTaskMenu(tasks[idx].id)
            }
            .frame(minHeight: 228, maxHeight: textSize > .xLarge ? nil : 228, alignment: .top)
            .padding(.top, 8).padding(.bottom, 20)
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                ForEach(0..<min(2, n - 1), id: \.self) { k in next(at(k + 1)) { index = (idx + 1 + k) % n } }
            }
            .padding(.top, 4)
        }
        .padding(.bottom, 16)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { g in
            guard abs(g.translation.width) > 48, abs(g.translation.width) > abs(g.translation.height) * 1.5 else { return }
            flip(g.translation.width < 0 ? 1 : -1)
        }
    }

    private func flip(_ dir: Int) {
        let n = tasks.count
        guard !flipping, n > 1 else { return }
        flipping = true
        let out: Pose = still ? .faded : dir > 0 ? .over : .sinking, back: Pose = still ? .faded : dir > 0 ? .rising : .over
        withAnimation(still ? .linear(duration: 0.12) : dir > 0 ? .timingCurve(0.4, 0, 0.6, 1, duration: 0.38) : .easeOut(duration: 0.38)) { pose = out } completion: {
            index = ((max(0, min(index, n - 1)) + dir) % n + n) % n
            pose = back
            withAnimation(still ? .linear(duration: 0.12) : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.32)) { pose = .rest } completion: { flipping = false }
        }
    }

    private func sheet(_ t: Doc) -> some View { RoundedRectangle(cornerRadius: 8).fill(DueLook.of(t).fill).frame(height: 200) }

    private func next(_ t: Doc, _ jump: @escaping () -> Void) -> some View {
        Button(action: jump) {
            HStack(spacing: 12) {
                Circle().fill(DueLook.of(t).ink).frame(width: 8, height: 8)
                Text(t.string("title")).workFont(TKType(size: 13, weight: .regular, lineHeight: 1.2, relativeTo: .subheadline)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text((t.str("dueDate").map { T.fmtShort($0) } ?? "No date").uppercased()).workFont(.chip).foregroundStyle(TK.textSecondary)
            }
            .foregroundStyle(TK.textPrimary)
            .padding(.vertical, 8).padding(.horizontal, 12)
            .background(TK.row, in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .workTaskMenu(t.id)
        .accessibilityHint(Text("Brings it to the front"))
    }

    private func front(_ t: Doc, pos: String, n: Int) -> some View {
        let s = engine.state
        let look = DueLook.of(t)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(look.chip.uppercased()).workFont(.chip)
                    .padding(.vertical, 4).padding(.horizontal, 8)
                    .background(.white.opacity(0.55), in: .rect(cornerRadius: 4))
                Spacer(minLength: 0)
                Text(pos).workFont(.chip).padding(.trailing, 4)
                step("chevron-left", "Previous task") { flip(-1) }.disabled(n < 2).opacity(n < 2 ? 0.4 : 1)
                step("chevron-right", "Next task") { flip(1) }.disabled(n < 2).opacity(n < 2 ? 0.4 : 1)
            }
            Spacer(minLength: 4)
            Button { router.openTask(t.id, engine) } label: {
                BalancedLines { title(t).lineLimit(2); title(t).hidden() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Text(WorkText.join([WorkText.parentLabel(s, t) ?? s.boards[t.string("boardId")]?.string("name"), t.str("dueDate").map { "due " + T.fmtShort($0) }]))
                .workFont(TKType(size: 13, weight: .regular, lineHeight: 1.2, relativeTo: .footnote)).foregroundStyle(Color(hex: 0x3A392D))
                .lineLimit(1).padding(.top, 8)
            HStack(spacing: 8) {
                Button { engine.toggleDone(t.id, toasts: toasts) } label: {
                    HStack(spacing: 8) { TKIcon("check", size: 14); Text("MARK DONE") }
                        .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 36)
                        .background(DueLook.deckInk, in: .rect(cornerRadius: 6))
                }
                .accessibilityLabel(Text("Mark done"))
                Button { router.openTask(t.id, engine) } label: {
                    Text("OPEN").padding(.horizontal, 16).frame(minHeight: 36).background(.white.opacity(0.55), in: .rect(cornerRadius: 6))
                }
                .accessibilityLabel(Text("Open"))
            }
            .workControl(TKType(size: 12, weight: .medium, lineHeight: 1.2, relativeTo: .footnote))
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
        .foregroundStyle(DueLook.deckInk)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { RoundedRectangle(cornerRadius: 8).fill(look.fill).shadow(color: Color(hex: 0x1B1A14, opacity: 0.1), radius: 12, y: 10) }
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 8))
    }

    /// The title breaks after a hyphen too, as in a browser.
    private func title(_ t: Doc) -> some View {
        Text(t.string("title").replacingOccurrences(of: "-", with: "-\u{200B}")).workFont(TKType(size: 28, weight: .light, lineHeight: 1.05, tracking: -0.04, relativeTo: .title))
            .multilineTextAlignment(.leading).accessibilityLabel(Text(t.string("title")))
    }

    private func step(_ icon: String, _ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            TKIcon(icon, size: 15).frame(width: 28, height: 28).background(.white.opacity(0.55), in: .rect(cornerRadius: 6))
        }
        .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text(label))
    }
}

/// CSS `text-wrap: balance`: the narrowest width that keeps the text on as many lines. Takes the text
/// with its line limit, then the same text without one (hidden, to measure).
struct BalancedLines: Layout {
    private func fit(_ views: Subviews, _ width: CGFloat) -> CGSize {
        guard let shown = views.first, let whole = views.last else { return .zero }
        let height = { (w: CGFloat) in whole.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }
        let full = shown.sizeThatFits(ProposedViewSize(width: width, height: nil))
        // One line, or more than the limit: nothing to balance.
        if whole.sizeThatFits(.unspecified).width <= width || height(width) > full.height + 0.5 { return full }
        var lo = width / 2, hi = width
        for _ in 0..<8 { let mid = (lo + hi) / 2; if height(mid) <= full.height + 0.5 { hi = mid } else { lo = mid } }
        return CGSize(width: min(width, hi.rounded(.up)), height: full.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let w = proposal.width, w.isFinite else { return subviews.first?.sizeThatFits(proposal) ?? .zero }
        return fit(subviews, w)
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for v in subviews { v.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: b.height)) }
    }
}

/// Your tasks' list view: one ticket per task, scrolling inside the card.
struct HomeTickets: View {
    let tasks: [Doc]
    @State private var cut = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) { ForEach(tasks, id: \.id) { HomeTicket(task: $0) } }.padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .fixedSize(horizontal: false, vertical: textSize > .xLarge)
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 0.5 } action: { _, now in cut = now }
        .padding(.horizontal, -20)
        .overlay(alignment: .top) { if cut { Rectangle().fill(TK.borderDefault.opacity(0.5)).frame(height: 1).padding(.horizontal, -20) } }
    }
}

/// A ticket: the date stub in the due colour, the title, Mark done, who has it.
private struct HomeTicket: View {
    let task: Doc
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state
        let look = DueLook.of(task)
        let date = task.str("dueDate").map { T.fmtShort($0).split(separator: " ").map(String.init) }
        let who = task.strings("assigneeIds").first.flatMap { s.users[$0] }
        HStack(spacing: 0) {
            VStack(spacing: 3) {
                if let day = date?.last { Text(day).workFont(TKType(size: 24, weight: .light, lineHeight: 1, tracking: -0.04, relativeTo: .title2)) }
                Text((date?.first ?? "No date").uppercased()).workFont(TKType(size: 9.5, weight: .medium, lineHeight: 1, relativeTo: .caption2))
            }
            .foregroundStyle(DueLook.deckInk)
            .padding(.vertical, 8)
            .frame(width: 58).frame(maxHeight: .infinity)
            .background(look.fill)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.string("title")).workFont(TKType(size: 13.5, weight: .medium, lineHeight: 1.2, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary)
                    .opensForVoiceOver { router.openTask(task.id, engine) }
                Text(WorkText.join([WorkText.parentLabel(s, task) ?? s.boards[task.string("boardId")]?.string("name"), look.chip]).uppercased())
                    .workFont(.chip).foregroundStyle(TK.textSecondary)
            }
            .lineLimit(1)
            .padding(.vertical, 8).padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Path { p in p.move(to: CGPoint(x: 0.5, y: 0)); p.addLine(to: CGPoint(x: 0.5, y: 400)) }
                    .stroke(TK.textPrimary.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(width: 1).clipped()
            }
            HStack(spacing: 8) {
                Button { engine.toggleDone(task.id, toasts: toasts) } label: {
                    TKIcon("check", size: 13).foregroundStyle(TK.textPrimary).frame(width: 26, height: 26)
                        .background(TK.surfaceDefault, in: .rect(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.textPrimary.opacity(0.2), lineWidth: 1))
                }
                .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Mark done"))
                if let who {
                    TKAvatar(name: who.string("name"), src: who.str("avatar"), color: who.str("color"), size: .sm).scaleEffect(26 / 24).frame(width: 26, height: 26)
                } else {
                    Text("—").workFont(TKType(size: 10, weight: .medium, lineHeight: 1.2, relativeTo: .caption2)).foregroundStyle(TK.textPrimary)
                        .frame(width: 26, height: 26).background(TK.surfaceMuted, in: .circle).accessibilityLabel(Text("No one assigned"))
                }
            }
            .padding(.trailing, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(TK.row)
        .clipShape(.rect(cornerRadius: 7))
        .contentShape(.rect)
        .onTapGesture { router.openTask(task.id, engine) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open")) { router.openTask(task.id, engine) }
        .workTaskMenu(task.id)
    }
}
