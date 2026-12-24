import SwiftUI
import TaskeniKit

/// Settings › Audit log (owners and admins, Business): who changed what, newest first.
struct AuditPage: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var log = AuditLog()
    @State private var area = "all"
    @State private var person = "anyone"
    @State private var exporting = false
    @State private var file: SharedFile?

    private static let about = "Who changed people, roles, boards, sharing, integrations, API tokens, and the plan in this workspace. Entries are kept for a year and can’t be edited or removed."

    var body: some View {
        let s = engine.state
        let plan = s.workspace?.str("plan") ?? "free"
        if !Engine.canManageWorkspace(s) {
            SettingsSection("Audit log", description: Self.about) { TKNote("Only the workspace owner and admins can see the audit log.") }
        } else if plan != "business" {
            SettingsSection("Audit log", description: Self.about) {
                TKEmptyState(icon: "eye", title: "The audit log is part of Business",
                             description: "This workspace is on \(Engine.planNames[plan] ?? "Free"). Taskeni already records these changes, so the last year of history is there on Business.", big: true)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
        } else {
            SettingsSection("Audit log", description: Self.about) {
                FlowRow(spacing: 12) {
                    SettingsSelect(label: "Area", options: [("all", "Everything")] + AuditWords.areas, value: area) { area = $0 }.frame(width: 230)
                    SettingsSelect(label: "Person", options: [("anyone", "Anyone")] + people(s), value: person) { person = $0 }.frame(width: 200)
                }
                .padding(.bottom, 8)
                entries
            } actions: {
                TKButton("Export CSV", icon: "download", size: .sm, loading: exporting, action: export).disabled(log.rows.isEmpty)
            }
            .task(id: args) { await log.load(engine, args) }
            .sharesFile($file)
        }
    }

    private func people(_ s: AppState) -> [(value: String, label: String)] {
        (s.workspace?.strings("memberIds") ?? []).compactMap { s.users[$0] }.filter { !$0.bool("deleted") }
            .map { ($0.id, $0.string("name")) }.sorted { $0.1.localizedCompare($1.1) == .orderedAscending }
    }

    private var args: [String: JSONValue] {
        var a: [String: JSONValue] = ["wsId": .string(engine.state.currentWorkspaceId ?? "")]
        if area != "all" { a["area"] = .string(area) }
        if person != "anyone" { a["actorId"] = .string(person) }
        return a
    }

    @ViewBuilder private var entries: some View {
        let filtered = area != "all" || person != "anyone"
        if let why = log.failed, log.rows.isEmpty {
            SettingsLoadError(title: "The audit log", reason: why) { Task { await log.load(engine, args) } }
        } else if log.rows.isEmpty && !log.done {
            SettingsLoading()
        } else if log.rows.isEmpty {
            TKEmptyState(icon: "eye", title: filtered ? "No entries match these filters" : "Nothing recorded yet",
                         description: filtered ? "Try another area or person." : "Changes to people, boards, integrations, and the plan show up here.")
        } else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(log.rows.enumerated()), id: \.element.id) { i, r in row(r).overlay(alignment: .top) { if i > 0 { SettingsLine() } } }
                if let why = log.failed { SettingsLoadError(title: "Older entries", reason: why) { Task { await log.more(engine, args) } }.padding(.top, 12) }
                else if !log.done {
                    TKButton("Show older entries", size: .sm, loading: log.loading) { Task { await log.more(engine, args) } }
                        .frame(maxWidth: .infinity).padding(.top, 12)
                }
            }
        }
    }

    private func row(_ r: Doc) -> some View {
        let via = r.str("source").flatMap { $0 == "app" ? nil : AuditWords.sources[$0] ?? $0 }
        let at = Date(timeIntervalSince1970: (r.num("at") ?? 0) / 1000)
        let f: Date.FormatStyle = .dateTime.month(.abbreviated).day().hour().minute()
        let when = at.formatted(Calendar.current.isDate(at, equalTo: Date(), toGranularity: .year) ? f : f.year())
        return HStack(alignment: .top, spacing: 12) {
            if let id = r.str("actorId") {
                let u = engine.state.users[id]
                TKAvatar(name: AuditWords.actor(r), src: u?.str("avatar"), color: u?.str("color") ?? "gray", size: .sm)
            } else {
                TKIcon(AuditWords.icons[r.string("area")] ?? "info", size: 13).foregroundStyle(TK.textSecondary).frame(width: 24, height: 24).background(TK.surfaceSubtle, in: .circle)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Text(AuditWords.actor(r)).font(TKType.bodySm.with(weight: .medium).font)) \(AuditWords.sentence(r))").tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                SettingsMeta("\(when) · \(AuditWords.area(r))" + (via.map { " · via " + $0 } ?? ""))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func export() {
        exporting = true
        Task {
            await toasts.run(fail: "Couldn’t export the audit log") {
                let rows = try await engine.settingsCall(.query, "audit:exportRows", args).array.map(\.object)
                let day = Date().ISO8601Format().prefix(10)
                let name = "audit-log-\(engine.state.workspace?.string("name") ?? "workspace")-\(day)".replacing(/[^\w.-]+/, with: "-") + ".csv"
                file = try SharedFile.write(name, Data(AuditWords.csv(rows).utf8))
                return .null
            }
            exporting = false
        }
    }
}

/// The log, 50 entries at a time (`audit:list`).
@MainActor
@Observable
final class AuditLog {
    private(set) var rows: [Doc] = []
    private(set) var loading = false
    private(set) var done = false
    private(set) var failed: String?
    @ObservationIgnored private var cursor: JSONValue = .null
    @ObservationIgnored private var turn = 0

    func load(_ engine: Engine, _ args: [String: JSONValue]) async {
        rows = []
        cursor = .null
        done = false
        await page(engine, args)
    }

    func more(_ engine: Engine, _ args: [String: JSONValue]) async {
        guard !loading, !done else { return }
        await page(engine, args)
    }

    private func page(_ engine: Engine, _ args: [String: JSONValue]) async {
        turn += 1
        let mine = turn
        loading = true
        failed = nil
        var a = args
        a["paginationOpts"] = ["numItems": 50, "cursor": cursor]
        do {
            let r = try await engine.settingsCall(.query, "audit:list", a)
            // Another filter was picked meanwhile.
            guard mine == turn else { return }
            let known = Set(rows.map(\.id))
            rows += r["page"].array.map(\.object).filter { !known.contains($0.id) }
            cursor = r["continueCursor"]
            done = r["isDone"].bool ?? true
        } catch {
            guard mine == turn else { return }
            if !Task.isCancelled { failed = Engine.errorText(error) }
        }
        loading = false
    }
}
