import SwiftUI
import TaskeniKit

/// Settings › Plan: the workspace's plan, its status and members, and Keni AI's credits. Read
/// only: plans are managed on the web.
struct SettingsPlanView: View {
    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        Form {
            if let b = account.billing {
                Section {
                    HStack(spacing: 14) {
                        SettingsTile(icon: Self.icon(b["plan"].string), tone: Self.tone(b["plan"].string))
                            .scaleEffect(1.3)
                            .padding(6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b["planName"].string ?? String(localized: "Free")).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
                            Text(account.workspace?.name ?? "").font(.subheadline).foregroundStyle(Palette.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                    if let status = Self.status(b) { LabeledContent("Status", value: status) }
                    LabeledContent("Members", value: "\(b["members"].int ?? account.members.count)")
                }
                .cellBackground()
                if let ai = account.ai, ai["configured"].bool == true {
                    Section("Keni AI") {
                        LabeledContent("Keni AI", value: ai["enabled"].bool == true ? String(localized: "On") : String(localized: "Off"))
                        if let used = ai["used"].double, let allowance = ai["allowance"].double, allowance > 0 {
                            VStack(alignment: .leading, spacing: 8) {
                                LabeledContent("Credits This Month") {
                                    Text("\(used.rounded().safeInt ?? 0) of \(allowance.safeInt ?? 0)").monospacedDigit()
                                }
                                ProgressView(value: min(used / allowance, 1))
                                    .tint(used >= allowance ? Palette.danger : Palette.success)
                                    .accessibilityHidden(true)
                            }
                        }
                        if let topup = ai["topup"].double, topup > 0 {
                            LabeledContent("Extra Credits", value: "\(topup.safeInt ?? 0)")
                        }
                        if ai["exhausted"].bool == true {
                            Text("Out of credits until next month.").foregroundStyle(Palette.danger)
                        }
                    }
                    .cellBackground()
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            }
        }
        .settingsPage(String(localized: "Plan"))
        .task {
            await SettingsLoader.load()
            if !SettingsDemo.isOn { await account.loadWorkspace() }
        }
        .refreshable { if !SettingsDemo.isOn { await account.loadWorkspace() } }
    }

    private static func icon(_ plan: String?) -> String {
        switch plan {
        case "business": "briefcase"
        case "pro": "sparkles"
        default: "rocket"
        }
    }

    private static func tone(_ plan: String?) -> String {
        switch plan {
        case "business": "lavender"
        case "pro": "peach"
        default: "green"
        }
    }

    private static func status(_ b: JSONValue) -> String? {
        let sub = b["subscription"]
        if sub.isNull { return b["complimentary"].bool == true ? String(localized: "Active") : nil }
        if let trial = sub["trialEnd"].double { return String(localized: "Trial until \(SettingsDates.day(trial))") }
        if let end = sub["currentPeriodEnd"].double {
            let date = SettingsDates.day(end)
            return sub["cancelAtPeriodEnd"].bool == true ? String(localized: "Ends \(date)") : String(localized: "Active until \(date), then renews")
        }
        return String(localized: "Active")
    }
}

/// Your data or the workspace's, as JSON.
/// - `mine` (Settings › Export My Data): what Taskeni holds about you.
/// - `workspace` (Workspace › Data and Trash): the whole workspace, with Import and Trash, as the
///   web's "Data & Trash".
struct SettingsDataView: View {
    enum Kind { case mine, workspace }
    private struct Exported: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    let scope: Kind
    private var account: AccountStore { AccountStore.shared }
    @State private var working: Kind?
    @State private var exported: Exported?
    @State private var error: String?

    var body: some View {
        Form {
            if scope == .mine {
                Section {
                    SettingsActionButton(title: String(localized: "Download My Data"), icon: "download", working: working == .mine) { export(.mine) }
                        .disabled(working != nil)
                        .accessibilityIdentifier("settings.data.mine")
                } footer: {
                    Text("Your profile, tasks and comments, as JSON.")
                }
                .cellBackground()
            } else {
                Section {
                    SettingsActionButton(title: String(localized: "Export \(account.workspace?.name ?? String(localized: "Workspace"))"), icon: "file-down", working: working == .workspace) { export(.workspace) }
                        .disabled(working != nil)
                        .accessibilityIdentifier("settings.data.workspace")
                } footer: {
                    Text("Boards, lists, tasks, comments and recent activity, as JSON. Attachments aren't included.")
                }
                .cellBackground()
                Section {
                    NavigationLink(value: Route.section(.admin(.importData))) {
                        SettingsRowLabel(String(localized: "Import from Trello or a Taskeni File"), icon: "file-up", tone: "green")
                    }
                    .accessibilityIdentifier("settings.row.importData")
                    NavigationLink(value: Route.section(.admin(.trash))) {
                        SettingsRowLabel(String(localized: "Trash"), icon: "trash", tone: "red")
                    }
                    .accessibilityIdentifier("settings.row.trash")
                } footer: {
                    Text("Deleted tasks stay in Trash for 30 days, so you can put them back.")
                }
                .cellBackground()
            }
        }
        .settingsPage(scope == .mine ? String(localized: "Export My Data") : SettingsPage.workspaceData.workspaceTitle)
        .sheet(item: $exported) { file in
            NavigationStack {
                SettingsExportedFile(url: file.url)
            }
            .presentationDetents([.medium])
        }
        .settingsError($error, title: String(localized: "Couldn't Export"))
        .task { await SettingsLoader.load() }
    }

    private func export(_ kind: Kind) {
        working = kind
        Task {
            defer { working = nil }
            do {
                let url: URL
                if SettingsDemo.isOn {
                    url = FileManager.default.temporaryDirectory.appendingPathComponent(kind == .mine ? "taskeni-my-data.json" : "taskeni-taskeni-team.json")
                    let sample: JSONValue = ["sample": true, "exportedAt": .string(ISO8601DateFormatter().string(from: Date()))]
                    try sample.prettyData().write(to: url)
                } else {
                    url = kind == .mine ? try await account.exportMyData() : try await account.exportWorkspace()
                }
                Haptics.success()
                exported = Exported(url: url)
            } catch {
                self.error = errorText(error)
            }
        }
    }
}

/// The finished export: share it, or save it to Files.
private struct SettingsExportedFile: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    private var size: String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    SettingsTile(icon: "file-text", tone: "blue")
                    SettingsTwoLine(url.lastPathComponent, detail: size)
                }
                .accessibilityElement(children: .combine)
                ShareLink(item: url) { Label("Share or Save to Files", lucide: "share-2") }
                    .accessibilityIdentifier("settings.data.share")
            } footer: {
                Text("The file stays on this \(Platform.deviceKind) until you share or save it.")
            }
            .cellBackground()
        }
        .groupedSheet()
        .navigationTitle("Export Ready")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } } }
    }
}
