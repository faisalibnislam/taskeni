import SwiftUI
import TaskeniKit

/// New Board: a name, a template to start from, who sees it, and its colour and icon.
struct BoardsNewBoardSheet: View {
    var onCreated: (String) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var template = "blank"
    @State private var visibility = AccountStore.shared.workspace?.defaultVisibility ?? "workspace"
    @State private var color = BoardStyle.palette.randomElement()?.key ?? "periwinkle"
    @State private var icon = "columns-3"
    @State private var working = false
    @State private var error: String?
    @State private var askDiscard = false
    @FocusState private var focused: Bool

    private var chosen: BoardAdmin.Template? { BoardAdmin.templates.first { $0.id == template } }
    private var blank: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        BoardTile(id: "new", icon: icon, color: BoardStyle.hex(nil, key: color, id: "new"), size: 44)
                        TextField("Board Name", text: $name)
                            .font(.title3)
                            .focused($focused)
                            .submitLabel(.done)
                            .onSubmit { if !blank { create() } }
                            .accessibilityIdentifier("boards.new.name")
                    }
                }
                .cellBackground()
                Section {
                    NavigationLink {
                        BoardsTemplatePicker(selection: $template)
                    } label: {
                        LabeledContent("Start From", value: chosen?.name ?? "")
                    }
                    Picker("Visible To", selection: $visibility) {
                        Text("Everyone Here").tag("workspace")
                        Text("Only People I Add").tag("private")
                    }
                } footer: {
                    if let t = chosen { Text("Lists: \(t.lists.formatted(.list(type: .and))).") }
                }
                .cellBackground()
                BoardLookPicker(color: $color, icon: $icon)
            }
            .groupedPage()
            .navigationTitle("New Board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { DiscardCancelButton(dirty: !blank, asking: $askDiscard) }
                ToolbarItem(placement: .confirmationAction) {
                    if working {
                        ProgressView()
                    } else {
                        Button("Create", role: .confirm, action: create)
                            .disabled(blank)
                            .accessibilityIdentifier("boards.new.create")
                    }
                }
            }
            .onChange(of: template) { _, t in
                if let tpl = BoardAdmin.templates.first(where: { $0.id == t }) { icon = tpl.icon }
            }
            .onAppear { focused = true }
            .alert("Couldn't Create the Board", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .confirmsDiscard(!blank, asking: $askDiscard)
        }
    }

    private func create() {
        guard let tpl = chosen, !blank else { return }
        #if DEBUG
        if AppState.shared.isDemo {
            Haptics.success()
            AppState.shared.toast = ToastMessage(text: String(localized: "\(name) created"))
            dismiss()
            return
        }
        #endif
        working = true
        Task {
            defer { working = false }
            do {
                let id = try await BoardAdmin.shared.createBoard(name: name, template: tpl, color: color, icon: icon, visibility: visibility)
                Haptics.success()
                dismiss()
                onCreated(id)
            } catch {
                Haptics.error()
                self.error = errorText(error)
            }
        }
    }
}

/// The board templates.
private struct BoardsTemplatePicker: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(BoardAdmin.templates) { t in
                Button {
                    selection = t.id
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        BoardTile(id: t.id, icon: t.icon, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.name).foregroundStyle(Palette.ink)
                            Text(MetaLine.join(t.lists)).font(.footnote).foregroundStyle(Palette.secondary)
                        }
                        Spacer(minLength: 8)
                        if selection == t.id { Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .cellBackground()
                .accessibilityAddTraits(selection == t.id ? .isSelected : [])
                .accessibilityHint(t.detail)
            }
        }
        .groupedPage()
        .navigationTitle("Start From")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A board tile's colour (the web's 20 pastels) and icon (its 40 Lucide icons), as two grids.
struct BoardLookPicker: View {
    @Binding var color: String
    @Binding var icon: String
    @ScaledMetric(relativeTo: .body) private var swatch: CGFloat = 36

    var body: some View {
        Section("Colour") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: max(Metrics.touch, swatch + 8)), spacing: 10)], spacing: 10) {
                ForEach(BoardStyle.palette, id: \.key) { c in
                    Button { color = c.key } label: {
                        Circle()
                            .fill(Palette.board(c.hex, id: ""))
                            .frame(width: swatch, height: swatch)
                            .overlay {
                                if color == c.key { Image(lucide: "check", size: swatch * 0.45, weight: 2.5).foregroundStyle(Palette.inkFixed) }
                            }
                            .padding(3)
                            .overlay { Circle().strokeBorder(Palette.ink, lineWidth: 2).opacity(color == c.key ? 1 : 0) }
                            .frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(c.key.capitalized)
                    .accessibilityAddTraits(color == c.key ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
        }
        .cellBackground()
        Section("Icon") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: max(Metrics.touch, swatch + 8)), spacing: 8)], spacing: 8) {
                ForEach(BoardAdmin.icons, id: \.self) { name in
                    Button { icon = name } label: {
                        Image(lucide: name, size: swatch * 0.55)
                            .foregroundStyle(icon == name ? Palette.inkFixed : Palette.secondary)
                            .frame(width: swatch + 8, height: swatch + 8)
                            .background(icon == name ? Palette.board(BoardStyle.hex(nil, key: color, id: ""), id: "") : Palette.raised,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name.replacingOccurrences(of: "-", with: " "))
                    .accessibilityAddTraits(icon == name ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
        }
        .cellBackground()
    }
}
