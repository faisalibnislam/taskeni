import SwiftUI
import TaskeniKit

/// General: name, description, colour and icon, who sees it, its category, star and completion
/// list; duplicate, archive and delete.
struct BoardGeneralPage: View {
    let boardId: String
    @Environment(Router.self) private var router
    @State private var name = ""
    @State private var about = ""
    @State private var filledFor: String?
    @State private var showColours = false
    @State private var showIcons = false
    @State private var newCategory: String?
    @State private var duplicating = false
    @State private var confirmArchive = false
    @State private var confirmDelete = false
    @State private var error: String?
    @FocusState private var focus: Field?

    private enum Field { case name, about }

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        if let b = model.board(boardId) {
            form(b)
                .onAppear(perform: fill)
                .onChange(of: b.name) { _, _ in if focus != .name { name = b.name } }
                .onChange(of: b.description) { _, _ in if focus != .about { about = b.description } }
                .onChange(of: focus) { old, _ in
                    if old == .name { commitName() }
                    if old == .about { commitAbout() }
                }
                .onDisappear { commitName(); commitAbout() }
                .debugModal(delay: 2) { name in
                    switch name {
                    case "bs.duplicate": duplicating = true
                    case "bs.newCategory": newCategory = ""
                    case "bs.colours": showColours = true
                    case "bs.icons": showIcons = true
                    case "bs.archiveBoard": confirmArchive = true
                    case "bs.deleteBoard": confirmDelete = true
                    default: break
                    }
                }
                .sheet(isPresented: $duplicating) { BoardDuplicateSheet(board: b) }
                .sheet(isPresented: Binding(get: { newCategory != nil }, set: { if !$0 { newCategory = nil } })) {
                    TextEntrySheet(title: String(localized: "New Category"),
                                   message: String(localized: "\(b.name) moves into it. Everyone in the workspace sees the category."),
                                   prompt: String(localized: "Category name"), identifier: "boardsettings.newCategory") { createCategory($0) }
                }
                .boardSettingsError($error)
        }
    }

    private func form(_ b: BoardRecord) -> some View {
        BoardSettingsForm {
            Section {
                HStack(alignment: .center, spacing: 12) {
                    BoardTile(id: b.id, icon: b.icon, color: BoardStyle.hex(nil, key: b.color, id: b.id), size: 40)
                    TextField("Name", text: $name, prompt: Text("Board name"))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.leading)
                        .font(.title3.weight(.semibold))
                        .focused($focus, equals: .name)
                        .onSubmit(commitName)
                        .accessibilityLabel("Board name")
                        .accessibilityIdentifier("boardsettings.name")
                }
                .padding(.vertical, 2)
                TextField("Description", text: $about, prompt: Text("What this board is for"), axis: .vertical)
                    .lineLimit(2...6)
                    .focused($focus, equals: .about)
                    .accessibilityIdentifier("boardsettings.description")
            }

            Section("Look") {
                LabeledContent("Colour") {
                    Button { showColours = true } label: {
                        HStack(spacing: 6) {
                            Circle().fill(Palette.board(BoardStyle.hex(nil, key: b.color, id: b.id), id: b.id))
                                .frame(width: 14, height: 14)
                                .overlay { Circle().strokeBorder(Palette.separator, lineWidth: 0.5) }
                            Text((b.color ?? BoardGeneralPage.colourKey(b)).capitalized)
                        }
                    }
                    .popover(isPresented: $showColours, arrowEdge: .bottom) {
                        BoardColourGrid(selection: b.color ?? BoardGeneralPage.colourKey(b)) { key in
                            showColours = false
                            save(b.id, ["color": .string(key)])
                        }
                    }
                    .accessibilityIdentifier("boardsettings.colour")
                }
                LabeledContent("Icon") {
                    Button { showIcons = true } label: {
                        Label { Text("Choose…") } icon: { Image(lucide: b.icon ?? "columns-3", size: 14) }
                    }
                    .popover(isPresented: $showIcons, arrowEdge: .bottom) {
                        BoardIconGrid(selection: b.icon ?? "columns-3", tint: BoardStyle.hex(nil, key: b.color, id: b.id)) { icon in
                            showIcons = false
                            save(b.id, ["icon": .string(icon)])
                        }
                    }
                    .accessibilityIdentifier("boardsettings.icon")
                }
            }

            Section {
                if !model.isGuest {
                    Picker("Visible To", selection: Binding(get: { b.visibility }, set: { v in
                        save(b.id, ["visibility": .string(v)], toast: v == "private" ? String(localized: "Board is private") : String(localized: "Board is visible to the workspace"))
                    })) {
                        Text("Everyone in the Workspace").tag("workspace")
                        Text("Only People Added").tag("private")
                    }
                    .accessibilityIdentifier("boardsettings.visibility")
                    Picker("Category", selection: Binding(get: { b.categoryId.flatMap { id in model.categories.contains { $0.id == id } ? id : nil } ?? "" }, set: { v in
                        if v == "__new" { newCategory = ""; return }
                        moveToCategory(b, v.isEmpty ? nil : v)
                    })) {
                        Text("None").tag("")
                        if !model.categories.isEmpty { Divider() }
                        ForEach(model.categories) { Text($0.name).tag($0.id) }
                        Divider()
                        Text("New Category…").tag("__new")
                    }
                    .accessibilityIdentifier("boardsettings.category")
                }
                Toggle("Starred", isOn: Binding(get: { model.isStarred(b.id) }, set: { BoardsStars.shared.set(b.id, $0) }))
                    .toggleStyle(TaskeniSwitchStyle())
                Picker("Completion List", selection: Binding(get: { b.completionListId ?? "" }, set: { v in
                    save(b.id, ["completionListId": v.isEmpty ? .null : .string(v)])
                })) {
                    Text("None").tag("")
                    Divider()
                    ForEach(model.lists(of: b.id)) { Text($0.name).tag($0.id) }
                }
            } header: {
                Text("Organise")
            } footer: {
                Text(b.isPrivate ? "Only people added, plus owners and admins, can open this board. Moving a task to the completion list marks it done."
                                 : "Everyone in the workspace can open this board. Moving a task to the completion list marks it done.")
            }

            Section {
                LabeledContent {
                    Button("Duplicate…") { duplicating = true }
                        .accessibilityIdentifier("boardsettings.duplicate")
                } label: {
                    Text("Duplicate Board")
                    Text("A copy with the same lists, labels, fields and templates, and its tasks if you like.")
                }
                LabeledContent {
                    Button("Archive…") { confirmArchive = true }
                        .confirmationDialog(String(localized: "Archive \(b.name)?"), isPresented: $confirmArchive) {
                            Button("Archive Board") { archive(b) }
                        } message: {
                            Text("Its tasks stay, and you can restore it from Boards › Archived at any time.")
                        }
                } label: {
                    Text("Archive Board")
                    Text("Hides it from the sidebar and Boards.")
                }
                if model.canDelete(b) {
                    LabeledContent {
                        Button("Delete…", role: .destructive) { confirmDelete = true }
                            .confirmationDialog(String(localized: "Delete \(b.name)?"), isPresented: $confirmDelete) {
                                Button("Delete Board", role: .destructive) { delete(b) }
                            } message: {
                                Text("It's deleted for everyone, with its tasks. This can't be undone.")
                            }
                    } label: {
                        Text("Delete Board")
                        Text("For everyone, with its tasks.")
                    }
                }
            }
        }
    }

    // MARK: actions

    /// The palette key a board without one shows (its stable fallback colour).
    static func colourKey(_ b: BoardRecord) -> String {
        BoardStyle.palette.first { $0.hex == BoardStyle.hex(nil, id: b.id) }?.key ?? "periwinkle"
    }

    private func fill() {
        guard let b = model.board(boardId), filledFor != b.id else { return }
        filledFor = b.id
        name = b.name
        about = b.description
    }

    private func commitName() {
        guard let b = model.board(boardId) else { return }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { name = b.name; return }
        if n != b.name { save(b.id, ["name": .string(n)]) }
    }

    private func commitAbout() {
        guard let b = model.board(boardId) else { return }
        let d = about.trimmingCharacters(in: .whitespacesAndNewlines)
        if d != b.description { save(b.id, ["description": .string(d)]) }
    }

    private func save(_ id: String, _ fields: [String: JSONValue], toast: String? = nil) {
        boardSettingsRun($error) {
            try await model.update(id, fields)
            if let toast { AppState.shared.toast = ToastMessage(text: toast) }
        }
    }

    private func moveToCategory(_ b: BoardRecord, _ categoryId: String?) {
        guard categoryId != b.categoryId else { return }
        let name = model.categories.first { $0.id == categoryId }?.name ?? String(localized: "Boards")
        save(b.id, ["categoryId": categoryId.map { .string($0) } ?? .null, "sidebarOrder": .null], toast: String(localized: "\(b.name) moved to \(name)"))
    }

    private func createCategory(_ raw: String) {
        let n = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        guard !n.isEmpty, let b = model.board(boardId) else { return }
        let id = AccountStore.uid("cat")
        let order = (model.categories.map(\.order).max() ?? 0) + 1
        boardSettingsRun($error) {
            try await model.apply([
                .put("categories", id, ["wsId": .string(b.wsId), "name": .string(n), "order": .number(order)]),
                .put("boards", b.id, ["categoryId": .string(id), "sidebarOrder": .null]),
            ], board: b.id)
            AppState.shared.toast = ToastMessage(text: String(localized: "\(b.name) moved to \(n)"), icon: "folder")
        }
    }

    private func archive(_ b: BoardRecord) {
        boardSettingsRun($error) {
            try await model.update(b.id, ["archived": true])
            let id = b.id
            AppState.shared.toast = ToastMessage(text: String(localized: "Board archived"), icon: "archive", undoTitle: String(localized: "Undo")) {
                Task { try? await BoardSettingsModel.shared.update(id, ["archived": false]) }
            }
            leave()
        }
    }

    private func delete(_ b: BoardRecord) {
        boardSettingsRun($error) {
            try await model.apply([.delete("boards", b.id)], board: nil)
            AppState.shared.toast = ToastMessage(text: String(localized: "Board deleted"), icon: "trash")
            leave()
        }
    }

    /// After archiving or deleting: back to Boards.
    private func leave() {
        router.go(.boards)
    }
}

// MARK: - Look pickers

/// The web's 20 board pastels.
struct BoardColourGrid: View {
    let selection: String
    let pick: (String) -> Void
    @ScaledMetric(relativeTo: .body) private var swatch: CGFloat = 24

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(swatch + 8), spacing: 6), count: 5), spacing: 6) {
            ForEach(BoardStyle.palette, id: \.key) { c in
                Button { pick(c.key) } label: {
                    Circle()
                        .fill(Palette.board(c.hex, id: ""))
                        .frame(width: swatch, height: swatch)
                        .overlay {
                            if selection == c.key { Image(lucide: "check", size: swatch * 0.5, weight: 2.5).foregroundStyle(Palette.inkFixed) }
                        }
                        .padding(3)
                        .overlay { Circle().strokeBorder(Palette.ink, lineWidth: 1.5).opacity(selection == c.key ? 1 : 0) }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(c.key.capitalized)
                .accessibilityLabel(c.key.capitalized)
                .accessibilityAddTraits(selection == c.key ? .isSelected : [])
            }
        }
        .padding(12)
    }
}

/// The web's 40 board icons.
struct BoardIconGrid: View {
    let selection: String
    let tint: String
    let pick: (String) -> Void
    @ScaledMetric(relativeTo: .body) private var cell: CGFloat = 30

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 4), count: 8), spacing: 4) {
            ForEach(BoardAdmin.icons, id: \.self) { name in
                Button { pick(name) } label: {
                    Image(lucide: name, size: cell * 0.55)
                        .foregroundStyle(selection == name ? Palette.inkFixed : Palette.secondary)
                        .frame(width: cell, height: cell)
                        .background(selection == name ? Palette.board(tint, id: "") : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .rowHighlight(radius: 7)
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(name.replacingOccurrences(of: "-", with: " ").capitalized)
                .accessibilityLabel(name.replacingOccurrences(of: "-", with: " "))
                .accessibilityAddTraits(selection == name ? .isSelected : [])
            }
        }
        .padding(12)
    }
}

// MARK: - Duplicate

/// Duplicate board: a copy with its lists, labels, fields, templates and guide; its open tasks too
/// when asked (as the web's duplicateBoard).
struct BoardDuplicateSheet: View {
    let board: BoardRecord
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router
    @State private var name = ""
    @State private var withTasks = false
    @State private var working = false
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        DialogSheet(String(localized: "Duplicate \(board.name)"),
                    subtitle: String(localized: "Lists, labels, custom fields, templates and the guide come along. The copy gets its own colour.")) {
            Section {
                TextField("Name", text: $name)
                    .accessibilityIdentifier("boardsettings.duplicate.name")
                Toggle(isOn: $withTasks) {
                    Text("Copy its tasks")
                    Text("Open tasks with their checklists, labels and fields. Comments stay behind.")
                }
                .toggleStyle(TaskeniSwitchStyle())
            }
        } footer: {
            DialogButtons(String(localized: "Duplicate"), disabled: name.trimmingCharacters(in: .whitespaces).isEmpty, working: working,
                          identifier: "boardsettings.duplicate.confirm", cancel: { dismiss() }, run: duplicate) {
                if let error { BoardSettingsErrorText(message: error) }
            }
        }
        .onAppear { name = String(localized: "\(board.name) (copy)") }
    }

    private func duplicate() {
        working = true
        Task {
            defer { working = false }
            do {
                let id = try await Self.duplicate(board, name: name.trimmingCharacters(in: .whitespacesAndNewlines), withTasks: withTasks)
                AppState.shared.toast = ToastMessage(text: String(localized: "Board duplicated"), icon: "copy")
                dismiss()
                if !model.isDemo { router.openBoard(id) }
            } catch {
                self.error = errorText(error)
            }
        }
    }

    /// The ops the web's duplicateBoard makes, sent in chunks the server takes in one transaction.
    static func duplicate(_ src: BoardRecord, name: String, withTasks: Bool) async throws -> String {
        let model = BoardSettingsModel.shared
        let nid = AccountStore.uid("b")
        var listMap: [String: String] = [:]
        let open = model.lists(of: src.id)
        var changes: [BoardSettingsModel.Change] = []
        for (i, l) in open.enumerated() {
            let nl = AccountStore.uid("l")
            listMap[l.id] = nl
            var f: [String: JSONValue] = ["boardId": .string(nid), "name": .string(l.name), "order": .number(Double(i))]
            if let w = l.wipLimit { f["wipLimit"] = .number(Double(w)) }
            if let s = l.staleDays { f["staleDays"] = .number(Double(s)) }
            changes.append(.put("lists", nl, f))
        }
        var labelMap: [String: String] = [:]
        let labels: [JSONValue] = src.labels.map { l in
            let id = AccountStore.uid("lb")
            labelMap[l.id] = id
            return ["id": .string(id), "name": .string(l.name), "tone": .string(l.tone)]
        }
        // The copy keeps the icon and gets a colour of its own, so the two tell apart.
        let used = Set(model.boards.values.compactMap { $0["color"].string })
        let colour = BoardStyle.palette.map(\.key).first { !used.contains($0) && $0 != src.color } ?? BoardStyle.palette.map(\.key).first { $0 != src.color } ?? "mint"
        let listIds = open.compactMap { listMap[$0.id] }
        let templates: [JSONValue] = src.templates.map { t in
            var c = t
            c.id = AccountStore.uid("tt")
            c.labelIds = t.labelIds.compactMap { labelMap[$0] }
            return c.json
        }
        var board: [String: JSONValue] = [
            "wsId": .string(src.wsId), "name": .string(name), "description": .string(src.description), "visibility": .string(src.visibility),
            "memberIds": .array(src.memberIds.map { .string($0) }), "icon": .string(src.icon ?? "columns-3"), "color": .string(colour),
            "labels": .array(labels), "listOrder": .array(listIds.map { .string($0) }),
            "completionListId": .from(src.completionListId.flatMap { listMap[$0] } ?? listIds.last),
            "categoryId": .from(src.categoryId), "fields": .array(src.fields.map(\.json)), "templates": .array(templates),
            "votes": .bool(src.votes),
        ]
        if !src.guide.isEmpty { board["guide"] = .string(src.guide) }
        if let s = src.totalsSource { board["listTotals"] = ["source": .string(s), "op": .string(src.totalsOp)] }
        changes.insert(.put("boards", nid, board), at: 0)
        if withTasks {
            try await model.loadTasks(src.id)
            let rows = model.tasks.filter { $0["archived"].bool != true && $0["listId"].string.flatMap { listMap[$0] } != nil }
            var taskMap: [String: String] = [:]
            for t in rows { if let id = t["id"].string { taskMap[id] = AccountStore.uid("t") } }
            for t in rows {
                guard let id = t["id"].string, let nt = taskMap[id], let list = t["listId"].string.flatMap({ listMap[$0] }) else { continue }
                var f: [String: JSONValue] = ["boardId": .string(nid), "listId": .string(list)]
                for key in ["order", "title", "description", "assigneeIds", "priority", "startDate", "dueDate", "dueTime", "done", "completedAt", "estimate", "custom"] {
                    let v = t[key]
                    if !v.isNull { f[key] = v }
                }
                f["labelIds"] = .array(t["labelIds"].array.compactMap { $0.string.flatMap { labelMap[$0] } }.map { .string($0) })
                f["checklists"] = .array(t["checklists"].array.map { c in
                    ["id": .string(AccountStore.uid("cl")), "title": c["title"],
                     "items": .array(c["items"].array.map { ["id": .string(AccountStore.uid("ci")), "text": $0["text"], "done": $0["done"]] })]
                })
                if let p = t["parentId"].string { f["parentId"] = .from(taskMap[p]) }
                changes.append(.put("tasks", nt, f))
            }
        }
        // Boards and lists first, then tasks, 400 ops at a time (the web's chunk size).
        var start = 0
        while start < changes.count {
            let chunk = Array(changes[start..<min(start + 400, changes.count)])
            try await model.apply(chunk, board: nil)
            start += 400
        }
        return nid
    }
}
