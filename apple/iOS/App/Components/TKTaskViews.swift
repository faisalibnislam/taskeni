import SwiftUI

/// `DS.TaskListRow` (src/ds/data/TaskListRow.jsx): 44 tall, grip, checkbox, priority dot, title,
/// up to two labels, due chip, assignee.
struct TKTaskRow: View {
    let task: TaskVM
    var showGrip = true
    var indent = 0
    /// A subtask names its parent ("in Launch plan"); it gives way to the title first.
    var parent: String?
    var selected = false
    let onToggle: () -> Void
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                // Large text: the title gets its own lines, its details go under it.
                HStack(alignment: .top, spacing: 12) {
                    check
                    VStack(alignment: .leading, spacing: 8) {
                        title.lineLimit(4).fixedSize(horizontal: false, vertical: true)
                        if let parent { parentName(parent) }
                        FlowRow(spacing: 8) { dot; details }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    person
                }
                .padding(.vertical, 12)
            } else {
                HStack(spacing: 12) {
                    if showGrip { TKIcon("grip-vertical", size: 14).foregroundStyle(Color(light: 0x98A19B, dark: 0x5E6662)).opacity(0.28) }
                    check
                    dot
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        title.lineLimit(1).layoutPriority(1)
                        if let parent { parentName(parent) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    details
                    person
                }
                .frame(height: 44)
            }
        }
        .padding(.leading, 12 + CGFloat(indent) * 22)
        .padding(.trailing, 12)
        .background(selected ? TK.surfaceAccentSubtle : .clear)
        .contentShape(.rect)
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text(task.done ? "Reopen" : "Complete"), onToggle)
        .accessibilityAddTraits(.isButton)
    }

    private var check: some View {
        TKCheckbox(checked: task.done, size: 15, label: task.done ? "Reopen \(task.title)" : "Complete \(task.title)", toggle: onToggle)
    }

    @ViewBuilder private var dot: some View {
        if let p = task.priority { Circle().fill(p.color).frame(width: 7, height: 7).accessibilityLabel(Text("\(p.label) priority")) }
    }

    private var title: some View {
        Text(task.title).tkFont(.bodySm).foregroundStyle(task.done ? TK.textTertiary : TK.textPrimary).strikethrough(task.done)
    }

    private func parentName(_ name: String) -> some View { Text(name).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1) }

    @ViewBuilder private var details: some View {
        if let c = task.checklist {
            HStack(spacing: 3) { TKIcon("circle-check", size: 13); Text(c) }.tkFont(.labelSm).foregroundStyle(TK.textTertiary).fixedSize()
        }
        ForEach(task.labels.prefix(2), id: \.id) { TKTag(text: $0.name, tone: $0.tone, size: .sm).fixedSize() }
        if let due = task.due { TKDueBadge(date: due, status: task.dueStatus, size: .sm).fixedSize() }
    }

    @ViewBuilder private var person: some View {
        if let a = task.assignees.first { TKAvatar(name: a.name, src: a.avatar, color: a.color, size: .sm) } else { Color.clear.frame(width: 24, height: 24) }
    }
}

/// `DS.TaskCard` (src/ds/task/TaskCard.jsx): a board card. Padding 12, radius 6, shadow-xs; labels,
/// title 13/1.42, chips (priority, due), counts and assignees.
struct TKTaskCard: View {
    let task: TaskVM
    var faded = false
    var selected = false
    let onToggle: () -> Void
    let onOpen: () -> Void
    var menu: AnyView?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !task.labels.isEmpty {
                FlowRow(spacing: 4) {
                    ForEach(task.labels, id: \.id) { TKTag(text: $0.name, tone: $0.tone, size: .sm) }
                }
                .padding(.bottom, 8)
            }
            HStack(alignment: .top, spacing: 8) {
                Text(task.title)
                    .font(.custom("Geist-Regular", size: 13, relativeTo: .subheadline))
                    .lineSpacing(13 * 0.42 - 3)
                    .foregroundStyle(task.done ? TK.textTertiary : faded ? TK.textSecondary : TK.textPrimary)
                    .strikethrough(task.done)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let hasChips = task.priority != nil || task.due != nil || !task.chips.isEmpty
            if hasChips {
                FlowRow(spacing: 8) {
                    if let p = task.priority { TKPriorityBadge(level: p, showLabel: false, size: .sm) }
                    if let due = task.due { TKDueBadge(date: due, status: task.dueStatus, size: .sm) }
                    ForEach(task.chips.indices, id: \.self) { i in
                        TKTag(text: task.chips[i].text, tone: "gray", size: .sm, icon: task.chips[i].icon)
                    }
                }
                .padding(.top, 8)
            }
            let hasMeta = task.comments > 0 || task.attachments > 0 || task.checklist != nil || !task.assignees.isEmpty
            if hasMeta {
                HStack(spacing: 12) {
                    Spacer(minLength: 0)
                    if task.comments > 0 { meta("message-square", "\(task.comments)") }
                    if task.attachments > 0 { meta("paperclip", "\(task.attachments)") }
                    if let c = task.checklist { meta("circle-check", c) }
                    TKAvatarGroup(people: task.assignees.map { ($0.name, $0.avatar, $0.color) }, max: 3, size: .sm)
                }
                .padding(.top, 12)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(faded ? TK.surfaceSubtle : TK.surfaceDefault, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(selected ? TK.accent : TK.borderSubtle, lineWidth: 1))
        // The card's "…" button sits in the top corner, over the labels' row.
        .overlay(alignment: .topTrailing) { if let menu { menu.padding(4) } }
        .tkShadow(.xs)
        .contentShape(.rect(cornerRadius: 6))
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text(task.done ? "Reopen" : "Complete"), onToggle)
    }

    private func meta(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 3) {
            TKIcon(icon, size: 13)
            Text(text)
        }
        .tkFont(.labelSm)
        .foregroundStyle(TK.textTertiary)
    }
}

/// Wrapping row (CSS `flex-wrap: wrap; align-items: center`). `grow` shares each line's spare width
/// between its items (CSS `flex: 1 1 auto`). An item wider than the line gets the line's width.
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat?
    var grow = false

    private struct Line { var items: [(index: Int, size: CGSize)] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func lines(_ subviews: Subviews, width: CGFloat) -> [Line] {
        var out: [Line] = [], cur = Line()
        for (i, v) in subviews.enumerated() {
            var s = v.sizeThatFits(.unspecified)
            if s.width > width { s = v.sizeThatFits(ProposedViewSize(width: width, height: nil)); s.width = min(s.width, width) }
            if !cur.items.isEmpty && cur.width + spacing + s.width > width + 0.5 { out.append(cur); cur = Line() }
            cur.width += (cur.items.isEmpty ? 0 : spacing) + s.width
            cur.height = max(cur.height, s.height)
            cur.items.append((i, s))
        }
        if !cur.items.isEmpty { out.append(cur) }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let ls = lines(subviews, width: width)
        let h = ls.reduce(0) { $0 + $1.height } + CGFloat(max(0, ls.count - 1)) * (lineSpacing ?? spacing)
        return CGSize(width: grow && width.isFinite ? width : (ls.map(\.width).max() ?? 0), height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, width: bounds.width) {
            let extra = grow ? max(0, bounds.width - line.width) / CGFloat(line.items.count) : 0
            var x = bounds.minX
            for (i, s) in line.items {
                let size = CGSize(width: s.width + extra, height: s.height)
                subviews[i].place(at: CGPoint(x: x, y: y + (line.height - s.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + (lineSpacing ?? spacing)
        }
    }
}
