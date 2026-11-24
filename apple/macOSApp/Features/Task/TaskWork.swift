import SwiftUI
import TaskeniKit

// The work itself: the description, checklists, subtasks and dependencies.

// MARK: - Description

/// The description in Markdown; Edit (or a double-click) turns it into an editor. ⌘↩ saves,
/// Esc cancels.
struct TaskDescriptionSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        let empty = task.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !empty || store.canEdit {
            Section {
                if editing {
                    VStack(alignment: .leading, spacing: 8) {
                        TextEditor(text: $draft)
                            .writingToolsBehavior(.complete)
                            .font(.body)
                            .frame(minHeight: 120, maxHeight: 360)
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .focused($focused)
                            .onKeyPress(.return, phases: .down) { press in
                                guard press.modifiers.contains(.command) else { return .ignored }
                                save()
                                return .handled
                            }
                            .onExitCommand { editing = false }
                            .accessibilityIdentifier("task.description.editor")
                        HStack {
                            Text("Markdown works: **bold**, lists, `code`, links.").font(.subheadline).foregroundStyle(Palette.secondary)
                            Spacer()
                            Button("Cancel") { editing = false }
                            Button("Save", action: save).buttonStyle(.prominent).help("Save (⌘↩)")
                        }
                        .controlSize(.small)
                    }
                } else if empty {
                    Button(action: start) {
                        VStack(alignment: .leading, spacing: 3) {
                            Label("Add a Description", lucide: "pencil").foregroundStyle(Palette.ink)
                            Text("What does done look like? Markdown works.").font(.subheadline).foregroundStyle(Palette.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("task.description.add")
                } else {
                    MarkdownText(task.description)
                        .padding(.vertical, 2)
                        .onTapGesture(count: 2) { if store.canEdit { start() } }
                        .accessibilityIdentifier("task.description")
                }
            } header: {
                HStack {
                    Text("Description")
                    Spacer()
                    if !empty, !editing, store.canEdit {
                        Button("Edit", action: start).buttonStyle(.borderless).controlSize(.small)
                            .accessibilityLabel("Edit Description")
                            .accessibilityIdentifier("task.description.edit")
                    }
                }
            }
        }
    }

    private func start() {
        draft = task.description
        editing = true
        focused = true
    }

    private func save() {
        TaskEngine.shared.setDescription(task, draft)
        editing = false
    }
}

// MARK: - Checklists

/// Each checklist as a section: tick, rename (double-click), reorder (drag, or Move Up/Down),
/// copy and delete items; rename, copy and delete the checklist; add items with Return.
struct TaskChecklistsSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc

    var body: some View {
        let lists = task.checklists
        if lists.isEmpty {
            if store.canEdit {
                Section("Checklist") {
                    TaskAddField(prompt: String(localized: "Add an Item"), id: "task.checklist.add") { TaskEngine.shared.addItem(task, to: nil, text: $0) }
                }
            }
        } else {
            ForEach(lists) { c in
                TaskChecklistSection(store: store, task: task, checklist: c, isLast: c.id == lists.last?.id)
            }
        }
    }
}

private struct TaskChecklistSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    let checklist: TaskChecklist
    let isLast: Bool
    @State private var renaming = false
    @State private var title = ""
    @State private var confirmDelete = false

    private var engine: TaskEngine { .shared }

    var body: some View {
        Section {
            if !checklist.items.isEmpty {
                ProgressView(value: Double(checklist.doneCount), total: Double(max(checklist.items.count, 1)))
                    .tint(checklist.doneCount == checklist.items.count ? Palette.success : Palette.accent)
                    .accessibilityLabel(String(localized: "\(checklist.doneCount) of \(checklist.items.count) done"))
            }
            ForEach(Array(checklist.items.enumerated()), id: \.element.id) { i, item in
                TaskChecklistItemRow(store: store, task: task, item: item, first: i == 0, last: i == checklist.items.count - 1)
            }
            .onMove { from, to in if store.canEdit { engine.moveItems(task, checklist: checklist.id, from: from, to: to) } }
            if store.canEdit {
                TaskAddField(prompt: String(localized: "Add an Item"), id: "task.checklist.add") { engine.addItem(task, to: checklist.id, text: $0) }
                if isLast {
                    Button { engine.addChecklist(task) } label: { Label("Add Checklist", lucide: "plus") }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("task.checklist.new")
                }
            }
        } header: {
            HStack(spacing: 8) {
                if renaming {
                    TextField("Checklist name", text: $title)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { engine.renameChecklist(task, checklist.id, to: title); renaming = false }
                        .onExitCommand { renaming = false }
                } else {
                    Text(checklist.title.isEmpty ? String(localized: "Checklist") : checklist.title)
                        .onTapGesture(count: 2) { if store.canEdit { title = checklist.title; renaming = true } }
                }
                Spacer()
                if !checklist.items.isEmpty {
                    Text("\(checklist.doneCount) of \(checklist.items.count)").monospacedDigit().foregroundStyle(Palette.secondary)
                        .contentTransition(.numericText(value: Double(checklist.doneCount)))
                }
                Menu {
                    Button { title = checklist.title; renaming = true } label: { Label("Rename", lucide: "pencil") }.disabled(!store.canEdit)
                    Button {
                        Clipboard.copy(checklist.plainText)
                        AppState.shared.toast = ToastMessage(text: String(localized: "Checklist copied"), icon: "copy")
                    } label: { Label("Copy as Text", lucide: "copy") }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete Checklist…", lucide: "trash") }.disabled(!store.canEdit)
                } label: {
                    Image(lucide: "ellipsis", size: 14)
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(String(localized: "\(checklist.title) options"))
            }
        }
        .debugModal(delay: 2) { if $0 == "task.checklistDelete", isLast { confirmDelete = true } }
        .confirmationDialog(String(localized: "Delete “\(checklist.title)”?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Checklist", role: .destructive) { engine.deleteChecklist(task, checklist.id) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its \(checklist.items.count) items are removed from this task.")
        }
    }
}

private struct TaskChecklistItemRow: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    let item: TaskChecklist.Item
    let first: Bool
    let last: Bool
    @State private var editing = false
    @State private var text = ""
    @State private var hovering = false
    @FocusState private var focused: Bool

    private var engine: TaskEngine { .shared }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button { engine.toggleItem(task, item) } label: {
                Icon(item.done ? "square-check" : "square", size: 16)
                    .foregroundStyle(item.done ? Palette.success : Palette.tertiary)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            }
            .buttonStyle(.plain)
            .disabled(!store.canEdit)
            .accessibilityLabel(item.text)
            .accessibilityValue(item.done ? Text("Done") : Text("Not done"))
            .accessibilityAddTraits(.isToggle)
            .accessibilityIdentifier("task.checklist.item")
            if editing {
                TextField("Item", text: $text)
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { engine.editItem(task, item, text: text); editing = false }
                    .onExitCommand { editing = false }
                    .onChange(of: focused) { _, f in if !f, editing { engine.editItem(task, item, text: text); editing = false } }
            } else {
                Text(item.text)
                    .foregroundStyle(item.done ? Palette.secondary : Palette.ink)
                    .strikethrough(item.done, color: Palette.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { startEdit() }
            }
            if hovering, store.canEdit, !editing {
                Button { engine.deleteItem(task, item) } label: { Icon("x", size: 12).foregroundStyle(Palette.secondary) }
                    .buttonStyle(.borderless)
                    .help("Delete Item")
            }
        }
        .motion(Motion.snappy, value: item.done)
        .onHover { hovering = $0 }
        .contextMenu {
            if store.canEdit {
                Button { engine.toggleItem(task, item) } label: { Label(item.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"), lucide: "circle-check") }
                Button { startEdit() } label: { Label("Edit", lucide: "pencil") }
            }
            Button {
                Clipboard.copy(item.text)
                AppState.shared.toast = ToastMessage(text: String(localized: "Copied"), icon: "copy")
            } label: { Label("Copy Text", lucide: "copy") }
            if store.canEdit {
                Divider()
                Button { engine.moveItem(task, item, by: -1) } label: { Label("Move Up", lucide: "chevron-up") }.disabled(first)
                Button { engine.moveItem(task, item, by: 1) } label: { Label("Move Down", lucide: "chevron-down") }.disabled(last)
                Divider()
                Button(role: .destructive) { engine.deleteItem(task, item) } label: { Label("Delete Item", lucide: "trash") }
            }
        }
        .accessibilityAction(named: Text("Edit")) { startEdit() }
        .accessibilityAction(named: Text("Move Up")) { engine.moveItem(task, item, by: -1) }
        .accessibilityAction(named: Text("Move Down")) { engine.moveItem(task, item, by: 1) }
        .accessibilityAction(named: Text("Delete")) { engine.deleteItem(task, item) }
    }

    private func startEdit() {
        guard store.canEdit else { return }
        text = item.text
        editing = true
        focused = true
    }
}

/// A field that adds a line on Return and stays ready for the next one.
struct TaskAddField: View {
    let prompt: String
    let id: String
    let add: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Icon("plus", size: 14).foregroundStyle(Palette.secondary).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt))
                .labelsHidden()
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit {
                    let v = text
                    text = ""
                    add(v)
                    if !v.trimmingCharacters(in: .whitespaces).isEmpty { focused = true }
                }
                .accessibilityIdentifier(id)
        }
    }
}

// MARK: - Subtasks

/// The task's subtasks (same board): tick, open in the panel, add with Return.
struct TaskSubtasksSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    @Environment(Router.self) private var router

    var body: some View {
        let engine = TaskEngine.shared
        let subs = engine.subtasks(of: task.id)
        if task.parentId == nil, !subs.isEmpty || store.canEdit {
            let done = subs.count(where: \.done)
            Section {
                if !subs.isEmpty {
                    ProgressView(value: Double(done), total: Double(max(subs.count, 1)))
                        .tint(done == subs.count ? Palette.success : Palette.accent)
                        .accessibilityLabel(String(localized: "\(done) of \(subs.count) done"))
                }
                ForEach(subs) { s in
                    TaskRefRow(task: s, showsKey: false) { engine.setDone(s, !s.done) }
                }
                if store.canEdit {
                    TaskAddField(prompt: String(localized: "Add a Subtask"), id: "task.subtask.add") { engine.addSubtask(task, title: $0) }
                }
            } header: {
                HStack {
                    Text("Subtasks")
                    Spacer()
                    if !subs.isEmpty {
                        Text("\(done) of \(subs.count)").monospacedDigit().foregroundStyle(Palette.secondary)
                            .contentTransition(.numericText(value: Double(done)))
                    }
                }
            }
        }
    }
}

/// A related task: done, title, key, due and people; click opens it in the panel.
struct TaskRefRow: View {
    let task: TaskDoc
    var showsKey = true
    var tag: (text: String, tone: String)? = nil
    var toggle: (() -> Void)? = nil
    var remove: (() -> Void)? = nil
    @Environment(Router.self) private var router
    @State private var hovering = false

    var body: some View {
        let engine = TaskEngine.shared
        HStack(spacing: 8) {
            if let toggle {
                CompletionButton(done: task.done, title: task.title, size: 15, action: toggle)
            } else {
                Icon(task.done ? "circle-check" : "circle", size: 14).foregroundStyle(task.done ? Palette.success : Palette.tertiary)
            }
            Button { router.openTask(task.ref) } label: {
                HStack(spacing: 6) {
                    Text(task.title)
                        .font(.taskName)
                        .foregroundStyle(task.done ? Palette.secondary : Palette.ink)
                        .strikethrough(task.done, color: Palette.tertiary)
                        .lineLimit(2)
                    if showsKey, !task.key.isEmpty { Text(task.key).font(.subheadline).foregroundStyle(Palette.secondary).monospacedDigit() }
                    Spacer(minLength: 4)
                    if let tag { LabelChip(name: tag.text, tone: tag.tone) }
                    if let d = task.dueDate { DueBadge(status: DueStatus(due: d, time: task.dueTime, done: task.done, today: engine.today)) }
                    if !task.assigneeIds.isEmpty { AvatarStack(names: task.assigneeIds.map(engine.name), size: 16) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(task.ref) })
            if let remove {
                Button(action: remove) { Icon("x", size: 12).foregroundStyle(Palette.secondary) }
                    .buttonStyle(.borderless)
                    .opacity(hovering ? 1 : 0.35)
                    .help("Remove")
                    .accessibilityLabel(String(localized: "Remove \(task.title)"))
            }
        }
        .onHover { hovering = $0 }
        .contextMenu {
            Button { router.openTask(task.ref) } label: { Label("Open", lucide: "panel-right") }
            Button { router.openTaskPage(task.ref) } label: { Label("Open as Page", lucide: "maximize-2") }
            if let toggle { Button(action: toggle) { Label(task.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"), lucide: "circle-check") } }
            if let remove { Divider(); Button(role: .destructive, action: remove) { Label("Remove", lucide: "x") } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Open")) { router.openTask(task.ref) }
    }
}

// MARK: - Dependencies

/// "Blocked by" (add and remove) and "Blocking" (read-only, set on the other task).
struct TaskDependenciesSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    @State private var adding = false

    var body: some View {
        let engine = TaskEngine.shared
        let blockers = engine.blockers(of: task)
        let blocking = engine.blocking(task)
        if !blockers.isEmpty || !blocking.isEmpty || store.canEdit {
            Section {
                ForEach(blockers) { b in
                    TaskRefRow(task: b, tag: (b.done ? String(localized: "Done") : String(localized: "Blocked by"), b.done ? "green" : "amber"),
                               remove: store.canEdit ? { engine.removeBlocker(task, b) } : nil)
                }
                ForEach(blocking) { b in
                    TaskRefRow(task: b, tag: (String(localized: "Blocking"), "gray"))
                }
                if blockers.isEmpty && blocking.isEmpty {
                    Text("Nothing blocks this task.").foregroundStyle(Palette.secondary)
                }
            } header: {
                HStack {
                    Text("Dependencies")
                    Spacer()
                    if store.canEdit {
                        Button { adding = true } label: { Label("Add Blocker", lucide: "plus") }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                            .popover(isPresented: $adding, arrowEdge: .bottom) { TaskBlockerPicker(task: task) { adding = false } }
                            .debugModal(delay: 2) { if $0 == "task.blocker" { adding = true } }
                            .accessibilityIdentifier("task.addBlocker")
                    }
                }
            }
        }
    }
}

/// The tasks on this board that could block this one, to search and pick.
private struct TaskBlockerPicker: View {
    let task: TaskDoc
    let close: () -> Void
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        let engine = TaskEngine.shared
        let all = engine.blockerCandidates(for: task).filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.key.localizedCaseInsensitiveContains(query) }
        VStack(alignment: .leading, spacing: 6) {
            Text("Blocked By").font(.dialogHeading)
            TextField("Find a Task", text: $query).textFieldStyle(.roundedBorder).focused($focused)
            ScrollView {
                VStack(spacing: 1) {
                    ForEach(all.prefix(40)) { c in
                        Button {
                            engine.addBlocker(engine.task(task.id) ?? task, c)
                            close()
                        } label: {
                            HStack(spacing: 8) {
                                Icon(c.done ? "circle-check" : "circle", size: 13).foregroundStyle(c.done ? Palette.success : Palette.tertiary)
                                Text(c.title).lineLimit(1)
                                Spacer(minLength: 8)
                                Text(c.key).font(.subheadline).foregroundStyle(Palette.secondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .rowHighlight()
                    }
                    if all.isEmpty { Text("No other tasks on this board.").foregroundStyle(Palette.secondary).padding(8) }
                }
            }
            .frame(maxHeight: 260)
        }
        .padding(10)
        .frame(width: 300)
        .onAppear { focused = true }
    }
}
