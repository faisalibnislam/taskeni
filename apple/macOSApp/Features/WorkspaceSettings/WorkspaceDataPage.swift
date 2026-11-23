import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Workspace › Data & Backups: JSON exports (yours, the workspace's), spreadsheets (CSV export
/// and import into a board), and nightly backups with Download and Restore a Board (Business).
struct WorkspaceDataPage: View {
    private var account: AccountStore { AccountStore.shared }
    @Environment(\.showWorkspacePage) private var showPage
    @State private var working: String?
    @State private var backups: JSONValue?
    @State private var importingCSV = false
    @State private var restoring: BackupRow?
    @State private var error: String?

    var body: some View {
        Form {
            exports
            spreadsheets
            backupSection
            Section {
                Button { showPage(.importData) } label: { Label("Import from Trello or a Taskeni File…", lucide: "file-up") }
                Button { showPage(.trash) } label: { Label("Open Trash", lucide: "trash") }
            } footer: {
                Text("Deleted tasks stay in Trash for 30 days, so you can put them back.").foregroundStyle(Palette.secondary)
            }
        }
        .workspacePage()
        .task {
            await SettingsLoader.load()
            await loadBackups()
        }
        .sheet(isPresented: $importingCSV) { CSVImportSheet() }
        .sheet(item: $restoring) { RestoreBoardSheet(row: $0) }
        .settingsError($error, title: String(localized: "Couldn't Export"))
    }

    // MARK: exports

    private var exports: some View {
        Section {
            LabeledContent {
                SettingsActionButton(title: String(localized: "Export…"), working: working == "workspace") { exportWorkspace() }
                    .disabled(working != nil)
                    .accessibilityIdentifier("workspace.data.exportWorkspace")
            } label: {
                SettingsTwoLine(String(localized: "Workspace (JSON)"), detail: String(localized: "Boards, lists, tasks, comments, recurring schedules, automations and forms. Import it into any workspace."))
            }
            LabeledContent {
                SettingsActionButton(title: String(localized: "Download…"), working: working == "mine") { exportMine() }
                    .disabled(working != nil)
            } label: {
                SettingsTwoLine(String(localized: "Your Data (JSON)"), detail: String(localized: "Your profile, tasks and comments."))
            }
        } header: {
            Text("Export")
        } footer: {
            Text("Attachments aren't included.").foregroundStyle(Palette.secondary)
        }
    }

    private func exportWorkspace() {
        run("workspace") {
            if SettingsDemo.isOn { return try sample("Taskeni Team.json") }
            guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { throw ConvexClient.Failure.signedOut }
            return try await WorkspaceTransfer.exportFile(try await client.action("dataExport:exportWorkspace", ["wsId": .string(wsId)]))
        }
    }

    private func exportMine() {
        run("mine") {
            if SettingsDemo.isOn { return try sample("taskeni-my-data.json") }
            return try await account.exportMyData()
        }
    }

    private func sample(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let doc: JSONValue = ["sample": true, "exportedAt": .string(ISO8601DateFormatter().string(from: Date()))]
        try doc.prettyData().write(to: url)
        return url
    }

    // MARK: spreadsheets

    private var spreadsheets: some View {
        Section {
            LabeledContent {
                SettingsActionButton(title: String(localized: "Export CSV…"), working: working == "csv") { exportCSV() }
                    .disabled(working != nil)
                    .accessibilityIdentifier("workspace.data.exportCSV")
            } label: {
                SettingsTwoLine(String(localized: "Every Task as a Spreadsheet"), detail: String(localized: "Opens in Numbers, Excel and Google Sheets."))
            }
            LabeledContent {
                Button("Import CSV…") { importingCSV = true }
                    .disabled(working != nil)
                    .accessibilityIdentifier("workspace.data.importCSV")
            } label: {
                SettingsTwoLine(String(localized: "Tasks from a Spreadsheet"), detail: String(localized: "Into one board. Columns are matched by name: Title, List, Due date, Assignees, Labels, Priority…"))
            }
        } header: {
            Text("Spreadsheets")
        }
    }

    private func exportCSV() {
        run("csv") {
            let name = account.workspace?.name ?? String(localized: "Workspace")
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(WorkspaceCSV.fileName(name, today: AppState.shared.today))
            let people = account.users.values.map { WorkspaceCSV.Person(id: $0.id, name: $0.name, email: $0.email) }
            let csv: String
            if SettingsDemo.isOn {
                let tasks: [JSONValue] = AppState.shared.demoBoardTasks("b_marketing").map { t in
                    ["key": .string(t.key), "title": .string(t.title), "boardId": "b_marketing", "listId": .string(t.listId), "done": .bool(t.done),
                     "dueDate": t.dueDate.map { .string($0) } ?? .null, "priority": .string(t.priority)]
                }
                csv = WorkspaceCSV.tasksToCsv(tasks: tasks, boards: [["id": "b_marketing", "name": "Marketing"]], lists: [], people: people)
            } else {
                guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { throw ConvexClient.Failure.signedOut }
                async let core = client.query("app:workspaceCore", ["wsId": .string(wsId)])
                async let rows = client.query("app:workspaceTasks", ["wsId": .string(wsId)])
                let c = try await core
                let tasks = try await rows.array.filter { $0["archived"].bool != true }
                csv = WorkspaceCSV.tasksToCsv(tasks: tasks, boards: c["boards"].array, lists: c["lists"].array, people: people)
            }
            try Data(csv.utf8).write(to: file)
            return file
        }
    }

    // MARK: backups

    struct BackupRow: Identifiable, Hashable {
        let id: String
        let createdAt: Double
        let boards: [IntegrationBoard]
        let tasks: Int
        let comments: Int
        let size: Double?

        init?(_ v: JSONValue) {
            guard let id = v["id"].string else { return nil }
            self.id = id
            createdAt = v["createdAt"].double ?? 0
            boards = v["boards"].array.compactMap { b in b["id"].string.map { IntegrationBoard(id: $0, name: b["name"].string ?? "Untitled board", isPrivate: false) } }
            tasks = v["counts"]["tasks"].int ?? 0
            comments = v["counts"]["comments"].int ?? 0
            size = v["size"].double
        }

        var title: String { Date(ms: createdAt).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()) }

        var detail: String {
            let b = boards.count
            var parts = ["\(b) \(b == 1 ? "board" : "boards")", "\(tasks) \(tasks == 1 ? "task" : "tasks")", "\(comments) \(comments == 1 ? "comment" : "comments")"]
            if let size { parts.append(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)) }
            return parts.joined(separator: " · ")
        }
    }

    @ViewBuilder
    private var backupSection: some View {
        Section {
            if let backups {
                if backups["business"].bool != true {
                    LabeledContent {
                        Button("See Plans…") { showPage(.plan) }
                    } label: {
                        Text("Nightly backups are part of the Business plan.").foregroundStyle(Palette.secondary)
                    }
                } else if backups["canManage"].bool != true {
                    Text("Owners and admins can download backups and restore boards from them.").foregroundStyle(Palette.secondary)
                } else {
                    let rows = backups["rows"].array.compactMap(BackupRow.init)
                    if rows.isEmpty {
                        Text("No backups yet. The first one is made tonight.").foregroundStyle(Palette.secondary)
                    }
                    ForEach(rows) { r in
                        HStack(spacing: 8) {
                            SettingsTwoLine(r.title, detail: r.detail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if working == r.id { ProgressView().controlSize(.small) }
                            Button("Download…") { download(r) }
                                .disabled(r.boards.isEmpty || working != nil)
                            Button("Restore a Board…") { restoring = r }
                                .disabled(r.boards.isEmpty || working != nil)
                                .accessibilityIdentifier("workspace.backup.restore.\(r.id)")
                        }
                        .controlSize(.small)
                        .contextMenu {
                            Button { download(r) } label: { Label("Download…", lucide: "download") }
                            Button { restoring = r } label: { Label("Restore a Board…", lucide: "archive-restore") }
                        }
                        .accessibilityElement(children: .contain)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            Text("Backups")
        } footer: {
            Text("Every night Taskeni saves a copy of the whole workspace and keeps it for 30 days.").foregroundStyle(Palette.secondary)
        }
    }

    private func loadBackups() async {
        #if DEBUG
        if SettingsDemo.isOn { backups = WorkspaceFixtures.backups; return }
        #endif
        guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { return }
        backups = (try? await client.query("dataExport:backups", ["wsId": .string(wsId)])) ?? ["business": false]
    }

    private func download(_ r: BackupRow) {
        run(r.id) {
            let name = "Taskeni backup " + String(ISO8601DateFormatter().string(from: Date(ms: r.createdAt)).prefix(10)) + ".json"
            if SettingsDemo.isOn { return try sample(name) }
            guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
            return try await WorkspaceTransfer.exportFile(try await client.action("dataExport:backupFile", ["backupId": .string(r.id)]))
        }
    }

    /// Makes a file with `work`, then asks where to save it.
    private func run(_ id: String, _ work: @escaping () async throws -> URL) {
        working = id
        Task {
            defer { working = nil }
            do {
                let file = try await work()
                if SettingsFiles.save(file) != nil {
                    SettingsDemo.toast(String(localized: "Saved \(file.lastPathComponent)"))
                }
            } catch {
                self.error = errorText(error)
            }
        }
    }
}

// MARK: - CSV import

/// Pick a board and a spreadsheet; see what will be added and what was skipped; import.
private struct CSVImportSheet: View {
    private struct Target: Identifiable, Hashable {
        let id: String
        let name: String
        let lists: [WorkspaceCSV.List]
        let labels: [WorkspaceCSV.Label]
        let lastOrder: [String: Double]

        static func == (a: Target, b: Target) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var targets: [Target] = []
    @State private var boardId = ""
    @State private var fileName: String?
    @State private var drafts: [WorkspaceCSV.Draft] = []
    @State private var warnings: [String] = []
    @State private var text: String?
    @State private var working = false
    @State private var loadError: String?

    private var target: Target? { targets.first { $0.id == boardId } }
    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker("Board", selection: $boardId) {
                        ForEach(targets) { Text($0.name).tag($0.id) }
                    }
                    .disabled(targets.isEmpty)
                    .accessibilityIdentifier("workspace.csv.board")
                    LabeledContent("Spreadsheet") {
                        HStack(spacing: 8) {
                            if let fileName { Text(fileName).foregroundStyle(Palette.secondary).lineLimit(1).truncationMode(.middle) }
                            Button(fileName == nil ? "Choose File…" : "Choose Another…") { choose() }
                                .accessibilityIdentifier("workspace.csv.choose")
                        }
                    }
                } header: {
                    Text("Import Tasks from a CSV File").font(.headline)
                } footer: {
                    Text("Needs a header row with a Title (or Name, Task) column. List, Status, Due date, Start date, Assignees, Labels, Priority and Description are read when present.")
                        .foregroundStyle(Palette.secondary)
                }
                if text != nil {
                    Section {
                        if drafts.isEmpty {
                            Text(warnings.first ?? String(localized: "No tasks found in this file.")).foregroundStyle(Palette.danger)
                        } else {
                            LabeledContent("Tasks to Add", value: "\(drafts.count)")
                            ForEach(Array(drafts.prefix(5).enumerated()), id: \.offset) { _, d in
                                SettingsTwoLine(d.title, detail: [target?.lists.first { $0.id == d.listId }?.name, d.dueDate.map { String(localized: "due \($0)") }]
                                    .compactMap { $0 }.joined(separator: " · "))
                            }
                            if drafts.count > 5 { Text("and \(drafts.count - 5) more").foregroundStyle(Palette.secondary) }
                        }
                    } header: {
                        Text("Preview")
                    }
                    if !warnings.isEmpty, !drafts.isEmpty {
                        Section("Skipped or Changed") {
                            ForEach(Array(warnings.prefix(8).enumerated()), id: \.offset) { _, w in
                                Label(w, lucide: "info").foregroundStyle(Palette.secondary)
                            }
                            if warnings.count > 8 { Text("and \(warnings.count - 8) more").foregroundStyle(Palette.secondary) }
                        }
                    }
                }
                if let loadError { Section { Text(loadError).foregroundStyle(Palette.danger) } }
            }
            .workspaceSheet(width: 520, minHeight: 320)
            WorkspaceSheetButtons(confirm: drafts.count == 1 ? String(localized: "Import 1 Task") : String(localized: "Import \(drafts.count) Tasks"),
                                  working: working, disabled: drafts.isEmpty || target == nil, cancel: { dismiss() }, run: importTasks)
        }
        .task { await loadTargets() }
        .onChange(of: boardId) { _, _ in reparse() }
    }

    private func loadTargets() async {
        #if DEBUG
        if SettingsDemo.isOn {
            targets = WorkspaceFixtures.csvBoards.map { Target(id: $0.id, name: $0.name, lists: $0.lists, labels: $0.labels, lastOrder: [:]) }
            boardId = AppState.shared.defaultBoardID.flatMap { id in targets.first { $0.id == id }?.id } ?? targets.first?.id ?? ""
            return
        }
        #endif
        guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { return }
        do {
            async let coreQ = client.query("app:workspaceCore", ["wsId": .string(wsId)])
            async let tasksQ = client.query("app:workspaceTasks", ["wsId": .string(wsId)])
            let core = try await coreQ
            let tasks = try await tasksQ.array
            let lists = core["lists"].array
            var last: [String: Double] = [:]
            for t in tasks { if let l = t["listId"].string { last[l] = max(last[l] ?? 0, t["order"].double ?? 0) } }
            targets = core["boards"].array.filter { $0["archived"].bool != true }.compactMap { b in
                guard let id = b["id"].string else { return nil }
                let mine = lists.filter { $0["boardId"].string == id && $0["archived"].bool != true }
                let order = b["listOrder"].array.compactMap(\.string)
                let sorted = order.isEmpty ? mine.sorted { ($0["order"].double ?? 0) < ($1["order"].double ?? 0) }
                    : order.compactMap { lid in mine.first { $0["id"].string == lid } } + mine.filter { !order.contains($0["id"].string ?? "") }
                return Target(id: id, name: b["name"].string ?? "Board",
                              lists: sorted.compactMap { l in l["id"].string.map { WorkspaceCSV.List(id: $0, name: l["name"].string ?? "List") } },
                              labels: b["labels"].array.compactMap { l in l["id"].string.map { WorkspaceCSV.Label(id: $0, name: l["name"].string ?? "") } },
                              lastOrder: last)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            boardId = AppState.shared.defaultBoardID.flatMap { id in targets.first { $0.id == id }?.id } ?? targets.first?.id ?? ""
        } catch {
            loadError = errorText(error)
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url), let s = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            loadError = String(localized: "Couldn't open \(url.lastPathComponent).")
            return
        }
        loadError = nil
        fileName = url.lastPathComponent
        text = s
        reparse()
    }

    private func reparse() {
        guard let text, let target else { drafts = []; warnings = []; return }
        let people = account.users.values.map { WorkspaceCSV.Person(id: $0.id, name: $0.name, email: $0.email) }
        (drafts, warnings) = WorkspaceCSV.drafts(from: text, lists: target.lists, labels: target.labels, people: people)
    }

    private func importTasks() {
        guard let target, !drafts.isEmpty else { return }
        if SettingsDemo.isOn {
            SettingsDemo.toast(String(localized: "Sample data: changes aren't saved."), icon: "info")
            dismiss()
            return
        }
        working = true
        let count = drafts.count
        Task {
            defer { working = false }
            do {
                guard let client = AppState.shared.session.convex(), let me = account.me else { throw ConvexClient.Failure.signedOut }
                for ops in WorkspaceCSV.ops(drafts, boardId: target.id, meId: me.id, startOrder: target.lastOrder, uid: AccountStore.uid) {
                    try await client.apply(ops)
                }
                await AppState.shared.refreshAll()
                let id = target.id
                AppState.shared.toast = ToastMessage(text: String(localized: "\(count) tasks imported into \(target.name)"), icon: "circle-check",
                                                     undoTitle: String(localized: "Open Board"), undo: { AppState.shared.openBoard(id) })
                dismiss()
            } catch {
                loadError = String(localized: "The import stopped part-way: ") + errorText(error)
            }
        }
    }
}

// MARK: - Restore a board

/// Pick one board in a backup and add it back as a new board ("Roadmap (restored)"). Nothing that
/// exists now changes.
private struct RestoreBoardSheet: View {
    let row: WorkspaceDataPage.BackupRow
    @Environment(\.dismiss) private var dismiss
    @State private var boardId = ""
    @State private var plan: ImportPlan?
    @State private var working = false
    @State private var progress: Double?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker("Board", selection: $boardId) {
                        ForEach(row.boards) { Text($0.name).tag($0.id) }
                    }
                    .accessibilityIdentifier("workspace.restore.board")
                    if let b = plan?.boards.first {
                        LabeledContent("Comes Back As", value: b.name)
                        LabeledContent("Lists and Tasks", value: "\(b.lists.count) lists · \(b.tasks.count) tasks")
                    }
                    if let progress { ProgressView(value: progress) }
                } header: {
                    Text("Restore a Board from \(Date(ms: row.createdAt).formatted(date: .abbreviated, time: .omitted))").font(.headline)
                } footer: {
                    Text("The board comes back as a new board next to the current one. Nothing that exists now changes. Comments, history and files aren't restored.")
                        .foregroundStyle(Palette.secondary)
                }
                if let error { Section { Text(error).foregroundStyle(Palette.danger) } }
            }
            .workspaceSheet(minHeight: 220)
            WorkspaceSheetButtons(confirm: plan == nil ? String(localized: "Next") : String(localized: "Restore Board"), working: working,
                                  disabled: boardId.isEmpty, cancel: { dismiss() }, run: next)
        }
        .onAppear { if boardId.isEmpty { boardId = row.boards.first?.id ?? "" } }
        .onChange(of: boardId) { _, _ in plan = nil }
        .interactiveDismissDisabled(progress != nil)
    }

    private func next() {
        if let plan { restore(plan); return }
        if SettingsDemo.isOn {
            let name = row.boards.first { $0.id == boardId }?.name ?? "Board"
            plan = ImportPlan(source: "Taskeni", boards: [ImportPlan.Board(id: "b_restored", name: name + " (restored)", description: "", icon: nil, color: nil,
                                                                          labels: [], lists: [("l1", "To do", nil), ("l2", "Doing", nil), ("l3", "Done", nil)],
                                                                          completionListId: "l3", tasks: Array(repeating: [:], count: 14), activityText: nil)],
                              summary: "")
            return
        }
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                guard let client = AppState.shared.session.convex(), let me = AccountStore.shared.me else { throw ConvexClient.Failure.signedOut }
                let link = try await client.action("dataExport:backupFile", ["backupId": .string(row.id)])
                guard let s = link["url"].string, let url = URL(string: s) else { throw ConvexClient.Failure.server("") }
                let (data, _) = try await URLSession.shared.data(from: url)
                let json = try JSONDecoder().decode(JSONValue.self, from: data)
                var p = try TaskeniImport.plan(WorkspaceTransfer.normalized(json, board: boardId), fileName: "the backup", meId: me.id, uid: AccountStore.uid)
                for i in p.boards.indices { p.boards[i].name += " (restored)" }
                plan = p
            } catch {
                self.error = String(localized: "Couldn't open the backup. ") + errorText(error)
            }
        }
    }

    private func restore(_ plan: ImportPlan) {
        if SettingsDemo.isOn {
            SettingsDemo.toast(String(localized: "Sample data: changes aren't saved."), icon: "info")
            dismiss()
            return
        }
        working = true
        Task {
            defer { working = false; progress = nil }
            do {
                try await WorkspaceTransfer.write(plan) { progress = $0 }
                let id = plan.boards.first?.id
                AppState.shared.toast = ToastMessage(text: String(localized: "Restored \(plan.boards.first?.name ?? "the board")"), icon: "circle-check",
                                                     undoTitle: id == nil ? nil : String(localized: "Open Board"), undo: { if let id { AppState.shared.openBoard(id) } })
                dismiss()
            } catch {
                self.error = String(localized: "The restore stopped part-way: ") + errorText(error)
            }
        }
    }
}
