import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Workspace › Import: a Trello board export or a Taskeni export (the web's "Export workspace" or
/// this app's), read on the Mac, previewed, then written as new boards. Nothing is written until
/// the preview is confirmed. A JSON file dropped on the page is read the same way.
struct WorkspaceImportPage: View {
    private enum Kind { case trello, taskeni }

    private struct PlanRef: Identifiable {
        let plan: ImportPlan
        var id: String { plan.boards.map(\.id).joined() }
    }

    private var account: AccountStore { AccountStore.shared }
    @State private var plan: PlanRef?
    @State private var progress: Double?
    @State private var dropTargeted = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                SettingsSteps(steps: [
                    String(localized: "In Trello, open the board menu → **Print, export and share** → **Export as JSON**."),
                    String(localized: "Choose the downloaded file here, or drop it on this page."),
                ])
                Button { pick(.trello) } label: { Label("Import Trello JSON…", lucide: "file-up") }
                    .accessibilityIdentifier("import.trello")
            } header: {
                Text("From Trello")
            } footer: {
                Text("Attachments, comments and archived lists stay in Trello.").foregroundStyle(Palette.secondary)
            }
            .disabled(progress != nil)
            Section {
                Button { pick(.taskeni) } label: { Label("Import Taskeni JSON…", lucide: "file-up") }
                    .accessibilityIdentifier("import.taskeni")
            } header: {
                Text("From a Taskeni Export")
            } footer: {
                Text("A file made with Export Workspace or Export Board, from the web, iPhone, iPad or Mac. Its boards are added as new boards.")
                    .foregroundStyle(Palette.secondary)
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
        .workspacePage()
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, url.pathExtension.lowercased() == "json" else { return false }
            read(url, as: nil)
            return true
        } isTargeted: { dropTargeted = $0 }
        .sheet(item: $plan) { ref in preview(ref.plan) }
        .task { await SettingsLoader.load() }
        .settingsError($error, title: String(localized: "Couldn't Import"))
    }

    private func preview(_ plan: ImportPlan) -> some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Text(plan.summary).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text(plan.source == "Trello" ? String(localized: "Import from Trello") : String(localized: "Import \(plan.boards.count) \(plan.boards.count == 1 ? "Board" : "Boards")"))
                        .font(.headline)
                }
                Section("What Gets Added") {
                    ForEach(plan.boards, id: \.id) { b in
                        SettingsTwoLine(b.name, detail: Self.counts(b))
                            .accessibilityElement(children: .combine)
                    }
                }
            }
            .workspaceSheet(minHeight: 260)
            WorkspaceSheetButtons(confirm: plan.boards.count == 1 ? String(localized: "Import Board") : String(localized: "Import Boards"),
                                  cancel: { self.plan = nil }, run: { run(plan) })
        }
    }

    private static func counts(_ b: ImportPlan.Board) -> String {
        let l = b.lists.count, t = b.tasks.count, n = b.labels.count
        return String(localized: "\(l) \(l == 1 ? "list" : "lists") · \(t) \(t == 1 ? "task" : "tasks") · \(n) \(n == 1 ? "label" : "labels")")
    }

    private func pick(_ kind: Kind) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = kind == .trello ? String(localized: "Choose a Trello board export (JSON).") : String(localized: "Choose a Taskeni export (JSON).")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        read(url, as: kind)
    }

    /// Reads `url`; with no kind (a dropped file), a Taskeni export is read as one, anything else as Trello.
    private func read(_ url: URL, as kind: Kind?) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { error = String(localized: "Couldn't open \(url.lastPathComponent)."); return }
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            error = kind == .trello
                ? String(localized: "That file isn't a Trello board export. In Trello, open the board menu → Print, export and share → Export as JSON.")
                : String(localized: "Couldn't import \(url.lastPathComponent). It isn't a Taskeni export. Use a file made with Export JSON.")
            return
        }
        let me = account.me?.id ?? (SettingsDemo.isOn ? "u_priya" : nil)
        guard let me else { error = String(localized: "Sign in again, then try once more."); return }
        let asTaskeni = kind == .taskeni || (kind == nil && WorkspaceTransfer.isTaskeniFile(json))
        do {
            if asTaskeni {
                plan = PlanRef(plan: try TaskeniImport.plan(WorkspaceTransfer.normalized(json), fileName: url.lastPathComponent, meId: me, uid: AccountStore.uid))
            } else {
                let members = account.members.map { TrelloImport.Member(id: $0.id, email: $0.email ?? "", name: $0.name) }
                plan = PlanRef(plan: try TrelloImport.plan(json, meId: me, members: members, today: AppState.shared.today, uid: AccountStore.uid))
            }
        } catch {
            self.error = String(localized: "Couldn't import \(url.lastPathComponent). ") + errorText(error)
        }
    }

    private func run(_ plan: ImportPlan) {
        self.plan = nil
        if SettingsDemo.isOn {
            SettingsDemo.toast(String(localized: "Sample data: changes aren't saved."), icon: "info")
            return
        }
        Task {
            defer { progress = nil }
            do {
                try await WorkspaceTransfer.write(plan) { progress = $0 }
                let what = plan.boards.count == 1
                    ? String(localized: "Imported \(plan.boards[0].name)")
                    : String(localized: "Imported \(plan.boards.count) boards and \(plan.taskCount) tasks")
                let first = plan.boards.first?.id
                AppState.shared.toast = ToastMessage(text: what, icon: "circle-check", undoTitle: first == nil ? nil : String(localized: "Open Board"),
                                                     undo: { if let first { AppState.shared.openBoard(first) } })
            } catch {
                self.error = String(localized: "The import stopped part-way: ") + errorText(error) + String(localized: " Boards already added stay; check Boards before trying again.")
                await AppState.shared.refreshAll()
            }
        }
    }
}
