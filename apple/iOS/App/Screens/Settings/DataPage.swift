import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Settings › Data & Trash.
struct DataPage: View {
    enum Reading { case taskeni, trello, csv }

    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    @State private var file: SharedFile?
    @State private var reading: Reading = .taskeni
    @State private var choosing = false
    @State private var ask: SettingsAsk?
    @State private var exporting = false

    var body: some View {
        let s = engine.state
        let manages = Engine.canManageWorkspace(s)
        SettingsSection("Workspace copy", anchor: "set-data") {
            SettingsStats(items: [
                (s.boards.values.count { !$0.bool("stub") }, "Boards"), (s.tasks.count, "Tasks"),
                (s.tasks.values.reduce(0) { $0 + ($1["attachments"]?.array.count ?? 0) }, "Attachments"), (s.series.count, "Recurring schedules"),
            ], minimum: 130)
            FlowRow(spacing: 8) {
                if manages { TKButton("Export workspace (JSON)", icon: "download", size: .sm, loading: exporting, action: exportWorkspace) }
                TKButton("Import a Taskeni export", icon: "upload", size: .sm) { choose(.taskeni) }
            }
            .padding(.top, 16)
            SettingsMeta(manages
                ? "Every board you can see, with comments, custom fields and history in each column. Files are listed with download links. Importing adds boards as new; nothing already here changes."
                : "Owners and admins can export the whole workspace. You can export any board you can see from its board menu.").padding(.top, 8)
        }
        BackupsSection(file: $file, propose: propose)
        SettingsSection("Import from Trello", anchor: "set-trello") {
            SettingsSteps(items: ["In Trello, open the board menu → Print, export and share → Export as JSON.", "Choose the downloaded file here."])
            SettingsMeta("Attachments, comments, and archived lists stay in Trello.").padding(.top, 8)
            TKButton("Import Trello JSON", icon: "upload", size: .sm) { choose(.trello) }.padding(.top, 16)
        }
        SettingsSection("Spreadsheets", description: "CSV import and export.", anchor: "set-csv") {
            FlowRow(spacing: 8) {
                TKButton("Import CSV", icon: "upload", size: .sm) { choose(.csv) }
                TKButton("Export CSV", icon: "download", size: .sm, action: exportCSV)
            }
        }
        TrashSection()
            .sharesFile($file)
            .settingsAsk($ask)
            .fileImporter(isPresented: $choosing, allowedContentTypes: reading == .csv ? [.commaSeparatedText, .plainText] : [.json]) { result in
                switch result {
                case .success(let url): read(url)
                case .failure(let error): toasts.push(Toast(tone: .error, title: "Couldn’t open the file", description: error.localizedDescription))
                }
            }
    }

    // MARK: out

    private func exportWorkspace() {
        guard let ws = engine.state.workspace else { return }
        exporting = true
        toasts.push(Toast(title: "Preparing the export…"))
        Task {
            await toasts.run(fail: "Couldn’t export") {
                if engine.isDemo {
                    file = try SharedFile.write(ws.string("name", "Workspace") + " \(T.todayISO()).json", json: WorkspaceExport.fromStore(engine.state))
                } else {
                    file = try await ExportedFile(engine.settingsCall(.action, "dataExport:exportWorkspace", ["wsId": .string(ws.id)])).shared()
                }
                return .null
            }
            exporting = false
        }
    }

    private func exportCSV() {
        let s = engine.state
        let tasks = T.visibleTasks(s, s.userId).sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }
        do {
            file = try SharedFile.write((s.workspace?.string("name") ?? "Tasks") + " \(T.todayISO()).csv", Data(TaskSheet.export(tasks, s).utf8))
        } catch { toasts.push(Toast(tone: .error, title: "Couldn’t export", description: Engine.errorText(error))) }
    }

    // MARK: in

    private func choose(_ what: Reading) {
        if what == .csv && targetBoard == nil { toasts.push(Toast(title: "Create a board first")); return }
        reading = what
        choosing = true
    }

    private var targetBoard: Doc? { T.visibleBoards(engine.state, engine.state.userId).first { !$0.bool("archived") } }

    private func read(_ url: URL) {
        let name = url.lastPathComponent
        guard let data = PickedFile.data(url) else {
            toasts.push(Toast(tone: .error, title: "Couldn’t open \(name)"))
            return
        }
        if reading == .csv { readCSV(data, name); return }
        let json = BoardImport.json(data)
        if let json, BoardImport.isTaskeni(json) { propose(json, name, nil); return }
        if reading == .taskeni {
            toasts.push(Toast(tone: .error, title: "Couldn’t import \(name)", description: "It isn’t a Taskeni export. Use a file made with Export workspace (JSON) or Export board (JSON). Trello files go under Import from Trello."))
            return
        }
        do {
            guard let o = engine.importOptions() else { return }
            let x = try BoardImport.trello(json ?? .null, o)
            let board = x.boards[0]
            ask = SettingsAsk(title: "Import “\(board.string("name"))” from Trello?", message: x.summary, action: "Import board", danger: false) {
                engine.add(x, freshLook: true)
                toasts.push(Toast(tone: .success, title: "Imported " + board.string("name"), actionLabel: "Open board") { router.open(path: "/b/" + board.id) })
                return nil
            }
        } catch { toasts.push(Toast(tone: .error, title: "Couldn't import \(name)", description: Engine.errorText(error))) }
    }

    /// `importTaskeni`: says what would be added, then adds it.
    private func propose(_ json: JSONValue, _ name: String, _ restore: (board: String, name: String)?) {
        guard let o = engine.importOptions(json, only: restore.map { [$0.board] }, suffix: restore == nil ? "" : " (restored)") else { return }
        do {
            let x = try BoardImport.taskeni(json, o)
            let one = x.boards.count == 1
            let first = x.boards[0]
            ask = SettingsAsk(title: restore.map { "Restore “\($0.name)”?" } ?? (one ? "Import “\(first.string("name"))”?" : "Import \(x.boards.count) boards?"),
                              message: x.summary, action: one ? "Add board" : "Add \(x.boards.count) boards", danger: false) {
                engine.add(x)
                toasts.push(Toast(tone: .success, title: one ? "Added " + first.string("name") : "Added \(x.boards.count) boards",
                                  actionLabel: one ? "Open board" : "See boards") { router.open(path: one ? "/b/" + first.id : "/boards") })
                return nil
            }
        } catch { toasts.push(Toast(tone: .error, title: "Couldn’t import \(name)", description: Engine.errorText(error))) }
    }

    private func readCSV(_ data: Data, _ name: String) {
        guard let board = targetBoard else { return }
        let s = engine.state
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let lists = board.strings("listOrder").compactMap { s.lists[$0] }
        let (drafts, warnings) = TaskSheet.drafts(text, board: board, lists: lists, users: Array(s.users.values))
        guard !drafts.isEmpty else {
            toasts.push(Toast(tone: .error, title: "No tasks found in \(name)", description: warnings.first ?? "The file needs a header row with a Title (or Name/Task) column."))
            return
        }
        let more = warnings.count > 4 ? " (+\(warnings.count - 4) more)" : ""
        ask = SettingsAsk(title: "Import \(drafts.count) task\(drafts.count == 1 ? "" : "s") into \(board.string("name"))?",
                          message: warnings.isEmpty ? "Columns were matched by name." : warnings.prefix(4).joined(separator: " ") + more, action: "Import tasks", danger: false) {
            let undo = engine.editWithUndo { st in for d in drafts { Engine.addTask(&st, board: board.id, list: d.listId, title: d.title, extra: d.extra) } }
            toasts.push(Toast(tone: .success, title: "\(drafts.count) tasks imported", actionLabel: "Undo", action: undo))
            return nil
        }
    }
}

enum PickedFile {
    static func data(_ url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }
}

/// What the export functions return: the file itself, or a link to it when it's large.
struct ExportedFile: Sendable {
    let name: String
    let json: String?
    let url: URL?

    init(_ r: JSONValue) {
        name = r["name"].string ?? "Taskeni export.json"
        json = r["json"].string
        url = r["url"].string.flatMap(URL.init(string:))
    }

    func data() async throws -> Data {
        if let json { return Data(json.utf8) }
        guard let url else { throw KitClient.Failure.server("") }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw KitClient.Failure.server("") }
            return data
        } catch is URLError { throw KitClient.Failure.offline }
    }

    func shared() async throws -> SharedFile { try await SharedFile.write(name, data()) }
}

/// Nightly backups (Business): the last 30, to download or to copy one board back from.
private struct BackupsSection: View {
    @Binding var file: SharedFile?
    let propose: (JSONValue, String, (board: String, name: String)?) -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var data = ServerValue()
    @State private var busy: String?
    @State private var restoring: OpenBackup?
    @State private var chosen: (json: JSONValue, board: String, name: String)?

    struct OpenBackup: Identifiable { let id: String; let when: String; let json: JSONValue; let boards: [(value: String, label: String)] }

    var body: some View {
        SettingsSection("Backups", description: "Every night Taskeni saves a copy of the whole workspace and keeps it for 30 days.", anchor: "set-backups") {
            switch data.phase {
            case .loading: SettingsLoading()
            case .failed(let why): SettingsLoadError(title: "Backups", reason: why) { data.retry() }
            case .ready(let v):
                let rows = v["rows"].array.map(\.object)
                if v["business"].bool != true { SettingsMeta("Nightly backups are part of the Business plan.") }
                else if v["canManage"].bool != true { SettingsMeta("Owners and admins can download backups and restore boards from them.") }
                else if rows.isEmpty { TKEmptyState(icon: "clock", title: "No backups yet", description: "The first one is made tonight.") }
                else { ForEach(rows, id: \.id) { row($0, first: $0.id == rows.first?.id) } }
            }
        }
        .loads(data, engine, "dataExport:backups", engine.state.currentWorkspaceId.map { ["wsId": .string($0)] })
        .sheet(item: $restoring, onDismiss: {
            // The confirmation opens once this sheet is gone.
            if let c = chosen { chosen = nil; propose(c.json, "the backup", (c.board, c.name)) }
        }) { b in RestoreBoardDialog(backup: b) { id, name in chosen = (b.json, id, name) } }
    }

    private func row(_ r: Doc, first: Bool) -> some View {
        let c = r.doc("counts")
        let n = { (k: String, one: String) in BoardImport.plural(c.int(k) ?? 0, one) }
        let when = Date(timeIntervalSince1970: (r.num("createdAt") ?? 0) / 1000)
        let meta = [n("boards", "board"), n("tasks", "task"), n("comments", "comment"), r.num("size").map(Self.size)].compactMap { $0 }.joined(separator: " · ")
        return SettingsListRow(when.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()), meta: meta, first: first) {
            TKButton("Download", icon: "download", size: .sm, loading: busy == "d" + r.id) { open("d", r) }
            TKButton("Restore a board…", icon: "archive-restore", size: .sm, loading: busy == "r" + r.id) { open("r", r) }
        }
        .disabled((c.int("boards") ?? 0) == 0 || busy != nil)
    }

    static func size(_ n: Double) -> String {
        n >= 1_048_576 ? String(format: "%.1f MB", n / 1_048_576) : "\(max(1, Int((n / 1024).rounded()))) KB"
    }

    private func open(_ what: String, _ r: Doc) {
        busy = what + r.id
        let made = Date(timeIntervalSince1970: (r.num("createdAt") ?? 0) / 1000)
        Task {
            await toasts.run(fail: what == "d" ? "Couldn’t download the backup" : "Couldn’t open the backup") {
                let name: String, bytes: Data
                if engine.isDemo {
                    name = "Taskeni backup \(made.ISO8601Format().prefix(10)).json"
                    bytes = try JSONEncoder().encode(WorkspaceExport.fromStore(engine.state, scope: "backup"))
                } else {
                    let f = ExportedFile(try await engine.settingsCall(.action, "dataExport:backupFile", ["backupId": .string(r.id)]))
                    name = f.name
                    bytes = try await f.data()
                }
                if what == "d" { file = try SharedFile.write(name, bytes); return .null }
                guard let json = BoardImport.json(bytes) else { throw KitClient.Failure.server("The backup’s file couldn’t be read.") }
                let boards = json["boards"].array.map(\.object).filter { !$0.id.isEmpty }
                if boards.isEmpty { toasts.push(Toast(title: "This backup has no boards")); return .null }
                restoring = OpenBackup(id: r.id, when: made.formatted(.dateTime.month(.abbreviated).day().year()), json: json,
                                       boards: boards.map { ($0.id, $0.string("name", "Untitled board") + ($0.bool("archived") ? " (archived)" : "")) })
                return .null
            }
            busy = nil
        }
    }
}

private struct RestoreBoardDialog: View {
    let backup: BackupsSection.OpenBackup
    let next: (String, String) -> Void
    @State private var board: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let id = board ?? backup.boards.first?.value ?? ""
        TKDialog("Restore a board from \(backup.when)", description: "The board comes back as a new board next to the current one. Nothing that exists now changes.") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Board").tkFont(.label).foregroundStyle(TK.textSecondary)
                SettingsSelect(label: "Board", options: backup.boards, value: id) { board = $0 }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Next", variant: .primary, fullWidth: true) {
                next(id, backup.json["boards"].array.first { $0["id"].string == id }?["name"].string ?? "board")
                dismiss()
            }
        }
    }
}

/// Deleted tasks, for 30 days.
private struct TrashSection: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var rows = ServerValue()
    @State private var ask: SettingsAsk?
    @State private var busy: String?

    var body: some View {
        SettingsSection("Trash", description: "Deleted for good after 30 days.", anchor: "set-trash") {
            switch rows.phase {
            case .loading: SettingsLoading()
            case .failed(let why): SettingsLoadError(title: "Trash", reason: why) { rows.retry() }
            case .ready(let v):
                let list = v.array.map(\.object)
                if list.isEmpty { TKEmptyState(icon: "trash", title: "Nothing in Trash", description: "Deleted tasks stay here for 30 days.") }
                LazyVStack(spacing: 0) { ForEach(list, id: \.id) { row($0, first: $0.id == list.first?.id) } }
            }
        }
        .loads(rows, engine, "platform:trash", engine.state.currentWorkspaceId.map { ["wsId": .string($0)] })
        .settingsAsk($ask)
    }

    private func row(_ t: Doc, first: Bool) -> some View {
        let sub = t.str("parentId") != nil
        let by = t.string("deletedBy")
        let day = { (k: String) in Date(timeIntervalSince1970: (t.num(k) ?? 0) / 1000).formatted(.dateTime.month(.abbreviated).day().year()) }
        let canPurge = Engine.canManageWorkspace(engine.state) || (!by.isEmpty && by == engine.state.me.string("name"))
        let meta = [t.string("board"), sub ? "in " + t.string("parentTitle", "Untitled task") : nil, "Deleted by \(by.isEmpty ? "someone" : by) on \(day("deletedAt"))",
                    "Deleted forever on \(day("purgeAt"))"].compactMap { $0 }.joined(separator: " · ")
        return SettingsListRow(sub ? t.string("title") : t.string("key") + " " + t.string("title"), meta: meta, first: first) {
            TKButton("Restore", size: .sm, loading: busy == t.id) { restore(t) }
            if canPurge { TKButton("Delete forever", variant: .destructiveSubtle, size: .sm) { purge(t) } }
        }
        .contextMenu {
            Button("Restore", systemImage: "arrow.up.right") { restore(t) }
            if !sub { Button("Copy " + t.string("key"), systemImage: "doc.on.doc") { toasts.copy(t.string("key"), t.string("key") + " copied") } }
            if canPurge {
                Divider()
                Button("Delete forever", systemImage: "trash", role: .destructive) { purge(t) }
            }
        }
    }

    /// A subtask goes by its title; its key stays internal.
    private func name(_ t: Doc) -> String { t.str("parentId") != nil ? "“\(t.string("title"))”" : t.string("key") }

    private func restore(_ t: Doc) {
        busy = t.id
        Task {
            await toasts.run(ok: name(t) + " restored", fail: "Couldn’t restore it") { try await engine.settingsCall(.mutation, "platform:restore", ["taskId": .string(t.id)]) }
            busy = nil
            rows.attempt += 1
        }
    }

    private func purge(_ t: Doc) {
        ask = SettingsAsk(title: "Delete \(name(t)) forever?", message: "Deleted for good, with its comments and files.", action: "Delete forever") {
            do {
                try await engine.settingsCall(.mutation, "platform:deleteForever", ["taskId": .string(t.id)])
                toasts.push(Toast(tone: .success, title: name(t) + " deleted forever"))
                rows.attempt += 1
                return nil
            } catch { return "Couldn’t delete it. " + Engine.errorText(error) }
        }
    }
}
