import SwiftUI

/// Wrapping row where a `TaskSpring()` takes the rest of its line, like `flex-wrap` with a `flex: 1`
/// spacer: what follows it sits at the right edge, or starts the next line when it doesn't fit.
struct TaskSpringRow: Layout {
    var spacing: CGFloat = 12
    var lineSpacing: CGFloat = 12

    private struct Line { var items: [(index: Int, size: CGSize)] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func lines(_ subviews: Subviews, _ width: CGFloat) -> [Line] {
        var out: [Line] = [], cur = Line()
        for (i, v) in subviews.enumerated() {
            var s = v[TaskSpringKey.self] ? CGSize.zero : v.sizeThatFits(.unspecified)
            if s.width > width { s = v.sizeThatFits(ProposedViewSize(width: width, height: nil)); s.width = min(s.width, width) }
            if !cur.items.isEmpty, cur.width + spacing + s.width > width + 0.5 { out.append(cur); cur = Line() }
            cur.width += (cur.items.isEmpty ? 0 : spacing) + s.width
            cur.height = max(cur.height, s.height)
            cur.items.append((i, s))
        }
        if !cur.items.isEmpty { out.append(cur) }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 10_000
        let ls = lines(subviews, width)
        return CGSize(width: proposal.width ?? ls.map(\.width).max() ?? 0, height: ls.reduce(0) { $0 + $1.height } + CGFloat(max(0, ls.count - 1)) * lineSpacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, bounds.width) {
            let springs = line.items.count { subviews[$0.index][TaskSpringKey.self] }
            let extra = springs > 0 ? max(0, bounds.width - line.width) / CGFloat(springs) : 0
            var x = bounds.minX
            for (i, s) in line.items {
                let w = subviews[i][TaskSpringKey.self] ? extra : s.width
                subviews[i].place(at: CGPoint(x: x, y: y + (line.height - s.height) / 2), proposal: ProposedViewSize(width: w, height: s.height))
                x += w + spacing
            }
            y += line.height + lineSpacing
        }
    }
}

private struct TaskSpringKey: LayoutValueKey { static let defaultValue = false }

struct TaskSpring: View {
    var body: some View { Color.clear.frame(height: 0).layoutValue(key: TaskSpringKey.self, value: true).accessibilityHidden(true) }
}

/// A section of the Overview tab: its label (12 medium, secondary) with something beside it, 12 above the content.
struct TaskSection<Trailing: View, Content: View>: View {
    let title: String
    var note = ""
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    init(_ title: String, note: String = "", @ViewBuilder content: () -> Content, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title; self.note = note; self.trailing = trailing(); self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(title).tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                if !note.isEmpty { Text(note).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                Spacer(minLength: 0)
                trailing
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Nothing here" inside a dashed outline.
struct TaskDashed: View {
    let text: String
    var padY: CGFloat = 16
    var centered = false

    var body: some View {
        Text(text).tkFont(.bodySm).foregroundStyle(TK.textTertiary)
            .multilineTextAlignment(centered ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, padY)
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
    }
}

/// `DS.PropertyRow`: icon and label (116 wide), then the control.
struct TaskPropertyRow<Value: View>: View {
    let icon: String
    let label: String
    @ViewBuilder let value: Value
    /// Wider with larger text, so labels keep to whole words.
    @ScaledMetric(relativeTo: .footnote) private var labelWidth: CGFloat = 116

    init(_ icon: String, _ label: String, @ViewBuilder value: () -> Value) { self.icon = icon; self.label = label; self.value = value() }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            HStack(spacing: 8) { TKIcon(icon, size: 14); Text(label).multilineTextAlignment(.leading) }
                .tkFont(.label).foregroundStyle(TK.textTertiary)
                .frame(width: min(labelWidth, 150), alignment: .leading).padding(.top, 8)
            value.padding(.vertical, 4)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        }
        .padding(.vertical, 1)
        .frame(minHeight: 34)
        .contentShape(.rect)
    }
}

/// The controller's `trig`: a value with a chevron (or a leading icon) that opens a menu.
struct TaskTrigger: View {
    let text: String
    var lead: String?

    var body: some View {
        HStack(spacing: 8) {
            if let lead { TKIcon(lead, size: 14).foregroundStyle(TK.textSecondary) }
            Text(text).tkFont(.bodySm).foregroundStyle(TK.textPrimary).multilineTextAlignment(.leading)
            if lead == nil { TKIcon("chevron-down", size: 13).foregroundStyle(TK.textTertiary) }
        }
        .frame(minHeight: 24)
        .contentShape(.rect)
    }
}

/// A popover's title bar (DS.Popover `title`).
struct TaskPopoverPanel<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).tkFont(.label).foregroundStyle(TK.textSecondary)
                .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            content.padding(8)
        }
    }
}

/// `DS.Checkbox size="sm"` with its label and description, all of it tappable.
struct TaskCheck: View {
    let label: String
    var description: String?
    let checked: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: description == nil ? .center : .top, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 2).fill(checked ? TK.accent : TK.surfaceDefault)
                    RoundedRectangle(cornerRadius: 2).strokeBorder(checked ? TK.accent : TK.borderDefault, lineWidth: 1)
                    if checked { TKIcon("check", size: 9, strokeWidth: 2.25).foregroundStyle(TK.textInverse) }
                }
                .frame(width: 15, height: 15).padding(.top, description == nil ? 0 : 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                    if let description { Text(description).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text(label)).accessibilityHint(Text(description ?? ""))
        .accessibilityAddTraits(checked ? .isSelected : [])
    }
}

/// `DS.Spinner`.
struct TaskSpinner: View {
    var size: CGFloat = 16
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TKIcon("loader-circle", size: size, strokeWidth: 1.75)
            .rotationEffect(.degrees(on ? 360 : 0))
            .onAppear { if !still { withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { on = true } } }
            .accessibilityHidden(true)
    }
}

/// Dialog footer buttons (give them `fullWidth: true`): sharing the width and wrapping on phones
/// (`.tk-dialog-footer`), at their own size on the right on wider screens.
struct TaskFooter<Content: View>: View {
    @Environment(\.pageWidth) private var width
    @ViewBuilder let content: Content

    var body: some View {
        if width < TKSize.compactMax { FlowRow(spacing: 8, grow: true) { content } } else { HStack(spacing: 8) { content }.fixedSize() }
    }
}
