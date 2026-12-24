import SwiftUI
import TaskeniKit

/// `DS.EditableDescription`: prose until tapped, then a field with Save and Cancel.
struct TaskDescription: View {
    let page: TaskPage
    let t: Doc
    @State private var draft: String?
    @State private var focused = false

    var body: some View {
        let text = t.string("description")
        VStack(alignment: .leading, spacing: 12) {
            Text("Description").tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
            if draft != nil {
                VStack(alignment: .leading, spacing: 8) {
                    TaskTextView(text: Binding { draft ?? "" } set: { draft = $0 }, focused: $focused, minLines: 5, maxLines: 18, label: "Description", onSubmit: save)
                        .padding(.vertical, 12).modifier(TKFieldBox(focused: focused, radius: 5, padX: 12))
                    HStack(spacing: 8) {
                        TKButton("Save", variant: .primary, size: .sm, action: save)
                        TKButton("Cancel", variant: .subtle, size: .sm) { draft = nil; focused = false }
                    }
                }
            } else {
                Group {
                    if text.isEmpty {
                        Text("Add a description. What does done look like? Markdown works.").tkFont(.body).foregroundStyle(TK.textPlaceholder)
                    } else {
                        TaskMarkdownView(text: text, names: names, onToggle: { line, on in
                            page.edit { TaskOps.patch(&$0, t.id, ["description": .string(TaskMarkdown.toggle(text, line: line, checked: on))]) }
                        })
                    }
                }
                .padding(.vertical, 12)
                .frame(maxWidth: 560, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture(perform: start)
                .accessibilityElement(children: text.isEmpty ? .combine : .contain)
                .accessibilityAction(named: Text("Edit description"), start)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var names: [String] { TaskOps.people(page.state, board: page.board).compactMap { $0.string("name").split(separator: " ").first.map(String.init) } }
    private func start() { draft = t.string("description"); focused = true }

    private func save() {
        guard let d = draft else { return }
        draft = nil
        focused = false
        if d != t.string("description") { page.scoped(["description": .string(d)], "updated the description") }
    }
}

/// Subtasks: progress, the rows, adding one, and the way back to a parent.
struct TaskSubtasks: View {
    let page: TaskPage
    let t: Doc
    let s: AppState
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        let subs = TaskOps.subtasks(s, of: t.id), done = subs.count { $0.bool("done") }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("Subtasks").tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                if !subs.isEmpty { Text("\(done) of \(subs.count) done").tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            .padding(.bottom, 12)
            if !subs.isEmpty { TKProgressBar(value: Double(done), max: Double(subs.count), height: 4, label: "Subtasks done").padding(.bottom, 12) }
            VStack(spacing: 0) {
                ForEach(subs, id: \.id) { row($0) }
                HStack(spacing: 8) {
                    TKIcon("plus", size: 15).foregroundStyle(TK.textTertiary)
                    TextField("New subtask title", text: $draft, prompt: Text("Add a subtask").foregroundStyle(TK.textPlaceholder))
                        .tkFont(.control(16, .regular)).foregroundStyle(TK.textPrimary).focused($focused).submitLabel(.done)
                        .onSubmit { add(); focused = true }
                    if !draft.trimmingCharacters(in: .whitespaces).isEmpty { TKButton("Add", variant: .primary, size: .sm, action: add) }
                }
                .padding(.vertical, 8).padding(.trailing, 8).padding(.leading, 12).frame(minHeight: 46)
                .contentShape(.rect).onTapGesture { focused = true }
            }
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
            if let p = TaskOps.parent(s, t) {
                Button { page.open(p) } label: { Text("Subtask of \(p.string("title"))").underline().tkFont(.meta).foregroundStyle(TK.textSecondary).multilineTextAlignment(.leading) }
                    .buttonStyle(.plain).tkHitSlop().padding(.top, 8)
            }
        }
    }

    private func row(_ st: Doc) -> some View {
        let done = st.bool("done"), title = st.string("title")
        let who = st.strings("assigneeIds").compactMap { s.users[$0]?.string("name").split(separator: " ").first.map(String.init) }.joined(separator: ", ")
        let meta = [who, st.str("dueDate").map { T.fmtShort($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(spacing: 12) {
            TKCheckbox(checked: done, size: 16, label: (done ? "Reopen " : "Complete ") + title) { page.toggleDone(st.id) }
            Button { page.open(st) } label: {
                HStack(spacing: 12) {
                    Text(title).tkFont(.bodySm).strikethrough(done).foregroundStyle(done ? TK.textTertiary : TK.textPrimary).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !meta.isEmpty { Text(meta).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1) }
                }
                .frame(minHeight: 40).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        .contextMenu { TaskRowMenu(page: page, task: st) }
    }

    private func add() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        page.edit { s in
            Engine.addTask(&s, board: t.string("boardId"), list: t.string("listId"), title: title, extra: ["parentId": .string(t.id)])
            TaskOps.log(&s, t.id, "added subtask \"\(title)\"")
        }
        draft = ""
    }
}

/// Holding a subtask or a linked task: the quick actions of its own menu.
struct TaskRowMenu: View {
    let page: TaskPage
    let task: Doc

    var body: some View {
        Button("Open", systemImage: "arrow.up.right") { page.open(task) }
        Button(task.bool("done") ? "Mark incomplete" : "Mark complete", systemImage: "checkmark.circle") { page.toggleDone(task.id) }
        Button("Copy link", systemImage: "link") { page.copy(AppModel.shared.server.appURL(path: "/b/\(task.string("boardId"))/t/\(task.id)").absoluteString, "Link copied") }
        Divider()
        Button("Archive", systemImage: "archivebox") {
            page.engine.finish("Task archived", toasts: page.toasts) { TaskOps.patch(&$0, task.id, ["archived": true], log: "archived this task") }
        }
    }
}

/// Dependencies: what blocks this task and what it blocks.
struct TaskDependencies: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        let blockedBy = t.strings("blockedBy")
        let live = s.tasks.values.filter { !$0.bool("archived") }
        let blockers = blockedBy.compactMap { s.tasks[$0] }.filter { !$0.bool("archived") }
        let blocking = live.filter { $0.strings("blockedBy").contains(t.id) }.sorted { $0.string("title") < $1.string("title") }
        let taken = Set(blockedBy + blocking.map(\.id) + [t.id])
        let candidates = live.filter { $0.str("boardId") == t.str("boardId") && !taken.contains($0.id) }
            .sorted { $0.bool("done") != $1.bool("done") ? !$0.bool("done") : $0.string("title").localizedCompare($1.string("title")) == .orderedAscending }.prefix(40)
        TaskSection("Dependencies") {
            VStack(alignment: .leading, spacing: 8) {
                if blockers.isEmpty && blocking.isEmpty { TaskDashed(text: "Nothing blocks this task.", padY: 12) }
                ForEach(blockers, id: \.id) { row("Blocked by", $0, tone: "amber", removable: true) }
                ForEach(blocking, id: \.id) { row("Blocking", $0, tone: "gray", removable: false) }
            }
        } trailing: {
            Menu {
                if candidates.isEmpty { Button("No other tasks on this board") {}.disabled(true) }
                ForEach(candidates, id: \.id) { x in
                    Button(x.string("title"), systemImage: x.bool("done") ? "checkmark.circle" : "list.bullet") {
                        page.edit { TaskOps.patch(&$0, t.id, ["blockedBy": .strings(blockedBy + [x.id])], log: "marked this blocked by " + TaskOps.name(s, x)) }
                    }
                }
            } label: { TaskTrigger(text: "Add blocker", lead: "plus") }
                .buttonStyle(.plain).tkHitSlop()
        }
    }

    private func row(_ rel: String, _ x: Doc, tone: String, removable: Bool) -> some View {
        HStack(spacing: 12) {
            Button { page.open(x) } label: {
                HStack(spacing: 12) {
                    Text(rel).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize()
                    Text(x.string("title")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    TKTag(text: x.bool("done") ? "Done" : "Open", tone: x.bool("done") ? "leaf" : tone, size: .sm)
                }
                .frame(minHeight: 40).contentShape(.rect)
            }
            .buttonStyle(.plain)
            if removable {
                TKIconButton("x", label: "Remove dependency", size: .sm) {
                    page.edit { TaskOps.patch(&$0, t.id, ["blockedBy": .strings(t.strings("blockedBy").filter { $0 != x.id })], log: "removed blocker " + TaskOps.name(s, x)) }
                }
            }
        }
        .padding(.leading, 12).padding(.trailing, removable ? 4 : 12)
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .contextMenu { TaskRowMenu(page: page, task: x) }
    }
}

/// Time: tracked of estimated, the timer, and the latest entries.
struct TaskTime: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        let logs = t.docs("timeLogs").sorted { ($0.num("at") ?? 0) > ($1.num("at") ?? 0) }
        let tracked = TaskNumbers.logged(t), estimate = t.num("estimate") ?? 0
        let subs = TaskOps.subtasks(s, of: t.id), roll = TaskNumbers.rollup(subs, fields: [])
        VStack(alignment: .leading, spacing: 0) {
            TaskSpringRow {
                Text("Time").tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                Text(TaskNumbers.fmtMins(tracked) + " tracked" + (estimate > 0 ? " of \(TaskNumbers.fmtMins(estimate)) estimated" : "")).tkFont(.meta).foregroundStyle(TK.textTertiary)
                if roll.estimate > 0 || roll.logged > 0 {
                    Text("+ " + [roll.logged > 0 ? TaskNumbers.fmtMins(roll.logged) + " tracked" : "", roll.estimate > 0 ? TaskNumbers.fmtMins(roll.estimate) + " estimated" : ""]
                        .filter { !$0.isEmpty }.joined(separator: ", ") + " in subtasks").tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
                TaskSpring()
                TKButton(estimate > 0 ? "Estimate " + TaskNumbers.fmtMins(estimate) : "Add estimate", variant: .subtle, size: .sm) { page.show(.estimate) }
                TKButton("Log time", icon: "plus", variant: .subtle, size: .sm) { page.show(.logTime) }
                TaskTimerButton(page: page, startedAt: TaskOps.timer(t, of: s.userId))
            }
            .padding(.bottom, 12)
            if estimate > 0 { TKProgressBar(value: min(100, (tracked / estimate * 100).rounded()), label: "Time tracked") }
            ForEach(logs.prefix(6), id: \.id) { entry($0) }
        }
    }

    private func entry(_ l: Doc) -> some View {
        let mine = l.str("userId") == s.userId, billable = l.bool("billable")
        return HStack(spacing: 12) {
            Text(TaskNumbers.fmtMins(l.num("minutes"))).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).frame(minWidth: 64, alignment: .leading)
            Text((s.users[l.string("userId")]?.string("name") ?? "Someone") + " · " + T.relTime(l.num("at") ?? 0)).tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if mine {
                Button { page.edit { TaskOps.toggleBillable(&$0, t.id, entry: l.id) } } label: {
                    Text(billable ? "Billable" : "Not billable").tkFont(.labelSm).foregroundStyle(billable ? TK.textPrimary : TK.textTertiary)
                        .padding(.horizontal, 8).frame(minHeight: 24)
                        .background(billable ? TK.surfaceMuted : .clear, in: .rect(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(billable ? TK.borderStrong : TK.borderSubtle, lineWidth: 1))
                        .fixedSize()
                }
                .buttonStyle(.plain).tkHitSlop()
                .accessibilityHint(Text(billable ? "Marks this entry not billable" : "Marks this entry billable"))
                TKIconButton("trash", label: "Remove entry", size: .sm) { page.edit { TaskOps.removeTime(&$0, t.id, entry: l.id) } }
            } else if billable {
                Text("Billable").tkFont(.labelSm).foregroundStyle(TK.textTertiary).fixedSize()
            }
        }
        .frame(minHeight: 34)
    }
}

/// Start timer, or "Stop · 12m" counting while it runs.
private struct TaskTimerButton: View {
    let page: TaskPage
    let startedAt: Double?

    var body: some View {
        if let startedAt {
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
                let mins = max(0, ((ctx.date.timeIntervalSince1970 * 1000 - startedAt) / 60_000).rounded())
                TKButton("Stop · " + TaskNumbers.fmtMins(mins), icon: "clock", variant: .primary, size: .sm, action: page.toggleTimer)
            }
        } else {
            TKButton("Start timer", icon: "clock", size: .sm, action: page.toggleTimer)
        }
    }
}

/// Checklists: rename, tick, edit, reorder, delete, add.
struct TaskChecklists: View {
    let page: TaskPage
    let t: Doc
    @State private var renaming: (id: String, text: String)?
    @State private var editing: (id: String, text: String)?
    @State private var adding: [String: String] = [:]

    var body: some View {
        let lists = t.docs("checklists")
        TaskSection("Checklists") {
            VStack(alignment: .leading, spacing: 20) {
                if lists.isEmpty { TaskDashed(text: "No checklists yet. Add one to break this task into steps.") }
                ForEach(lists, id: \.id) { checklist($0) }
            }
        } trailing: {
            TKButton("Add checklist", icon: "plus", variant: .subtle, size: .sm) { page.edit { TaskOps.addChecklist(&$0, t.id) } }
        }
    }

    private func field(_ label: String, _ text: Binding<String>, placeholder: String = "", submit: @escaping () -> Void) -> some View {
        TextField(label, text: text, prompt: Text(placeholder).foregroundStyle(TK.textPlaceholder)).tkFont(.control(16, .regular)).foregroundStyle(TK.textPrimary)
            .submitLabel(.done).onSubmit(submit).modifier(TKFieldBox(radius: 4, padX: 12, height: 36))
    }

    private func checklist(_ cl: Doc) -> some View {
        let items = cl.docs("items"), done = items.count { $0.bool("done") }, name = cl.string("title")
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if renaming?.id == cl.id {
                    field("Checklist name", Binding { renaming?.text ?? "" } set: { renaming?.text = $0 }) { rename(cl) }
                    TKIconButton("check", label: "Save checklist name", variant: .primary, size: .sm) { rename(cl) }
                } else {
                    Button { renaming = (cl.id, name) } label: { Text(name).tkFont(.control(13)).foregroundStyle(TK.textPrimary).multilineTextAlignment(.leading) }
                        .buttonStyle(.plain).tkHitSlop().accessibilityHint(Text("Renames the checklist"))
                    Text(items.isEmpty ? "No items yet" : "\(done) of \(items.count) done").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    Spacer(minLength: 0)
                    TKIconButton("trash", label: "Delete checklist", size: .sm) {
                        page.ask(TKConfirm(title: "Delete this checklist?", message: "\(name) and its \(items.count) items will be removed from this task.", action: "Delete checklist") {
                            page.edit { s in
                                TaskOps.patch(&s, t.id, ["checklists": .docs((s.tasks[t.id]?.docs("checklists") ?? []).filter { $0.id != cl.id })], log: "deleted the checklist " + name)
                            }
                        })
                    }
                }
            }
            TKProgressBar(value: Double(done), max: Double(max(1, items.count)), height: 4, label: name)
            VStack(spacing: 2) { ForEach(Array(items.enumerated()), id: \.element.id) { i, it in item(cl, it, first: i == 0, last: i == items.count - 1) } }
            HStack(spacing: 8) {
                field("Add an item", Binding { adding[cl.id] ?? "" } set: { adding[cl.id] = $0 }, placeholder: "Add an item") { add(cl) }
                TKButton("Add", size: .sm) { add(cl) }
            }
        }
        .padding(16)
        .background(TK.surfaceSubtle, in: .rect(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }

    private func item(_ cl: Doc, _ it: Doc, first: Bool, last: Bool) -> some View {
        let done = it.bool("done"), text = it.string("text")
        let toggle = { page.edit { TaskOps.toggleItem(&$0, t.id, cl.id, it.id) } }
        let move = { (by: Int) in page.edit { TaskOps.moveItem(&$0, t.id, cl.id, it.id, by: by) } }
        let remove = { change(cl) { items in items.removeAll { $0.id == it.id } } }
        return HStack(spacing: 8) {
            TKCheckbox(checked: done, label: text, toggle: toggle)
            if editing?.id == it.id {
                field("Item", Binding { editing?.text ?? "" } set: { editing?.text = $0 }) { save(cl, it) }
                TKIconButton("check", label: "Save item", variant: .primary, size: .sm) { save(cl, it) }
                TKIconButton("x", label: "Cancel", size: .sm) { editing = nil }
            } else {
                Button { editing = (it.id, text) } label: {
                    Text(text).tkFont(.bodySm).strikethrough(done).foregroundStyle(done ? TK.textTertiary : TK.textPrimary)
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityHint(Text("Edits the item"))
                HStack(spacing: 8) {
                    TKIconButton("chevron-up", label: "Move item up", size: .sm) { move(-1) }.disabled(first).opacity(first ? 0.45 : 1)
                    TKIconButton("chevron-down", label: "Move item down", size: .sm) { move(1) }.disabled(last).opacity(last ? 0.45 : 1)
                    TKIconButton("x", label: "Delete item", size: .sm, action: remove)
                }
            }
        }
        .padding(.vertical, 4).padding(.horizontal, 2)
        .contextMenu {
            Button(done ? "Mark not done" : "Mark done", systemImage: "checkmark.circle", action: toggle)
            Button("Edit", systemImage: "pencil") { editing = (it.id, text) }
            Button("Copy text", systemImage: "doc.on.doc") { page.copy(text, "Copied") }
            Divider()
            Button("Move up", systemImage: "chevron.up") { move(-1) }.disabled(first)
            Button("Move down", systemImage: "chevron.down") { move(1) }.disabled(last)
            Divider()
            Button("Delete item", systemImage: "trash", role: .destructive, action: remove)
        }
    }

    private func change(_ cl: Doc, _ edit: @escaping (inout [Doc]) -> Void) {
        page.edit { s in TaskOps.editChecklist(&s, t.id, cl.id) { c in var items = c.docs("items"); edit(&items); c["items"] = .docs(items) } }
    }

    private func rename(_ cl: Doc) {
        let v = (renaming?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = nil
        if !v.isEmpty { page.edit { TaskOps.editChecklist(&$0, t.id, cl.id) { $0["title"] = .string(v) } } }
    }

    private func save(_ cl: Doc, _ it: Doc) {
        let v = (editing?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        editing = nil
        if !v.isEmpty { change(cl) { items in if let i = items.firstIndex(where: { $0.id == it.id }) { items[i]["text"] = .string(v) } } }
    }

    private func add(_ cl: Doc) {
        let v = (adding[cl.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        change(cl) { $0.append(["id": .string(UID.make("ci")), "text": .string(v), "done": false]) }
        adding[cl.id] = ""
    }
}
