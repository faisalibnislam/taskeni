import SwiftUI

/// A weekly chart as the web draws it (Reports.jsx `Chart`): four gridlines, bars and an optional
/// line on one scale, week labels. Tap a week (or slide across) to read its numbers.
struct ReportChart: View {
    struct Series: Identifiable {
        enum Kind { case bar, line }
        let name: String, kind: Kind, color: Color, values: [Double?]
        var id: String { name }
    }

    let starts: [String]
    let series: [Series]
    let unit: String
    let summary: String
    @State private var width: CGFloat = 0
    @State private var picked: Int?
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    /// Where everything sits at a width (the web's `PAD` and `slot`).
    private struct Plot {
        let width: CGFloat, scale: CGFloat, weeks: Int, most: Double
        var left: CGFloat { 36 * scale }
        var bottom: CGFloat { 28 * scale }
        var right: CGFloat { 12 }
        var top: CGFloat { 12 }
        var height: CGFloat { 182 + bottom }
        var plotH: CGFloat { height - top - bottom }
        var slot: CGFloat { max(1, width - left - right) / CGFloat(max(1, weeks)) }
        func y(_ v: Double) -> CGFloat { top + plotH - CGFloat(v / most) * plotH }
        func x(_ i: Int) -> CGFloat { left + slot * (CGFloat(i) + 0.5) }
    }

    private var plot: Plot { plot(width) }
    private func plot(_ width: CGFloat) -> Plot {
        Plot(width: width, scale: scale, weeks: starts.count, most: Self.niceMax(series.flatMap(\.values).compactMap { $0 }.max() ?? 0))
    }

    /// A rounded-up axis maximum (`niceMax`).
    static func niceMax(_ v: Double) -> Double {
        if v <= 4 { return 4 }
        let step = pow(10, log10(v).rounded(.down))
        for m in [1, 2, 2.5, 5, 10] where m * step >= v { return m * step }
        return 10 * step
    }

    /// Weeks with a label: every one, second or fourth, and always the last.
    /// `room`: how many weeks one label covers when the text is large.
    static func labelled(_ n: Int, room: Int = 1) -> [Int] {
        let every = max(room, n > 13 ? 4 : n > 6 ? 2 : 1)
        return (0..<n).filter { $0 == n - 1 || ($0 % every == 0 && n - 1 - $0 >= every) }
    }

    var body: some View {
        Canvas { c, size in draw(c, plot(size.width)) }
            .frame(height: plot.height)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .contentShape(.rect)
            .onTapGesture { p in let i = week(at: p.x); picked = picked == i ? nil : i }
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { g in
                if abs(g.translation.width) > abs(g.translation.height) { picked = week(at: g.location.x) }
            })
            .overlay(alignment: .topLeading) { if let i = picked { tip(i) } }
            .sensoryFeedback(.selection, trigger: picked) { _, now in now != nil }
            .onChange(of: summary) { picked = nil }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(summary))
            .accessibilityValue(Text(picked.map(spoken) ?? ""))
            .accessibilityAdjustableAction { d in
                let i = picked ?? starts.count
                picked = max(0, min(starts.count - 1, d == .increment ? i + 1 : i - 1))
            }
    }

    private func week(at px: CGFloat) -> Int { max(0, min(starts.count - 1, Int((px - plot.left) / plot.slot))) }

    private func value(_ v: Double?) -> String { v.map { TeamMath.tenth($0) + " " + unit } ?? "–" }
    private func spoken(_ i: Int) -> String {
        "Week of \(T.fmtShort(starts[i])): " + series.map { "\($0.name) \($0.values[i] == nil ? "none" : value($0.values[i]))" }.joined(separator: ", ")
    }

    private func draw(_ c: GraphicsContext, _ p: Plot) {
        let label = { (s: String) in Text(s).font(TKType.meta.font).foregroundStyle(TK.textTertiary) }
        for f in [0, 0.25, 0.5, 0.75, 1] {
            let t = Double(TeamMath.round(p.most * f * 10)) / 10, py = p.y(t)
            c.stroke(Path { $0.move(to: CGPoint(x: p.left, y: py)); $0.addLine(to: CGPoint(x: p.width - p.right, y: py)) }, with: .color(TK.borderSubtle), lineWidth: 1)
            c.draw(label(TeamMath.tenth(t)), at: CGPoint(x: p.left - 8, y: py), anchor: .trailing)
        }
        if let i = picked { c.fill(Path(CGRect(x: p.left + p.slot * CGFloat(i), y: p.top, width: p.slot, height: p.plotH)), with: .color(TK.textPrimary.opacity(0.06))) }
        for i in Self.labelled(starts.count, room: Int((40 * scale / p.slot).rounded(.up))) {
            c.draw(label(T.fmtShort(starts[i])), at: CGPoint(x: min(p.x(i), p.width + 4 - 20 * scale), y: p.height - 8 * scale), anchor: UnitPoint(x: 0.5, y: 0.78))
        }
        let bars = series.filter { $0.kind == .bar }
        let barW = min(28, p.slot * 0.62 / CGFloat(max(1, bars.count)))
        for (si, s) in bars.enumerated() {
            for (i, v) in s.values.enumerated() {
                guard let v else { continue }
                let h = max(v > 0 ? 2 : 0, p.top + p.plotH - p.y(v))
                let px = p.x(i) - barW * CGFloat(bars.count) / 2 + CGFloat(si) * barW
                c.fill(Path(roundedRect: CGRect(x: px + 1, y: p.top + p.plotH - h, width: max(2, barW - 2), height: h), cornerRadius: min(3, h / 2)), with: .color(s.color))
            }
        }
        for s in series where s.kind == .line {
            let points = s.values.enumerated().compactMap { i, v in v.map { CGPoint(x: p.x(i), y: p.y($0)) } }
            if points.count > 1 { c.stroke(Path { $0.addLines(points) }, with: .color(s.color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)) }
            for at in points {
                let dot = Path(ellipseIn: CGRect(x: at.x - 4, y: at.y - 4, width: 8, height: 8))
                c.fill(dot, with: .color(TK.surfaceDefault))
                c.stroke(dot, with: .color(s.color), lineWidth: 2)
            }
        }
    }

    /// What the web shows when the pointer rests on a mark, for the whole week at once.
    private func tip(_ i: Int) -> some View {
        // Copies: alignment guides may run off the main thread.
        let right = plot.x(i) + plot.slot / 2 + 6, left = plot.x(i) - plot.slot / 2 - 6, top = plot.top, width = width
        return VStack(alignment: .leading, spacing: 4) {
            Text("Week of \(T.fmtShort(starts[i]))").tkLine(.labelSm).foregroundStyle(TK.textInverse.opacity(0.75))
            ForEach(series) { s in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: s.kind == .line ? 4 : 2).fill(s.color).frame(width: 8, height: 8)
                    Text("\(s.name) \(value(s.values[i]))").tkLine(TKType.meta).monospacedDigit().foregroundStyle(TK.textInverse)
                }
            }
        }
        .fixedSize()
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(TK.surfaceInverse, in: .rect(cornerRadius: 5))
        .tkShadow(.popover)
        // Beside the week, on whichever side has room.
        .alignmentGuide(.leading) { d in -(right + d.width <= width ? right : max(0, left - d.width)) }
        .alignmentGuide(.top) { _ in -top }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// `ColumnBars`: one bar per list, in board order.
struct ReportColumnBars: View {
    let columns: [ReportData.Column]
    let color: Color
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let most = max(0.1, columns.map(\.avgDays).max() ?? 0)
        VStack(spacing: 12) {
            ForEach(columns) { c in
                let text = "\(TeamMath.tenth(c.avgDays)) \(c.avgDays == 1 ? "day" : "days") · \(c.tasks) \(c.tasks == 1 ? "task" : "tasks")"
                let bar = GeometryReader { g in
                    RoundedRectangle(cornerRadius: 4).fill(TK.surfaceMuted)
                        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 4).fill(color).frame(width: g.size.width * max(0.02, c.avgDays / most)) }
                }
                .frame(height: 12).clipShape(.rect(cornerRadius: 4))
                let name = Text(c.name).tkLine(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                Group {
                    if textSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 4) { name; bar; TeamMeta(text, color: TK.textSecondary) }
                    } else {
                        HStack(spacing: 12) {
                            name.frame(width: 140, alignment: .leading)
                            bar
                            TeamMeta(text, color: TK.textSecondary).fixedSize()
                        }
                    }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(Text("\(c.name): \(text)"))
            }
        }
    }
}
