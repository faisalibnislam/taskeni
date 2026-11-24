import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

// MARK: - Email to this board

/// A private address; mail sent to it from people in the workspace becomes tasks in the first list
/// (convex/inbound.ts).
struct BoardEmailPage: View {
    let boardId: String
    @State private var info: JSONValue?
    @State private var working = false
    @State private var confirmNew = false
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        BoardSettingsForm {
            if let info {
                if info["available"].bool != true {
                    Section {
                        BoardSettingsNote(String(localized: "Email to task isn't set up on this server yet (it needs the inbound email domain)."))
                    }
                } else {
                    Section {
                        if let address = info["address"].string {
                            LabeledContent {
                                Button { copy(address) } label: { Label("Copy", lucide: "copy") }
                                    .accessibilityIdentifier("boardsettings.email.copy")
                            } label: {
                                Text(address).font(.body.monospaced()).textSelection(.enabled)
                                    .accessibilityIdentifier("boardsettings.email.address")
                                Text("This board's address")
                            }
                        } else {
                            BoardSettingsNote(String(localized: "This board has no address yet."))
                        }
                        HStack {
                            if working { ProgressView().controlSize(.small) }
                            Spacer()
                            if info["address"].string != nil {
                                Button("Turn Off") { set(false) }
                                Button("New Address…") { confirmNew = true }
                            } else {
                                Button("Create Address") { set(true) }
                                    .buttonStyle(.prominent)
                                    .accessibilityIdentifier("boardsettings.email.create")
                            }
                        }
                        .disabled(working)
                    } header: {
                        Text("Email to This Board")
                    } footer: {
                        Text("Emails sent here become tasks in the first list: the subject is the title, the message the description.")
                    }
                    Section {
                        Label {
                            Text("Only emails from people in this workspace who can see the board are accepted, and the sender's domain has to pass email authentication, so forged senders can't add tasks. Keep the address private.")
                                .foregroundStyle(Palette.secondary)
                        } icon: {
                            Icon("lock", size: 15).foregroundStyle(Palette.secondary)
                        }
                    }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .debugModal(delay: 2) { if $0 == "bs.newAddress" { confirmNew = true } }
        .confirmationDialog("Make a new address?", isPresented: $confirmNew) {
            Button("New Address", role: .destructive) { set(true) }
        } message: {
            Text("The old address stops working.")
        }
        .boardSettingsError($error, title: "Something Went Wrong")
        .task { await load() }
    }

    private func copy(_ s: String) {
        Clipboard.copy(s)
        AppState.shared.toast = ToastMessage(text: String(localized: "Address copied"), icon: "mail")
    }

    private func load() async {
        do { info = try await model.query("inbound:address", ["boardId": .string(boardId)]) } catch {
            info = ["available": false]
            self.error = errorText(error)
        }
    }

    private func set(_ enabled: Bool) {
        working = true
        Task {
            defer { working = false }
            do {
                try await model.mutation("inbound:setAddress", ["boardId": .string(boardId), "enabled": .bool(enabled)])
                AppState.shared.toast = ToastMessage(text: enabled ? String(localized: "Address ready") : String(localized: "Address turned off"), icon: "mail")
                await load()
            } catch { self.error = errorText(error) }
        }
    }
}

// MARK: - Votes

/// Votes: everyone who can see the board votes on its tasks (a votes column, sort by votes), and
/// optionally visitors on the request page.
struct BoardVotesPage: View {
    let boardId: String
    @Environment(\.boardSettingsPage) private var page
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        if let b = model.board(boardId) {
            BoardSettingsForm {
                Section {
                    Toggle(isOn: Binding(get: { b.votes }, set: { on in
                        var f: [String: JSONValue] = ["votes": .bool(on)]
                        if !on { f["publicVotes"] = false }
                        boardSettingsRun($error) {
                            try await model.update(b.id, f)
                            AppState.shared.toast = ToastMessage(text: on ? String(localized: "Votes are on") : String(localized: "Votes are off"), icon: "thumbs-up")
                        }
                    })) {
                        Text("Votes")
                        Text("Everyone who can see this board can vote on its tasks. Sort any view by votes; the Table gets a Votes column.")
                    }
                    .toggleStyle(TaskeniSwitchStyle())
                    .accessibilityIdentifier("boardsettings.votes.toggle")
                }
                Section {
                    Toggle(isOn: Binding(get: { b.publicVotes && b.votes && !b.isPrivate }, set: { on in
                        boardSettingsRun($error) {
                            do {
                                try await model.update(b.id, ["publicVotes": .bool(on)])
                            } catch { throw ConvexClient.Failure.function(boardSettingsPlanError(error, feature: String(localized: "Visitor votes"))) }
                            AppState.shared.toast = ToastMessage(text: on ? String(localized: "Visitors can vote on the request page") : String(localized: "Visitors can no longer vote"))
                        }
                    })) {
                        Text("Let visitors vote on the request page")
                        Text(b.isPrivate ? "Not on private boards: visitors would see the titles of open requests."
                             : !b.votes ? "Turn on votes for this board first."
                             : "Visitors see the open requests in the form's list, titles and vote counts only, and vote with their email. Each voter gets one email when the request is done.")
                    }
                    .toggleStyle(TaskeniSwitchStyle())
                    .disabled(!b.votes || b.isPrivate)
                    LabeledContent {
                        Button("Request Form…") { page?.wrappedValue = .requestForm }
                    } label: {
                        Text("Request form")
                    }
                } header: {
                    Text("Request Page")
                } footer: {
                    Text("Part of the Pro and Business plans, with client share links.")
                }
            }
            .boardSettingsError($error)
        }
    }
}

// MARK: - Guide

/// The board guide (boards.guide): one Markdown page on how the board works, with a legend of its
/// lists and labels. Members write it; guests read it. Everyone sees a new version once.
struct BoardGuidePage: View {
    let boardId: String
    @State private var draft: String?
    @State private var mode = "edit"
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }
    static let maxLength = 20_000
    static let starter = "## What this board is for\n\n\n## What each list means\n\n- **To do**: \n\n## When a task is done\n\n\n## Who to ask\n\n"

    var body: some View {
        if let b = model.board(boardId) {
            let editable = !model.isGuest
            BoardSettingsForm {
                Section {
                    if let draft {
                        Picker("Mode", selection: $mode) {
                            Text("Write").tag("edit")
                            Text("Preview").tag("preview")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        if mode == "edit" {
                            TextEditor(text: Binding(get: { draft }, set: { self.draft = $0 }))
                                .font(.body.monospaced())
                                .frame(minHeight: 280)
                                .scrollContentBackground(.hidden)
                                .accessibilityLabel("Guide")
                                .accessibilityIdentifier("boardsettings.guide.editor")
                        } else {
                            MarkdownText(draft)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 4)
                        }
                        HStack {
                            Text(draft.count > Self.maxLength ? String(localized: "\((draft.count - Self.maxLength).formatted()) characters over")
                                 : String(localized: "Markdown works. Everyone on the board sees it once after you change it."))
                                .font(.subheadline)
                                .foregroundStyle(draft.count > Self.maxLength ? Palette.danger : Palette.tertiary)
                            Spacer()
                            Button("Cancel") { self.draft = nil }
                                .keyboardShortcut(.cancelAction)
                            Button("Save Guide") { save(b, draft) }
                                .buttonStyle(.prominent)
                                .keyboardShortcut("s", modifiers: .command)
                                .disabled(draft.count > Self.maxLength || draft == b.guide)
                                .accessibilityIdentifier("boardsettings.guide.save")
                        }
                    } else if b.guide.isEmpty {
                        BoardSettingsNote(editable ? String(localized: "No guide yet. Write down what each list means, what done looks like and who to ask. New members see it the first time they open the board, and Keni AI follows it.")
                                                   : String(localized: "This board has no guide yet."))
                    } else {
                        MarkdownText(b.guide)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .textSelection(.enabled)
                    }
                } header: {
                    HStack {
                        Text("How This Board Works")
                        Spacer()
                        if editable && draft == nil {
                            Button { draft = b.guide.isEmpty ? Self.starter : b.guide; mode = "edit" } label: {
                                Label(b.guide.isEmpty ? "Write a Guide" : "Edit Guide", lucide: "pencil")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("boardsettings.guide.edit")
                        }
                    }
                }
                legend(b)
            }
            .boardSettingsError($error)
        }
    }

    /// The lists (with their limits) and labels, worked out from the board.
    @ViewBuilder
    private func legend(_ b: BoardRecord) -> some View {
        Section("Lists") {
            ForEach(model.lists(of: b.id)) { l in
                LabeledContent {
                    HStack(spacing: 6) {
                        if b.completionListId == l.id { BoardSettingsTag(text: String(localized: "Completes tasks"), tone: "teal") }
                        if let w = l.wipLimit { BoardSettingsTag(text: String(localized: "Limit \(w)")) }
                    }
                } label: {
                    Text(l.name)
                }
            }
        }
        if !b.labels.isEmpty {
            Section("Labels") {
                FlowChips(labels: b.labels)
            }
        }
    }

    private func save(_ b: BoardRecord, _ text: String) {
        var clean = String(text.prefix(Self.maxLength))
        while clean.last?.isWhitespace == true { clean.removeLast() }
        let final = clean
        boardSettingsRun($error) {
            try await model.update(b.id, ["guide": .string(final)])
            draft = nil
            AppState.shared.toast = ToastMessage(text: final.isEmpty ? String(localized: "Guide cleared") : String(localized: "Guide saved"), icon: "book-open")
        }
    }
}

/// Label chips that wrap onto more lines.
private struct FlowChips: View {
    let labels: [BoardAdmin.Label]

    var body: some View {
        ChipFlow(spacing: 6) {
            ForEach(labels) { LabelChip(name: $0.name, tone: $0.tone) }
        }
        .padding(.vertical, 2)
    }
}

/// A wrapping row layout.
private struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { y += line + spacing; x = 0; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { y += line + spacing; x = bounds.minX; line = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

// MARK: - Archived items

/// Archived lists (their tasks come back with them) and archived tasks (back to their list, or the
/// first list when theirs is gone).
struct BoardArchivedPage: View {
    let boardId: String
    @State private var loading = true
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        let lists = model.archivedLists(of: boardId)
        let tasks = archivedTasks
        BoardSettingsForm {
            Section {
                if lists.isEmpty { BoardSettingsNote(String(localized: "No archived lists.")) }
                ForEach(lists) { l in
                    let n = model.tasks.filter { $0["archivedWithList"].string == l.id && $0["archived"].bool == true }.count
                    LabeledContent {
                        Button("Restore") { restore(l) }
                            .accessibilityLabel("Restore \(l.name)")
                    } label: {
                        Text(l.name)
                        Text(n == 1 ? String(localized: "1 task comes back with it") : String(localized: "\(n) tasks come back with it"))
                    }
                }
            } header: {
                Text("Lists")
            }
            Section {
                if loading {
                    ProgressView().frame(maxWidth: .infinity)
                } else if tasks.isEmpty {
                    BoardSettingsNote(String(localized: "No archived tasks."))
                }
                ForEach(tasks, id: \.self) { t in
                    let back = returnList(t)
                    LabeledContent {
                        Button("Restore") { restore(t, to: back) }
                            .accessibilityLabel("Restore \(t["title"].string ?? "")")
                    } label: {
                        Text(t["title"].string ?? "Untitled task")
                        Text([t["key"].string, String(localized: "Returns to \(back?.name ?? String(localized: "the first list"))")].compactMap { $0 }.joined(separator: " · "))
                    }
                    .accessibilityIdentifier("boardsettings.archived.task")
                }
            } header: {
                Text("Tasks")
            } footer: {
                Text("Restored tasks go back to their list.")
            }
        }
        .boardSettingsError($error, title: "Something Went Wrong")
        .task {
            do { try await model.loadTasks(boardId) } catch { self.error = errorText(error) }
            loading = false
        }
    }

    /// Archived tasks that didn't go with an archived list, most recently changed first.
    private var archivedTasks: [JSONValue] {
        let archivedLists = Set(model.archivedLists(of: boardId).map(\.id))
        return model.tasks.filter { t in
            t["archived"].bool == true && !(t["archivedWithList"].string.map(archivedLists.contains) ?? false)
        }
        .sorted { ($0["updatedAt"].double ?? 0) > ($1["updatedAt"].double ?? 0) }
    }

    private func returnList(_ t: JSONValue) -> ListRecord? {
        let open = model.lists(of: boardId)
        return open.first { $0.id == t["listId"].string } ?? open.first
    }

    private func restore(_ l: ListRecord) {
        boardSettingsRun($error) {
            try await model.restoreList(l)
            AppState.shared.toast = ToastMessage(text: String(localized: "\(l.name) restored"), icon: "archive")
        }
    }

    private func restore(_ t: JSONValue, to list: ListRecord?) {
        guard let id = t["id"].string else { return }
        var f: [String: JSONValue] = ["archived": false, "archivedWithList": .null]
        if let list { f["listId"] = .string(list.id) }
        boardSettingsRun($error) {
            try await model.apply([.put("tasks", id, f)], board: boardId)
            AppState.shared.toast = ToastMessage(text: String(localized: "Task restored"), icon: "archive")
        }
    }
}

// MARK: - Import and export

/// Export the board's tasks as CSV or the whole board as JSON (api.dataExport.exportBoard), and
/// import tasks from a CSV (matched by column name, as the web's csvToTaskDrafts).
struct BoardDataPage: View {
    let boardId: String
    @State private var working: String?
    @State private var pending: BoardCSV.Import?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        if let b = model.board(boardId) {
            BoardSettingsForm {
                Section {
                    LabeledContent {
                        Button("Export CSV…") { exportCSV(b) }
                            .accessibilityIdentifier("boardsettings.data.csv")
                    } label: {
                        Text("Tasks as a spreadsheet")
                        Text("Open tasks with their list, people, labels, dates, time and custom fields.")
                    }
                    LabeledContent {
                        Button("Export JSON…") { exportJSON(b) }
                            .accessibilityIdentifier("boardsettings.data.json")
                    } label: {
                        Text("The whole board")
                        Text("Lists, tasks, comments and history in Taskeni's format, to keep or import into another workspace.")
                    }
                } header: {
                    Text("Export")
                }
                Section {
                    LabeledContent {
                        Button("Import CSV…") { importCSV(b) }
                            .accessibilityIdentifier("boardsettings.data.import")
                    } label: {
                        Text("Tasks from a spreadsheet")
                        Text("Needs a header row with a Title (or Name or Task) column. List, Assignee, Labels, Priority, Start, Due and Description are matched by name.")
                    }
                } header: {
                    Text("Import")
                }
                if let working {
                    Section {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(working).foregroundStyle(Palette.secondary)
                        }
                    }
                }
            }
            .confirmationDialog(pending.map { $0.drafts.count == 1 ? String(localized: "Import 1 task into \(b.name)?") : String(localized: "Import \($0.drafts.count) tasks into \(b.name)?") } ?? "",
                                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), presenting: pending) { p in
                Button("Import Tasks") { run(p, on: b) }
            } message: { p in
                Text(p.warnings.isEmpty ? String(localized: "Columns were matched by name.")
                     : p.warnings.prefix(4).joined(separator: " ") + (p.warnings.count > 4 ? String(localized: " (+\(p.warnings.count - 4) more)") : ""))
            }
            .boardSettingsError($error, title: "Something Went Wrong")
        }
    }

    private static func fileName(_ name: String, _ ext: String) -> String {
        let safe = name.replacingOccurrences(of: #"[\\/:*?"<>|]+"#, with: "-", options: .regularExpression)
        return "\(safe) \(Date().formatted(.iso8601.year().month().day())).\(ext)"
    }

    private func savePanel(_ name: String, _ type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func exportCSV(_ b: BoardRecord) {
        working = String(localized: "Gathering tasks…")
        Task {
            defer { working = nil }
            do {
                try await model.loadTasks(b.id)
                let tasks = model.tasks.filter { $0["archived"].bool != true }
                let csv = BoardCSV.export(tasks, board: b, lists: model.allLists(of: b.id), people: model.members)
                working = nil
                guard let url = savePanel(Self.fileName(b.name, "csv"), .commaSeparatedText) else { return }
                try Data(csv.utf8).write(to: url, options: .atomic)
                AppState.shared.toast = ToastMessage(text: tasks.count == 1 ? String(localized: "Exported 1 task") : String(localized: "Exported \(tasks.count) tasks"), icon: "download")
            } catch { self.error = errorText(error) }
        }
    }

    private func exportJSON(_ b: BoardRecord) {
        working = String(localized: "Preparing the export…")
        Task {
            defer { working = nil }
            do {
                let r = try await model.action("dataExport:exportBoard", ["boardId": .string(b.id)])
                let data: Data
                if let json = r["json"].string {
                    data = Data(json.utf8)
                } else if let link = r["url"].string, let url = URL(string: link) {
                    working = String(localized: "Downloading…")
                    data = try await URLSession.shared.data(from: url).0
                } else {
                    throw ConvexClient.Failure.function(String(localized: "The export came back empty."))
                }
                working = nil
                guard let url = savePanel(r["name"].string ?? Self.fileName(b.name, "json"), .json) else { return }
                try data.write(to: url, options: .atomic)
                AppState.shared.toast = ToastMessage(text: String(localized: "Export saved"), icon: "download")
            } catch { self.error = errorText(error) }
        }
    }

    private func importCSV(_ b: BoardRecord) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a CSV file to import into \(b.name).")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let result = BoardCSV.parse(text, board: b, lists: model.lists(of: b.id), people: model.members)
            if result.drafts.isEmpty {
                error = String(localized: "No tasks found in \(url.lastPathComponent). \(result.warnings.first ?? String(localized: "The file needs a header row with a Title (or Name or Task) column."))")
                return
            }
            pending = result
        } catch { self.error = errorText(error) }
    }

    private func run(_ p: BoardCSV.Import, on b: BoardRecord) {
        let base = Date().ms
        let me = model.me
        let changes: [BoardSettingsModel.Change] = p.drafts.enumerated().map { i, d in
            .put("tasks", AccountStore.uid("t"), [
                "boardId": .string(b.id), "listId": .string(d.listId), "order": .number(base + Double(i)), "title": .string(d.title),
                "description": .string(d.description), "assigneeIds": .array(d.assigneeIds.map { .string($0) }),
                "labelIds": .array(d.labelIds.map { .string($0) }), "priority": .string(d.priority),
                "startDate": .from(d.startDate), "dueDate": .from(d.dueDate), "dueTime": .from(d.dueTime),
                "followers": me.isEmpty ? [] : [.string(me)],
            ])
        }
        working = String(localized: "Importing…")
        Task {
            defer { working = nil }
            do {
                var start = 0
                while start < changes.count {
                    try await model.apply(Array(changes[start..<min(start + 400, changes.count)]), board: b.id)
                    start += 400
                }
                AppState.shared.toast = ToastMessage(text: String(localized: "\(changes.count) tasks imported"), icon: "upload")
            } catch { self.error = errorText(error) }
        }
    }
}
