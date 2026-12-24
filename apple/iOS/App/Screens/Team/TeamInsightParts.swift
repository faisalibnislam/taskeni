import SwiftUI
import TaskeniKit

/// `InsightTile`: a named tile with a note (or a switch) at its right, its headline, and whatever
/// it lists. Tiles in a row share one height; `footer` sits at the bottom.
struct TeamTile<Note: View, Content: View, Footer: View>: View {
    let title: String
    var bottom: CGFloat = 12
    @ViewBuilder let note: Note
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title).tkLine(.label).foregroundStyle(TK.textSecondary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                note.fixedSize()
            }
            .frame(minHeight: 32).padding(.bottom, 8)
            content
            Spacer(minLength: 0)
            footer
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, bottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .teamRow()
        .accessibilityElement(children: .contain)
    }
}

extension TeamTile where Footer == EmptyView {
    init(title: String, @ViewBuilder note: () -> Note, @ViewBuilder content: () -> Content) {
        self.init(title: title, note: note, content: content, footer: { EmptyView() })
    }
}

/// A tile's note: a pill, neutral, good or a warning.
struct TeamTileNote: View {
    enum Tone { case neutral, success, warning }
    let text: String
    var tone: Tone = .neutral
    var icon: String?

    init(_ text: String, tone: Tone = .neutral, icon: String? = nil) { self.text = text; self.tone = tone; self.icon = icon }
    /// "2 juggling 6+" with a warning sign, or all clear with a tick.
    init(_ text: String, warns: Bool) { self.init(text, tone: warns ? .warning : .success, icon: warns ? "triangle-alert" : "circle-check") }

    var body: some View {
        let (fg, bg): (Color, Color) = switch tone {
        case .neutral: (TK.textSecondary, TK.surfaceDefault)
        case .success: (TK.textSuccess, TK.surfaceSuccessSubtle)
        case .warning: (TK.textWarning, TK.surfaceWarningSubtle)
        }
        HStack(spacing: 4) {
            if let icon { TKIcon(icon, size: 12) }
            Text(text).lineLimit(1)
        }
        .tkLine(.labelSm).foregroundStyle(fg).padding(.horizontal, 8).frame(minHeight: 24)
        .background(bg, in: .rect(cornerRadius: 8))
        .overlay { if tone == .neutral { RoundedRectangle(cornerRadius: 9).stroke(TK.borderSubtle, lineWidth: 1).padding(-0.5) } }
    }
}

/// `type-metric-sm`: 32, light, tight.
extension TKType { static let teamMetric = TKType.metricSm.with(tracking: -0.055) }

/// `Headline`: a number, then a caption that always takes two lines so tiles line up.
struct TeamHeadline: View {
    let value: String
    var ink: Color = TK.textPrimary
    let caption: String
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).tkLine(.teamMetric).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).tkLine(TKType(size: 12, weight: .regular, lineHeight: 1.35, relativeTo: .footnote)).foregroundStyle(TK.textTertiary)
                .lineLimit(2).frame(minHeight: 32.4 * scale, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// `InsightRow`: a name with a quiet line under it, and a figure or bar at the right.
struct TeamInsightRow<Leading: View, Right: View>: View {
    let title: String
    var sub: String?
    var action: (() -> Void)?
    @ViewBuilder let leading: Leading
    @ViewBuilder let right: Right

    init(_ title: String, sub: String? = nil, action: (() -> Void)? = nil, @ViewBuilder leading: () -> Leading, @ViewBuilder right: () -> Right) {
        self.title = title; self.sub = sub; self.action = action; self.leading = leading(); self.right = right()
    }

    var body: some View {
        if let action {
            Button(action: action) { label }.buttonStyle(TeamRowStyle()).padding(.horizontal, -8)
        } else {
            label.padding(.horizontal, -8)
        }
    }

    private var label: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) { leading; Text(title).tkLine(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1) }
                if let sub { TeamMeta(sub).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            right.fixedSize()
        }
        .padding(8).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension TeamInsightRow where Leading == EmptyView {
    init(_ title: String, sub: String? = nil, action: (() -> Void)? = nil, @ViewBuilder right: () -> Right) {
        self.init(title, sub: sub, action: action, leading: { EmptyView() }, right: right)
    }
}

/// The web's `tkhr` row: a faint fill while pressed.
struct TeamRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? TK.surfaceHover : .clear, in: .rect(cornerRadius: 4))
    }
}

/// A figure at the end of a row (13, medium).
struct TeamFigure: View {
    let text: String
    var ink: Color = TK.textPrimary
    init(_ text: String, ink: Color = TK.textPrimary) { self.text = text; self.ink = ink }
    var body: some View { Text(text).tkLine(.control(13)).monospacedDigit().foregroundStyle(ink) }
}

/// A thin bar filled to a share.
struct TeamBar: View {
    let share: Double
    let color: Color
    var width: CGFloat?
    var height: CGFloat = 6
    var track: Color = TeamInk.track

    var body: some View {
        GeometryReader { g in
            RoundedRectangle(cornerRadius: height / 2).fill(track)
                .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: height / 2).fill(color).frame(width: g.size.width * max(0, min(1, share))) }
        }
        .frame(width: width, height: height).clipShape(.rect(cornerRadius: height / 2)).accessibilityHidden(true)
    }
}

/// One bar split into its parts, 2 apart, on a full-width track (`share` of the width per part).
struct TeamSplitBar: View {
    let parts: [(share: Double, color: Color)]

    var body: some View {
        GeometryReader { g in
            let shown = parts.filter { $0.share > 0 }
            let total = shown.reduce(0) { $0 + $1.share }
            // Flex items shrink to make room for the gaps when the parts fill the bar.
            let room = g.size.width - 2 * CGFloat(max(0, shown.count - 1))
            let k = total * g.size.width > room ? room / total : g.size.width
            HStack(spacing: 2) {
                ForEach(shown.indices, id: \.self) { i in RoundedRectangle(cornerRadius: 2).fill(shown[i].color).frame(width: max(0, shown[i].share * k)) }
            }
        }
        .frame(height: 8).background(TK.surfacePage).clipShape(.rect(cornerRadius: 4)).accessibilityHidden(true)
    }
}

/// "All 18 stages →" at the bottom of a tile.
struct TeamAllButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View { TKButton(title, iconRight: "arrow-right", variant: .subtle, size: .sm, action: action).padding(.top, 8) }
}

/// The week labels under an eight-week chart: the first, the fifth, and Now.
struct TeamWeekLabels: View {
    let weeks: [TeamWeek]
    var body: some View {
        HStack(spacing: 8) {
            ForEach(weeks) { w in
                Text(w.id == 7 ? "Now" : w.id == 0 || w.id == 4 ? w.label : "")
                    .tkLine(TKType.meta.with(size: 10.5)).foregroundStyle(TK.textTertiary).fixedSize()
                    // Wider than its column, a label starts at the column's left edge, as on the web.
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: w.id == 7 ? .center : .leading)
            }
        }
        .padding(.top, 4).accessibilityHidden(true).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
