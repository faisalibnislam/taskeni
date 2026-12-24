import SwiftUI

/// What the web keeps in the controller's UI state for these screens: filters, tabs and views stay
/// as you left them when you come back to a page, until the app is closed or the workspace changes.
@MainActor
@Observable
final class WorkUI {
    static let shared = WorkUI()

    struct Home: Equatable { var tab = "all"; var view = "focus"; var index = 0 }
    struct My: Equatable { var view = "list"; var boards: [String] = []; var priority: [String] = []; var sort = "due" }
    struct Inbox: Equatable {
        var tab = "activity"; var q = ""; var unread = false; var kinds: [String] = []; var person = "all"; var board = "all"; var limit = 40
        mutating func clear() { q = ""; unread = false; kinds = []; person = "all"; board = "all"; limit = 40 }
    }

    var home = Home()
    var my = My()
    var inbox = Inbox()
    var activity = ActivityFilter()
    /// A question Search hands to Keni AI ("Ask Keni AI about …"); its chat can take it when it opens.
    var keniQuestion: String?
    /// Where in the task to land (`openTask(t, focus)` on the web): "c-<comment>", "a-<activity>",
    /// "tf-assignees", "tf-due" or "comment" (the comment box). The task screen can take it.
    @ObservationIgnored private var focus: (task: String, spot: String)?
    @ObservationIgnored private var owner = ""

    /// Starts afresh for another person or workspace.
    func bind(_ s: AppState) {
        let now = s.userId + "|" + (s.currentWorkspaceId ?? "")
        guard now != owner else { return }
        if !owner.isEmpty { home = Home(); my = My(); inbox = Inbox(); activity = ActivityFilter() }
        owner = now
    }

    func setFocus(_ task: String, _ spot: String?) { focus = spot.map { (task, $0) } }

    /// The spot to land on in this task, once.
    func takeFocus(_ task: String) -> String? {
        guard let f = focus, f.task == task else { return nil }
        focus = nil
        return f.spot
    }
}

/// Text on the web's metrics. The size stays exact at every text size (`Font.custom(relativeTo:)`
/// rounds 10.5 to 11), and each line is as tall as the CSS line-height with the glyphs centred in it,
/// where Geist's own line (1.3) is taller than most of the web's.
private struct WorkType: ViewModifier {
    let type: TKType
    let plain: Bool
    @ScaledMetric private var hundred: CGFloat

    init(_ type: TKType, plain: Bool = false) {
        self.type = type
        self.plain = plain
        _hundred = ScaledMetric(wrappedValue: 100, relativeTo: type.relativeTo)
    }

    func body(content: Content) -> some View {
        let size = type.size * hundred / 100
        let text = content.font(.custom(type.weight.postScript, fixedSize: size)).tracking(type.tracking * size)
        if plain { text } else { text.lineHeight(.multiple(factor: type.lineHeight)).offset(y: size * (type.lineHeight - 1.3) / 2) }
    }
}

extension View {
    func workFont(_ type: TKType, line: CGFloat? = nil) -> some View {
        var t = type
        if let line { t.lineHeight = line }
        return modifier(WorkType(t))
    }

    /// The same exact size on Geist's own line, for a control's icon and text centred together.
    func workControl(_ type: TKType) -> some View { modifier(WorkType(type, plain: true)) }
}

/// CSS `display: flex; flex-wrap: wrap`: items keep their ideal width, or start at `flex(basis:)`
/// and share the line's spare width by `grow`.
struct FlexWrap: Layout {
    enum Align { case top, center, bottom, stretch }
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat?
    var align: Align = .center

    fileprivate struct Flex: LayoutValueKey { static let defaultValue: (grow: CGFloat, basis: CGFloat?) = (0, nil) }
    private struct Item { let index: Int; var width: CGFloat; let grow: CGFloat; var height: CGFloat = 0 }

    private func lines(_ views: Subviews, _ width: CGFloat) -> [[Item]] {
        var out: [[Item]] = [], cur: [Item] = [], used: CGFloat = 0
        for (i, v) in views.enumerated() {
            let f = v[Flex.self]
            let w = min(width, f.basis ?? v.sizeThatFits(.unspecified).width)
            if !cur.isEmpty, used + spacing + w > width + 0.5 { out.append(cur); cur = []; used = 0 }
            used += (cur.isEmpty ? 0 : spacing) + w
            cur.append(Item(index: i, width: w, grow: f.grow))
        }
        if !cur.isEmpty { out.append(cur) }
        for l in out.indices {
            let grow = out[l].reduce(0) { $0 + $1.grow }
            if grow > 0, width.isFinite {
                let spare = width - out[l].reduce(0) { $0 + $1.width } - spacing * CGFloat(out[l].count - 1)
                for i in out[l].indices { out[l][i].width += max(0, spare) * out[l][i].grow / grow }
            }
            for i in out[l].indices { out[l][i].height = views[out[l][i].index].sizeThatFits(ProposedViewSize(width: out[l][i].width, height: nil)).height }
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let ls = lines(subviews, width)
        let h = ls.reduce(0) { $0 + ($1.map(\.height).max() ?? 0) } + CGFloat(max(0, ls.count - 1)) * (lineSpacing ?? spacing)
        let used = ls.map { l in l.reduce(0) { $0 + $1.width } + spacing * CGFloat(l.count - 1) }.max() ?? 0
        return CGSize(width: width.isFinite ? width : used, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, bounds.width) {
            let h = line.map(\.height).max() ?? 0
            var x = bounds.minX
            for it in line {
                let dy: CGFloat = switch align { case .top, .stretch: 0; case .center: (h - it.height) / 2; case .bottom: h - it.height }
                subviews[it.index].place(at: CGPoint(x: x, y: y + dy), proposal: ProposedViewSize(width: it.width, height: align == .stretch ? h : it.height))
                x += it.width + spacing
            }
            y += h + (lineSpacing ?? spacing)
        }
    }
}

extension View {
    /// CSS `flex: <grow> 1 <basis>` inside a `FlexWrap`.
    func flex(_ grow: CGFloat = 1, basis: CGFloat? = nil) -> some View { layoutValue(key: FlexWrap.Flex.self, value: (grow, basis)) }
}

/// CSS `<div style="flex: 1">` between two groups of a wrapping row.
struct FlexSpace: View { var body: some View { Color.clear.frame(height: 0).flex(1, basis: 0).accessibilityHidden(true) } }

/// A scrolling area as tall as its content, up to `maxHeight`, with the web's light line at an edge
/// where content is cut off (features/cutLines.js). It reaches 8 pt past the card's padding.
struct CutScroll<Content: View>: View {
    var maxHeight: CGFloat = 330
    var spacing: CGFloat = 8
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0
    @State private var cut: [Bool] = [false, false]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: spacing) { content }
                .padding(.horizontal, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: [Bool].self) { g in
            [g.contentOffset.y > 0.5, g.contentOffset.y + g.containerSize.height < g.contentSize.height - 1]
        } action: { _, now in cut = now }
        .frame(height: min(maxHeight, max(1, height)))
        .overlay(alignment: .top) { if cut[0] { line } }
        .overlay(alignment: .bottom) { if cut[1] { line } }
        .padding(.horizontal, -8)
    }

    private var line: some View { Rectangle().fill(TK.borderDefault.opacity(0.5)).frame(height: 1) }
}

/// A full-width segmented control that scrolls sideways when large text doesn't fit.
struct WorkSegmented<Value: Hashable>: View {
    let options: [(value: Value, label: String, icon: String?)]
    @Binding var selection: Value

    var body: some View {
        ViewThatFits(in: .horizontal) {
            TKSegmented(options: options, selection: $selection, size: .sm, fullWidth: true)
            ScrollView(.horizontal) { TKSegmented(options: options, selection: $selection, size: .sm) }.scrollIndicators(.hidden)
        }
    }
}

extension View {
    /// Home's top cards are 460 tall whatever they show; with large text they grow instead of cutting off.
    func homeCardHeight(_ size: DynamicTypeSize) -> some View {
        frame(minHeight: 460, maxHeight: size > .xLarge ? nil : 460, alignment: .top)
    }
}

extension View {
    /// A card's title as VoiceOver's button for the whole card.
    func opensForVoiceOver(_ open: @escaping () -> Void) -> some View { accessibilityAddTraits(.isButton).accessibilityAction(.default, open) }
}

/// `DS.Spinner`: an open ring, turning (a system spinner with Reduce Motion).
struct WorkSpinner: View {
    var size: CGFloat = 16
    @State private var turning = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        if still { ProgressView().controlSize(.small) } else {
            Circle().trim(from: 0, to: 0.75).stroke(TK.textTertiary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .padding(1).frame(width: size, height: size)
                .rotationEffect(.degrees(turning ? 360 : 0))
                .onAppear { withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { turning = true } }
                .accessibilityLabel(Text("Loading"))
        }
    }
}

/// The dashed box around a page's empty state.
struct DashedEmpty: View {
    var icon = "inbox"
    let title: String
    let text: String

    var body: some View {
        TKEmptyState(icon: icon, title: title, description: text, big: true)
            .padding(.vertical, 40).padding(.horizontal, 20)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
    }
}
