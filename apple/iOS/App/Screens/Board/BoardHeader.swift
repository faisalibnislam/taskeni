import SwiftUI
import TaskeniKit

/// The board's name, look, visibility, description, people and settings (ScrBoard.jsx, top).
struct BoardHeader: View {
    let data: BoardData
    let model: BoardModel
    let files: BoardFiles
    let width: CGFloat
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var editingName = false
    @State private var editingDescription = false
    @State private var name = ""
    @State private var text = ""

    var body: some View {
        let compact = width - 2 * TKSpace.pagePadX(width: width) < 360 + 16 + 260
        let layout = compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 0) { title; description }.frame(maxWidth: .infinity, alignment: .leading)
            actions
        }
    }

    // MARK: name and description

    @ViewBuilder private var title: some View {
        let b = data.board, starred = engine.state.stars[b.id] != nil
        if editingName {
            HStack(spacing: 8) {
                TKInput(nil, placeholder: "Board name", text: $name, onSubmit: saveName).modifier(BoardAutoFocus()).frame(maxWidth: 420)
                TKButton("Save", variant: .primary, size: .sm, action: saveName).fixedSize()
                TKButton("Cancel", variant: .subtle, size: .sm) { editingName = false }.fixedSize()
            }
            .padding(.bottom, 8)
        } else {
            FlowRow(spacing: 12) {
                HStack(spacing: 12) {
                    Button { model.dialog = .look(b.id) } label: { TKBoardIcon(board: b, size: .xl) }
                        .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Change board icon and colour"))
                    Button(action: editName) {
                        Text(b.string("name")).tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain).accessibilityHint(Text("Rename board")).accessibilityAddTraits(.isHeader)
                    Button { engine.toggleStar(b.id) } label: { BoardStar(on: starred, size: 19).frame(width: 32, height: 32) }
                        .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text(starred ? "Remove from Starred" : "Add to Starred")).accessibilityAddTraits(starred ? .isSelected : [])
                }
                visibility
            }
        }
    }

    @ViewBuilder private var description: some View {
        let d = data.board.string("description")
        if editingDescription {
            VStack(alignment: .leading, spacing: 8) {
                TKTextArea(placeholder: "Add a description so people know what belongs here.", text: $text, rows: 3)
                HStack(spacing: 8) {
                    TKButton("Save", variant: .primary, size: .sm) {
                        engine.patchBoard(data.board.id, ["description": .string(text.trimmingCharacters(in: .whitespacesAndNewlines))])
                        editingDescription = false
                    }
                    TKButton("Cancel", variant: .subtle, size: .sm) { editingDescription = false }
                }
            }
            .frame(maxWidth: 640).padding(.top, 12)
        } else {
            Button(action: editDescription) {
                Text(d.isEmpty ? "Add a description so people know what belongs here." : d).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 680, alignment: .leading)
            }
            .buttonStyle(.plain).padding(.top, 8).accessibilityHint(Text("Edit description"))
        }
    }

    private func editName() { name = data.board.string("name"); editingName = true }
    private func editDescription() { text = data.board.string("description"); editingDescription = true }

    private func saveName() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { engine.patchBoard(data.board.id, ["name": .string(n)]) }
        editingName = false
    }

    private var visibility: some View {
        let priv = data.board.str("visibility") == "private"
        let set = { (v: String, title: String) in
            engine.patchBoard(data.board.id, ["visibility": .string(v)])
            toasts.push(Toast(tone: .success, title: title))
        }
        return Menu {
            Section("Who can see this board") {
                BoardMenuButton("Everyone in the workspace", priv ? "users" : "check") { set("workspace", "Board is visible to the workspace") }
                BoardMenuButton("Only added members", priv ? "check" : "lock") { set("private", "Board is private") }
            }
        } label: { TKTag(text: priv ? "Private board" : "Workspace visible", tone: priv ? "gray" : "teal", size: .sm, icon: priv ? "lock" : "users").padding(.vertical, 13).contentShape(.rect) }
        .padding(.vertical, -13)
        .accessibilityLabel(Text(priv ? "Private board" : "Workspace visible")).accessibilityHint(Text("Who can see this board"))
    }

    // MARK: people, settings, New task

    private var actions: some View {
        let b = data.board, s = engine.state
        let people = b.strings("memberIds").compactMap { s.users[$0] }
        return HStack(spacing: 8) {
            BoardPresence(room: "board:" + b.id)
            TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 4, size: .md)
            TKButton("Invite", icon: "users", size: .sm) { model.dialog = .members(b.id) }
            settings
            TKButton("New task", icon: "plus", variant: .primary, size: .sm) {
                if model.view == "board" { model.compose(b.strings("listOrder").first, lane: firstLane) } else { router.quickAdd(QuickAddDraft(boardId: b.id)) }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(minHeight: 44)
    }

    /// With rows on, the composer opens in the first row.
    private var firstLane: String? {
        data.laneBy == "none" ? nil : BoardLanes.lanes(by: data.laneBy, data.board, tasks: data.shown, users: data.state.users).first?.key
    }

    private var settings: some View {
        let b = data.board, id = b.id, s = engine.state, member = !Engine.isGuest(s), open = { (d: BoardDialog) in model.dialog = d }
        let templates = b.docs("templates").count, votes = b.bool("votes")
        let done = b.str("completionListId").flatMap { s.lists[$0]?.str("name") }
        return Menu {
            BoardMenuButton(s.stars[id] == nil ? "Add to Starred" : "Remove from Starred", "star") { engine.toggleStar(id) }
            if member && !b.bool("archived") { BoardMenuButton("Move to category…", "folder") { open(.category(id)) } }
            Section {
                BoardMenuButton("Rename board", "pencil", action: editName)
                BoardMenuButton("Edit description", "pencil", action: editDescription)
                BoardMenuButton("Board guide", "book-open") { model.view = "guide" }
                BoardMenuButton("Icon and colour", b.str("icon") ?? "columns-3") { open(.look(id)) }
                BoardMenuButton("Board members", "users") { open(.members(id)) }
                BoardMenuButton("Archived items", "folder") { open(.archived(id)) }
                BoardMenuButton("Labels", "tag") { open(.labels(id)) }
                BoardMenuButton("Custom fields", "sliders-horizontal") { open(.fields(id)) }
                BoardMenuButton("List totals", "sigma") { open(.totals(id)) }
                if member { BoardMenuButton(votes ? "Turn off votes" : "Turn on votes", "thumbs-up") { engine.setBoardVotes(id, !votes, toasts: toasts) } }
                BoardMenuButton("Task templates" + (templates > 0 ? " (\(templates))" : ""), "layout-grid") { open(.templates(id)) }
                BoardMenuButton(done.map { "Completion list: " + $0 } ?? "Set a completion list", "circle-check") { open(.completion(id)) }
                if member { BoardMenuButton("Share with clients", "share-2") { open(.share(id)) } }
                BoardMenuButton("Automations", "zap") { open(.automations(id)) }
                BoardMenuButton("Request form", "file-text") { open(.form(id)) }
                BoardMenuButton("Email to this board", "mail") { open(.email(id)) }
                BoardMenuButton("Export CSV", "download") { files.exportCSV(b, engine, toasts) }
                BoardMenuButton("Export board (JSON)", "download") { Task { await files.exportJSON(b, engine, toasts) } }
                BoardMenuButton("Import CSV", "upload") { files.picking = .csv(board: id) }
                BoardMenuButton("Print board", "printer") { files.print(data, asList: model.view == "list") }
            }
            Section {
                BoardMenuButton("Add list", "plus") { model.view = "board"; model.addingList = true }
                BoardMenuButton("Duplicate board", "copy") { open(.duplicate(id)) }
            }
            Section {
                BoardMenuButton("Archive board", "folder", role: .destructive) {
                    model.menus.confirm = TKConfirm(title: "Archive this board?", message: b.string("name") + " leaves the boards list. You can restore it from All boards → Archived.", action: "Archive board") {
                        router.go(.boards)
                        engine.archiveBoard(id, toasts: toasts)
                    }
                }
            }
        } label: { BoardIconLabel(icon: "sliders-horizontal", secondary: true) }
        .boardMenuSlop()
        .menuOrder(.fixed)
        .accessibilityLabel(Text("Board settings"))
    }
}

/// The star, filled in amber when it's mine.
struct BoardStar: View {
    let on: Bool
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            if on, let icon = TKIconCache.icon("star") {
                Canvas { ctx, box in
                    ctx.scaleBy(x: box.width / 24, y: box.width / 24)
                    for e in icon.elements { ctx.fill(Path(e.path), with: .foreground) }
                }
                .frame(width: size, height: size)
            }
            TKIcon("star", size: size, strokeWidth: 1.75)
        }
        .foregroundStyle(on ? TK.textWarning : TK.textTertiary)
        .contentShape(.rect)
    }
}

/// Who else has the board open right now (Presence.jsx): a heartbeat every 10 seconds, and their faces.
struct BoardPresence: View {
    let room: String
    @Environment(Engine.self) private var engine
    @Environment(\.scenePhase) private var phase
    @State private var others: [Doc] = []
    @State private var token: String?

    var body: some View {
        Group {
            if !others.isEmpty {
                let names = others.map { $0.string("name").split(separator: " ").first.map(String.init) ?? "Someone" }
                HStack(spacing: 8) {
                    Circle().fill(TK.stateSuccess).frame(width: 7, height: 7)
                    TKAvatarGroup(people: others.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 3, size: .sm)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text((names.count > 2 ? names.prefix(2).joined(separator: ", ") + " and \(names.count - 2) more" : names.joined(separator: " and ")) + (names.count == 1 ? " is" : " are") + " here now"))
            }
        }
        .task(id: "\(room)\(phase == .active)") { if phase == .active, !engine.isDemo { await beat() } }
        .task(id: token) {
            guard let token else { return }
            for await rows in engine.watch("presence:list", ["roomToken": .string(token)]) {
                others = rows.array.filter { $0["online"].bool == true }.compactMap { $0["userId"].string }.filter { $0 != engine.state.userId }.compactMap { engine.state.users[$0] }
            }
        }
    }

    private func beat() async {
        let session = UUID().uuidString
        var end: String?
        while !Task.isCancelled {
            // Being offline only means nobody sees me here; the next beat tries again.
            if let r = try? await engine.mutation("presence:heartbeat", ["roomId": .string(room), "userId": .string(engine.state.userId), "sessionId": .string(session), "interval": 10000]) {
                token = r["roomToken"].string
                end = r["sessionToken"].string
            }
            try? await Task.sleep(for: .seconds(10))
        }
        if let end { Task { _ = try? await engine.mutation("presence:disconnect", ["sessionToken": .string(end)]) } }
    }
}
