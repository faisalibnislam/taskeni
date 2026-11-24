import SwiftUI
import TaskeniKit

/// The List view: a system list grouped by list, in the chosen sort. Click selects (the panel shows
/// the task), ⌘/⇧-click select several, double-click or Return opens the page. Rows drag between
/// lists when sorted by list order.
struct BoardListMode: View {
    let model: BoardModel
    @State private var folded: Set<String> = []
    @State private var adding: String?
    @State private var draft = ""
    @FocusState private var addFocus: Bool

    var body: some View {
        let groups = model.listGroups()
        List(selection: selection) {
            ForEach(groups, id: \.list.id) { group in
                Section(isExpanded: Binding(get: { !folded.contains(group.list.id) }, set: { open in
                    if open { folded.remove(group.list.id) } else { folded.insert(group.list.id) }
                })) {
                    ForEach(group.tasks) { t in
                        BoardListModeRow(model: model, task: t)
                            .tag(t.id)
                            .draggable(TaskDragItem(t, boardId: model.boardId))
                    }
                    .dropDestination(for: TaskDragItem.self) { items, index in
                        guard model.sort == .list else {
                            // Sorted another way the rows have no places to drop between: to the list's end.
                            model.receive(items, list: group.list.id)
                            return
                        }
                        model.receive(items, list: group.list.id, index: index)
                    }
                    addRow(group.list)
                } header: {
                    HStack(spacing: 6) {
                        Text(group.list.name)
                        Text("\(group.tasks.count)").monospacedDigit().foregroundStyle(Palette.secondary)
                            .contentTransition(.numericText(value: Double(group.tasks.count)))
                        if group.list.id == model.completionListId {
                            Icon("circle-check", size: 12, relativeTo: .subheadline, label: String(localized: "Completes tasks moved here")).foregroundStyle(Palette.success)
                        }
                        Spacer()
                        if let total = model.total(group.tasks) { Text(total).monospacedDigit().foregroundStyle(Palette.secondary) }
                    }
                    .contextMenu { BoardColumnMenu(model: model, list: group.list, index: model.lists.firstIndex(of: group.list) ?? 0) }
                    .accessibilityAddTraits(.isHeader)
                }
            }
        }
        .listStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: String.self) { ids in
            if let id = ids.first, let t = model.task(id) { BoardTaskMenu(model: model, task: t) }
        } primaryAction: { ids in
            if let id = ids.first { model.openPage(id) }
        }
        .modifier(BoardKeys(model: model))
        .overlay {
            if groups.allSatisfy(\.tasks.isEmpty), model.filtersActive || !model.search.isEmpty {
                EmptyState("No Matching Tasks", icon: "list", message: "Try clearing the filters.") {
                    Button("Clear Filters") { model.clearFilters() }
                }
            }
        }
        .accessibilityIdentifier("board.listView")
    }

    /// The List's selection: the selected tasks, else the focused one. Picking one shows it in the
    /// panel; picking several selects them for the bulk bar.
    private var selection: Binding<Set<String>> {
        Binding(get: {
            model.selection.isEmpty ? (model.focused.map { [$0] } ?? []) : model.selection
        }, set: { new in
            if new.count <= 1 {
                model.selection = []
                if let id = new.first, id != model.focused { model.focus(id) } else if new.isEmpty { model.focused = nil }
            } else {
                model.selection = new
                if let f = model.focused, !new.contains(f) { model.focused = new.first }
            }
        })
    }

    @ViewBuilder private func addRow(_ list: BoardDetail.List) -> some View {
        if adding == list.id {
            TextField("New task in \(list.name)", text: $draft)
                .textFieldStyle(.plain)
                .font(.taskName)
                .focused($addFocus)
                .onSubmit {
                    let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { model.add(t, list: list.id) }
                    draft = ""
                    addFocus = true
                }
                .onKeyPress(.escape) { adding = nil; draft = ""; return .handled }
                .onChange(of: addFocus) { _, on in if !on, draft.isEmpty { adding = nil } }
                .onAppear { addFocus = true }
                .selectionDisabled()
        } else {
            Button { adding = list.id } label: {
                Label("Add Task", lucide: "plus").foregroundStyle(Palette.secondary)
            }
            .buttonStyle(.plain)
            .selectionDisabled()
            .accessibilityLabel(String(localized: "Add a task to \(list.name)"))
        }
    }
}

/// A task as a list row: done button, priority, name, labels, checklist, votes, due, people.
struct BoardListModeRow: View {
    let model: BoardModel
    let task: BoardTask

    var body: some View {
        let store = model.store
        let labels = store.labels(task.labelIds)
        let people = store.people(task.assigneeIds)
        HStack(spacing: 8) {
            CompletionButton(done: task.done, title: task.title, size: 16) { model.setDone([task.id]) }
            if task.priority != "none" {
                Circle().fill(Palette.priority(task.priority).dot).frame(width: 7, height: 7)
                    .help(Palette.priority(task.priority).label)
            }
            Text(task.title)
                .font(.taskName)
                .foregroundStyle(task.done ? Palette.tertiary : Palette.ink)
                .strikethrough(task.done, color: Palette.tertiary)
                .lineLimit(1)
            if !task.key.isEmpty {
                Text(task.key).font(.subheadline).monospacedDigit().foregroundStyle(Palette.tertiary)
            }
            Spacer(minLength: 8)
            ForEach(labels.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) }
            if task.checklistTotal > 0 { ProgressTag(done: task.checklistDone, total: task.checklistTotal) }
            if model.extras.votesOn, model.extras.voteCount(task.id) > 0 {
                HStack(spacing: 2) { Icon("thumbs-up", size: 12, relativeTo: .subheadline); Text("\(model.extras.voteCount(task.id))").monospacedDigit() }
                    .font(.subheadline).foregroundStyle(Palette.secondary)
            }
            if task.dueDate != nil {
                DueBadge(status: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: store.today), font: .subheadline)
            }
            if !people.isEmpty { AvatarStack(names: people.map(\.name), size: 18) }
        }
        .padding(.vertical, 2)
        .opacity(task.id.hasPrefix("pending-") ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BoardTaskSpeech.label(task, model: model))
        .accessibilityAction(named: task.done ? "Mark as Not Done" : "Mark as Done") { model.setDone([task.id]) }
        .accessibilityAction(named: "Open") { model.openPage(task.id) }
        .accessibilityIdentifier("board.row.\(task.key)")
    }
}
