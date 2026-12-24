import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// A file made for sharing.
struct BoardExportFile: Identifiable { let url: URL; var id: URL { url } }

/// Exports, imports and printing for boards (controller.jsx exportCsv, importCsv, importTrello;
/// features/dataTransfer.js; PrintBoard.jsx).
@MainActor
@Observable
final class BoardFiles {
    /// What the file picker is open for.
    enum Pick: Equatable { case trello, csv(board: String) }
    var picking: Pick?
    var exported: BoardExportFile?
    var confirm: TKConfirm?

    private func write(_ name: String, _ data: Data) throws -> BoardExportFile {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("exports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return BoardExportFile(url: url)
    }

    func exportCSV(_ board: Doc, _ engine: Engine, _ toasts: Toasts) {
        let s = engine.state
        let tasks = Engine.boardTasks(s, board.id).filter { !$0.bool("archived") }.sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }
        do {
            exported = try write(BoardTaskeniFile.fileName(board.string("name"), T.todayISO(), ext: "csv"), Data(BoardCSV.export(tasks, s).utf8))
            toasts.push(Toast(tone: .success, title: "Exported " + boardPlural(tasks.count, "task")))
        } catch { toasts.push(Toast(tone: .error, title: "Couldn’t export", description: error.localizedDescription)) }
    }

    /// The server builds the file, so it holds older finished tasks too; the sample workspace builds its own.
    func exportJSON(_ board: Doc, _ engine: Engine, _ toasts: Toasts) async {
        do {
            if engine.isDemo {
                let doc = BoardTaskeniFile.export(engine.state, board: board.id)
                exported = try write(BoardTaskeniFile.fileName(board.string("name"), T.todayISO(), ext: "json"), doc.prettyData())
                toasts.push(Toast(tone: .success, title: "Export downloaded", description: "1 board, \(doc["counts"]["tasks"].int ?? 0) tasks."))
                return
            }
            toasts.push(Toast(title: "Preparing the export…"))
            let r = try await engine.action("dataExport:exportBoard", ["boardId": .string(board.id)])
            let name = r["name"].string ?? BoardTaskeniFile.fileName(board.string("name"), T.todayISO(), ext: "json")
            if let json = r["json"].string { exported = try write(name, Data(json.utf8)) }
            else if let link = r["url"].string.flatMap(URL.init(string:)) { exported = try write(name, try await URLSession.shared.data(from: link).0) }
            else { throw BoardImportError("The server sent no file. Try again.") }
            toasts.push(Toast(tone: .success, title: "Export downloaded"))
        } catch { toasts.push(Toast(tone: .error, title: "Couldn’t export", description: boardErrorText(error))) }
    }

    /// A picked file: read it, say what it would add, and ask.
    func picked(_ result: Result<URL, Error>, for pick: Pick, _ engine: Engine, _ toasts: Toasts, _ router: Router) {
        guard case .success(let url) = result else {
            if case .failure(let e) = result { toasts.push(Toast(tone: .error, title: "Couldn’t open the file", description: e.localizedDescription)) }
            return
        }
        let name = url.lastPathComponent, scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            switch pick {
            case .trello: try readBoards(data, name, engine, toasts, router)
            case .csv(let board): readCSV(data, name, board, engine, toasts)
            }
        } catch { toasts.push(Toast(tone: .error, title: "Couldn't import " + name, description: error.localizedDescription)) }
    }

    /// A Trello export, or one of Taskeni's own.
    func readBoards(_ data: Data, _ name: String, _ engine: Engine, _ toasts: Toasts, _ router: Router) throws {
        let s = engine.state
        guard let ws = s.workspace else { return }
        let json = (try? JSONDecoder().decode(JSONValue.self, from: data)) ?? .null
        let members = ws.strings("memberIds").compactMap { s.users[$0] }, today = T.todayISO(), pro = BoardPlan(ws).isPaid
        let own = BoardTaskeniFile.isFile(json)
        let plan = own ? try BoardTaskeniFile.map(json, ws: ws.id, me: s.userId, members: members, today: today, keepFiles: json["workspace"]["id"].string == ws.id, pro: pro)
            : try BoardTrello.map(json, ws: ws.id, me: s.userId, members: members, today: today)
        let first = plan.boards[0], title = first.string("name"), one = plan.boards.count == 1
        let what = one ? "“\(title)”" : "\(plan.boards.count) boards"
        confirm = TKConfirm(title: "Import " + what + (own ? "?" : " from Trello?"), message: plan.summary,
                            action: own ? (one ? "Add board" : "Add \(plan.boards.count) boards") : "Import board", danger: false) {
            engine.edit { plan.add(to: &$0) }
            toasts.push(Toast(tone: .success, title: own ? "Added " + (one ? title : "\(plan.boards.count) boards") : "Imported " + title,
                              actionLabel: one ? "Open board" : "See boards") { router.go(one ? .board(first.id, view: nil) : .boards) })
        }
    }

    func readCSV(_ data: Data, _ name: String, _ boardId: String, _ engine: Engine, _ toasts: Toasts) {
        let s = engine.state
        guard let board = s.boards[boardId] else { return }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? ""
        let r = BoardCSV.drafts(text, board: board, lists: board.strings("listOrder").compactMap { s.lists[$0] }, users: Array(s.users.values))
        guard !r.drafts.isEmpty else {
            toasts.push(Toast(tone: .error, title: "No tasks found in " + name, description: r.warnings.first ?? "The file needs a header row with a Title (or Name/Task) column."))
            return
        }
        let extra = r.warnings.count - 4
        confirm = TKConfirm(title: "Import \(boardPlural(r.drafts.count, "task")) into \(board.string("name"))?",
                            message: r.warnings.isEmpty ? "Columns were matched by name." : r.warnings.prefix(4).joined(separator: " ") + (extra > 0 ? " (+\(extra) more)" : ""),
                            action: "Import tasks", danger: false) {
            let undo = engine.boardUndoable("CSV import") { s in
                for d in r.drafts {
                    Engine.addTask(&s, board: boardId, list: d.listId, title: d.title, extra: [
                        "description": .string(d.description), "assigneeIds": .strings(d.assigneeIds), "labelIds": .strings(d.labelIds), "priority": .string(d.priority),
                        "startDate": .from(d.startDate), "dueDate": .from(d.dueDate), "dueTime": .from(d.dueTime),
                    ])
                }
            }
            toasts.push(Toast(tone: .success, title: boardPlural(r.drafts.count, "task") + " imported", actionLabel: "Undo") { undo(toasts) })
        }
    }

    /// Prints the board as it's filtered now: a column per list, or sections for the List view.
    func print(_ data: BoardData, asList: Bool) {
        let c = UIPrintInteractionController.shared, info = UIPrintInfo.printInfo()
        info.jobName = data.board.string("name")
        info.orientation = asList ? .portrait : .landscape
        c.printInfo = info
        let f = UIMarkupTextPrintFormatter(markupText: BoardPrint.html(data, asList: asList))
        f.perPageContentInsets = UIEdgeInsets(top: 36, left: 36, bottom: 36, right: 36)
        c.printFormatter = f
        c.present(animated: true)
    }
}

/// The board on paper (PrintBoard.jsx): ink on white, up to four lists across.
@MainActor
enum BoardPrint {
    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func card(_ t: Doc, _ d: BoardData) -> String {
        let c = BoardCard(t, d).base, key = t.string("key")
        let meta = [c.assignees.map(\.name).joined(separator: ", "), c.due.map { "Due " + $0 } ?? "", c.priority?.label ?? "", c.checklist.map { "Checklist " + $0 } ?? ""].filter { !$0.isEmpty }
        return "<div class='card'>" + (key.isEmpty ? "" : "<span class='key'>\(escape(key))</span> ") + (c.done ? "<s>\(escape(c.title))</s>" : escape(c.title))
            + (c.labels.isEmpty ? "" : "<div class='meta'>\(c.labels.map { "[" + escape($0.name) + "]" }.joined(separator: " "))</div>")
            + (meta.isEmpty ? "" : "<div class='meta'>\(escape(meta.joined(separator: " · ")))</div>") + "</div>"
    }

    static func html(_ d: BoardData, asList: Bool) -> String {
        let section = { (c: BoardData.Column) -> String in
            "<h2>\(escape(c.name)) <span class='meta'>\(c.cards.count)\(c.sum.map { " · " + escape($0.text) } ?? "")</span></h2>"
                + (c.cards.isEmpty ? "<p class='meta'>No tasks</p>" : c.cards.map { card($0, d) }.joined())
        }
        var body = ""
        if asList { body = d.columns.map { "<div>\(section($0))</div>" }.joined() } else {
            let across = max(1, min(4, d.columns.count))
            for i in stride(from: 0, to: d.columns.count, by: across) {
                body += "<table><tr>" + d.columns[i..<min(i + across, d.columns.count)].map { "<td width='\(100 / across)%'>\(section($0))</td>" }.joined() + "</tr></table>"
            }
        }
        let line = [d.countLabel, d.isFiltered ? "filtered" : nil, "Printed " + Date().formatted(date: .long, time: .omitted)].compactMap { $0 }.joined(separator: " · ")
        return """
        <html><head><style>
        body{font-family:-apple-system,Helvetica;font-size:10pt;color:#111}h1{font-size:15pt;margin:0}h2{font-size:10pt;margin:10px 0 6px;border-bottom:1px solid #999}
        table{width:100%;border-spacing:8px}td{vertical-align:top}.card{border:1px solid #bbb;padding:4px 6px;margin:0 0 5px}.meta,.key{font-size:8pt;color:#555;font-weight:normal}
        </style></head><body><h1>\(escape(d.board.string("name")))</h1><p class='meta'>\(escape(line))</p>\(body)</body></html>
        """
    }
}

private struct BoardShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}

private struct BoardFilesModifier: ViewModifier {
    @Bindable var files: BoardFiles
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    /// Kept while the picker closes, which clears `picking` before the file arrives.
    @State private var last: BoardFiles.Pick = .trello

    func body(content: Content) -> some View {
        content
            .onChange(of: files.picking) { _, p in if let p { last = p } }
            .fileImporter(isPresented: Binding(get: { files.picking != nil }, set: { if !$0 { files.picking = nil } }),
                          allowedContentTypes: files.picking == .trello ? [.json] : [.commaSeparatedText, .plainText]) { result in
                files.picked(result, for: last, engine, toasts, router)
            }
            .sheet(item: $files.exported) { BoardShareSheet(url: $0.url).presentationDetents([.medium, .large]).ignoresSafeArea() }
            .tkConfirm($files.confirm)
    }
}

extension View {
    /// The file picker, the import question and the share sheet for `BoardFiles`.
    func boardFiles(_ files: BoardFiles) -> some View { modifier(BoardFilesModifier(files: files)) }
}
