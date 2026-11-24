import SwiftUI
import TaskeniKit

/// A deleted task in Trash (`platform:trash`).
struct TrashItem: Codable, Identifiable, Hashable {
    var id: String
    var key: String
    var title: String
    var board: String
    var deletedAt: Double
    var deletedBy: String
    var purgeAt: Double
    var files: Int
}

/// Settings › Trash: deleted tasks from boards you can see, kept for 30 days. Restore puts a task
/// back on its board; owners, admins and whoever deleted it can also delete it forever.
struct TrashView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var rows: [TrashItem]?
    @State private var working: String?
    @State private var confirm: SettingsConfirm?
    @State private var error: String?

    var body: some View {
        List {
            if let rows {
                if rows.isEmpty {
                    EmptyState("Nothing in Trash", icon: "trash", message: String(localized: "Deleted tasks stay here for 30 days."))
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(rows) { t in
                            TrashRow(item: t, canPurge: canPurge(t), working: working == t.id, disabled: working != nil,
                                     restore: { restore(t) }, purge: { askPurge(t) })
                                .cellBackground()
                        }
                    } footer: {
                        Text("Deleted for good after 30 days.")
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            }
        }
        .settingsPage(String(localized: "Trash"))
        .refreshable { await load() }
        .task {
            // Opened straight from a link (Workspace › Data and Trash › Trash): the account too.
            await SettingsLoader.load()
            await load()
        }
        .settingsConfirm($confirm)
        .settingsError($error)
        .accessibilityIdentifier("trash.list")
    }

    /// Owners, admins, or the person who deleted it (the server checks too).
    private func canPurge(_ t: TrashItem) -> Bool {
        account.canManage || (account.me.map { !$0.name.isEmpty && $0.name == t.deletedBy } ?? false)
    }

    private func askPurge(_ t: TrashItem) {
        let files = t.files > 0 ? String(localized: ", and \(t.files) \(t.files == 1 ? "file" : "files")") : ""
        confirm = SettingsConfirm(
            title: String(localized: "Delete \(t.key) Forever?"),
            message: String(localized: "The task, its comments, activity\(files) are removed for good. This can't be undone."),
            action: String(localized: "Delete Forever")) { _ in
                run(t, ok: String(localized: "\(t.key) deleted forever"), function: "platform:deleteForever")
            }
    }

    private func restore(_ t: TrashItem) {
        run(t, ok: String(localized: "\(t.key) restored"), function: "platform:restore")
    }

    private func run(_ t: TrashItem, ok: String, function: String) {
        if SettingsDemo.isOn {
            Motion.perform { rows?.removeAll { $0.id == t.id } }
            SettingsDemo.toast(ok)
            return
        }
        guard let client = AppState.shared.session.convex() else { return }
        working = t.id
        Task {
            defer { working = nil }
            do {
                _ = try await client.mutation(function, ["taskId": .string(t.id)])
                Haptics.success()
                SettingsDemo.toast(ok)
                await load()
                await AppState.shared.refreshAll()
            } catch {
                self.error = errorText(error)
            }
        }
    }

    private func load() async {
        #if DEBUG
        if SettingsDemo.isOn {
            if rows == nil { rows = SettingsFixtures.trash }
            return
        }
        #endif
        guard let client = AppState.shared.session.convex(), let wsId = account.wsId else {
            if rows == nil { rows = [] }
            return
        }
        do {
            rows = try await client.query("platform:trash", ["wsId": .string(wsId)]).decode([TrashItem].self)
        } catch {
            if rows == nil { rows = [] }
            self.error = errorText(error)
        }
    }
}

private struct TrashRow: View {
    let item: TrashItem
    let canPurge: Bool
    let working: Bool
    let disabled: Bool
    let restore: () -> Void
    let purge: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var detail: String {
        let who = item.deletedBy.isEmpty ? String(localized: "someone") : item.deletedBy
        return MetaLine.join([item.board,
                String(localized: "Deleted by \(who) on \(SettingsDates.day(item.deletedAt))"),
                String(localized: "Deleted forever on \(SettingsDates.day(item.purgeAt))")])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.key).font(.caption.monospacedDigit()).foregroundStyle(Palette.secondary)
                Text(item.title).font(.taskName).foregroundStyle(Palette.ink)
                Text(detail).font(.footnote).foregroundStyle(Palette.secondary)
            }
            .accessibilityElement(children: .combine)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button(action: restore) { Label("Restore", lucide: "rotate-ccw") }
                    .buttonStyle(.bordered)
                if canPurge {
                    Button(role: .destructive, action: purge) { Label("Delete Forever", lucide: "trash") }
                        .buttonStyle(.bordered)
                        .tint(Palette.danger)
                }
                if working { ProgressView() }
            }
            .controlSize(.small)
            .labelStyle(.titleAndIcon)
            .disabled(disabled)
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .leading) {
            Button(action: restore) { Label("Restore", lucide: "rotate-ccw") }.tint(Palette.swipeInfo)
        }
        .swipeActions(edge: .trailing) {
            if canPurge {
                Button(role: .destructive, action: purge) { Label("Delete Forever", lucide: "trash") }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trash.row.\(item.key)")
    }
}
