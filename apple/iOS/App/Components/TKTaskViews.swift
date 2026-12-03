import SwiftUI

/// `DS.TaskListRow` (src/ds/data/TaskListRow.jsx): 44 tall, grip, checkbox, priority dot, title,
/// up to two labels, due chip, assignee.
struct TKTaskRow: View {
    let task: TaskVM
    var showGrip = true
    var indent = 0
    let onToggle: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if showGrip { TKIcon("grip-vertical", size: 14).foregroundStyle(Color(light: 0x98A19B, dark: 0x5E6662)).opacity(0.28) }
            TKCheckbox(checked: task.done, size: 15, label: task.done ? "Reopen \(task.title)" : "Complete \(task.title)", toggle: onToggle)
            if let p = task.priority { Circle().fill(p.color).frame(width: 7, height: 7).accessibilityLabel(Text("\(p.label) priority")) }
            Text(task.title)
                .tkFont(.bodySm)
                .foregroundStyle(task.done ? TK.textTertiary : TK.textPrimary)
                .strikethrough(task.done)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let c = task.checklist {
                HStack(spacing: 3) { TKIcon("circle-check", size: 13); Text(c) }.tkFont(.labelSm).foregroundStyle(TK.textTertiary)
            }
            ForEach(task.labels.prefix(2), id: \.id) { TKTag(text: $0.name, tone: $0.tone, size: .sm) }
            if let due = task.due { TKDueBadge(date: due, status: task.dueStatus, size: .sm) }
            if let a = task.assignees.first { TKAvatar(name: a.name, src: a.avatar, color: a.color, size: .sm) } else { Color.clear.frame(width: 24, height: 24) }
        }
        .padding(.leading, 12 + CGFloat(indent) * 22)
        .padding(.trailing, 12)
        .frame(height: 44)
        .contentShape(.rect)
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text(task.done ? "Reopen" : "Complete"), onToggle)
        .accessibilityAddTraits(.isButton)
    }
}

/// `DS.TaskCard` (src/ds/task/TaskCard.jsx): a board card. Padding 12, radius 6, shadow-xs; labels,
/// title 13/1.42, chips (priority, due), counts and assignees.
struct TKTaskCard: View {
    let task: TaskVM
    var faded = false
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
                    .foregroundStyle(task.done ? TK.textTertiary : TK.textPrimary)
                    .strikethrough(task.done)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let menu { menu }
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
                    if task.comments > 0 { meta("message-square", "\(task.comments)") }
                    if task.attachments > 0 { meta("paperclip", "\(task.attachments)") }
                    if let c = task.checklist { meta("circle-check", c) }
                    Spacer(minLength: 0)
                    TKAvatarGroup(people: task.assignees.map { ($0.name, $0.avatar, $0.color) }, max: 3, size: .sm)
                }
                .padding(.top, 12)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(faded ? TK.surfaceSubtle : TK.surfaceDefault, in: .rect(cornerRadius: 6))
        .tkShadow(.xs)
        .contentShape(.rect(cornerRadius: 6))
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text(task.done ? "Reopen" : "Complete"), onToggle)
    }

    private func meta(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            TKIcon(icon, size: 13)
            Text(text)
        }
        .tkFont(.labelSm)
        .foregroundStyle(TK.textTertiary)
    }
}

/// Wrapping row (CSS flex-wrap).
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { y += line + (lineSpacing ?? spacing); x = 0; line = 0 }
            x += s.width + spacing
            maxX = max(maxX, x - spacing)
            line = max(line, s.height)
        }
        return CGSize(width: min(maxX, width), height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { y += line + (lineSpacing ?? spacing); x = bounds.minX; line = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            line = max(line, s.height)
        }
    }
}
