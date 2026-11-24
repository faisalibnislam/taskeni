import SwiftUI
import TaskeniKit

/// A board's settings: name, description, look and who sees it; its lists, labels and people;
/// automations, the request form and client share links; archive and delete. Pushed from the
/// board (Board › Settings). Edits to the name, description, look and visibility are kept until
/// Save; everything else saves as it's changed.
struct BoardSettingsView: View {
    let boardId: String
    @Environment(Router.self) private var router
    @State private var name = ""
    @State private var about = ""
    @State private var color = ""
    @State private var icon = ""
    @State private var visibility = "workspace"
    @State private var filledFor: String?
    @State private var saving = false
    @State private var confirmArchive = false
    @State private var confirmDelete = false
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }
    private var board: BoardAdmin.Board? { model.board(boardId) }

    private var dirty: Bool {
        guard let b = board else { return false }
        return name != b.name || about != (b.description ?? "") || color != (b.color ?? Self.color(for: b))
            || icon != (b.icon ?? "columns-3") || visibility != (b.visibility ?? "workspace")
    }

    var body: some View {
        Group {
            if let b = board {
                form(b)
            } else if model.loaded {
                EmptyState(String(localized: "Board not found"), icon: "columns-3", message: String(localized: "It may have been deleted, or you no longer have access."))
            } else {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.background)
        .navigationTitle("Board Settings")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(dirty)
        .toolbar {
            if dirty {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { filledFor = nil; fill() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save", action: save)
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("boardsettings.save")
                    }
                }
            }
        }
        .task {
            if !model.loaded || board == nil { await model.load() }
            fill()
        }
        .onChange(of: board) { _, _ in fill() }
        .boardSettingsError($error)
    }

    private func form(_ b: BoardAdmin.Board) -> some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    BoardTile(id: b.id, icon: icon, color: BoardStyle.hex(nil, key: color, id: b.id), size: 44)
                    TextField("Board Name", text: $name)
                        .font(.title3.weight(.semibold))
                        .accessibilityIdentifier("boardsettings.name")
                }
                TextField("What this board is for", text: $about, axis: .vertical)
                    .lineLimit(2...5)
            }
            .cellBackground()

            Section {
                NavigationLink {
                    BoardSettingsListsPage(boardId: boardId).toastHost()
                } label: {
                    BoardSettingsLabel("Lists", icon: "columns-3", tone: "blue", value: "\(model.lists(of: boardId).count)")
                }
                .accessibilityIdentifier("boardsettings.lists")
                NavigationLink {
                    BoardSettingsLabelsPage(boardId: boardId).toastHost()
                } label: {
                    BoardSettingsLabel("Labels", icon: "tag", tone: "pink", value: "\(b.labels.count)")
                }
                .accessibilityIdentifier("boardsettings.labels")
                Toggle(isOn: Binding(get: { model.isStarred(boardId) }, set: { BoardsStars.shared.set(boardId, $0) })) {
                    BoardSettingsLabel("Starred", icon: "star", tone: "yellow")
                }.toggleStyle(TaskeniSwitchStyle())
            }
            .cellBackground()

            // Who can see the board, in its own group so the footer explains this row alone.
            if !model.isGuest {
                Section {
                    Picker(selection: $visibility) {
                        Text("Everyone Here").tag("workspace")
                        Text("Only People Added").tag("private")
                    } label: {
                        BoardSettingsLabel("Visible To", icon: visibility == "private" ? "lock" : "users", tone: "green")
                    }
                    if visibility == "private" {
                        NavigationLink {
                            BoardSettingsPeoplePage(boardId: boardId).toastHost()
                        } label: {
                            BoardSettingsLabel("People", icon: "user", tone: "blue", value: "\(b.memberIds.count)")
                        }
                    }
                } footer: {
                    Text(visibility == "private" ? "Only people added, plus owners and admins." : "Everyone in the workspace.")
                }
                .cellBackground()
            }

            if !model.isGuest {
                Section {
                    NavigationLink {
                        BoardSettingsAutomationsPage(boardId: boardId).toastHost()
                    } label: {
                        BoardSettingsLabel("Automations", icon: "zap", tone: "lavender")
                    }
                    .accessibilityIdentifier("boardsettings.automations")
                    NavigationLink {
                        BoardSettingsFormPage(boardId: boardId).toastHost()
                    } label: {
                        BoardSettingsLabel("Request Form", icon: "inbox", tone: "peach")
                    }
                    .accessibilityIdentifier("boardsettings.form")
                    if visibility != "private" {
                        NavigationLink {
                            BoardSettingsShareLinksPage(boardId: boardId).toastHost()
                        } label: {
                            BoardSettingsLabel("Share with Clients", icon: "link", tone: "pink")
                        }
                        .accessibilityIdentifier("boardsettings.share")
                    }
                } footer: {
                    Text("Rules, request forms and share links.")
                }
                .cellBackground()
            }

            BoardLookPicker(color: $color, icon: $icon)

            Section {
                Button { confirmArchive = true } label: {
                    BoardSettingsLabel("Archive Board", icon: "archive", tone: "gray")
                }
                .confirmationDialog(String(localized: "Archive \(b.name)?"), isPresented: $confirmArchive, titleVisibility: .visible) {
                    Button("Archive Board", role: .destructive, action: archive)
                } message: {
                    Text("Its tasks stay, and you can restore it from Boards any time.")
                }
                if model.canDelete(b) {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label { Text("Delete Board…").foregroundStyle(Palette.danger) } icon: { SettingsTile(icon: "trash", tone: "red") }
                    }
                    .confirmationDialog(String(localized: "Delete \(b.name)?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete Board", role: .destructive, action: delete)
                    } message: {
                        Text("It's deleted for everyone, with its tasks. This can't be undone.")
                    }
                }
            } footer: {
                Text("Restore archived boards from Boards › Archived.")
            }
            .cellBackground()
        }
        .groupedPage()
    }

    // MARK: actions

    /// The board's colour key, or the palette colour its tile shows when it has none.
    static func color(for b: BoardAdmin.Board) -> String {
        BoardStyle.palette.first { $0.hex == BoardStyle.hex(nil, id: b.id) }?.key ?? "periwinkle"
    }

    private func fill() {
        guard let b = board, filledFor != b.id else { return }
        filledFor = b.id
        name = b.name
        about = b.description ?? ""
        color = b.color ?? Self.color(for: b)
        icon = b.icon ?? "columns-3"
        visibility = b.visibility ?? "workspace"
    }

    private func save() {
        var fields: [String: JSONValue] = ["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "description": .string(about),
                                           "color": .string(color), "icon": .string(icon)]
        if !model.isGuest { fields["visibility"] = .string(visibility) }
        saving = true
        Task {
            defer { saving = false }
            do {
                try await model.update(boardId, fields)
                filledFor = nil
                fill()
                Haptics.success()
                AppState.shared.toast = ToastMessage(text: String(localized: "Board saved"))
            } catch {
                Haptics.error()
                self.error = errorText(error)
            }
        }
    }

    private func archive() {
        Task {
            do {
                try await model.setArchived(boardId, true)
                let id = boardId
                AppState.shared.toast = ToastMessage(text: String(localized: "Board archived"), icon: "archive", undoTitle: String(localized: "Undo"),
                                                     undoName: String(localized: "Archive Board")) {
                    Task { try? await BoardSettingsModel.shared.setArchived(id, false) }
                }
                leaveBoard()
            } catch { self.error = errorText(error) }
        }
    }

    private func delete() {
        Task {
            do {
                try await model.delete(boardId)
                AppState.shared.toast = ToastMessage(text: String(localized: "Board deleted"), icon: "trash")
                leaveBoard()
            } catch { self.error = errorText(error) }
        }
    }

    /// After archiving or deleting: back to Boards.
    private func leaveBoard() {
        router.boardsPath = []
        if case .board(let id) = router.section, id == boardId { router.go(.boards) }
        #if DEBUG
        if model.isDemo, let b = board { BoardsDemo.shared.archive(boardId, name: b.name) }
        #endif
    }
}

/// A settings row's title beside its coloured tile (the same `SettingsTile` as Settings), and an
/// optional value.
struct BoardSettingsLabel: View {
    let title: LocalizedStringKey
    let icon: String
    var tone: String
    var value: String? = nil

    init(_ title: LocalizedStringKey, icon: String, tone: String = "gray", value: String? = nil) {
        self.title = title
        self.icon = icon
        self.tone = tone
        self.value = value
    }

    var body: some View {
        if let value {
            LabeledContent {
                Text(value).monospacedDigit()
            } label: {
                label
            }
        } else {
            label
        }
    }

    private var label: some View {
        Label { Text(title).foregroundStyle(Palette.ink) } icon: { SettingsTile(icon: icon, tone: tone) }
    }
}
