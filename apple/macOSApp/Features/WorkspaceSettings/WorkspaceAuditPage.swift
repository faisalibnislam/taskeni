import SwiftUI
import TaskeniKit

/// Workspace › Audit Log (owners and admins, Business plan; `AuditTab.jsx`): who changed people,
/// boards, sharing, integrations, API tokens and the plan, newest first, in a sortable table,
/// filtered by area and person, exported as CSV.
struct WorkspaceAuditPage: View {
    private var account: AccountStore { AccountStore.shared }
    @Environment(\.showWorkspacePage) private var showPage
    @State private var area = "all"
    @State private var actor = "anyone"
    @State private var rows: [AuditEntry]?
    @State private var cursor: JSONValue = .null
    @State private var done = true
    @State private var loadingMore = false
    @State private var exporting = false
    @State private var selection = Set<AuditEntry.ID>()
    @State private var sort = [KeyPathComparator(\AuditEntry.at, order: .reverse)]
    @State private var error: String?

    private static let description = String(localized: "Who changed people, roles, boards, sharing, integrations, API tokens, and the plan in this workspace. Entries are kept for a year and can't be edited or removed.")

    private var allowed: Bool { account.canManage && WorkspacePlan.isBusiness }

    var body: some View {
        Group {
            if !account.canManage {
                EmptyState(String(localized: "Audit Log"), icon: "eye", message: String(localized: "Only the workspace owner and admins can see the audit log."))
            } else if !WorkspacePlan.isBusiness {
                EmptyState(String(localized: "The Audit Log Is Part of Business"), icon: "eye",
                           message: String(localized: "This workspace is on \(WorkspaceBilling.planName(WorkspacePlan.plan)). Taskeni already records these changes, so when you move to Business the last year of history is there.")) {
                    Button("See Plans…") { showPage(.plan) }
                        .buttonStyle(.prominent)
                }
            } else {
                VStack(spacing: 0) {
                    filters
                    Divider()
                    content
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .task(id: "\(area)|\(actor)") { await load() }
        .settingsError($error, title: String(localized: "Couldn't Load the Audit Log"))
    }

    private var people: [AccountStore.Profile] {
        account.members.filter { $0.deleted != true }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var filters: some View {
        HStack(spacing: 12) {
            Picker("Area", selection: $area) {
                Text("Everything").tag("all")
                Divider()
                ForEach(WorkspaceAudit.areas, id: \.self) { Text(WorkspaceAudit.areaLabels[$0] ?? $0).tag($0) }
            }
            .fixedSize()
            .accessibilityIdentifier("audit.area")
            Picker("Person", selection: $actor) {
                Text("Anyone").tag("anyone")
                Divider()
                ForEach(people) { Text($0.name).tag($0.id) }
            }
            .fixedSize()
            .accessibilityIdentifier("audit.person")
            Spacer()
            if exporting { ProgressView().controlSize(.small) }
            Button { exportCSV() } label: { Label("Export CSV…", lucide: "download") }
                .disabled(rows?.isEmpty != false || exporting)
                .help("Up to 5,000 of the newest matching entries")
                .accessibilityIdentifier("audit.export")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        if let rows {
            if rows.isEmpty {
                let unfiltered = area == "all" && actor == "anyone"
                EmptyState(unfiltered ? String(localized: "Nothing Recorded Yet") : String(localized: "No Entries Match These Filters"), icon: "eye",
                           message: unfiltered ? String(localized: "Changes to people, boards, integrations, and the plan show up here.") : String(localized: "Try another area or person."))
            } else {
                Table(rows.sorted(using: sort), selection: $selection, sortOrder: $sort) {
                    TableColumn("When", value: \.at) { r in
                        Text(Self.when(r.at)).monospacedDigit().foregroundStyle(Palette.secondary)
                    }
                    .width(min: 110, ideal: 130, max: 170)
                    TableColumn("Who", value: \.actor) { r in
                        HStack(spacing: 6) {
                            if let id = r.actorId {
                                let p = account.users[id]
                                Avatar(name: r.actor, color: p?.color, image: p?.avatar, size: 18)
                            } else {
                                Icon(WorkspaceAudit.areaIcons[r.area] ?? "info", size: 12).foregroundStyle(Palette.secondary)
                                    .frame(width: 18, height: 18)
                                    .background(Palette.raised, in: Circle())
                            }
                            Text(r.actor).lineLimit(1)
                        }
                    }
                    .width(min: 100, ideal: 140, max: 200)
                    TableColumn("What Happened", value: \.sentence) { r in
                        Text(r.sentence).lineLimit(2).help(r.sentence)
                    }
                    .width(min: 220, ideal: 360)
                    TableColumn("Area", value: \.areaLabel) { Text($0.areaLabel).foregroundStyle(Palette.secondary).lineLimit(1) }
                        .width(min: 90, ideal: 150)
                    TableColumn("Via", value: \.sourceLabel) { Text($0.sourceLabel).foregroundStyle(Palette.secondary).lineLimit(1) }
                        .width(min: 70, ideal: 110)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .contextMenu(forSelectionType: AuditEntry.ID.self) { ids in
                    let picked = rows.filter { ids.contains($0.id) }
                    if !picked.isEmpty {
                        Button { copy(picked) } label: { Label(picked.count == 1 ? "Copy Entry" : "Copy \(picked.count) Entries", lucide: "copy") }
                    }
                }
                .onCopyCommand { copyProviders() }
                .accessibilityIdentifier("audit.table")
                if !done {
                    Divider()
                    HStack {
                        Spacer()
                        Button("Show Older Entries") { Task { await loadMore() } }
                            .disabled(loadingMore)
                        if loadingMore { ProgressView().controlSize(.small) }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private static func when(_ ms: Double) -> String {
        let d = Date(ms: ms)
        let sameYear = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year)
        return sameYear ? d.formatted(.dateTime.month(.abbreviated).day().hour().minute())
            : d.formatted(.dateTime.month(.abbreviated).day().year().hour().minute())
    }

    private static func line(_ r: AuditEntry) -> String {
        "\(when(r.at)) · \(r.actor) \(r.sentence) · \(r.areaLabel)" + (r.via.map { " · via \($0)" } ?? "")
    }

    private func copy(_ picked: [AuditEntry]) {
        Clipboard.copy(picked.sorted { $0.at > $1.at }.map(Self.line).joined(separator: "\n"))
    }

    private func copyProviders() -> [NSItemProvider] {
        let picked = (rows ?? []).filter { selection.contains($0.id) }.sorted { $0.at > $1.at }
        guard !picked.isEmpty else { return [] }
        return [NSItemProvider(object: picked.map(Self.line).joined(separator: "\n") as NSString)]
    }

    // MARK: data

    private var filterArgs: [String: JSONValue] {
        var a: [String: JSONValue] = ["wsId": .string(account.wsId ?? "")]
        if area != "all" { a["area"] = .string(area) }
        if actor != "anyone" { a["actorId"] = .string(actor) }
        return a
    }

    /// The demo's entries, filtered the way the server filters.
    private func demoRows() -> [AuditEntry] {
        #if DEBUG
        return WorkspaceFixtures.audit.compactMap(AuditEntry.init).filter {
            (area == "all" || $0.area == area) && (actor == "anyone" || $0.actorId == actor)
        }
        #else
        return []
        #endif
    }

    private func load() async {
        guard allowed else { return }
        if SettingsDemo.isOn { rows = demoRows(); done = true; return }
        guard let client = AppState.shared.session.convex() else { return }
        var args = filterArgs
        args["paginationOpts"] = ["numItems": 50, "cursor": .null]
        do {
            let r = try await client.query("audit:list", args)
            rows = r["page"].array.compactMap(AuditEntry.init)
            cursor = r["continueCursor"]
            done = r["isDone"].bool ?? true
        } catch {
            if rows == nil { rows = [] }
            self.error = errorText(error)
        }
    }

    private func loadMore() async {
        guard !done, !loadingMore, let client = AppState.shared.session.convex() else { return }
        loadingMore = true
        defer { loadingMore = false }
        var args = filterArgs
        args["paginationOpts"] = ["numItems": 50, "cursor": cursor]
        do {
            let r = try await client.query("audit:list", args)
            let more = r["page"].array.compactMap(AuditEntry.init)
            let seen = Set((rows ?? []).map(\.id))
            rows = (rows ?? []) + more.filter { !seen.contains($0.id) }
            cursor = r["continueCursor"]
            done = r["isDone"].bool ?? true
        } catch {
            self.error = errorText(error)
        }
    }

    private func exportCSV() {
        exporting = true
        Task {
            defer { exporting = false }
            do {
                let all: [AuditEntry]
                if SettingsDemo.isOn {
                    all = demoRows()
                } else {
                    guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                    all = try await client.query("audit:exportRows", filterArgs).array.compactMap(AuditEntry.init)
                }
                let name = WorkspaceAudit.fileName(workspace: account.workspace?.name ?? "", today: AppState.shared.today)
                if SettingsFiles.save(Data(WorkspaceAudit.csv(all).utf8), name: name) != nil {
                    SettingsDemo.toast(String(localized: "Exported \(all.count) entries"))
                }
            } catch {
                self.error = errorText(error)
            }
        }
    }
}
