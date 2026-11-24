import SwiftUI
import TaskeniKit

/// New Board: a name, a template (its lists shown), who sees it, and its colour and icon.
struct NewBoardSheet: View {
    var onCreated: (String) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var template = "blank"
    @State private var visibility = AccountStore.shared.workspace?.defaultVisibility ?? "workspace"
    @State private var color = BoardStyle.palette.randomElement()?.key ?? "periwinkle"
    @State private var icon = "columns-3"
    @State private var working = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var chosen: BoardAdmin.Template? { BoardAdmin.templates.first { $0.id == template } }
    private var blank: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(spacing: 12) {
                        BoardTile(id: "new", icon: icon, color: BoardStyle.hex(nil, key: color, id: "new"), size: 40)
                        TextField("Board Name", text: $name, prompt: Text("Board name"))
                            .labelsHidden()
                            .font(.title3.weight(.semibold))
                            .textFieldStyle(.plain)
                            .focused($focused)
                            .onSubmit { if !blank { create() } }
                            .accessibilityIdentifier("boards.new.name")
                    }
                }
                Section("Start From") {
                    ForEach(BoardAdmin.templates) { t in
                        Button { template = t.id; icon = t.icon } label: {
                            HStack(spacing: 10) {
                                BoardTile(id: t.id, icon: t.icon, size: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(t.name).foregroundStyle(Palette.ink)
                                    Text(t.lists.joined(separator: " · ")).font(.subheadline).foregroundStyle(Palette.secondary)
                                }
                                Spacer()
                                if template == t.id { Image(lucide: "check", size: 15, weight: 2.25).foregroundStyle(Palette.accent) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(t.detail)
                        .accessibilityAddTraits(template == t.id ? .isSelected : [])
                        .accessibilityHint(t.detail)
                        .accessibilityIdentifier("boards.new.template.\(t.id)")
                    }
                }
                Section {
                    Picker("Visible To", selection: $visibility) {
                        Text("Everyone Here").tag("workspace")
                        Text("Only People I Add").tag("private")
                    }
                }
                Section("Colour") {
                    HStack(spacing: 8) {
                        ForEach(BoardStyle.palette, id: \.key) { c in
                            Button { color = c.key } label: {
                                Circle()
                                    .fill(Palette.board(c.hex, id: ""))
                                    .frame(width: 22, height: 22)
                                    .overlay { if color == c.key { Circle().strokeBorder(Palette.accent, lineWidth: 2).padding(-3) } }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(c.key.capitalized)
                            .accessibilityAddTraits(color == c.key ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 10), spacing: 6) {
                        ForEach(BoardAdmin.icons, id: \.self) { name in
                            Button { icon = name } label: {
                                Image(lucide: name, size: 16)
                                    .frame(width: 30, height: 30)
                                    .background(icon == name ? Palette.raised : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay { if icon == name { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.accent, lineWidth: 1.5) } }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(name)
                            .accessibilityAddTraits(icon == name ? .isSelected : [])
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                if let error {
                    // A failed save shows here, beside the buttons, not in an alert over the sheet.
                    Label { Text(error) } icon: { Icon("circle-alert", size: 13, relativeTo: .callout) }
                        .font(.callout)
                        .foregroundStyle(Palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("boards.new.error")
                } else if let t = chosen {
                    Text("Lists: \(t.lists.formatted(.list(type: .and)))").font(.callout).foregroundStyle(Palette.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create Board", action: create)
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(blank || working)
                    .accessibilityIdentifier("boards.new.create")
                if working { ProgressView().controlSize(.small) }
            }
            .padding(16)
        }
        .frame(width: 520, height: 640)
        .onAppear { focused = true }
        .onChange(of: name) { error = nil }
    }

    private func create() {
        guard let tpl = chosen, !blank else { return }
        #if DEBUG
        if AppState.shared.isDemo {
            AppState.shared.toast = ToastMessage(text: String(localized: "\(name) created"))
            dismiss()
            return
        }
        #endif
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                let id = try await BoardAdmin.shared.createBoard(name: name, template: tpl, color: color, icon: icon, visibility: visibility)
                dismiss()
                onCreated(id)
            } catch {
                Haptics.error()
                self.error = String(localized: "Couldn't create the board. \(AppState.shared.message(for: error))")
            }
        }
    }
}

/// File › New Board…: asks a window's Boards page to show its New Board sheet. The command goes
/// to Boards first, so the request waits here until that window's page is on screen to take it.
@MainActor
@Observable
final class NewBoardRequest {
    static let shared = NewBoardRequest()
    /// The router of the window that asked.
    private(set) var pending: ObjectIdentifier?

    static var allowed: Bool { AppState.shared.isLinked && AccountStore.shared.myRole != "guest" }

    func open(in router: Router) {
        router.go(.boards)
        pending = ObjectIdentifier(router)
    }

    /// True once, for the window that asked.
    func take(for router: Router) -> Bool {
        guard pending == ObjectIdentifier(router) else { return false }
        pending = nil
        return true
    }
}
