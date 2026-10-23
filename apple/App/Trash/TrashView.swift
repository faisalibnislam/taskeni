import SwiftUI
import TaskeniKit

/// Settings › Your data › Trash: deleted tasks from boards you can see (platform.trash), kept for
/// 30 days. Restore puts a task back on its board; owners, admins and whoever deleted it can also
/// delete it forever.
struct TrashView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var rows: [Item]?
    @State private var working: String?
    @State private var purging: Item?
    @State private var error: String?

    struct Item: Codable, Identifiable, Hashable {
        var id: String
        var key: String
        var title: String
        var board: String
        var deletedAt: Double
        var deletedBy: String
        var purgeAt: Double
        var files: Int
    }

    var body: some View {
        List {
            if let rows {
                if rows.isEmpty {
                    EmptyState(icon: "trash", title: "Nothing in Trash", message: "Deleted tasks stay here for 30 days.")
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(rows) { t in row(t) }
                    } footer: {
                        Text("Deleted tasks from boards you can see. Each one is deleted for good 30 days after it was removed.")
                    }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .groupedList()
        .settingsPage("Trash")
        .refreshable { await load() }
        .task { await load() }
        .confirmationDialog(purging.map { "Delete \($0.key) forever?" } ?? "", isPresented: Binding(get: { purging != nil }, set: { if !$0 { purging = nil } }), titleVisibility: .visible) {
            Button("Delete forever", role: .destructive) {
                guard let t = purging else { return }
                run(t.id, ok: "\(t.key) deleted forever") { try await $0.mutation("platform:deleteForever", ["taskId": .string(t.id)]) }
            }
        } message: {
            if let t = purging {
                Text("The task, its comments, activity" + (t.files > 0 ? ", and \(t.files) \(t.files == 1 ? "file" : "files")" : "") + " are removed for good. This can't be undone.")
            }
        }
        .errorAlert($error)
    }

    private func row(_ t: Item) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(t.key).font(.geist(.footnote).monospacedDigit()).foregroundStyle(Theme.ink3)
                Text(t.title).foregroundStyle(Theme.ink).lineLimit(2)
            }
            Text([t.board, "Deleted by \(t.deletedBy.isEmpty ? "someone" : t.deletedBy) on \(Self.day(t.deletedAt))", "Deleted forever on \(Self.day(t.purgeAt))"].joined(separator: " · "))
                .font(.geist(.footnote))
                .foregroundStyle(Theme.ink3)
            HStack(spacing: 10) {
                Button("Restore") { restore(t) }
                    .buttonStyle(.bordered)
                if canPurge(t) {
                    Button("Delete forever", role: .destructive) { purging = t }
                        .buttonStyle(.bordered)
                }
                if working == t.id { ProgressView() }
            }
            .font(.geist(.subheadline).weight(.medium))
            .disabled(working != nil)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .swipeActions(edge: .leading) {
            Button { restore(t) } label: { Label("Restore", systemImage: "arrow.uturn.backward") }.tint(Theme.info)
        }
        .swipeActions {
            if canPurge(t) {
                Button(role: .destructive) { purging = t } label: { Label("Delete forever", systemImage: "trash") }.tint(Theme.destructiveFill)
            }
        }
        .contextMenu {
            Button { restore(t) } label: { Label("Restore", systemImage: "arrow.uturn.backward") }
            Button {
                Clipboard.copy(t.key)
                AppState.shared.toast = ToastMessage(text: "\(t.key) copied", icon: "doc.on.doc")
            } label: { Label("Copy \(t.key)", systemImage: "doc.on.doc") }
            if canPurge(t) {
                Divider()
                Button(role: .destructive) { purging = t } label: { Label("Delete forever", systemImage: "trash") }
            }
        }
    }

    /// Owners, admins, or the person who deleted it (the server checks too).
    private func canPurge(_ t: Item) -> Bool {
        account.canManage || (account.me.map { !$0.name.isEmpty && $0.name == t.deletedBy } ?? false)
    }

    private func restore(_ t: Item) {
        run(t.id, ok: "\(t.key) restored") { try await $0.mutation("platform:restore", ["taskId": .string(t.id)]) }
    }

    private func run(_ id: String, ok: String, _ work: @escaping (ConvexClient) async throws -> JSONValue) {
        guard let client = AppState.shared.session.convex() else { return }
        working = id
        Task {
            defer { working = nil }
            do {
                _ = try await work(client)
                AppState.shared.toast = ToastMessage(text: ok, icon: "checkmark.circle.fill")
                await load()
                await AppState.shared.refreshAll()
            } catch { self.error = errorText(error) }
        }
    }

    private func load() async {
        guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { return }
        do {
            rows = try await client.query("platform:trash", ["wsId": .string(wsId)]).decode([Item].self)
        } catch {
            if rows == nil { rows = [] }
            self.error = errorText(error)
        }
    }

    static func day(_ ms: Double) -> String {
        Date(ms: ms).formatted(.dateTime.month(.abbreviated).day().year())
    }
}
