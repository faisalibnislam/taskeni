import SwiftUI

/// The small pickers behind the task menu and the selection bar (features/Pickers.jsx): due date,
/// snooze, labels, people, priority, another board, and "Also show on…", for one or many tasks.
struct WorkPicker: View {
    let kind: WorkMenuState.Kind
    let ids: [String]
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var due: String?
    @State private var boardId = ""
    @State private var copy = false
    @State private var snooze = ""

    static let priorities = [("urgent", "Urgent"), ("high", "High"), ("medium", "Medium"), ("low", "Low"), ("none", "No priority")]

    private var tasks: [Doc] { ids.compactMap { engine.state.tasks[$0] } }
    private var many: Bool { ids.count > 1 }
    private var subject: String { many ? "\(tasks.count) tasks" : "“" + (tasks.first?.string("title") ?? "") + "”" }
    /// Their board, when they share one.
    private var board: Doc? {
        let b = Set(tasks.map { $0.string("boardId") })
        return b.count == 1 ? b.first.flatMap { engine.state.boards[$0] } : nil
    }

    var body: some View {
        TKDialog(title, large: kind == .move || kind == .place) {
            VStack(alignment: .leading, spacing: 0) {
                switch kind {
                case .due: dueBody
                case .snooze: snoozeBody
                case .labels: labelsBody
                case .priority: priorityBody
                case .assign: assignBody
                case .move: moveBody
                case .place: placeBody
                }
            }
        }
        .onAppear {
            if !many { due = tasks.first?.str("dueDate") }
            if kind == .move { boardId = board?.id ?? "" }
        }
    }

    private var title: String {
        switch kind {
        case .due: "Due date for " + subject
        case .snooze: "Snooze " + subject
        case .labels: "Labels for " + subject
        case .priority: "Priority for " + subject
        case .assign: "Assign " + subject
        case .move: (copy ? "Copy " : "Move ") + subject
        case .place: "Also show " + subject + " on…"
        }
    }

    private func done(_ run: () -> Void) { run(); dismiss() }

    // MARK: dates

    private var dueBody: some View {
        let today = T.todayISO()
        return VStack(alignment: .leading, spacing: 16) {
            FlowRow(spacing: 8) {
                ForEach([("Today", 0), ("Tomorrow", 1), ("In 3 days", 3), ("Next week", 7)], id: \.0) { label, n in
                    TKButton(label, size: .sm) { done { engine.workSetDue(ids, T.addDays(today, n), toasts: toasts) } }
                }
            }
            TKDatePicker(value: due, shortcuts: false) { due = $0 }
            HStack(spacing: 8) {
                Spacer()
                TKButton("Remove date", variant: .subtle, size: .sm) { done { engine.workSetDue(ids, nil, toasts: toasts) } }
                TKButton("Set date", variant: .primary, size: .sm) { done { engine.workSetDue(ids, due, toasts: toasts) } }.disabled(due == nil)
            }
        }
    }

    private var snoozeBody: some View {
        let today = T.todayISO()
        let typed = WorkSnooze.parse(snooze, today: today)
        let blank = snooze.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 16) {
            note("\(many ? "They leave" : "It leaves") your boards and My tasks until then, and you get an Inbox note when \(many ? "they come" : "it comes") back.")
            FlowRow(spacing: 8) {
                ForEach(WorkSnooze.picks(today), id: \.label) { p in
                    TKButton(p.label, size: .sm) { done { engine.workSnooze(ids, p.date, toasts: toasts) } }
                }
            }
            TKInput("Pick a date", placeholder: "Friday, in 2 weeks, Dec 3", text: $snooze, size: .md,
                    hint: blank ? nil : typed.map { "Until " + T.fmtLong($0) } ?? "Type a date after today",
                    onSubmit: { if let typed { done { engine.workSnooze(ids, typed, toasts: toasts) } } })
            VStack(alignment: .leading, spacing: 8) {
                Text("Or choose on the calendar").workFont(.label).foregroundStyle(TK.textSecondary)
                TKDatePicker(value: typed, shortcuts: false) { snooze = $0 }
            }
            HStack(spacing: 8) {
                Spacer()
                if tasks.contains(where: { WorkSnooze.isSnoozed($0, today) }) {
                    TKButton("Unsnooze", variant: .subtle, size: .sm) { done { engine.workSnooze(ids, nil, toasts: toasts) } }
                }
                TKButton(typed.map { "Snooze until " + T.fmtShort($0) } ?? "Snooze", variant: .primary, size: .sm) {
                    done { engine.workSnooze(ids, typed, toasts: toasts) }
                }
                .disabled(typed == nil)
            }
        }
    }

    // MARK: labels, priority, people

    @ViewBuilder private var labelsBody: some View {
        if let board {
            let labels = board.docs("labels")
            if labels.isEmpty { note(board.string("name") + " has no labels yet. Add them from the board’s Labels menu.") }
            VStack(spacing: 2) {
                ForEach(labels, id: \.id) { l in
                    let on = tasks.allSatisfy { $0.strings("labelIds").contains(l.id) }
                    row(on: on, highlight: false) { engine.workToggleLabel(ids, l.id, on: !on, toasts: toasts) } label: {
                        TKIcon(on ? "check" : "tag", size: 15).foregroundStyle(TK.textTertiary)
                        TKTag(text: l.string("name"), tone: l.str("tone"), size: .sm)
                        Spacer(minLength: 0)
                    }
                    .accessibilityLabel(Text(l.string("name")))
                }
            }
        } else {
            note("These tasks are on different boards, and labels belong to a board. Select tasks from one board.")
        }
    }

    private var priorityBody: some View {
        VStack(spacing: 2) {
            ForEach(Self.priorities, id: \.0) { p, label in
                choice(label, icon: "flag", on: tasks.allSatisfy { $0.string("priority", "none") == p }) {
                    done { engine.workSetPriority(ids, p, toasts: toasts) }
                }
            }
        }
    }

    private var assignBody: some View {
        let s = engine.state
        let from = board?.str("visibility") == "private" ? board?.strings("memberIds") : s.workspace?.strings("memberIds")
        let people = (from ?? []).compactMap { s.users[$0] }.filter { !$0.bool("deleted") }
        return VStack(spacing: 2) {
            ForEach(people, id: \.id) { u in
                let on = tasks.allSatisfy { $0.strings("assigneeIds").contains(u.id) }
                row(on: on) { engine.workAssign(ids, u.id, on: !on, toasts: toasts) } label: {
                    TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .sm)
                    Text(u.string("name") + (u.id == s.userId ? " (you)" : "")).frame(maxWidth: .infinity, alignment: .leading)
                    if on { TKIcon("check", size: 15) }
                }
                .accessibilityLabel(Text(u.string("name")))
            }
        }
    }

    // MARK: boards

    private var moveBody: some View {
        let s = engine.state
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let target = s.boards[boardId] ?? board ?? boards.first
        let same = target != nil && board?.id == target?.id
        return VStack(alignment: .leading, spacing: 12) {
            boardSelect(boards, target)
            Button { copy.toggle() } label: {
                HStack(spacing: 8) { TKCheckbox(checked: copy) {}.allowsHitTesting(false); Text("Copy instead of move").workFont(.bodySm).foregroundStyle(TK.textPrimary) }
                    .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityAddTraits(copy ? .isSelected : [])
            lists(target) { l in !copy && same && tasks.allSatisfy { $0.str("listId") == l.id } } pick: { l in
                guard let target else { return }
                if copy { engine.workCopyToBoard(ids, target.id, l, toasts: toasts) }
                else if same { engine.workMoveToList(ids, l, toasts: toasts) }
                else { engine.workMoveToBoard(ids, target.id, l, toasts: toasts) }
            }
            if copy { small("Copies get new keys and keep the description, checklists, files, dates, and matching labels. Comments aren’t copied.") }
            else if !same { small("Comments, files, and history move with the task, and its key stays the same. Labels are matched by name.") }
        }
    }

    @ViewBuilder private var placeBody: some View {
        let s = engine.state
        let able = tasks.filter { !$0.bool("homeHidden") && WorkText.parent(s, $0) == nil }
        let boards = T.visibleBoards(s, s.userId).filter { b in !b.bool("archived") && able.contains { Engine.workFits(s, b, $0) } }
        let target = boards.first { $0.id == boardId } ?? boards.first
        if !engine.workPlanPlaces {
            note("Showing one task on several boards is part of the Pro plan. Tasks already on other boards stay there.")
        } else if able.isEmpty {
            note("Subtasks show inside their parent, and a task whose home board is private to you can only be shown elsewhere by someone on that board.")
        } else if boards.isEmpty {
            note("There’s no other board to show \(many ? "them" : "it") on. \(many ? "They already show" : "It already shows") on every board you can see.")
        } else {
            VStack(alignment: .leading, spacing: 12) {
                boardSelect(boards, target)
                lists(target) { _ in false } pick: { l in if let target { engine.workPlace(able.map(\.id), target.id, l, toasts: toasts) } }
                small("It’s the same task, not a copy: one title, one set of comments and one done state. It keeps its home board, and moving it on \(target?.string("name") ?? "that board") doesn’t move it there.")
            }
        }
    }

    private func boardSelect(_ boards: [Doc], _ target: Doc?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Board").workFont(.label).foregroundStyle(TK.textSecondary)
            FilterSelect(label: "Board", options: FilterOption.boards(boards), value: target?.id ?? "", width: 260) { boardId = $0 }
        }
    }

    private func lists(_ target: Doc?, on: @escaping (Doc) -> Bool, pick: @escaping (String) -> Void) -> some View {
        VStack(spacing: 2) {
            ForEach((target?.strings("listOrder") ?? []).compactMap { engine.state.lists[$0] }.filter { !$0.bool("archived") }, id: \.id) { l in
                choice(l.string("name"), icon: "arrow-right", meta: target?.str("completionListId") == l.id ? "Completes tasks" : nil, on: on(l)) { done { pick(l.id) } }
            }
        }
    }

    // MARK: rows

    private func choice(_ label: String, icon: String, meta: String? = nil, on: Bool, run: @escaping () -> Void) -> some View {
        row(on: on, run) {
            TKIcon(on ? "check" : icon, size: 15).foregroundStyle(on ? TK.textPrimary : TK.textTertiary)
            Text(label).frame(maxWidth: .infinity, alignment: .leading)
            if let meta { Text(meta).workFont(.meta).foregroundStyle(TK.textTertiary) }
        }
    }

    private func row<L: View>(on: Bool, highlight: Bool = true, _ run: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Button(action: run) {
            HStack(spacing: 12) { label() }
                .workControl(.bodySm).foregroundStyle(TK.textPrimary)
                .padding(.vertical, 8).padding(.horizontal, 12).frame(minHeight: 44)
                .background(on && highlight ? TK.surfaceAccentSubtle : .clear, in: .rect(cornerRadius: 4))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func note(_ text: String) -> some View {
        Text(text).workFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true)
    }

    private func small(_ text: String) -> some View {
        Text(text).workFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true)
    }
}
