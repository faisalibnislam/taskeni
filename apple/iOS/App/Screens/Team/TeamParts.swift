import SwiftUI
import TaskeniKit

// MARK: layout

/// CSS `grid-template-columns: repeat(auto-fit, minmax(min(100%, <min>), 1fr))`: as many equal
/// columns as fit. `equalRows` makes every row as tall as the tallest (`grid-auto-rows: 1fr`).
struct TeamGrid: Layout {
    var minimum: CGFloat
    var spacing: CGFloat = 16
    var lineSpacing: CGFloat?
    var equalRows = false
    /// `auto-fill`: keep the empty columns instead of stretching the items over them.
    var fill = false
    /// `align-items: start` (items keep their own height) instead of stretching to the row.
    var stretch = true

    struct Cache { var width: CGFloat = -1; var columns = 1; var rows: [CGFloat] = [] }
    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    private func measure(_ width: CGFloat, _ subviews: Subviews, _ cache: inout Cache) {
        if cache.width == width { return }
        let fit = max(1, Int((width + spacing) / (min(minimum, width) + spacing)))
        let n = fill ? fit : max(1, min(fit, subviews.count))
        let w = (width - spacing * CGFloat(n - 1)) / CGFloat(n)
        var rows: [CGFloat] = []
        for start in stride(from: 0, to: subviews.count, by: n) {
            rows.append(subviews[start..<min(start + n, subviews.count)].map { $0.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0)
        }
        if equalRows, let tallest = rows.max() { rows = rows.map { _ in tallest } }
        cache = Cache(width: width, columns: n, rows: rows)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: minimum, height: 0)).width
        measure(width, subviews, &cache)
        return CGSize(width: width, height: cache.rows.reduce(0, +) + (lineSpacing ?? spacing) * CGFloat(max(0, cache.rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        measure(bounds.width, subviews, &cache)
        let n = cache.columns, w = (bounds.width - spacing * CGFloat(n - 1)) / CGFloat(n)
        var y = bounds.minY
        for (r, h) in cache.rows.enumerated() {
            for c in 0..<n where r * n + c < subviews.count {
                subviews[r * n + c].place(at: CGPoint(x: bounds.minX + CGFloat(c) * (w + spacing), y: y), proposal: ProposedViewSize(width: w, height: stretch ? h : nil))
            }
            y += h + (lineSpacing ?? spacing)
        }
    }
}

/// CSS `display: flex; flex-wrap: wrap` with a flex basis per item (`.flex(basis:grow:)`): items
/// wrap by their basis, then share each line's spare width by `grow`.
struct TeamFlex: Layout {
    var spacing: CGFloat = 12
    var lineSpacing: CGFloat?
    var alignment: VerticalAlignment = .center
    /// Stretches every item to its line's height.
    var stretch = false

    struct Item: LayoutValueKey, Sendable {
        var basis: CGFloat?, grow: CGFloat = 0, maxWidth: CGFloat?, trailing = false
        static let defaultValue = Item()
    }

    private struct Line { var items: [(index: Int, width: CGFloat)] = []; var height: CGFloat = 0 }

    private func lines(_ subviews: Subviews, _ width: CGFloat) -> [Line] {
        var groups: [[(Int, CGFloat, Item)]] = [[]], used: CGFloat = 0
        for (i, v) in subviews.enumerated() {
            let it = v[Item.self]
            let w = min(width, it.basis ?? v.sizeThatFits(.unspecified).width)
            if !groups[groups.count - 1].isEmpty, used + spacing + w > width + 0.5 { groups.append([]); used = 0 }
            used += (groups[groups.count - 1].isEmpty ? 0 : spacing) + w
            groups[groups.count - 1].append((i, w, it))
        }
        return groups.filter { !$0.isEmpty }.map { g in
            let spare = width.isFinite ? max(0, width - g.reduce(0) { $0 + $1.1 } - spacing * CGFloat(g.count - 1)) : 0
            let total = g.reduce(0) { $0 + $1.2.grow }
            var line = Line()
            for (i, w, it) in g {
                let final = min(it.maxWidth ?? .infinity, w + (total > 0 ? spare * it.grow / max(1, total) : 0))
                line.items.append((i, final))
                line.height = max(line.height, subviews[i].sizeThatFits(ProposedViewSize(width: final, height: nil)).height)
            }
            return line
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let ls = lines(subviews, width)
        let natural = ls.map { $0.items.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, $0.items.count - 1)) }.max() ?? 0
        return CGSize(width: width.isFinite ? width : natural, height: ls.reduce(0) { $0 + $1.height } + (lineSpacing ?? spacing) * CGFloat(max(0, ls.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, bounds.width) {
            let used = line.items.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, line.items.count - 1))
            var x = bounds.minX
            for (i, w) in line.items {
                if subviews[i][Item.self].trailing { x += max(0, bounds.width - used) }
                let size = subviews[i].sizeThatFits(ProposedViewSize(width: w, height: nil))
                let dy: CGFloat = stretch || alignment == .top ? 0 : alignment == .bottom ? line.height - size.height : (line.height - size.height) / 2
                subviews[i].place(at: CGPoint(x: x, y: y + dy), proposal: ProposedViewSize(width: w, height: stretch ? line.height : size.height))
                x += w + spacing
            }
            y += line.height + (lineSpacing ?? spacing)
        }
    }
}

extension View {
    /// `flex: <grow> 1 <basis>` inside a `TeamFlex`.
    func flex(basis: CGFloat? = nil, grow: CGFloat = 0, maxWidth: CGFloat? = nil, trailing: Bool = false) -> some View {
        layoutValue(key: TeamFlex.Item.self, value: TeamFlex.Item(basis: basis, grow: grow, maxWidth: maxWidth, trailing: trailing))
    }

    /// The Team cards' frame: 20 padding, radius 8, a hairline and shadow-xs (teamStyle.js `card`).
    func teamCard(_ padding: CGFloat = 20) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .topLeading).tkCard(shadow: .xs)
    }

    /// A row on a card (`--tk-row`).
    func teamRow(_ radius: CGFloat = 7) -> some View { background(TK.row, in: .rect(cornerRadius: radius)) }
}

/// A row's text beside its controls; under it at the accessibility text sizes, so titles stay readable.
struct TeamControlRow<Label: View, Controls: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder let label: Label
    @ViewBuilder let controls: Controls
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) { label; HStack(spacing: spacing) { controls } }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: spacing) { label; controls }
        }
    }
}

/// A list that scrolls inside its card once it is taller than `maxHeight`, with the hairline the web
/// draws at an edge that cuts something off (`.tkscroll[data-cut-lines]`).
struct TeamScroll<Content: View>: View {
    let maxHeight: CGFloat
    var spacing: CGFloat = 8
    var cutTop = true, cutBottom = true
    /// How far the box reaches past its card's padding on each side.
    var bleed: CGFloat = 8
    var bottom: CGFloat = 0
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0
    @State private var cut = Edges()
    @ScaledMetric private var scale: CGFloat = 1

    private struct Edges: Equatable { var top = false, bottom = false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, bleed)
                .padding(.bottom, bottom)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(height: min(height, maxHeight * scale))
        .onScrollGeometryChange(for: Edges.self) { g in
            Edges(top: g.contentOffset.y > 0.5, bottom: g.contentOffset.y + g.containerSize.height < g.contentSize.height - 1)
        } action: { cut = $1 }
        .overlay(alignment: .top) { if cut.top && cutTop { line } }
        .overlay(alignment: .bottom) { if cut.bottom && cutBottom { line } }
        .padding(.horizontal, -bleed)
    }

    private var line: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
}

// MARK: text

/// `tkFont` with the web's exact line box: CSS puts half the leading above the first line and below
/// the last, SwiftUI only between lines, so stacked rows drift without it.
private struct TeamLine: ViewModifier {
    let type: TKType
    @ScaledMetric private var scale: CGFloat
    /// Geist's own line height, per point of size.
    private static let natural = (UIFont(name: TKType.Weight.regular.postScript, size: 100)?.lineHeight ?? 130) / 100

    init(type: TKType) { self.type = type; _scale = ScaledMetric(wrappedValue: 1, relativeTo: type.relativeTo) }

    func body(content: Content) -> some View {
        content.tkFont(type).padding(.vertical, (type.lineHeight - Self.natural) * type.size / 2 * scale)
    }
}

extension View {
    func tkLine(_ type: TKType) -> some View { modifier(TeamLine(type: type)) }
}

/// A card's title (`h2`: type-section, uppercase).
struct TeamTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).textCase(.uppercase).tkLine(.section).foregroundStyle(TK.textPrimary)
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

/// `type-meta` in the quietest ink.
struct TeamMeta: View {
    let text: String
    var color: Color = TK.textTertiary
    init(_ text: String, color: Color = TK.textTertiary) { self.text = text; self.color = color }
    var body: some View { Text(text).tkLine(.meta).foregroundStyle(color) }
}

/// `Empty`: a quiet sentence where a list would be.
struct TeamEmpty: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).tkLine(.bodySm).foregroundStyle(TK.textTertiary).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}

struct TeamLoading: View {
    var text: String?
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small).tint(TK.textTertiary)
            if let text { Text(text).tkLine(.bodySm).foregroundStyle(TK.textTertiary) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(text ?? "Loading…"))
    }
}

/// `CardHead`: title, optional ⓘ and note, and a control beside them (or, `wide`, on its own row).
struct TeamCardHead<Control: View>: View {
    let title: String
    var note: String?
    var info: String?
    var wide = false
    @ViewBuilder let control: Control

    init(_ title: String, note: String? = nil, info: String? = nil, wide: Bool = false, @ViewBuilder control: () -> Control) {
        self.title = title; self.note = note; self.info = info; self.wide = wide; self.control = control()
    }

    var body: some View {
        TeamFlex(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    TeamTitle(title)
                    if let info { TKInfoTip(info) }
                }
                if let note { TeamMeta(note) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .flex(basis: 200, grow: 1)
            if Control.self != EmptyView.self {
                if wide { control.flex(basis: 100_000, grow: 1) } else { control }
            }
        }
        .padding(.bottom, 16)
    }
}

extension TeamCardHead where Control == EmptyView {
    init(_ title: String, note: String? = nil, info: String? = nil) { self.init(title, note: note, info: info, control: { EmptyView() }) }
}

/// A small tinted label (a band, a board's health, "High load").
struct TeamPill: View {
    let text: String
    let ink: Color, bg: Color
    init(_ text: String, ink: Color, bg: Color) { self.text = text; self.ink = ink; self.bg = bg }
    init(_ band: TeamBand) { self.init(band.label, ink: band.ink, bg: band.bg) }
    init(_ s: TeamBoardStatus, text: String? = nil) { self.init(text ?? s.label, ink: s.ink, bg: s.bg) }

    var body: some View {
        Text(text).tkLine(.labelSm).foregroundStyle(ink).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(bg, in: .rect(cornerRadius: 4)).fixedSize()
    }
}

extension TeamBoardStatus {
    var ink: Color { switch self { case .risk: TK.textDanger; case .attention: TK.textWarning; case .good: TK.textSuccess } }
    var bg: Color { switch self { case .risk: TK.surfaceDangerSubtle; case .attention: TK.surfaceWarningSubtle; case .good: TK.surfaceSuccessSubtle } }
}

/// The data colours (skin.css --data-1 … --data-5, --sage-300, --sage-400).
enum TeamInk {
    static let data: [Color] = [Color(light: 0xE3A58C, dark: 0xDDA088), Color(light: 0xA9D0D4, dark: 0x97C3C7), Color(light: 0xB4D18E, dark: 0xA3C27E),
                                Color(light: 0xE2C680, dark: 0xD9BE78), Color(light: 0xE6B8C4, dark: 0xD9A9B6)]
    static let sage300 = Color(light: 0xB4BCB6, dark: 0x414845)
    static let sage400 = Color(light: 0x98A19B, dark: 0x5E6662)
    static let track = TK.textPrimary.opacity(0.09)
}

/// The star that pins a person or board to my watchlist.
struct TeamPinButton: View {
    let on: Bool
    let name: String
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            TKIcon("star", size: 14).foregroundStyle(on ? TK.textWarning : TK.textTertiary).frame(width: 28, height: 28).contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityLabel(Text(on ? "Remove \(name) from your watchlist" : "Add \(name) to your watchlist"))
    }
}

extension TKAvatar {
    init(_ p: TeamPerson, size: Size = .md, square: Bool = false) { self.init(name: p.name, src: p.avatar, color: p.color, size: size, square: square) }
}

/// The period switch: 30 days, 90 days, 6 months, 1 year.
struct TeamPeriodSwitch: View {
    @Bindable var ui: TeamUI
    var body: some View {
        TKSegmented(options: TeamPeriod.all.map { ($0.days, $0.label, nil) }, selection: $ui.days, size: .sm)
            .accessibilityElement(children: .contain).accessibilityLabel(Text("Period"))
    }
}

// MARK: choosing from a list

/// `DS.Select` where the system menu can't do what the web's does: a board's colour tile, a check
/// mark, and a search field for more than 12 choices (or when asked).
struct TeamSelect: View {
    struct Option: Identifiable { let id: String; let label: String; var board: Doc? }

    let options: [Option]
    let value: String?
    var placeholder = "Select"
    /// For VoiceOver: what this filter is about.
    var label: String?
    var searchPlaceholder = "Search"
    var searchable = false
    var size: Size = .sm
    let pick: (String) -> Void
    @State private var open = false
    @State private var query = ""

    enum Size { case sm, md }

    var body: some View {
        let chosen = options.first { $0.id == value }
        Button { open = true } label: {
            HStack(spacing: 8) {
                if let b = chosen?.board { TKBoardIcon(board: b, size: .xs) }
                Text(chosen?.label ?? placeholder).tkLine(.bodySm).foregroundStyle(chosen == nil ? TK.textPlaceholder : TK.textPrimary).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TKIcon("chevron-down", size: 15).foregroundStyle(TK.textTertiary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: size == .sm ? 32 : 36)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(open ? TK.accent : TK.borderDefault, lineWidth: 1))
            .tkShadow(.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text(label ?? placeholder))
        .accessibilityValue(Text(chosen?.label ?? ""))
        .tkPopover(isPresented: $open, width: 280, padding: 8) { panel }
        .onChange(of: open) { _, now in if !now { query = "" } }
    }

    private var panel: some View {
        let words = query.lowercased().trimmingCharacters(in: .whitespaces)
        let shown = words.isEmpty ? options : options.filter { $0.label.lowercased().contains(words) }
        return LazyVStack(alignment: .leading, spacing: 1) {
            if searchable || options.count > 12 { TKSearchField(placeholder: searchPlaceholder, text: $query).padding(4) }
            ForEach(shown) { o in
                Button { pick(o.id); open = false } label: {
                    HStack(spacing: 12) {
                        if let b = o.board { TKBoardIcon(board: b, size: .xs) }
                        Text(o.label).tkLine(.bodySm).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                        if o.id == value { TKIcon("check", size: 15, strokeWidth: 2).foregroundStyle(TK.accent) }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8).frame(minHeight: 44)
                    .background(o.id == value ? TK.surfaceSubtle : .clear, in: .rect(cornerRadius: 4))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(o.id == value ? .isSelected : [])
            }
            if shown.isEmpty { Text("No matches for “\(query.trimmingCharacters(in: .whitespaces))”").tkLine(.bodySm).foregroundStyle(TK.textTertiary).padding(.horizontal, 8).padding(.vertical, 12) }
        }
    }
}

extension View {
    /// Holding a task's row (`data-ctx="task:…"`).
    func teamTaskMenu(_ id: String, open: (() -> Void)? = nil) -> some View { modifier(TeamTaskMenu(id: id, open: open)) }
}

private struct TeamTaskMenu: ViewModifier {
    let id: String
    let open: (() -> Void)?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    func body(content: Content) -> some View {
        content.contextMenu {
            if let t = engine.state.tasks[id] {
                Button("Open", systemImage: "arrow.up.right") { if let open { open() } else { router.go(.task(id)) } }
                Button(t.bool("done") ? "Mark incomplete" : "Mark complete", systemImage: "checkmark.circle") { engine.toggleDone(id, toasts: toasts) }
                if t.strings("assigneeIds").contains(where: { $0 != engine.state.userId }) {
                    Button("Nudge", systemImage: "bell") { engine.teamNudge(id, toasts: toasts) }
                }
            }
        }
    }
}
