import SwiftUI
import TaskeniKit

/// Board settings › Lists: the open lists in order (Edit to drag them into a new order), each
/// opening its own settings; Add List; archived lists with Restore.
struct BoardSettingsListsPage: View {
    let boardId: String
    @State private var editing: BoardAdmin.List?
    @State private var adding = false
    @State private var newName = ""
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        let lists = model.lists(of: boardId)
        let completion = model.board(boardId)?.completionListId
        Form {
            Section {
                ForEach(lists) { l in
                    Button { editing = l } label: {
                        HStack(spacing: 8) {
                            Text(l.name).foregroundStyle(Palette.ink)
                            if completion == l.id {
                                Icon("circle-check", size: 17, label: String(localized: "Completes tasks")).foregroundStyle(Palette.success)
                            }
                            Spacer(minLength: 8)
                            if let w = l.wipLimit { Text("Limit \(w.safeInt ?? 0)").font(.subheadline).foregroundStyle(Palette.secondary) }
                            Image(lucide: "chevron-right", size: 16).foregroundStyle(Palette.tertiary).accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: Metrics.touch)
                    .swipeActions(edge: .trailing) {
                        Button { run { try await model.updateList(l, ["archived": true]) } } label: {
                            Label("Archive", lucide: "archive")
                        }
                        .tint(Palette.swipeDestructive)
                    }
                    .accessibilityAction(named: "Archive") { run { try await model.updateList(l, ["archived": true]) } }
                }
                .onMove { from, to in
                    var ids = lists.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    Haptics.select()
                    run { try await model.reorderLists(boardId, ids) }
                }
                Button {
                    newName = ""
                    adding = true
                } label: {
                    Label("Add List", lucide: "plus")
                }
                .accessibilityIdentifier("boardsettings.lists.add")
            } footer: {
                Text("Tasks moved to the ticked list are marked done. Tap Edit to change the order.")
            }
            .cellBackground()
            let archived = model.archivedLists(of: boardId)
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { l in
                        HStack {
                            Text(l.name).foregroundStyle(Palette.secondary)
                            Spacer(minLength: 8)
                            Button("Restore") { run { try await model.updateList(l, ["archived": false]) } }
                                .buttonStyle(.bordered)
                        }
                        .frame(minHeight: Metrics.touch)
                    }
                }
                .cellBackground()
            }
        }
        .groupedPage()
        .navigationTitle("Lists")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .sheet(item: $editing) { BoardSettingsListSheet(list: $0) }
        .alert("New List", isPresented: $adding) {
            TextField("List name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Add List") { run { try await model.addList(boardId, name: newName) } }
        }
        .boardSettingsError($error)
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

/// One list's settings: name, a limit on open tasks, whether moving a task here completes it,
/// and Archive.
private struct BoardSettingsListSheet: View {
    let list: BoardAdmin.List
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var limitOn = false
    @State private var limit = 5
    @State private var completes = false
    @State private var working = false
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("List Name", text: $name)
                }
                .cellBackground()
                Section {
                    Toggle("Limit Open Tasks", isOn: $limitOn.animation(Motion.standard)).toggleStyle(TaskeniSwitchStyle())
                    if limitOn {
                        Stepper(value: $limit, in: 1...99) {
                            Text("At most \(limit)").monospacedDigit()
                        }
                    }
                } footer: {
                    Text("The count turns red above the limit.")
                }
                .cellBackground()
                Section {
                    Toggle("Moving a Task Here Completes It", isOn: $completes).toggleStyle(TaskeniSwitchStyle())
                }
                .cellBackground()
                Section {
                    Button("Archive List", role: .destructive) { save(["archived": true]) }
                } footer: {
                    Text("Restore it from Lists.")
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle(list.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if working {
                        ProgressView()
                    } else {
                        Button(role: .confirm) {
                            save(["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "wipLimit": limitOn ? .number(Double(limit)) : .null])
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onAppear {
                name = list.name
                limitOn = list.wipLimit != nil
                limit = (list.wipLimit ?? 5).safeInt.map { max(0, min($0, 999)) } ?? 5
                completes = model.board(list.boardId)?.completionListId == list.id
            }
            .boardSettingsError($error)
        }
        .presentationDetents([.medium, .large])
    }

    private func save(_ fields: [String: JSONValue]) {
        working = true
        Task {
            defer { working = false }
            do {
                try await model.updateList(list, fields)
                let wasCompletion = model.board(list.boardId)?.completionListId == list.id
                if completes != wasCompletion {
                    try await model.update(list.boardId, ["completionListId": completes ? .string(list.id) : .null])
                }
                Haptics.success()
                dismiss()
            } catch {
                self.error = errorText(error)
            }
        }
    }
}
