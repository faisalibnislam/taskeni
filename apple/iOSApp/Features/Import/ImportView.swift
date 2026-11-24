import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Settings › Import: a Trello board export or a Taskeni export, read on the device, previewed,
/// then written as new boards. Nothing is written until the preview is confirmed.
struct ImportView: View {
    private enum Kind { case trello, taskeni }

    private struct PlanRef: Identifiable {
        let plan: ImportPlan
        var id: String { plan.boards.map(\.id).joined() }
    }

    private var account: AccountStore { AccountStore.shared }
    @State private var picking: Kind?
    @State private var plan: PlanRef?
    @State private var progress: Double?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                SettingsSteps(steps: [
                    String(localized: "In Trello, open the board menu → **Print, export and share** → **Export as JSON**."),
                    String(localized: "Choose the downloaded file here."),
                ])
                Button { picking = .trello } label: { Label("Import Trello JSON", lucide: "file-up") }
                    .accessibilityIdentifier("import.trello")
            } header: {
                Text("From Trello")
            } footer: {
                Text("Attachments and comments stay in Trello.")
            }
            .disabled(progress != nil)
            Section {
                Button { picking = .taskeni } label: { Label("Import Taskeni JSON", lucide: "file-up") }
                    .accessibilityIdentifier("import.taskeni")
            } header: {
                Text("From a Taskeni Export")
            } footer: {
                Text("Added as new boards.")
            }
            .disabled(progress != nil)
            if let progress {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Importing…").foregroundStyle(Palette.ink)
                        ProgressView(value: progress)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Importing")
                    .accessibilityValue(Text("\(Int(progress * 100)) percent"))
                }
            }
        }
        .settingsPage(String(localized: "Import"))
        .fileImporter(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }), allowedContentTypes: [.json]) { result in
            let kind = picking ?? .taskeni
            picking = nil
            switch result {
            case .success(let url): read(url, as: kind)
            case .failure(let e): error = errorText(e)
            }
        }
        .sheet(item: $plan) { ref in
            NavigationStack { preview(ref.plan) }
                .presentationDetents([.medium, .large])
        }
        .settingsError($error, title: String(localized: "Couldn't Import"))
        // Opened straight from a link: the account (you and the members) is needed to import.
        .task { await SettingsLoader.load() }
    }

    private func preview(_ plan: ImportPlan) -> some View {
        Form {
            Section {
                Text(plan.summary).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .cellBackground()
            Section("What Gets Added") {
                ForEach(plan.boards, id: \.id) { b in
                    SettingsTwoLine(b.name, detail: Self.counts(b))
                        .accessibilityElement(children: .combine)
                        .cellBackground()
                }
            }
        }
        // A medium-height sheet: the system's glass behind the rows, no page fill.
        .groupedSheet()
        .navigationTitle(plan.source == "Trello" ? String(localized: "Import from Trello") : String(localized: "Import \(plan.boards.count) \(plan.boards.count == 1 ? "Board" : "Boards")"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { self.plan = nil } }
            ToolbarItem(placement: .confirmationAction) {
                Button(plan.boards.count == 1 ? "Import Board" : "Import Boards", role: .confirm) { run(plan) }
                    .accessibilityIdentifier("import.confirm")
            }
        }
    }

    private static func counts(_ b: ImportPlan.Board) -> String {
        let l = b.lists.count, t = b.tasks.count, n = b.labels.count
        return String(localized: "\(l) \(l == 1 ? "list" : "lists") · \(t) \(t == 1 ? "task" : "tasks") · \(n) \(n == 1 ? "label" : "labels")")
    }

    private func read(_ url: URL, as kind: Kind) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { error = String(localized: "Couldn't open \(url.lastPathComponent)."); return }
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            error = kind == .trello
                ? String(localized: "That file isn't a Trello board export. In Trello, open the board menu → Print, export and share → Export as JSON.")
                : String(localized: "Couldn't import \(url.lastPathComponent). It isn't a Taskeni export. Use a file made with Export JSON.")
            return
        }
        guard let me = account.me else { error = String(localized: "Sign in again, then try once more."); return }
        do {
            switch kind {
            case .trello:
                let members = account.members.map { TrelloImport.Member(id: $0.id, email: $0.email ?? "", name: $0.name) }
                plan = PlanRef(plan: try TrelloImport.plan(json, meId: me.id, members: members, today: AppState.shared.today, uid: AccountStore.uid))
            case .taskeni:
                plan = PlanRef(plan: try TaskeniImport.plan(json, fileName: url.lastPathComponent, meId: me.id, uid: AccountStore.uid))
            }
        } catch {
            self.error = String(localized: "Couldn't import \(url.lastPathComponent). ") + errorText(error)
        }
    }

    private func showDone(_ plan: ImportPlan) {
        let what = plan.boards.count == 1
            ? String(localized: "Imported \(plan.boards[0].name)")
            : String(localized: "Imported \(plan.boards.count) boards and \(plan.taskCount) tasks")
        guard let first = plan.boards.first?.id else { SettingsDemo.toast(what); return }
        let open: @MainActor () -> Void = {
            AppState.shared.router.showSettings = false
            AppState.shared.openBoard(first)
        }
        AppState.shared.toast = ToastMessage(text: what, icon: "circle-check", undoTitle: String(localized: "Open Board"), undo: open)
    }

    private func run(_ plan: ImportPlan) {
        self.plan = nil
        if SettingsDemo.isOn {
            SettingsDemo.toast(String(localized: "Sample data: changes aren't saved."), icon: "info")
            return
        }
        guard let client = AppState.shared.session.convex(), let wsId = account.wsId, let me = account.me else { return }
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
                Haptics.success()
                showDone(plan)
            } catch {
                self.error = String(localized: "The import stopped part-way: ") + errorText(error) + String(localized: " Boards already added stay; check Boards before trying again.")
                await AppState.shared.refreshAll()
            }
        }
    }
}
