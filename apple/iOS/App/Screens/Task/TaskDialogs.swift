import SwiftUI
import TaskeniKit

/// The dialog for a `TaskSheet`.
struct TaskSheetView: View {
    let page: TaskPage
    let sheet: TaskSheet

    var body: some View {
        switch sheet {
        case .scope(let patch, let label):
            TaskScopeDialog(title: "Change this occurrence or the series?", description: nil, close: close) { future in page.applyScoped(patch, label, future: future) }
        case .reschedule(let iso):
            TaskScopeDialog(title: "Reschedule this occurrence or the series?", description: "Only this occurrence moves.", close: close) { future in page.reschedule(iso, future: future) }
        case .repeats(let rule): TaskRepeatsDialog(engine: page.engine, toasts: page.toasts, taskId: page.id, start: rule, close: close)
        case .logTime:
            TaskDurationDialog(title: "Log time", description: "How long did you spend? For example 45m, 1h 30m, or 2h.", initial: "", action: "Log time", allowEmpty: false, close: close) { m in
                page.edit { TaskOps.logTime(&$0, page.id, minutes: m) }
            }
        case .estimate:
            let e = page.task?.num("estimate") ?? 0
            TaskDurationDialog(title: "Estimate", description: "How long should this take? Leave empty to clear it.", initial: e > 0 ? TaskNumbers.fmtMins(e) : "",
                               action: "Save estimate", allowEmpty: true, close: close) { m in page.edit { TaskOps.setEstimate(&$0, page.id, minutes: m) } }
        case .move: TaskMoveDialog(page: page, close: close)
        case .place: TaskPlaceDialog(page: page, close: close)
        case .snooze: TaskSnoozeDialog(page: page, close: close)
        case .labels: TaskLabelsDialog(page: page, close: close)
        case .completion: TaskCompletionDialog(page: page, close: close)
        }
    }

    private func close() { page.sheet = nil }
}

/// This occurrence, or this and future ones.
private struct TaskScopeDialog: View {
    let title: String
    let description: String?
    let close: () -> Void
    let choose: (Bool) -> Void

    var body: some View {
        TKDialog(title, description: description) { EmptyView() } footer: {
            TaskFooter {
                TKButton("Cancel", variant: .subtle, fullWidth: true, action: close)
                TKButton("This occurrence", fullWidth: true) { close(); choose(false) }
                TKButton("This and future", variant: .primary, fullWidth: true) { close(); choose(true) }
            }
        }
    }
}

private struct TaskDurationDialog: View {
    let title: String
    let description: String
    let initial: String
    let action: String
    let allowEmpty: Bool
    let close: () -> Void
    let done: (Int) -> Void
    @State private var text = ""
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        TKDialog(title, description: description) {
            TKInput("Duration", placeholder: "1h 30m", text: $text, error: error, onSubmit: save).focused($focused)
        } footer: {
            TaskFooter {
                TKButton("Cancel", variant: .subtle, fullWidth: true, action: close)
                TKButton(action, variant: .primary, fullWidth: true, action: save)
            }
        }
        .onAppear { text = initial; focused = true }
        .onChange(of: text) { error = nil }
    }

    private func save() {
        let m = TaskNumbers.parseDuration(text), blank = text.trimmingCharacters(in: .whitespaces).isEmpty
        if m == 0 && !(allowEmpty && blank) { error = "Enter a duration such as 45m or 1h 30m"; return }
        close()
        done(m)
    }
}

/// `Choice` in Pickers.jsx.
private struct TaskChoice: View {
    let label: String
    var meta: String?
    var selected = false
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 12) {
                TKIcon(selected ? "check" : "arrow-right", size: 15).foregroundStyle(selected ? TK.textPrimary : TK.textTertiary)
                Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                if let meta { Text(meta).tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            .padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 36)
            .background(selected ? TK.surfaceAccentSubtle : .clear, in: .rect(cornerRadius: 4)).contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A board choice with its tile (`DS.Select` with board options).
struct TaskBoardSelect: View {
    var label = "Board"
    let boards: [Doc]
    @Binding var selection: String

    var body: some View {
        let b = boards.first { $0.id == selection }
        VStack(alignment: .leading, spacing: 8) {
            Text(label).tkFont(.label).foregroundStyle(TK.textSecondary)
            Menu {
                Picker(label, selection: $selection) { ForEach(boards, id: \.id) { Text($0.string("name")).tag($0.id) } }
            } label: {
                HStack(spacing: 8) {
                    if let b { TKBoardIcon(board: b, size: .sm) }
                    Text(b?.string("name") ?? "Choose a board").tkFont(.control(14, .regular)).foregroundStyle(b == nil ? TK.textPlaceholder : TK.textPrimary).lineLimit(1)
                    Spacer(minLength: 0)
                    TKIcon("chevron-down", size: 16).foregroundStyle(TK.textTertiary)
                }
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
                .tkShadow(.xs).contentShape(.rect)
            }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityLabel(Text(label)).accessibilityValue(Text(b?.string("name") ?? ""))
        }
        .frame(maxWidth: 260, alignment: .leading)
    }
}

private func openLists(_ s: AppState, _ b: Doc?) -> [Doc] {
    (b?.strings("listOrder") ?? []).compactMap { s.lists[$0] }.filter { !$0.bool("archived") }
}

/// "Move or copy to another board…" (Pickers.jsx `move`).
private struct TaskMoveDialog: View {
    let page: TaskPage
    let close: () -> Void
    @State private var board = ""
    @State private var copy = false

    var body: some View {
        let s = page.state, t = page.task ?? [:], target = s.boards[board], same = board == t.str("boardId")
        TKDialog((copy ? "Copy " : "Move ") + "“\(t.string("title"))”", large: true) {
            VStack(alignment: .leading, spacing: 12) {
                TaskBoardSelect(boards: T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }, selection: $board)
                TaskCheck(label: "Copy instead of move", checked: copy) { copy.toggle() }.frame(minHeight: 36)
                VStack(spacing: 2) {
                    ForEach(openLists(s, target), id: \.id) { l in
                        TaskChoice(label: l.string("name"), meta: target?.str("completionListId") == l.id ? "Completes tasks" : nil, selected: !copy && same && t.str("listId") == l.id) {
                            close()
                            page.moveOrCopy(toBoard: board, list: l.id, copy: copy)
                        }
                    }
                }
                if copy { TaskNoteText("Copies get new keys and keep the description, checklists, files, dates, and matching labels. Comments aren’t copied.") } else if !same {
                    TaskNoteText("Comments, files, and history move with the task, and its key stays the same. Labels are matched by name.")
                }
            }
        }
        .onAppear { if board.isEmpty { board = t.string("boardId") } }
    }
}

private struct TaskNoteText: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true) }
}

/// "Also show on…" (Pickers.jsx `place`).
private struct TaskPlaceDialog: View {
    let page: TaskPage
    let close: () -> Void
    @State private var board = ""

    var body: some View {
        let s = page.state, t = page.task ?? [:], boards = TaskOps.placeBoards(s, t)
        let target = boards.first { $0.id == board } ?? boards.first
        let able = TaskOps.parent(s, t) == nil && !t.bool("homeHidden")
        TKDialog("Also show “\(t.string("title"))” on…", large: true) {
            if !TaskOps.planHasPlacements(s) {
                text("Showing one task on several boards is part of the Pro plan. Tasks already on other boards stay there.")
            } else if !able {
                text("Subtasks show inside their parent, and a task whose home board is private to you can only be shown elsewhere by someone on that board.")
            } else if let target {
                VStack(alignment: .leading, spacing: 12) {
                    TaskBoardSelect(boards: boards, selection: Binding { target.id } set: { board = $0 })
                    VStack(spacing: 2) {
                        ForEach(openLists(s, target), id: \.id) { l in
                            TaskChoice(label: l.string("name"), meta: target.str("completionListId") == l.id ? "Completes tasks" : nil) { close(); page.place(on: target.id, list: l.id) }
                        }
                    }
                    TaskNoteText("It’s the same task, not a copy: one title, one set of comments and one done state. It keeps its home board, and moving it on \(target.string("name")) doesn’t move it there.")
                }
            } else {
                text("There’s no other board to show it on. It already shows on every board you can see.")
            }
        }
    }

    private func text(_ s: String) -> some View { Text(s).tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true) }
}

/// "Snooze until…" (Pickers.jsx `snooze`).
private struct TaskSnoozeDialog: View {
    let page: TaskPage
    let close: () -> Void
    @State private var text = ""
    @State private var calendar = false

    var body: some View {
        let t = page.task ?? [:], today = T.todayISO(), date = TaskOps.parseSnooze(text, today: today)
        let go = { (iso: String?) in close(); page.snooze(iso) }
        TKDialog("Snooze “\(t.string("title"))”") {
            VStack(alignment: .leading, spacing: 16) {
                Text("It leaves your boards and My tasks until then, and you get an Inbox note when it comes back.").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                FlowRow(spacing: 8) { ForEach(TaskOps.snoozePicks(today), id: \.label) { q in TKButton(q.label, size: .sm) { go(q.date) } } }
                TKInput("Pick a date", placeholder: "Friday, in 2 weeks, Dec 3", text: $text,
                        hint: text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : date.map { "Until " + T.fmtLong($0) } ?? "Type a date after today",
                        onSubmit: { if let date { go(date) } })
                VStack(alignment: .leading, spacing: 8) {
                    Text("Or choose on the calendar").tkFont(.label).foregroundStyle(TK.textSecondary)
                    Button { calendar = true } label: {
                        HStack(spacing: 8) {
                            TKIcon("calendar", size: 16).foregroundStyle(TK.textTertiary)
                            Text(date.map { T.fmtLong($0) } ?? "Choose a date").tkFont(.control(16, .regular)).foregroundStyle(date == nil ? TK.textPlaceholder : TK.textPrimary)
                            Spacer(minLength: 0)
                        }
                        .modifier(TKFieldBox())
                    }
                    .buttonStyle(.plain)
                    .tkPopover(isPresented: $calendar, width: 300) {
                        TKDatePicker(value: date, shortcuts: false) { iso in if iso > today { text = iso; calendar = false } }
                    }
                }
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if TaskOps.isSnoozed(t) { TKButton("Unsnooze", variant: .subtle, size: .sm) { go(nil) } }
                    TKButton(date.map { "Snooze until " + T.fmtShort($0) } ?? "Snooze", variant: .primary, size: .sm) { go(date) }.disabled(date == nil)
                }
            }
        }
    }
}

/// "Board labels" (`openLabelEditor`): rename, clear to delete, add.
private struct TaskLabelsDialog: View {
    let page: TaskPage
    let close: () -> Void
    @State private var drafts: [String: String] = [:]
    @State private var new = ""

    var body: some View {
        let labels = page.board.docs("labels")
        let name = { (l: Doc) in drafts[l.id] ?? l.string("name") }
        let kept = labels.map { l -> Doc in ["id": .string(l.id), "name": .string(name(l))] }.filter { !$0.string("name").trimmingCharacters(in: .whitespaces).isEmpty }
        let problem = { (l: Doc) -> String? in
            name(l).trimmingCharacters(in: .whitespaces) == l.string("name").trimmingCharacters(in: .whitespaces) ? nil : TaskOps.labelProblem(name(l), kept, selfId: l.id)
        }
        let newProblem = TaskOps.labelProblem(new, kept)
        TKDialog("Board labels", description: "Clear a name to delete that label.") {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(labels.enumerated()), id: \.element.id) { i, l in
                    TKInput("Label \(i + 1)", placeholder: "", text: Binding { name(l) } set: { drafts[l.id] = $0 }, error: problem(l))
                }
                TKInput("Add a label", placeholder: "Label name", text: $new, error: newProblem)
            }
        } footer: {
            TaskFooter {
                TKButton("Cancel", variant: .subtle, fullWidth: true, action: close)
                TKButton("Save labels", variant: .primary, fullWidth: true) { save(labels.map { ($0, name($0).trimmingCharacters(in: .whitespacesAndNewlines)) }) }
                    .disabled(newProblem != nil || labels.contains { problem($0) != nil })
            }
        }
    }

    private func save(_ labels: [(Doc, String)]) {
        let bid = page.board.id, added = new.trimmingCharacters(in: .whitespacesAndNewlines)
        var next = labels.filter { !$0.1.isEmpty }.map { l, n -> Doc in var l = l; l["name"] = .string(n); return l }
        let gone = Set(labels.filter { $0.1.isEmpty }.map(\.0.id))
        if !added.isEmpty { next.append(["id": .string(UID.make("lb")), "name": .string(added), "tone": .string(TaskOps.nextLabelTone(next))]) }
        close()
        page.edit { s in
            s.boards[bid]?["labels"] = .docs(next)
            guard !gone.isEmpty else { return }
            for (id, t) in s.tasks where !gone.isDisjoint(with: t.strings("labelIds")) { s.tasks[id]?["labelIds"] = .strings(t.strings("labelIds").filter { !gone.contains($0) }) }
        }
        page.toast("Labels saved", tone: .success)
    }
}

/// "Completion list" (`openCompletionPicker`).
private struct TaskCompletionDialog: View {
    let page: TaskPage
    let close: () -> Void

    var body: some View {
        let b = page.board
        TKDialog("Completion list", description: "Tasks moved here are marked done.") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Completion list").tkFont(.label).foregroundStyle(TK.textSecondary)
                TKSelect(options: openLists(page.state, b).map { ($0.id, $0.string("name")) },
                         selection: Binding { b.string("completionListId") } set: { v in page.edit { $0.boards[b.id]?["completionListId"] = .string(v) } }, placeholder: "Choose a list")
            }
        } footer: { TaskFooter { TKButton("Done", variant: .primary, fullWidth: true, action: close) } }
    }
}
