import SwiftUI
import TaskeniKit

/// Workspace › Trash: deleted tasks from boards you can see, kept for 30 days, in a sortable
/// table. Restore puts a task back on its board; owners, admins and whoever deleted it can also
/// delete it forever. Select rows and use the buttons, the context menu, or ⌫ (Delete Forever).
struct WorkspaceTrashPage: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var rows: [TrashItem]?
    @State private var selection = Set<TrashItem.ID>()
    @State private var sort = [KeyPathComparator(\TrashItem.deletedAt, order: .reverse)]
    @State private var working = false
    @State private var confirm: SettingsConfirm?
    @State private var error: String?

    private var sorted: [TrashItem] { (rows ?? []).sorted(using: sort) }
    private var selected: [TrashItem] { sorted.filter { selection.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            if let rows {
                if rows.isEmpty {
                    EmptyState(String(localized: "Nothing in Trash"), icon: "trash", message: String(localized: "Deleted tasks stay here for 30 days."))
                } else {
                    table
                    Divider()
                    bar
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.background)
        .task { await load() }
        .settingsConfirm($confirm)
        .settingsError($error)
    }

    private var table: some View {
        Table(sorted, selection: $selection, sortOrder: $sort) {
            TableColumn("Task", value: \.title) { t in
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.taskNameSmall).foregroundStyle(Palette.ink).lineLimit(1)
                    Text(t.key).font(.caption.monospacedDigit()).foregroundStyle(Palette.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("trash.row.\(t.key)")
            }
            .width(min: 180, ideal: 260)
            TableColumn("Board", value: \.board) { Text($0.board).foregroundStyle(Palette.secondary) }
                .width(min: 80, ideal: 110)
            TableColumn("Deleted By", value: \.deletedBy) { t in
                Text(t.deletedBy.isEmpty ? String(localized: "Someone") : t.deletedBy).foregroundStyle(Palette.secondary)
            }
            .width(min: 80, ideal: 110)
            TableColumn("Deleted", value: \.deletedAt) { Text(SettingsDates.day($0.deletedAt)).foregroundStyle(Palette.secondary).monospacedDigit() }
                .width(min: 80, ideal: 100)
            TableColumn("Gone For Good", value: \.purgeAt) { Text(SettingsDates.day($0.purgeAt)).foregroundStyle(Palette.secondary).monospacedDigit() }
                .width(min: 90, ideal: 110)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: TrashItem.ID.self) { ids in
            let items = sorted.filter { ids.contains($0.id) }
            if !items.isEmpty {
                Button { restore(items) } label: { Label(items.count == 1 ? "Restore" : "Restore \(items.count) Tasks", lucide: "rotate-ccw") }
                if items.count == 1 {
                    Button { Clipboard.copy(items[0].key); SettingsDemo.toast(String(localized: "\(items[0].key) copied")) } label: { Label("Copy \(items[0].key)", lucide: "copy") }
                }
                if items.allSatisfy(canPurge) {
                    Divider()
                    Button(role: .destructive) { askPurge(items) } label: { Label("Delete Forever…", lucide: "trash") }
                }
            }
        } primaryAction: { ids in
            restore(sorted.filter { ids.contains($0.id) })
        }
        .onDeleteCommand { if !selected.isEmpty, selected.allSatisfy(canPurge) { askPurge(selected) } }
        .accessibilityIdentifier("trash.table")
    }

    private var bar: some View {
        HStack(spacing: 8) {
            Text("Deleted for good after 30 days. Double-click a task to restore it.")
                .font(.subheadline).foregroundStyle(Palette.secondary)
            Spacer()
            if working { ProgressView().controlSize(.small) }
            Button("Restore") { restore(selected) }
                .disabled(selected.isEmpty || working)
                .accessibilityIdentifier("trash.restore")
            Button("Delete Forever…", role: .destructive) { askPurge(selected) }
                .disabled(selected.isEmpty || !selected.allSatisfy(canPurge) || working)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// Owners, admins, or the person who deleted it (the server checks too).
    private func canPurge(_ t: TrashItem) -> Bool {
        account.canManage || (account.me.map { !$0.name.isEmpty && $0.name == t.deletedBy } ?? false)
    }

    private func askPurge(_ items: [TrashItem]) {
        guard !items.isEmpty else { return }
        let files = items.reduce(0) { $0 + $1.files }
        let filesText = files > 0 ? String(localized: ", and \(files) \(files == 1 ? "file" : "files")") : ""
        confirm = SettingsConfirm(
            title: items.count == 1 ? String(localized: "Delete \(items[0].key) Forever?") : String(localized: "Delete \(items.count) Tasks Forever?"),
            message: String(localized: "The tasks, their comments, activity\(filesText) are removed for good. This can't be undone."),
            action: String(localized: "Delete Forever")) { _ in
                run(items, ok: items.count == 1 ? String(localized: "\(items[0].key) deleted forever") : String(localized: "\(items.count) tasks deleted forever"),
                    function: "platform:deleteForever")
            }
    }

    private func restore(_ items: [TrashItem]) {
        guard !items.isEmpty else { return }
        run(items, ok: items.count == 1 ? String(localized: "\(items[0].key) restored") : String(localized: "\(items.count) tasks restored"), function: "platform:restore")
    }

    private func run(_ items: [TrashItem], ok: String, function: String) {
        let ids = Set(items.map(\.id))
        if SettingsDemo.isOn {
            Motion.perform { rows?.removeAll { ids.contains($0.id) } }
            selection.subtract(ids)
            SettingsDemo.toast(ok)
            return
        }
        guard let client = AppState.shared.session.convex() else { return }
        working = true
        Task {
            defer { working = false }
            do {
                for id in ids { _ = try await client.mutation(function, ["taskId": .string(id)]) }
                SettingsDemo.toast(ok)
                selection.subtract(ids)
                await load()
                await AppState.shared.refreshAll()
            } catch {
                self.error = errorText(error)
                await load()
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
