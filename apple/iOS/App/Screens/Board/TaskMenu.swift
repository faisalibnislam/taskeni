import SwiftUI
import TaskeniKit

/// A small picker for one or many tasks (Pickers.jsx).
struct TaskPickerRequest: Identifiable, Equatable {
    enum Kind: String { case due, snooze, labels, priority, assign, move, place }
    let kind: Kind
    let ids: [String]
    var id: String { kind.rawValue + ids.joined() }
}

/// What a screen hands its task menus: where pickers open (a board shows them itself, so they stay open
/// when the card moves), the selection, and the completion-list picker.
struct TaskMenuHost {
    var pick: (TaskPickerRequest) -> Void
    var confirm: (TKConfirm) -> Void
    var changeList: (String) -> Void
    var isSelected: ((String) -> Bool)?
    var toggleSelect: ((String) -> Void)?
}

extension EnvironmentValues {
    @Entry var taskMenuHost: TaskMenuHost?
}

/// A task's "…" menu (controller.jsx `taskMenu`), with what the web keeps on right-click under it:
/// assign, dates, priority, labels and selecting several.
struct TaskMenu: View {
    let task: Doc
    @Environment(\.taskMenuHost) private var host
    @State private var picker: TaskPickerRequest?
    @State private var confirm: TKConfirm?
    @State private var dialog: BoardDialog?

    var body: some View {
        Menu {
            TaskMenuItems(task: task, host: host ?? own)
        } label: { BoardIconLabel(icon: "ellipsis", secondary: true) }
        .boardMenuSlop()
        .accessibilityLabel(Text("Task actions for \(task.string("title"))"))
        .modifier(TaskMenuSheets(on: host == nil, picker: $picker, confirm: $confirm, dialog: $dialog))
    }

    private var own: TaskMenuHost { TaskMenuHost(pick: { picker = $0 }, confirm: { confirm = $0 }, changeList: { dialog = .completion($0) }) }
}

/// The pickers a menu opens, when the screen around it doesn't show them.
private struct TaskMenuSheets: ViewModifier {
    let on: Bool
    @Binding var picker: TaskPickerRequest?
    @Binding var confirm: TKConfirm?
    @Binding var dialog: BoardDialog?

    func body(content: Content) -> some View {
        if on {
            content.sheet(item: $picker) { TaskPicker(request: $0) }.tkConfirm($confirm).boardDialogs($dialog)
        } else { content }
    }
}

extension View {
    /// The same menu on a long press or right-click, for rows and cards.
    func taskContextMenu(_ task: Doc) -> some View { modifier(TaskContextMenu(task: task)) }
}

private struct TaskContextMenu: ViewModifier {
    let task: Doc
    @Environment(Engine.self) private var engine
    @Environment(\.taskMenuHost) private var host
    @State private var picker: TaskPickerRequest?
    @State private var confirm: TKConfirm?
    @State private var dialog: BoardDialog?

    func body(content: Content) -> some View {
        content.contextMenu {
            TaskMenuItems(task: task, host: host ?? TaskMenuHost(pick: { picker = $0 }, confirm: { confirm = $0 }, changeList: { dialog = .completion($0) }), withOpen: true)
        } preview: {
            // The task as a small card, whatever its row looks like. Previews don't get the environment.
            BoardCardView(card: BoardCard(task, engine.state)).frame(width: 280).padding(1)
        }
        .modifier(TaskMenuSheets(on: host == nil, picker: $picker, confirm: $confirm, dialog: $dialog))
    }
}

/// The menu's items, for a `Menu` or a `contextMenu`.
struct TaskMenuItems: View {
    let task: Doc
    let host: TaskMenuHost
    var withOpen = false
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state, t = task, id = t.id, today = T.todayISO()
        // A card placed on this board moves among this board's lists; the task's home stays.
        let placement = t.str("_placement").flatMap { s.placements[$0] }
        let board = s.boards[placement?.string("boardId") ?? t.string("boardId")] ?? [:]
        let homeHidden = t.bool("homeHidden")
        if withOpen {
            BoardMenuButton("Open task", "maximize-2") { router.go(.task(id)) }
            select
        }
        Section("Move to") {
            ForEach(board.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }, id: \.id) { l in
                let here = l.id == t.str("listId")
                BoardMenuButton(l.string("name"), here ? "check" : "arrow-right") { engine.moveTask(id, to: l.id, index: nil, toasts: toasts, changeList: host.changeList) }.disabled(here)
            }
            if !homeHidden { BoardMenuButton("Move or copy to another board…", "columns-3") { host.pick(.init(kind: .move, ids: [id])) } }
            if Engine.canPlace(s) && !Engine.isSubtask(s, t) && !homeHidden { BoardMenuButton("Also show on…", "copy-plus") { host.pick(.init(kind: .place, ids: [id])) } }
            if let placement { BoardMenuButton("Remove from " + board.string("name"), "x") { engine.unplace(placement.id, toasts: toasts) } }
        }
        Section {
            BoardMenuButton(t.bool("done") ? "Mark incomplete" : "Mark complete", "circle-check") { engine.toggleDone(id, toasts: toasts, changeList: host.changeList) }
            BoardMenuButton(t.strings("assigneeIds").contains(s.userId) ? "Unassign me" : "Assign to me", "user") { engine.bulkAssignToMe([id], toasts: toasts) }
            BoardMenuButton("Assign…", "users") { host.pick(.init(kind: .assign, ids: [id])) }
            Menu {
                BoardMenuButton("Today", "calendar") { engine.bulkSetDue([id], today, toasts: toasts) }
                BoardMenuButton("Tomorrow", "calendar") { engine.bulkSetDue([id], T.addDays(today, 1), toasts: toasts) }
                BoardMenuButton("Next week", "calendar-days") { engine.bulkSetDue([id], BoardCal.nextMonday(today), toasts: toasts) }
                Divider()
                BoardMenuButton("Pick a date…", "calendar-days") { host.pick(.init(kind: .due, ids: [id])) }
                BoardMenuButton("Remove due date", "x") { engine.bulkSetDue([id], nil, toasts: toasts) }.disabled(t.string("dueDate").isEmpty)
            } label: { BoardMenuLabel("Due date", "calendar") }
            Menu {
                ForEach(TaskPicker.priorities, id: \.value) { p in
                    BoardMenuButton(p.label, t.string("priority", "none") == p.value ? "check" : "flag") { engine.bulkSetPriority([id], p.value, toasts: toasts) }
                }
            } label: { BoardMenuLabel("Priority", "flag") }
            BoardMenuButton("Labels…", "tag") { host.pick(.init(kind: .labels, ids: [id])) }
            if BoardSnooze.isSnoozed(t, today: today) {
                BoardMenuButton("Unsnooze (until \(T.fmtShort(t.str("snoozedUntil"))))", "moon") { engine.bulkSnooze([id], until: nil, toasts: toasts) }
            } else { BoardMenuButton("Snooze until…", "moon") { host.pick(.init(kind: .snooze, ids: [id])) } }
        }
        Section {
            if !withOpen { select }
            BoardMenuButton("Duplicate", "copy") { engine.duplicateTask(id, toasts: toasts) }
            BoardMenuButton("Save as template", "layout-grid") { engine.saveTaskTemplate(id, toasts: toasts) }
            BoardMenuButton("Copy link", "link") { copy(link, "Link copied") }
            if !Engine.isSubtask(s, t), !t.string("key").isEmpty { BoardMenuButton("Copy " + t.string("key"), "copy") { copy(t.string("key"), t.string("key") + " copied") } }
            BoardMenuButton("Copy as brief", "copy") { copy(BoardBrief.text(engine.state, id, url: link), "Brief copied") }
        }
        // Archive and Trash belong to the home board.
        if !homeHidden {
            Section {
                BoardMenuButton("Archive", "folder") { leave(); engine.archiveTask(id, toasts: toasts) }
                BoardMenuButton("Delete", "trash", role: .destructive) {
                    host.confirm(TKConfirm(title: "Delete this task?", message: "You can restore it for 30 days.", action: "Move to Trash") { leave(); engine.deleteTask(id, toasts: toasts) })
                }
            }
        }
    }

    @ViewBuilder private var select: some View {
        if let toggle = host.toggleSelect {
            BoardMenuButton(host.isSelected?(task.id) == true ? "Remove from selection" : "Add to selection", "check") { toggle(task.id) }
        }
    }

    private var link: String { TaskLinks.url(for: task, in: engine.state).absoluteString }

    private func copy(_ text: String, _ title: String) {
        UIPasteboard.general.string = text
        toasts.push(Toast(title: title))
    }

    /// The task's own page closes when it's archived or deleted from there.
    private func leave() { if router.current == .task(task.id) { router.back() } }
}

enum TaskLinks {
    static func url(for t: Doc) -> URL { ServerConfig.production.appURL(path: "/b/\(t.string("boardId"))/t/\(t.id)") }
    /// Opens on a board the person can see, when the home board is private to them.
    @MainActor static func url(for t: Doc, in s: AppState) -> URL { ServerConfig.production.appURL(path: "/b/\(Engine.linkBoard(s, t))/t/\(t.id)") }
}

/// The pickers: due date, snooze, labels, priority, people, another list or board (Pickers.jsx).
struct TaskPicker: View {
    let request: TaskPickerRequest
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var date: String?
    @State private var board = ""
    @State private var copying = false
    @State private var typed = ""

    static let priorities: [(value: String, label: String)] = [("urgent", "Urgent"), ("high", "High"), ("medium", "Medium"), ("low", "Low"), ("none", "No priority")]

    private var tasks: [Doc] { request.ids.compactMap { engine.state.tasks[$0] } }
    private var ids: [String] { tasks.map(\.id) }
    private var many: Bool { tasks.count > 1 }
    private var subject: String { many ? "\(tasks.count) tasks" : "“\(tasks.first?.string("title") ?? "")”" }
    /// The board the tasks share, if they do.
    private var home: Doc? { Set(tasks.map { $0.string("boardId") }).count == 1 ? tasks.first.flatMap { engine.state.boards[$0.string("boardId")] } : nil }

    var body: some View {
        switch request.kind {
        case .due: due
        case .snooze: snooze
        case .labels: TKDialog("Labels for " + subject) { labels }
        case .priority: TKDialog("Priority for " + subject) { priority }
        case .assign: TKDialog("Assign " + subject) { people }
        case .move: move
        case .place: place
        }
    }

    private func finish(_ run: () -> Void) { dismiss(); run() }

    private var due: some View {
        let today = T.todayISO()
        return TKDialog("Due date for " + subject) {
            VStack(alignment: .leading, spacing: 16) {
                FlowRow(spacing: 8) {
                    ForEach([("Today", 0), ("Tomorrow", 1), ("In 3 days", 3), ("Next week", 7)], id: \.1) { label, n in
                        TKButton(label, size: .sm) { finish { engine.bulkSetDue(ids, T.addDays(today, n), toasts: toasts) } }
                    }
                }
                TKDatePicker(value: date, shortcuts: false) { date = $0 }
            }
        } footer: {
            TKButton("Remove date", variant: .subtle, fullWidth: true) { finish { engine.bulkSetDue(ids, nil, toasts: toasts) } }
            TKButton("Set date", variant: .primary, fullWidth: true) { let d = date; finish { engine.bulkSetDue(ids, d, toasts: toasts) } }.disabled(date == nil)
        }
        .onAppear { if !many { date = tasks.first?.str("dueDate") } }
    }

    private var snooze: some View {
        let today = T.todayISO(), until = BoardSnooze.parse(typed, today: today), blank = typed.trimmingCharacters(in: .whitespaces).isEmpty
        return TKDialog("Snooze " + subject) {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(many ? "They leave" : "It leaves") your boards and My tasks until then, and you get an Inbox note when \(many ? "they come" : "it comes") back.")
                    .tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true)
                FlowRow(spacing: 8) {
                    ForEach(BoardSnooze.picks(today), id: \.label) { p in TKButton(p.label, size: .sm) { finish { engine.bulkSnooze(ids, until: p.date, toasts: toasts) } } }
                }
                TKInput("Pick a date", placeholder: "Friday, in 2 weeks, Dec 3", text: $typed, size: .md,
                        hint: blank ? nil : until.map { "Until " + T.fmtLong($0) } ?? "Type a date after today", onSubmit: { if let until { finish { engine.bulkSnooze(ids, until: until, toasts: toasts) } } })
                TKDatePicker(value: until, shortcuts: false, emptyLabel: "Or choose on the calendar") { typed = $0 }
            }
        } footer: {
            if tasks.contains(where: { BoardSnooze.isSnoozed($0, today: today) }) {
                TKButton("Unsnooze", variant: .subtle, fullWidth: true) { finish { engine.bulkSnooze(ids, until: nil, toasts: toasts) } }
            }
            TKButton(until.map { "Snooze until " + T.fmtShort($0) } ?? "Snooze", variant: .primary, fullWidth: true) { finish { engine.bulkSnooze(ids, until: until, toasts: toasts) } }.disabled(until == nil)
        }
    }

    @ViewBuilder private var labels: some View {
        if let home {
            let all = home.docs("labels")
            if all.isEmpty { note("\(home.string("name")) has no labels yet. Add them from the board’s Labels menu.") }
            VStack(spacing: 2) {
                ForEach(all, id: \.id) { l in
                    let on = tasks.allSatisfy { $0.strings("labelIds").contains(l.id) }
                    Button { engine.bulkLabel(ids, l.id, on: !on, toasts: toasts) } label: {
                        HStack(spacing: 12) {
                            TKIcon(on ? "check" : "tag", size: 15).foregroundStyle(TK.textTertiary)
                            TKTag(text: l.string("name"), tone: l.str("tone"), size: .sm)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        } else { note("These tasks are on different boards, and labels belong to a board. Select tasks from one board.") }
    }

    private var priority: some View {
        VStack(spacing: 2) {
            ForEach(Self.priorities, id: \.value) { p in
                choice(p.label, icon: "flag", selected: tasks.allSatisfy { $0.string("priority", "none") == p.value }) { finish { engine.bulkSetPriority(ids, p.value, toasts: toasts) } }
            }
        }
    }

    private var people: some View {
        let s = engine.state
        let pool = home?.str("visibility") == "private" ? home?.strings("memberIds") ?? [] : s.workspace?.strings("memberIds") ?? []
        return VStack(spacing: 2) {
            ForEach(pool.compactMap { s.users[$0] }.filter { !$0.bool("deleted") }, id: \.id) { u in
                let on = tasks.allSatisfy { $0.strings("assigneeIds").contains(u.id) }
                Button { engine.bulkAssign(ids, person: u.id, on: !on, toasts: toasts) } label: {
                    HStack(spacing: 12) {
                        TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .sm)
                        Text(u.string("name") + (u.id == s.userId ? " (you)" : "")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                        if on { TKIcon("check", size: 15).foregroundStyle(TK.textPrimary) }
                    }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(on ? TK.surfaceAccentSubtle : .clear, in: .rect(cornerRadius: 4)).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var move: some View {
        let s = engine.state
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let target = boards.first { $0.id == board } ?? boards.first { $0.id == home?.id } ?? boards.first
        let same = home != nil && target?.id == home?.id
        return TKDialog((copying ? "Copy " : "Move ") + subject, large: true) {
            VStack(alignment: .leading, spacing: 12) {
                boardSelect(boards, target)
                BoardCheckRow(label: "Copy instead of move", isOn: $copying)
                lists(target) { l in !copying && same && tasks.allSatisfy { $0.str("listId") == l } } pick: { l in
                    guard let b = target?.id else { return }
                    finish {
                        if copying { engine.bulkCopy(ids, toBoard: b, list: l, toasts: toasts) }
                        else if same { engine.bulkMove(ids, to: l, toasts: toasts) }
                        else { engine.bulkMove(ids, toBoard: b, list: l, toasts: toasts) }
                    }
                }
                if copying { small("Copies get new keys and keep the description, checklists, files, dates, and matching labels. Comments aren’t copied.") }
                else if !same { small("Comments, files, and history move with the task, and its key stays the same. Labels are matched by name.") }
            }
        }
    }

    private var place: some View {
        let s = engine.state
        let able = tasks.filter { !$0.bool("homeHidden") && !Engine.isSubtask(s, $0) }
        let boards = T.visibleBoards(s, s.userId).filter { b in !b.bool("archived") && able.contains { Engine.canPlace(s, $0, on: b.id) } }
        let target = boards.first { $0.id == board } ?? boards.first
        return TKDialog("Also show " + subject + " on…", large: true) {
            if !BoardPlan(s.workspace).isPaid {
                // Plans are bought on the web; the app only says what the plan includes.
                note("Showing one task on several boards is part of the Pro plan. Tasks already on other boards stay there.")
            } else if able.isEmpty { note("Subtasks show inside their parent, and a task whose home board is private to you can only be shown elsewhere by someone on that board.") }
            else if boards.isEmpty { note("There’s no other board to show \(many ? "them" : "it") on. \(many ? "They already show" : "It already shows") on every board you can see.") }
            else {
                VStack(alignment: .leading, spacing: 12) {
                    boardSelect(boards, target)
                    lists(target) { _ in false } pick: { l in
                        guard let b = target?.id else { return }
                        finish { engine.bulkPlace(able.map(\.id), onBoard: b, list: l, toasts: toasts) }
                    }
                    small("It’s the same task, not a copy: one title, one set of comments and one done state. It keeps its home board, and moving it on \(target?.string("name") ?? "that board") doesn’t move it there.")
                }
            }
        }
    }

    private func boardSelect(_ boards: [Doc], _ target: Doc?) -> some View {
        BoardField("Board", width: 260) {
            Menu {
                Picker("Board", selection: Binding(get: { target?.id ?? "" }, set: { board = $0 })) { ForEach(boards, id: \.id) { Text($0.string("name")).tag($0.id) } }
            } label: {
                HStack(spacing: 8) {
                    if let target { TKBoardIcon(board: target, size: .sm) }
                    Text(target?.string("name") ?? "Choose a board").tkFont(.control(14, .regular)).foregroundStyle(TK.textPrimary).lineLimit(1)
                    Spacer(minLength: 0)
                    TKIcon("chevron-down", size: 16).foregroundStyle(TK.textTertiary)
                }
                .modifier(TKFieldBox(radius: 5, padX: 12, height: 36))
            }
        }
    }

    private func lists(_ b: Doc?, selected: @escaping (String) -> Bool, pick: @escaping (String) -> Void) -> some View {
        VStack(spacing: 2) {
            ForEach((b?.strings("listOrder") ?? []).compactMap { engine.state.lists[$0] }.filter { !$0.bool("archived") }, id: \.id) { l in
                choice(l.string("name"), icon: "arrow-right", meta: b?.str("completionListId") == l.id ? "Completes tasks" : nil, selected: selected(l.id)) { pick(l.id) }
            }
        }
    }

    private func choice(_ label: String, icon: String, meta: String? = nil, selected: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 12) {
                TKIcon(selected ? "check" : icon, size: 15).foregroundStyle(selected ? TK.textPrimary : TK.textTertiary)
                Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                if let meta { Text(meta).tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(selected ? TK.surfaceAccentSubtle : .clear, in: .rect(cornerRadius: 4)).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func note(_ text: String) -> some View { Text(text).tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true) }
    private func small(_ text: String) -> some View { Text(text).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true) }
}
