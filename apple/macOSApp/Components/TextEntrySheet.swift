import SwiftUI

/// A small sheet that asks for one line of text (a name): a title, an optional note, the field,
/// and Cancel / Save with Save as the default action. Used instead of an alert with a text field
/// (HIG, alerts.md: an alert isn't for collecting input).
struct TextEntrySheet: View {
    let title: String
    var message: String?
    var label: String
    var prompt: String?
    var saveTitle: String
    var identifier: String
    let save: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(title: String, message: String? = nil, label: String = String(localized: "Name"), prompt: String? = nil,
         text: String = "", saveTitle: String = String(localized: "Save"), identifier: String = "textEntry",
         save: @escaping (String) -> Void) {
        self.title = title
        self.message = message
        self.label = label
        self.prompt = prompt
        self.saveTitle = saveTitle
        self.identifier = identifier
        self.save = save
        _text = State(initialValue: text)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            TextField(label, text: $text, prompt: prompt.map { Text($0) })
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(commit)
                .accessibilityLabel(label)
                .accessibilityIdentifier("\(identifier).field")
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(saveTitle, action: commit)
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
                    .accessibilityIdentifier("\(identifier).save")
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { focused = true }
        .accessibilityIdentifier(identifier)
    }

    private func commit() {
        guard !trimmed.isEmpty else { return }
        save(trimmed)
        dismiss()
    }
}
