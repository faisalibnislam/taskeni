import SwiftUI
import TaskeniKit

/// Copies of your data as JSON files, handed to the share sheet (Save to Files, AirDrop, Mail…).
struct DataSettingsView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var working: String?
    @State private var file: ExportFile?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                button("Download my data", icon: "person.text.rectangle", id: "me") { try await account.exportMyData() }
            } footer: {
                Text("Your profile, your workspaces, the tasks assigned to you, the comments you wrote, and your notifications.")
            }
            Section {
                button("Export \(account.workspace?.name ?? "workspace")", icon: "shippingbox", id: "ws") { try await account.exportWorkspace() }
            } footer: {
                Text("Boards, lists, tasks, comments and recent history you can see in this workspace. Attachments aren't included.")
            }
        }
        .settingsPage("Your data")
        .sheet(item: $file) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        .errorAlert($error)
    }

    private func button(_ title: String, icon: String, id: String, _ make: @escaping () async throws -> URL) -> some View {
        Button {
            working = id
            Task {
                defer { working = nil }
                do { file = ExportFile(url: try await make()) } catch { self.error = errorText(error) }
            }
        } label: {
            HStack {
                Label(title, systemImage: icon).foregroundStyle(Theme.ink)
                Spacer()
                if working == id { ProgressView() }
            }
        }
        .disabled(working != nil)
    }
}

private struct ExportFile: Identifiable {
    let url: URL
    var id: URL { url }
}
