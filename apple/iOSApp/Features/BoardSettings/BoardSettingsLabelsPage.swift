import SwiftUI
import TaskeniKit

/// Board settings › Labels: add, rename, recolour and delete the board's labels.
struct BoardSettingsLabelsPage: View {
    let boardId: String
    @State private var editing: BoardAdmin.Label?
    @State private var deleting: BoardAdmin.Label?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        let labels = model.board(boardId)?.labels ?? []
        Form {
            Section {
                ForEach(labels) { l in
                    Button { editing = l } label: {
                        HStack {
                            LabelChip(name: l.name, tone: l.tone)
                            Spacer()
                            Image(lucide: "chevron-right", size: 16).foregroundStyle(Palette.tertiary).accessibilityHidden(true)
                        }
                        .frame(minHeight: Metrics.touch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(l.name)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { deleting = l } label: { Label("Delete", lucide: "trash") }
                    }
                    .accessibilityAction(named: "Delete") { deleting = l }
                }
                Button {
                    editing = BoardAdmin.Label(id: AccountStore.uid("lb"), name: "", tone: BoardAdmin.nextTone(after: labels.map(\.tone)))
                } label: {
                    Label("Add Label", lucide: "plus")
                }
                .accessibilityIdentifier("boardsettings.labels.add")
            } footer: {
                Text("Labels group tasks by type or theme, for filters, rules and reports. Swipe one to delete it.")
            }
            .cellBackground()
        }
        .groupedPage()
        .navigationTitle("Labels")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { label in
            BoardSettingsLabelSheet(label: label, others: labels.filter { $0.id != label.id }.map(\.name)) { saved in
                var next = labels
                if let i = next.firstIndex(where: { $0.id == saved.id }) { next[i] = saved } else { next.append(saved) }
                try await model.setLabels(boardId, next)
            }
        }
        .confirmationDialog(String(localized: "Delete \(deleting?.name ?? "")?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { l in
            Button("Delete Label", role: .destructive) {
                Task {
                    do { try await model.setLabels(boardId, labels.filter { $0.id != l.id }) } catch { self.error = errorText(error) }
                }
            }
        } message: { _ in
            Text("Tasks with this label lose it too.")
        }
        .boardSettingsError($error)
    }
}

/// A label's name (checked against task fields and the board's other labels) and colour.
private struct BoardSettingsLabelSheet: View {
    let label: BoardAdmin.Label
    let others: [String]
    let save: (BoardAdmin.Label) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var tone = "blue"
    @State private var working = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var problem: String? { BoardAdmin.labelProblem(name, others: others) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Label Name", text: $name)
                        .focused($focused)
                        .accessibilityIdentifier("boardsettings.label.name")
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Palette.danger) }
                }
                .cellBackground()
                Section("Colour") {
                    ForEach(BoardAdmin.labelTones, id: \.key) { t in
                        Button { tone = t.key } label: {
                            HStack {
                                LabelChip(name: name.isEmpty ? t.name : name, tone: t.key)
                                Spacer()
                                if tone == t.key { Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent) }
                            }
                            .frame(minHeight: Metrics.touch)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(t.name)
                        .accessibilityAddTraits(tone == t.key ? .isSelected : [])
                    }
                }
                .cellBackground()
            }
            .groupedSheet()
            .navigationTitle(label.name.isEmpty ? "New Label" : "Edit Label")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if working {
                        ProgressView()
                    } else {
                        Button(role: .confirm, action: commit)
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || problem != nil)
                    }
                }
            }
            .onAppear {
                name = label.name
                tone = label.tone
                if label.name.isEmpty { focused = true }
            }
            .boardSettingsError($error)
        }
        .presentationDetents([.medium, .large])
    }

    private func commit() {
        working = true
        Task {
            defer { working = false }
            do {
                try await save(BoardAdmin.Label(id: label.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), tone: tone))
                Haptics.success()
                dismiss()
            } catch { self.error = errorText(error) }
        }
    }
}

/// Board settings › People: who's on a private board. The last person can't be removed.
struct BoardSettingsPeoplePage: View {
    let boardId: String
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        let ids = Set(model.board(boardId)?.memberIds ?? [])
        Form {
            Section {
                ForEach(model.members) { p in
                    let on = ids.contains(p.id)
                    Button {
                        var next = ids
                        if on { next.remove(p.id) } else { next.insert(p.id) }
                        guard !next.isEmpty else {
                            Haptics.warning()
                            AppState.shared.toast = ToastMessage(text: String(localized: "A private board needs at least one person."), isError: true)
                            return
                        }
                        Haptics.select()
                        Task {
                            do { try await model.setMembers(boardId, Array(next)) } catch { self.error = errorText(error) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Avatar(name: p.name, color: p.color ?? "gray", image: p.avatar, size: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).foregroundStyle(Palette.ink)
                                if let e = p.email { Text(e).font(.footnote).foregroundStyle(Palette.secondary) }
                            }
                            Spacer()
                            if on { Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(on ? String(localized: "On this board") : "")
                    .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                }
            } footer: {
                Text("Owners and admins always see it.")
            }
            .cellBackground()
        }
        .groupedPage()
        .navigationTitle("People")
        .navigationBarTitleDisplayMode(.inline)
        .boardSettingsError($error)
    }
}
