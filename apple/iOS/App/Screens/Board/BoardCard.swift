import SwiftUI
import TaskeniKit


/// What a board card or list row shows (controller.jsx `cardVM`).
struct BoardCard: Identifiable {
    struct Vote { let count: Int; let mine: Bool; var label: String { (mine ? "Remove your vote" : "Vote for this") + (count > 0 ? " (\(count)\(count == 1 ? " vote)" : " votes)")" : "") } }

    let doc: Doc
    let base: TaskVM
    /// Quiet notes: snoozed, idle in its list, on other boards.
    let chips: [(icon: String, text: String, hint: String)]
    let faded: Bool
    let vote: Vote?
    let recurrence: String?
    let cover: String?
    /// "in Launch plan" for a subtask.
    let parent: String?
    var id: String { doc.id }

    @MainActor init(_ t: Doc, _ d: BoardData) { self.init(t, d.state, today: d.today, now: d.now) }

    @MainActor init(_ t: Doc, _ s: AppState, today: String = T.todayISO(), now: Double = Clock.nowMs) {
        doc = t
        base = TaskVM(t, in: s, today: today)
        let list = s.lists[t.string("listId")]
        var chips: [(String, String, String)] = []
        if WorkSnooze.isSnoozed(t, today) {
            let until = t.string("snoozedUntil")
            chips.append(("moon", "Until " + T.fmtShort(until), "Snoozed until \(T.fmtLong(until)). It comes back to the board then."))
        }
        if let idle = BoardStale.chip(t, list, now: now) { chips.append(("clock", idle, "In \(list?.string("name") ?? "this list") for \(BoardStale.daysInList(t, now: now)) days")) }
        if t.str("_placement") != nil {
            // A placed card names its home board, or says it's private when it is to me.
            let home = s.boards[t.string("boardId")]
            if let home, !home.bool("stub") { chips.append(("columns-3", home.string("name"), "This task lives on \(home.string("name")) and also shows here")) }
            else { chips.append(("lock", "From a private board", "This task lives on a board you can’t see")) }
        } else if !s.placements.isEmpty {
            let also = Engine.placements(s, of: t.id).compactMap { s.boards[$0.string("boardId")] }.filter { !$0.bool("archived") }
            if !also.isEmpty {
                chips.append(("columns-3", also.count == 1 ? "Also on " + also[0].string("name") : "Also on \(also.count) boards", "Also shows on " + also.map { $0.string("name") }.joined(separator: ", ")))
            }
        }
        self.chips = chips.map { (icon: $0.0, text: $0.1, hint: $0.2) }
        faded = BoardStale.isUntouched(t, list?.num("staleDays"), now: now)
        if s.boards[t.string("boardId")]?.bool("votes") == true {
            let e = s.votes[t.id]
            vote = Vote(count: BoardSort.voteCount(e), mine: e?.strings("ids").contains(s.userId) ?? false)
        } else { vote = nil }
        recurrence = t.str("seriesId").flatMap { s.series[$0] }.map { BoardRecurrence.shortCadence($0.doc("rule")) }
        cover = t.str("coverAttachmentId").flatMap { c in t.docs("attachments").first { $0.id == c }?.str("url") }
        parent = t.str("parentId").flatMap { s.tasks[$0] }.map { "in " + $0.string("title", "Untitled task") }
    }
}

/// `DS.TaskCard` (src/ds/task/TaskCard.jsx) with everything a board card can carry.
struct BoardCardView<MenuButton: View>: View {
    let card: BoardCard
    var lifted = false
    var selected = false
    var onVote: (() -> Void)?
    var onOpen: (() -> Void)?
    var onToggle: (() -> Void)?
    @ViewBuilder var menu: MenuButton

    var body: some View {
        let t = card.base
        VStack(alignment: .leading, spacing: 0) {
            if let cover = card.cover {
                TKRemoteImage(src: cover) { TK.surfaceMuted }.frame(height: 76).frame(maxWidth: .infinity).clipped().accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                if !t.labels.isEmpty {
                    FlowRow(spacing: 4) { ForEach(t.labels, id: \.id) { TKTag(text: $0.name, tone: $0.tone, size: .sm) } }.padding(.bottom, 8)
                }
                Text(t.title)
                    .tkFont(TKType(size: 13, weight: .regular, lineHeight: 1.42, relativeTo: .subheadline))
                    .foregroundStyle(t.done ? TK.textTertiary : card.faded ? TK.textSecondary : TK.textPrimary)
                    .strikethrough(t.done)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if t.priority != nil || t.due != nil || card.recurrence != nil || !card.chips.isEmpty {
                    FlowRow(spacing: 8) {
                        if let p = t.priority { TKPriorityBadge(level: p, showLabel: false, size: .sm).accessibilityLabel(Text(p.label + " priority")) }
                        if let due = t.due { TKDueBadge(date: due, status: t.dueStatus, size: .sm) }
                        if let r = card.recurrence {
                            TKIcon("repeat", size: 12).foregroundStyle(TK.textTertiary).frame(minHeight: 18)
                                .accessibilityElement().accessibilityLabel(Text("Repeats " + r.lowercased()))
                        }
                        ForEach(card.chips.indices, id: \.self) { chip(card.chips[$0]) }
                    }
                    .padding(.top, 8)
                }
                if t.comments > 0 || t.attachments > 0 || t.checklist != nil || !t.assignees.isEmpty || card.vote != nil {
                    HStack(spacing: 12) {
                        if let v = card.vote { BoardVoteButton(vote: v) { onVote?() }.padding(.leading, -4) }
                        Spacer(minLength: 0)
                        if t.comments > 0 { meta("message-square", "\(t.comments)", "comments") }
                        if t.attachments > 0 { meta("paperclip", "\(t.attachments)", "files") }
                        if let c = t.checklist { meta("circle-check", c, "checklist items done") }
                        if !t.assignees.isEmpty { TKAvatarGroup(people: t.assignees.map { ($0.name, $0.avatar, $0.color) }, max: 3, size: .sm) }
                    }
                    .padding(.top, 12)
                }
            }
            .padding(12)
        }
        .padding(1) // inside the card's border
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card.faded ? TK.surfaceSubtle : TK.surfaceDefault, in: .rect(cornerRadius: 6))
        .clipShape(.rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .tkShadow(lifted ? .drag : .xs)
        .modifier(BoardSelectedMark(on: selected))
        .contentShape(.rect(cornerRadius: 6))
        .onTapGesture { onOpen?() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text(t.done ? "Reopen" : "Complete")) { onToggle?() }
        // Over the corner, outside the card's own button for VoiceOver.
        .overlay(alignment: .topTrailing) { menu.padding(6) }
    }

    private func chip(_ c: (icon: String, text: String, hint: String)) -> some View {
        HStack(spacing: 4) { TKIcon(c.icon, size: 12); Text(c.text).lineLimit(1) }
            .tkFont(.control(12)).foregroundStyle(TK.textSecondary)
            .padding(.horizontal, 6).frame(minHeight: 18)
            .background(TK.surfaceMuted, in: .rect(cornerRadius: 4))
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(c.hint))
    }

    private func meta(_ icon: String, _ text: String, _ what: String) -> some View {
        HStack(spacing: 3) { TKIcon(icon, size: 13); Text(text) }.tkFont(.labelSm).foregroundStyle(TK.textTertiary)
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(text + " " + what))
    }
}

extension BoardCardView where MenuButton == EmptyView {
    init(card: BoardCard, lifted: Bool = false, selected: Bool = false, onVote: (() -> Void)? = nil, onOpen: (() -> Void)? = nil, onToggle: (() -> Void)? = nil) {
        self.init(card: card, lifted: lifted, selected: selected, onVote: onVote, onOpen: onOpen, onToggle: onToggle) { EmptyView() }
    }
}

/// A picked card or row: an ink ring and a check at the corner (features.css `data-tk-selected`).
struct BoardSelectedMark: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        content.overlay {
            if on { RoundedRectangle(cornerRadius: 8).stroke(TK.accent, lineWidth: 2).padding(-1) }
        }
        .overlay(alignment: .topLeading) {
            if on {
                TKIcon("check", size: 11, strokeWidth: 3).foregroundStyle(TK.textInverse).frame(width: 18, height: 18)
                    .background(TK.accent, in: .circle).offset(x: -6, y: -6)
            }
        }
    }
}

/// The thumbs-up on cards and rows of a board with votes on.
struct BoardVoteButton: View {
    let vote: BoardCard.Vote
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) { TKIcon("thumbs-up", size: 13); if vote.count > 0 { Text("\(vote.count)") } }
                .tkFont(.labelSm).foregroundStyle(vote.mine ? TK.textPrimary : TK.textTertiary)
                .padding(.horizontal, 8).frame(minHeight: 24)
                .background(vote.mine ? TK.surfaceMuted : .clear, in: .rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(vote.mine ? TK.borderStrong : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text(vote.label)).accessibilityAddTraits(vote.mine ? .isSelected : [])
    }
}

/// `DS.TaskListRow` in the board's List view and agenda, with votes.
struct BoardRowView: View {
    let card: BoardCard
    var showVote = true
    var selected = false
    let onToggle: () -> Void
    var onVote: (() -> Void)?
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let t = card.base
        Group {
            if textSize.isAccessibilitySize {
                // Large text: the title gets its own lines, its details go under it.
                HStack(alignment: .top, spacing: 12) {
                    check
                    VStack(alignment: .leading, spacing: 8) {
                        title.lineLimit(4).fixedSize(horizontal: false, vertical: true)
                        FlowRow(spacing: 8) { dot; details }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    person
                }
                .padding(.vertical, 12)
            } else {
                HStack(spacing: 12) {
                    TKIcon("grip-vertical", size: 14).foregroundStyle(Color(light: 0x98A19B, dark: 0x5E6662)).opacity(0.28)
                    check
                    dot
                    title.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    details
                    person
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(selected ? TK.surfaceAccentSubtle : .clear)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        .contentShape(.rect)
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text(t.done ? "Reopen" : "Complete"), onToggle)
    }

    private var check: some View {
        let t = card.base
        return TKCheckbox(checked: t.done, size: 15, label: t.done ? "Reopen \(t.title)" : "Complete \(t.title)", toggle: onToggle).accessibilityHidden(true)
    }

    @ViewBuilder private var dot: some View {
        if let p = card.base.priority { Circle().fill(p.color).frame(width: 7, height: 7).accessibilityLabel(Text("\(p.label) priority")) }
    }

    private var title: some View {
        Text(card.base.title).tkFont(.bodySm).foregroundStyle(card.base.done ? TK.textTertiary : TK.textPrimary).strikethrough(card.base.done)
    }

    @ViewBuilder private var details: some View {
        let t = card.base
        if let c = t.checklist { HStack(spacing: 3) { TKIcon("circle-check", size: 13); Text(c) }.tkFont(.labelSm).foregroundStyle(TK.textTertiary).fixedSize() }
        ForEach(t.labels.prefix(2), id: \.id) { TKTag(text: $0.name, tone: $0.tone, size: .sm).fixedSize() }
        if showVote, let v = card.vote { BoardVoteButton(vote: v) { onVote?() }.fixedSize() }
        if let due = t.due { TKDueBadge(date: due, status: t.dueStatus, size: .sm).fixedSize() }
    }

    @ViewBuilder private var person: some View {
        if let a = card.base.assignees.first { TKAvatar(name: a.name, src: a.avatar, color: a.color, size: .sm) } else { Color.clear.frame(width: 24, height: 24) }
    }
}

extension View {
    /// Around a `Menu` whose label is a `BoardIconLabel` or `BoardButtonLabel`: the label is 44 tall so
    /// all of it taps, and this takes the extra room back out of the layout.
    func boardMenuSlop(icon: Bool = true) -> some View { padding(.horizontal, icon ? -8 : 0).padding(.vertical, -8) }
}

/// The look of a small web button, for a SwiftUI `Menu`'s label (DS.Button, size sm).
struct BoardButtonLabel: View {
    let title: String
    var icon: String?
    var iconRight: String?
    var primary = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon { TKIcon(icon, size: 14) }
            Text(title).lineLimit(1)
            if let iconRight { TKIcon(iconRight, size: 14) }
        }
        .tkFont(.control(13)).foregroundStyle(primary ? TK.textInverse : TK.textPrimary)
        .padding(.horizontal, 12).frame(minHeight: 28)
        .background(primary ? TK.accent : TK.surfaceDefault, in: .rect(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(primary ? .clear : TK.borderDefault, lineWidth: 1))
        .tkShadow(.xs)
        .fixedSize()
        .padding(.vertical, 8).contentShape(.rect)
    }
}

/// The look of a small icon button, for a `Menu`'s label (DS.IconButton, size sm).
struct BoardIconLabel: View {
    let icon: String
    var secondary = false

    var body: some View {
        TKIcon(icon, size: 14).foregroundStyle(secondary ? TK.textSecondary : TK.textTertiary)
            .frame(width: 28, height: 28)
            .background(secondary ? TK.surfaceDefault : .clear, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(secondary ? TK.borderDefault : .clear, lineWidth: 1))
            .padding(8).contentShape(.rect)
    }
}

/// A Lucide icon beside a system menu item's title. Menus take images only, so the icon is drawn once.
struct BoardMenuLabel: View {
    let title: String
    let icon: String?
    init(_ title: String, _ icon: String?) { self.title = title; self.icon = icon }

    var body: some View {
        if let icon, let image = BoardMenuIcons.image(icon) { Label { Text(title) } icon: { Image(uiImage: image) } } else { Text(title) }
    }
}

@MainActor
enum BoardMenuIcons {
    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        guard LucideIcons.markup[name] != nil else { return nil }
        let r = ImageRenderer(content: TKIcon(name, size: 18, strokeWidth: 1.75).foregroundStyle(.black).environment(\.dynamicTypeSize, .large))
        r.scale = 3
        let image = r.uiImage?.withRenderingMode(.alwaysTemplate)
        cache[name] = image
        return image
    }
}

/// A menu item with the web's label and icon.
struct BoardMenuButton: View {
    let title: String
    var icon: String?
    var role: ButtonRole?
    let action: () -> Void

    init(_ title: String, _ icon: String? = nil, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.role = role; self.action = action
    }

    var body: some View { Button(role: role, action: action) { BoardMenuLabel(title, icon) } }
}
