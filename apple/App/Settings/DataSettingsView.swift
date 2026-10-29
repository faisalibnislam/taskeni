import SwiftUI
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif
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
            Section {
                NavigationLink { ImportView() } label: { TKLabel("Import from Trello or a Taskeni file", icon: "square.and.arrow.down.on.square") }
            } footer: {
                Text("Bring boards in from a Trello export or a Taskeni JSON export. You'll see what's in the file before anything is added.")
            }
            Section {
                NavigationLink { TrashView() } label: { TKLabel("Trash", icon: "trash") }
            } footer: {
                Text("Deleted tasks stay here for 30 days, so you can put them back.")
            }
        }
        .settingsPage("Your data")
        #if os(iOS)
        .sheet(item: $file) { ShareSheet(items: [$0.url]).sheetDetents([.medium, .large]) }
        #endif
        .errorAlert($error)
    }

    #if os(macOS)
    /// The Mac's Save dialog, starting in Downloads with the export's name.
    private static func save(_ file: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.lastPathComponent
        panel.allowedContentTypes = [.json]
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: file, to: dest)
        NSWorkspace.shared.activateFileViewerSelecting([dest])
    }
    #endif

    private func button(_ title: String, icon: String, id: String, _ make: @escaping () async throws -> URL) -> some View {
        Button {
            working = id
            Task {
                defer { working = nil }
                do {
                    let url = try await make()
                    #if os(iOS)
                    file = ExportFile(url: url)
                    #else
                    Self.save(url)
                    #endif
                } catch { self.error = errorText(error) }
            }
        } label: {
            HStack {
                TKLabel(title, icon: icon).foregroundStyle(Theme.ink)
                Spacer()
                if working == id { TKSpinner().foregroundStyle(TK.ink3) }
            }
        }
        .disabled(working != nil)
    }
}

private struct ExportFile: Identifiable {
    let url: URL
    var id: URL { url }
}
