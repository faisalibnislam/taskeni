import SwiftUI
import TaskeniKit

/// A colour swatch grid and an icon grid for a board's tile.
struct BoardLookPicker: View {
    @Binding var color: String
    @Binding var icon: String

    var body: some View {
        Section("Colour") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 12)], spacing: 12) {
                ForEach(BoardStyle.palette, id: \.key) { c in
                    Button { color = c.key } label: {
                        Circle()
                            .fill(Color(platform: PlatformColor(hex: UInt32(c.hex.dropFirst(), radix: 16) ?? 0)))
                            .frame(width: 36, height: 36)
                            .overlay {
                                if color == c.key {
                                    TKIcon("check", size: 15, weight: 2).foregroundStyle(TK.inkFixed)
                                }
                            }
                            .overlay { Circle().strokeBorder(TK.ink.opacity(color == c.key ? 0.7 : 0), lineWidth: 2).padding(-3) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(c.key.capitalized)
                    .accessibilityAddTraits(color == c.key ? .isSelected : [])
                }
            }
            .padding(.vertical, 8)
        }
        Section("Icon") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                ForEach(BoardAdmin.icons, id: \.self) { name in
                    Button { icon = name } label: {
                        TKIcon(name, size: 19, weight: 1.6)
                            .foregroundStyle(icon == name ? TK.inkFixed : TK.ink2)
                            .frame(width: 42, height: 42)
                            .background(icon == name ? BoardTile.color(BoardStyle.hex(nil, key: color, id: ""), id: "") : TK.muted,
                                        in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name.replacingOccurrences(of: "-", with: " "))
                    .accessibilityAddTraits(icon == name ? .isSelected : [])
                }
            }
            .padding(.vertical, 8)
        }
    }
}

/// New board: name, template, who sees it, and its look.
struct NewBoardSheet: View {
    var onCreated: (String) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var template = "blank"
    @State private var visibility = AccountStore.shared.workspace?.defaultVisibility ?? "workspace"
    @State private var color = BoardStyle.palette.randomElement()!.key
    @State private var icon = "columns-3"
    @State private var working = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        BoardTile(id: "", icon: icon, colorHex: BoardStyle.hex(nil, key: color, id: ""), size: 44)
                        TextField("Board name", text: $name)
                            .font(TK.Font.h3)
                            .focused($focused)
                            .submitLabel(.done)
                    }
                }
                Section {
                    NavigationLink {
                        TemplatePicker(selection: $template)
                    } label: {
                        LabeledContent("Start from", value: BoardAdmin.templates.first { $0.id == template }?.name ?? "")
                    }
                    WebPicker("Visible to", selection: $visibility) {
                        Text("Everyone here").tag("workspace")
                        Text("Only people I add").tag("private")
                    }
                } footer: {
                    if let t = BoardAdmin.templates.first(where: { $0.id == template }) {
                        Text("Lists: " + t.lists.joined(separator: ", ") + ".")
                    }
                }
                BoardLookPicker(color: $color, icon: $icon)
            }
            .settingsPage("New board")
            .settingsActions {
                SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                SettingsAction(.confirmationAction) {
                    if working { TKSpinner().foregroundStyle(TK.ink3) } else {
                        Button("Create") { create() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onChange(of: template) { _, t in
                if let tpl = BoardAdmin.templates.first(where: { $0.id == t }) { icon = tpl.icon }
            }
            .onAppear { focused = true }
            .errorAlert($error)
        }
    }

    private func create() {
        guard let tpl = BoardAdmin.templates.first(where: { $0.id == template }) else { return }
        working = true
        Task {
            defer { working = false }
            do {
                let id = try await BoardAdmin.shared.createBoard(name: name, template: tpl, color: color, icon: icon, visibility: visibility)
                Haptics.success()
                dismiss()
                onCreated(id)
            } catch { self.error = errorText(error) }
        }
    }
}

/// The board templates, on the app's own background like the rest of the sheet.
private struct TemplatePicker: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
          Section {
            ForEach(BoardAdmin.templates) { t in
                Button {
                    selection = t.id
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        BoardTile(id: t.id, icon: t.icon, colorHex: nil, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.name).foregroundStyle(TK.ink)
                            Text(t.lists.joined(separator: " · ")).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(2)
                        }
                        Spacer()
                        if selection == t.id { TKIcon("check", size: 15).foregroundStyle(TK.ink) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == t.id ? .isSelected : [])
                .accessibilityHint(t.detail)
            }
          }
        }
        .settingsPage("Start from")
    }
}

/// A board's settings: name, description, look, who sees it, lists, labels, star, archive, delete.
struct BoardSettingsView: View {
    @Environment(Router.self) private var router
    let boardId: String
    @Environment(\.dismiss) private var dismiss
    private var admin: BoardAdmin { BoardAdmin.shared }
    private var account: AccountStore { AccountStore.shared }
    @State private var name = ""
    @State private var detail = ""
    @State private var color = ""
    @State private var icon = ""
    @State private var visibility = "workspace"
    @State private var loadedFor: String?
    @State private var saving = false
    @State private var confirmArchive = false
    @State private var confirmDelete = false
    @State private var error: String?

    private var board: BoardAdmin.Board? { admin.board(boardId) }
    private var isGuest: Bool { account.myRole == "guest" }

    private var dirty: Bool {
        guard let b = board else { return false }
        return name != b.name || detail != (b.description ?? "") || color != (b.color ?? "") || icon != (b.icon ?? "") || visibility != (b.visibility ?? "workspace")
    }

    var body: some View {
        Form {
            if let b = board {
                Section {
                    HStack(spacing: 12) {
                        BoardTile(id: b.id, icon: icon, colorHex: BoardStyle.hex(nil, key: color, id: b.id), size: 44)
                        TextField("Board name", text: $name).font(TK.Font.h3)
                    }
                    TextField("What this board is for", text: $detail, axis: .vertical).lineLimit(2...5)
                }
                Section {
                    NavigationLink { BoardListsView(boardId: boardId) } label: {
                        LabeledContent("Lists", value: "\(admin.lists(of: boardId).count)")
                    }
                    NavigationLink { BoardLabelsView(boardId: boardId) } label: {
                        LabeledContent("Labels", value: "\(b.labels.count)")
                    }
                    if !isGuest {
                        WebPicker("Visible to", selection: $visibility) {
                            Text("Everyone here").tag("workspace")
                            Text("Only people added").tag("private")
                        }
                        if visibility == "private" {
                            NavigationLink { BoardPeopleView(boardId: boardId) } label: {
                                LabeledContent("People", value: "\(b.memberIds.count)")
                            }
                        }
                    }
                    Toggle("Starred", isOn: Binding(get: { admin.starred.contains(boardId) }, set: { on in run { try await admin.setStarred(boardId, on) } }))
                        .tint(TK.success)
                } footer: {
                    Text(visibility == "private" ? "Only people added, plus owners and admins." : "Everyone in the workspace.")
                }
                if !isGuest {
                    Section {
                        NavigationLink { BoardAutomationsView(boardId: boardId) } label: {
                            SettingsLabel(title: "Automations", icon: "bolt.fill", tone: "yellow")
                        }
                        NavigationLink { BoardFormView(boardId: boardId) } label: {
                            SettingsLabel(title: "Request form", icon: "tray.and.arrow.down.fill", tone: "blue")
                        }
                        if visibility != "private" {
                            NavigationLink { BoardShareLinksView(boardId: boardId) } label: {
                                SettingsLabel(title: "Share with clients", icon: "link", tone: "green")
                            }
                        }
                    } footer: {
                        Text("Rules, request forms and share links.")
                    }
                }
                BoardLookPicker(color: $color, icon: $icon)
                Section {
                    // Each confirmation is attached to its own button, so on iPad the popover points at it.
                    Button { confirmArchive = true } label: { TKLabel("Archive board", icon: "inbox").foregroundStyle(TK.ink) }
                        .buttonStyle(.plain)
                        .tkConfirm(isPresented: $confirmArchive, title: "Archive \(board?.name ?? "this board")?",
                                   message: "Its tasks stay, and you can restore it from Boards any time.", confirmTitle: "Archive board") {
                            run {
                                try await admin.setArchived(boardId, true)
                                AppState.shared.toast = ToastMessage(text: "Board archived", undoTitle: "Undo", undo: { Task { try? await BoardAdmin.shared.setArchived(boardId, false) } })
                                leaveBoard()
                            }
                        }
                    if admin.canDelete(b) {
                        Button { confirmDelete = true } label: { TKLabel("Delete board…", icon: "trash").foregroundStyle(TK.danger) }
                            .buttonStyle(.plain)
                            .tkConfirm(isPresented: $confirmDelete, title: "Delete \(board?.name ?? "this board")?",
                                       message: "Deleted for everyone, for good.",
                                       confirmTitle: "Delete board", destructive: true) {
                                run {
                                    try await admin.delete(boardId)
                                    AppState.shared.toast = ToastMessage(text: "Board deleted")
                                    leaveBoard()
                                }
                            }
                    }
                } footer: {
                    Text("Restore archived boards from Boards.")
                }
            } else {
                Section { TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity) }
            }
        }
        .settingsPage("Board settings")
        .settingsActions {
            SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
            SettingsAction(.confirmationAction, hidesUntilEnabled: true) {
                if saving { TKSpinner().foregroundStyle(TK.ink3) } else {
                    Button("Save") {
                        run {
                            var f: [String: JSONValue] = ["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "description": .string(detail), "color": .string(color), "icon": .string(icon)]
                            if !isGuest { f["visibility"] = .string(visibility) }
                            try await admin.update(boardId, f)
                            AppState.shared.toast = ToastMessage(text: "Board saved", icon: "checkmark.circle.fill")
                            dismiss()
                        }
                    }
                    .disabled(!dirty || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .errorAlert($error)
        .task {
            if !admin.loaded || board == nil { await admin.load() }
            fill()
        }
        .onChange(of: board) { _, _ in fill() }
    }

    private func fill() {
        guard let b = board, loadedFor != b.id else { return }
        loadedFor = b.id
        name = b.name
        detail = b.description ?? ""
        color = b.color ?? BoardStyle.palette.first { $0.hex == BoardStyle.hex(nil, id: b.id) }?.key ?? "periwinkle"
        icon = b.icon ?? "columns-3"
        visibility = b.visibility ?? "workspace"
    }

    /// After archiving or deleting: back to the boards list.
    private func leaveBoard() {
        let app = AppState.shared
        dismiss()
        router.boardsPath = []
    }

    private func run(_ work: @escaping () async throws -> Void) {
        saving = true
        Task {
            defer { saving = false }
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

/// Rename, reorder, limit, archive and add lists; pick the list that completes tasks.
struct BoardListsView: View {
    let boardId: String
    private var admin: BoardAdmin { BoardAdmin.shared }
    @State private var editing: BoardAdmin.List?
    @State private var adding = false
    @State private var newName = ""
    @State private var error: String?

    private func move(_ lists: [BoardAdmin.List], _ i: Int, _ by: Int) {
        var ids = lists.map(\.id)
        let to = i + by
        guard ids.indices.contains(to) else { return }
        ids.swapAt(i, to)
        Haptics.select()
        run { try await admin.reorderLists(boardId, ids) }
    }

    var body: some View {
        let lists = admin.lists(of: boardId)
        let board = admin.board(boardId)
        Form {
            Section {
                ForEach(Array(lists.enumerated()), id: \.element.id) { i, l in
                    HStack(spacing: 4) {
                    VStack(spacing: 0) {
                        TKIconButton(icon: "chevron-up", label: "Move \(l.name) up", variant: .subtle, size: .sm) { move(lists, i, -1) }
                            .frame(minWidth: 28, minHeight: 22).disabled(i == 0)
                        TKIconButton(icon: "chevron-down", label: "Move \(l.name) down", variant: .subtle, size: .sm) { move(lists, i, 1) }
                            .frame(minWidth: 28, minHeight: 22).disabled(i == lists.count - 1)
                    }
                    Button { editing = l } label: {
                        HStack {
                            Text(l.name).foregroundStyle(TK.ink)
                            if board?.completionListId == l.id {
                                TKIcon("circle-check", size: 15).foregroundStyle(TK.success)
                            }
                            Spacer()
                            if let w = l.wipLimit { Text("Limit \(Int(w))").font(TK.Font.meta).foregroundStyle(TK.ink3) }
                            TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3).accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(board?.completionListId == l.id ? "Completes tasks" : "")
                    }
                }
                Button { newName = ""; adding = true } label: { TKLabel("Add list", icon: "plus").foregroundStyle(TK.ink) }
                    .buttonStyle(.plain)
            } footer: {
                Text("Tasks moved to the ticked list are marked done.")
            }
            let archived = admin.archivedLists(of: boardId)
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { l in
                        HStack {
                            Text(l.name).foregroundStyle(TK.ink3)
                            Spacer()
                            TKButton("Restore", variant: .secondary, size: .sm) { run { try await admin.updateList(l, ["archived": false]) } }
                        }
                    }
                }
            }
        }
        .settingsPage("Lists")
        .tkPageCover(item: $editing) { ListEditSheet(list: $0) }
        .tkSheet(isPresented: $adding, title: "New list") {
            TKNameForm(placeholder: "List name", action: "Add list", text: $newName) { run { try await admin.addList(boardId, name: newName) } }
        }
        .errorAlert($error)
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

private struct ListEditSheet: View {
    let list: BoardAdmin.List
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var limitOn = false
    @State private var limit = 5
    @State private var completes = false
    @State private var working = false
    @State private var error: String?
    private var admin: BoardAdmin { BoardAdmin.shared }

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("List name", text: $name) }
                Section {
                    Toggle("Limit open tasks", isOn: $limitOn)
                    if limitOn { TKStepper("At most \(limit)", value: $limit, in: 1...99) }
                } footer: {
                    Text("The count turns red above this.")
                }
                Section {
                    Toggle("Moving a task here completes it", isOn: $completes)
                }
                Section {
                    Button("Archive list", role: .destructive) {
                        save(["archived": true])
                    }
                } footer: {
                    Text("Restore it from Lists.")
                }
            }
            .settingsPage(list.name)
            .settingsActions {
                SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                SettingsAction(.confirmationAction, hidesUntilEnabled: true) {
                    if working { TKSpinner().foregroundStyle(TK.ink3) } else {
                        Button("Save") {
                            save(["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "wipLimit": limitOn ? .number(Double(limit)) : .null])
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onAppear {
                name = list.name
                limitOn = list.wipLimit != nil
                limit = Int(list.wipLimit ?? 5)
                completes = admin.board(list.boardId)?.completionListId == list.id
            }
            .errorAlert($error)
        }
    }

    private func save(_ fields: [String: JSONValue]) {
        working = true
        Task {
            defer { working = false }
            do {
                try await admin.updateList(list, fields)
                let wasCompletion = admin.board(list.boardId)?.completionListId == list.id
                if completes != wasCompletion {
                    try await admin.update(list.boardId, ["completionListId": completes ? .string(list.id) : .null])
                }
                dismiss()
            } catch { self.error = errorText(error) }
        }
    }
}

/// The board's labels: add, rename, recolour, delete.
struct BoardLabelsView: View {
    let boardId: String
    private var admin: BoardAdmin { BoardAdmin.shared }
    @State private var editing: BoardAdmin.Label?
    @State private var error: String?

    var body: some View {
        let labels = admin.board(boardId)?.labels ?? []
        Form {
            Section {
                ForEach(labels) { l in
                    Button { editing = l } label: {
                        HStack {
                            LabelChip(name: l.name, tone: l.tone)
                            Spacer()
                            TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3).accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tkSwipe(trailing: [TKSwipeAction(title: "Delete", icon: "trash", fill: TK.stateDanger, ink: TK.inkFixed) {
                        run { try await admin.setLabels(boardId, labels.filter { $0.id != l.id }) }
                    }])
                }
                Button {
                    editing = BoardAdmin.Label(id: AccountStore.uid("lb"), name: "", tone: "blue")
                } label: { TKLabel("Add label", icon: "plus").foregroundStyle(TK.ink) }
                .buttonStyle(.plain)
            } footer: {
                Text("Labels group tasks by type or theme, for filters, rules and reports. Swipe one to delete it; tasks lose it too.")
            }
        }
        .settingsPage("Labels")
        .tkPageCover(item: $editing) { label in
            LabelEditSheet(label: label, others: labels.filter { $0.id != label.id }.map(\.name)) { saved in
                var next = labels
                if let i = next.firstIndex(where: { $0.id == saved.id }) { next[i] = saved } else { next.append(saved) }
                try await admin.setLabels(boardId, next)
            }
        }
        .errorAlert($error)
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

private struct LabelEditSheet: View {
    let label: BoardAdmin.Label
    /// The board's other label names, to keep names unique.
    var others: [String] = []
    let save: (BoardAdmin.Label) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var tone = "blue"
    @State private var working = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Label name", text: $name)
                } footer: {
                    if let problem = BoardAdmin.labelProblem(name, others: others) {
                        Text(problem).foregroundStyle(TK.danger)
                    }
                }
                Section("Colour") {
                    ForEach(BoardAdmin.labelTones, id: \.key) { t in
                        Button { tone = t.key } label: {
                            HStack {
                                LabelChip(name: name.isEmpty ? t.name : name, tone: t.key)
                                Spacer()
                                if tone == t.key { TKIcon("check", size: 15).foregroundStyle(TK.ink) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(t.name)
                        .accessibilityAddTraits(tone == t.key ? .isSelected : [])
                    }
                }
            }
            .settingsPage(label.name.isEmpty ? "New label" : "Edit label")
            .settingsActions {
                SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                SettingsAction(.confirmationAction, hidesUntilEnabled: true) {
                    if working { TKSpinner().foregroundStyle(TK.ink3) } else {
                        Button("Save") {
                            working = true
                            Task {
                                defer { working = false }
                                do {
                                    try await save(BoardAdmin.Label(id: label.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), tone: tone))
                                    dismiss()
                                } catch { self.error = errorText(error) }
                            }
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || BoardAdmin.labelProblem(name, others: others) != nil)
                    }
                }
            }
            .onAppear {
                name = label.name
                tone = label.tone
            }
            .errorAlert($error)
        }
    }
}

/// Who's on a private board.
struct BoardPeopleView: View {
    let boardId: String
    private var admin: BoardAdmin { BoardAdmin.shared }
    private var account: AccountStore { AccountStore.shared }
    @State private var error: String?

    var body: some View {
        let ids = Set(admin.board(boardId)?.memberIds ?? [])
        Form {
            Section {
                ForEach(account.members) { p in
                    Button {
                        var next = ids
                        if next.contains(p.id) { next.remove(p.id) } else { next.insert(p.id) }
                        guard !next.isEmpty else { return }
                        Task {
                            do { try await admin.setMembers(boardId, Array(next)) } catch { self.error = errorText(error) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Avatar(name: p.name, color: p.color ?? "gray", image: p.avatar, size: 32)
                            Text(p.name).foregroundStyle(TK.ink)
                            Spacer()
                            if ids.contains(p.id) { TKIcon("check", size: 15).foregroundStyle(TK.ink) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(ids.contains(p.id) ? "On this board" : "")
                    .accessibilityAddTraits(ids.contains(p.id) ? .isSelected : [])
                }
            } footer: {
                Text("Owners and admins always see it.")
            }
        }
        .settingsPage("People")
        .errorAlert($error)
    }
}
