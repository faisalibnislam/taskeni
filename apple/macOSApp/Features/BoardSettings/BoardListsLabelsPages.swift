import SwiftUI
import TaskeniKit

// MARK: - Lists

/// Lists: the open lists in order (drag to reorder, or Move Up/Down), each with its limit, idle
/// flag and whether it completes tasks; add a list; archived lists with Restore.
struct BoardListsPage: View {
    let boardId: String
    @State private var editing: ListRecord?
    @State private var newName = ""
    @State private var confirmArchive: ListRecord?
    @State private var error: String?
    @FocusState private var adding: Bool

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        let lists = model.lists(of: boardId)
        let completion = model.board(boardId)?.completionListId
        BoardSettingsForm {
            Section {
                ForEach(lists) { l in
                    BoardListRow(list: l, completes: completion == l.id,
                                 canMoveUp: l.id != lists.first?.id, canMoveDown: l.id != lists.last?.id,
                                 edit: { editing = l }, move: { move(l, by: $0, in: lists) }, archive: { confirmArchive = l })
                }
                .onMove { from, to in
                    var ids = lists.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    boardSettingsRun($error) { try await model.reorderLists(boardId, ids) }
                }
                HStack {
                    TextField("New list", text: $newName, prompt: Text("New list name"))
                        .labelsHidden()
                        .multilineTextAlignment(.leading)
                        .textFieldStyle(.roundedBorder)
                        .focused($adding)
                        .onSubmit(add)
                        .accessibilityIdentifier("boardsettings.lists.newName")
                    Button("Add List", action: add)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("boardsettings.lists.add")
                }
            } header: {
                Text("Lists")
            } footer: {
                Text("Drag lists to change their order. Moving a task to the list marked done completes it.")
            }

            let archived = model.archivedLists(of: boardId)
            if !archived.isEmpty {
                Section("Archived Lists") {
                    ForEach(archived) { l in
                        LabeledContent {
                            Button("Restore") { boardSettingsRun($error) {
                                try await model.restoreList(l)
                                AppState.shared.toast = ToastMessage(text: String(localized: "\(l.name) restored"), icon: "archive")
                            } }
                        } label: {
                            Text(l.name).foregroundStyle(Palette.secondary)
                        }
                    }
                }
            }
        }
        .sheet(item: $editing) { BoardListSheet(list: $0) }
        .confirmationDialog(String(localized: "Archive \(confirmArchive?.name ?? "")?"), isPresented: Binding(get: { confirmArchive != nil }, set: { if !$0 { confirmArchive = nil } }),
                            presenting: confirmArchive) { l in
            Button("Archive List") { archive(l) }
        } message: { _ in
            Text("Its tasks are archived with it and come back when you restore it.")
        }
        .boardSettingsError($error)
    }

    private func add() {
        let n = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        newName = ""
        adding = true
        boardSettingsRun($error) { try await model.addList(boardId, name: n) }
    }

    private func move(_ l: ListRecord, by step: Int, in lists: [ListRecord]) {
        var ids = lists.map(\.id)
        guard let i = ids.firstIndex(of: l.id), ids.indices.contains(i + step) else { return }
        ids.swapAt(i, i + step)
        boardSettingsRun($error) { try await model.reorderLists(boardId, ids) }
    }

    private func archive(_ l: ListRecord) {
        boardSettingsRun($error) {
            try await model.archiveList(l)
            AppState.shared.toast = ToastMessage(text: String(localized: "List archived"), icon: "archive", undoTitle: String(localized: "Undo")) {
                Task { try? await BoardSettingsModel.shared.restoreList(l) }
            }
        }
    }
}

private struct BoardListRow: View {
    let list: ListRecord
    let completes: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let edit: () -> Void
    let move: (Int) -> Void
    let archive: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(lucide: "grip-vertical", size: 14).foregroundStyle(Palette.tertiary).accessibilityHidden(true)
            Text(list.name).foregroundStyle(Palette.ink)
            if completes {
                Icon("circle-check", size: 14, label: String(localized: "Completes tasks")).foregroundStyle(Palette.success)
                    .help("Moving a task here marks it done")
            }
            Spacer(minLength: 8)
            if let w = list.wipLimit { BoardSettingsTag(text: String(localized: "Limit \(w)")) }
            if let s = list.staleDays { BoardSettingsTag(text: String(localized: "Idle after \(s)d"), tone: "amber") }
            Menu {
                items
            } label: {
                Image(lucide: "ellipsis", size: 15)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("List actions")
            .accessibilityLabel("Actions for \(list.name)")
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: edit)
        .contextMenu { items }
        .accessibilityElement(children: .combine)
        .accessibilityValue([completes ? String(localized: "completes tasks") : nil, list.wipLimit.map { String(localized: "limit \($0)") }]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAction(named: "Edit", edit)
        .accessibilityAction(named: "Archive", archive)
        .accessibilityIdentifier("boardsettings.list.\(list.name)")
    }

    @ViewBuilder private var items: some View {
        Button("Edit…", action: edit)
        Divider()
        Button("Move Up") { move(-1) }.disabled(!canMoveUp)
        Button("Move Down") { move(1) }.disabled(!canMoveDown)
        Divider()
        Button("Archive List…", action: archive)
    }
}

/// One list's settings: name, a limit on open tasks, flagging idle tasks, and whether moving a task
/// here completes it.
private struct BoardListSheet: View {
    let list: ListRecord
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var limitOn = false
    @State private var limit = 5
    @State private var staleOn = false
    @State private var stale = 5
    @State private var completes = false
    @State private var working = false
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        BoardSettingsSheet(title: String(localized: "List Settings"), working: working, canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, error: error, save: save) {
            Section {
                TextField("Name", text: $name)
                    .accessibilityIdentifier("boardsettings.listsheet.name")
            }
            Section {
                Toggle("Limit open tasks", isOn: $limitOn.motion()).toggleStyle(TaskeniSwitchStyle())
                if limitOn {
                    Stepper(value: $limit, in: 1...99) { LabeledContent("At most", value: "\(limit)").monospacedDigit() }
                }
            } footer: {
                Text("The list's count turns red above the limit.")
            }
            Section {
                Toggle("Flag idle tasks", isOn: $staleOn.motion()).toggleStyle(TaskeniSwitchStyle())
                if staleOn {
                    Stepper(value: $stale, in: 1...365) {
                        LabeledContent("After", value: stale == 1 ? String(localized: "1 day") : String(localized: "\(stale) days")).monospacedDigit()
                    }
                }
            } footer: {
                Text("Tasks that wait here longer show how long, and cards nobody touches fade a little.")
            }
            Section {
                Toggle("Moving a task here completes it", isOn: $completes).toggleStyle(TaskeniSwitchStyle())
            }
        }
        .onAppear {
            name = list.name
            limitOn = list.wipLimit != nil
            limit = max(1, min(list.wipLimit ?? 5, 99))
            staleOn = list.staleDays != nil
            stale = max(1, min(list.staleDays ?? 5, 365))
            completes = model.board(list.boardId)?.completionListId == list.id
        }
    }

    private func save() {
        working = true
        Task {
            defer { working = false }
            do {
                try await model.updateList(list, [
                    "name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)),
                    "wipLimit": limitOn ? .number(Double(limit)) : .null,
                    "staleDays": staleOn ? .number(Double(stale)) : .null,
                ])
                let was = model.board(list.boardId)?.completionListId == list.id
                if completes != was {
                    try await model.update(list.boardId, ["completionListId": completes ? .string(list.id) : .null])
                }
                dismiss()
            } catch { self.error = errorText(error) }
        }
    }
}

// MARK: - Labels

/// Labels: add, rename, recolour and delete the board's labels.
struct BoardLabelsPage: View {
    let boardId: String
    @State private var editing: BoardAdmin.Label?
    @State private var deleting: BoardAdmin.Label?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        let labels = model.board(boardId)?.labels ?? []
        BoardSettingsForm {
            Section {
                if labels.isEmpty {
                    BoardSettingsNote(String(localized: "No labels yet."))
                }
                ForEach(labels) { l in
                    HStack {
                        LabelChip(name: l.name, tone: l.tone)
                        Spacer()
                        Button("Edit…") { editing = l }
                            .buttonStyle(.borderless)
                        Button { deleting = l } label: { Image(lucide: "trash", size: 14) }
                            .buttonStyle(.icon)
                            .foregroundStyle(Palette.secondary)
                            .help("Delete label")
                            .accessibilityLabel("Delete \(l.name)")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { editing = l }
                    .contextMenu {
                        Button("Edit…") { editing = l }
                        Button("Delete…", role: .destructive) { deleting = l }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(l.name)
                    .accessibilityAction(named: "Edit") { editing = l }
                    .accessibilityAction(named: "Delete") { deleting = l }
                }
            } header: {
                HStack {
                    Text("Labels")
                    Spacer()
                    Button {
                        editing = BoardAdmin.Label(id: AccountStore.uid("lb"), name: "", tone: BoardAdmin.nextTone(after: labels.map(\.tone)))
                    } label: {
                        Label("Add Label", lucide: "plus")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("boardsettings.labels.add")
                }
            } footer: {
                Text("Labels group tasks by type or theme, for filters, rules and reports.")
            }
        }
        .sheet(item: $editing) { label in
            BoardLabelSheet(label: label, isNew: !labels.contains { $0.id == label.id },
                            others: labels.filter { $0.id != label.id }.map(\.name)) { saved in
                var next = labels
                if let i = next.firstIndex(where: { $0.id == saved.id }) { next[i] = saved } else { next.append(saved) }
                try await model.setLabels(boardId, next)
            }
        }
        .confirmationDialog(String(localized: "Delete \(deleting?.name ?? "")?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { l in
            Button("Delete Label", role: .destructive) {
                boardSettingsRun($error) { try await model.setLabels(boardId, labels.filter { $0.id != l.id }) }
            }
        } message: { _ in
            Text("Tasks with this label lose it too.")
        }
        .boardSettingsError($error)
    }
}

/// A label's name (checked against task fields and the board's other labels) and colour.
private struct BoardLabelSheet: View {
    let label: BoardAdmin.Label
    let isNew: Bool
    let others: [String]
    let save: (BoardAdmin.Label) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var tone = "blue"
    @State private var working = false
    @State private var error: String?

    private var problem: String? { BoardAdmin.labelProblem(name, others: others) }

    var body: some View {
        BoardSettingsSheet(title: isNew ? String(localized: "New Label") : String(localized: "Edit Label"), working: working,
                           canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && problem == nil, error: error, save: commit) {
            Section {
                TextField("Name", text: $name)
                    .accessibilityIdentifier("boardsettings.label.name")
            } footer: {
                if let problem { Text(problem).foregroundStyle(Palette.danger) }
            }
            Section("Colour") {
                Picker("Colour", selection: $tone) {
                    ForEach(BoardAdmin.labelTones, id: \.key) { t in
                        HStack(spacing: 8) {
                            Circle().fill(Tone.of(t.key).fill).overlay { Circle().strokeBorder(Tone.of(t.key).ink, lineWidth: 1) }
                                .frame(width: 12, height: 12)
                            Text(t.name)
                        }
                        .tag(t.key)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                LabeledContent("Preview") { LabelChip(name: name.isEmpty ? String(localized: "Label") : name, tone: tone) }
            }
        }
        .onAppear {
            name = label.name
            tone = label.tone
        }
    }

    private func commit() {
        working = true
        Task {
            defer { working = false }
            do {
                try await save(BoardAdmin.Label(id: label.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), tone: tone))
                dismiss()
            } catch { self.error = errorText(error) }
        }
    }
}

// MARK: - Sheet

/// A Mac-sized settings sheet: a title, a grouped form, and Cancel / Save at the bottom (Esc and
/// Return).
struct BoardSettingsSheet<Content: View>: View {
    let title: String
    var saveTitle: String = String(localized: "Save")
    var working = false
    var canSave = true
    var width: CGFloat = 460
    /// A failed save, shown in red beside the buttons (not an alert over the sheet).
    var error: String? = nil
    let save: () -> Void
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.headline)
                .padding(.top, 18)
                .accessibilityAddTraits(.isHeader)
            Form { content }
                .formStyle(.grouped)
            HStack {
                if let error {
                    BoardSettingsErrorText(message: error)
                }
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(saveTitle, action: save)
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || !canSave)
                    .accessibilityIdentifier("boardsettings.sheet.save")
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: width)
        .frame(minHeight: 260, idealHeight: 420, maxHeight: 720)
    }
}
