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
        case .work(let kind): WorkPicker(kind: kind, ids: [page.id])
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
