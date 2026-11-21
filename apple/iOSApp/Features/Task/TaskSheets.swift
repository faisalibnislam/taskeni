import SwiftUI
import TaskeniKit

// The task page's own sheets: the description editor, a duration (log time or the estimate) and
// a checklist item's rename and delete.

/// Writes the description, in Markdown. Save is on when it changed; closing with changes asks
/// first.
struct TaskDescriptionEditor: View {
    let original: String
    let save: (String) -> Void
    @State private var text: String
    @State private var askDiscard = false
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(original: String, save: @escaping (String) -> Void) {
        self.original = original
        self.save = save
        _text = State(initialValue: original)
    }

    private var dirty: Bool { text != original }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What does done look like?", text: $text, axis: .vertical)
                        .lineLimit(8...)
                        .focused($focused)
                        .accessibilityIdentifier("task.description.editor")
                } footer: {
                    Text("Markdown works: **bold**, *italic*, `code`, lines starting with - for a list and - [ ] for a box.")
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle("Description")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { if dirty { askDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(text); dismiss() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!dirty)
                        .accessibilityIdentifier("task.description.save")
                }
            }
            .confirmationDialog("Discard your changes to the description?", isPresented: $askDiscard, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(dirty)
        .presentationDetents([.large])
        .onAppear { focused = true }
    }
}

/// A duration typed as "45m", "1h 30m" or "1.5h": time to log, or the estimate (empty clears it).
struct TaskDurationSheet: View {
    enum Kind { case log, estimate }
    let kind: Kind
    let save: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(kind: Kind, initial: String, save: @escaping (String) -> Void) {
        self.kind = kind
        self.save = save
        _text = State(initialValue: initial)
    }

    private var minutes: Int { TimerStore.parse(text) }
    private var canSave: Bool { kind == .estimate ? (text.isEmpty || minutes > 0) : minutes > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("1h 30m", text: $text)
                        .keyboardType(.asciiCapable)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { if canSave { finish() } }
                        .accessibilityLabel(kind == .log ? Text("Time to log") : Text("Estimate"))
                        .accessibilityIdentifier("task.duration")
                    if minutes > 0 {
                        LabeledContent(kind == .log ? String(localized: "Logs") : String(localized: "Estimate"), value: TimerStore.format(minutes))
                    }
                } footer: {
                    Text(kind == .log ? "Such as 45m, 1h 30m or 1.5h. A plain number is minutes."
                                      : "Such as 2h or 1h 30m. Leave it empty to remove the estimate.")
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle(kind == .log ? "Log Time" : "Estimate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(kind == .log ? "Log Time" : "Save", action: finish)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { focused = true }
    }

    private func finish() {
        save(text)
        dismiss()
    }
}

/// Renames a checklist item, or deletes it (after asking).
struct TaskChecklistItemEditor: View {
    let item: TaskDetail.Checklist.Item
    let save: (String) -> Void
    let delete: () -> Void
    @State private var text: String
    @State private var askDelete = false
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(item: TaskDetail.Checklist.Item, save: @escaping (String) -> Void, delete: @escaping () -> Void) {
        self.item = item
        self.save = save
        self.delete = delete
        _text = State(initialValue: item.text)
    }

    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Item", text: $text, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($focused)
                        .accessibilityIdentifier("task.checklist.rename")
                }
                .cellBackground()
                Section {
                    Button(role: .destructive) { askDelete = true } label: {
                        Label("Delete Item", lucide: "trash").foregroundStyle(Palette.danger)
                    }
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle("Checklist Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(clean); dismiss() }
                        .buttonStyle(.borderedProminent)
                        .disabled(clean.isEmpty || clean == item.text)
                }
            }
            .confirmationDialog("Delete this checklist item?", isPresented: $askDelete, titleVisibility: .visible) {
                Button("Delete Item", role: .destructive) { delete(); dismiss() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This can't be undone.")
            }
        }
        .interactiveDismissDisabled(text != item.text)
        .presentationDetents([.medium])
        .onAppear { focused = true }
    }
}
