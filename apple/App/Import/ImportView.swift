import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Settings › Your data › Import: a Trello board export, or a Taskeni JSON export, added to this
/// workspace as new boards. A preview comes first; nothing is written until you confirm.
struct ImportView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var picking: Kind?
    @State private var plan: ImportPlan?
    @State private var progress: Double?
    @State private var error: String?

    enum Kind { case trello, taskeni }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label("In Trello, open the board menu → Print, export and share → Export as JSON.", systemImage: "1.circle")
                    Label("Choose the downloaded file here.", systemImage: "2.circle")
                }
                .font(.geist(.subheadline))
                .foregroundStyle(Theme.ink2)
                Button { picking = .trello } label: { Label("Import Trello JSON", systemImage: "square.and.arrow.down") }
                    .disabled(progress != nil)
            } header: {
                Text("Import from Trello")
            } footer: {
                Text("Brings a Trello board over with its lists, cards, checklists, labels, and due dates. Attachments, comments, and archived lists stay in Trello.")
            }
            Section {
                Button { picking = .taskeni } label: { Label("Import Taskeni JSON", systemImage: "square.and.arrow.down") }
                    .disabled(progress != nil)
            } header: {
                Text("Import from a Taskeni export")
            } footer: {
                Text("Boards from a file made with Export JSON are added to this workspace as new boards. Comments, history, and files are not part of an export.")
            }
            if let progress {
                Section {
                    VStack(alignment: .leading, spacing: 6) { Text("Importing…").font(TK.Font.bodySm); TKBar(fraction: progress, color: TK.stateSuccess) }
                        .tint(Theme.success)
                        .accessibilityValue("\(Int(progress * 100)) percent")
                }
            }
        }
        .settingsPage("Import")
        .fileImporter(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }), allowedContentTypes: [.json]) { result in
            let kind = picking ?? .taskeni
            picking = nil
            switch result {
            case .success(let url): read(url, as: kind)
            case .failure(let e): error = errorText(e)
            }
        }
        .sheet(item: Binding(get: { plan.map(PlanRef.init) }, set: { if $0 == nil { plan = nil } })) { ref in
            NavigationStack { preview(ref.plan) }
                .sheetDetents([.medium, .large])
        }
        .errorAlert($error)
    }

    private struct PlanRef: Identifiable {
        let plan: ImportPlan
        var id: String { plan.boards.map(\.id).joined() }
    }

    private func preview(_ plan: ImportPlan) -> some View {
        Form {
            Section {
                Text(plan.summary).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
            Section("What gets added") {
                ForEach(plan.boards, id: \.id) { b in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(b.name).foregroundStyle(Theme.ink)
                        Text("\(b.lists.count) \(b.lists.count == 1 ? "list" : "lists") · \(b.tasks.count) \(b.tasks.count == 1 ? "task" : "tasks") · \(b.labels.count) \(b.labels.count == 1 ? "label" : "labels")")
                            .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .settingsPage(plan.source == "Trello" ? "Import from Trello" : "Import \(plan.boards.count) \(plan.boards.count == 1 ? "board" : "boards")")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { self.plan = nil } }
            ToolbarItem(placement: .confirmationAction) {
                Button(plan.boards.count == 1 ? "Import board" : "Import boards") { run(plan) }.fontWeight(.semibold)
            }
        }
    }

    private func read(_ url: URL, as kind: Kind) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { error = "Couldn't open \(url.lastPathComponent)."; return }
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            error = kind == .trello
                ? "That file isn't a Trello board export. In Trello, open the board menu → Print, export and share → Export as JSON."
                : "Couldn't import \(url.lastPathComponent). It isn't a Taskeni export. Use a file made with Export JSON."
            return
        }
        guard let me = account.me else { error = "Sign in again, then try once more."; return }
        do {
            switch kind {
            case .trello:
                let members = account.members.map { TrelloImport.Member(id: $0.id, email: $0.email ?? "", name: $0.name) }
                plan = try TrelloImport.plan(json, meId: me.id, members: members, today: AppState.shared.today, uid: AccountStore.uid)
            case .taskeni:
                plan = try TaskeniImport.plan(json, fileName: url.lastPathComponent, meId: me.id, uid: AccountStore.uid)
            }
        } catch {
            self.error = "Couldn't import \(url.lastPathComponent). " + errorText(error)
        }
    }

    private func showDone(_ plan: ImportPlan) {
        let what: String = plan.boards.count == 1 ? "Imported \(plan.boards[0].name)" : "Imported \(plan.boards.count) boards and \(plan.taskCount) tasks"
        guard let first = plan.boards.first?.id else {
            AppState.shared.toast = ToastMessage(text: what, icon: "checkmark.circle.fill")
            return
        }
        let open: @MainActor () -> Void = { AppState.shared.openBoard(first) }
        AppState.shared.toast = ToastMessage(text: what, icon: "checkmark.circle.fill", undoTitle: "Open board", undo: open)
    }

    private func run(_ plan: ImportPlan) {
        guard let client = AppState.shared.session.convex(), let wsId = account.wsId, let me = account.me else { return }
        self.plan = nil
        let batches = plan.batches(wsId: wsId, meId: me.id, uid: AccountStore.uid)
        progress = 0
        Task {
            defer { progress = nil }
            do {
                for (i, ops) in batches.enumerated() {
                    try await client.apply(ops)
                    progress = Double(i + 1) / Double(max(batches.count, 1))
                }
                await BoardAdmin.shared.load()
                await AppState.shared.refreshAll()
                showDone(plan)
            } catch {
                self.error = "The import stopped part-way: " + errorText(error) + " Boards already added stay; check Boards before trying again."
                await AppState.shared.refreshAll()
            }
        }
    }
}
