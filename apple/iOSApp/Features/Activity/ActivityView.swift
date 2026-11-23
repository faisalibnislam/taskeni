import SwiftUI
import TaskeniKit

/// Activity: every update on the boards you can open, newest first, by day, for this month, this
/// year or a custom range. Filter by scope (all, my tasks, following), person, board and kind, or
/// search; one person's changes to one task within an hour fold together. Keni AI can recap what's
/// in view. Tapping an update opens its task at that update.
struct ActivityView: View {
    @State private var store = ActivityStore.shared
    @AppStorage("actRange") private var range = "month"
    @AppStorage("actScope") private var scope = "all"
    @State private var person = "all"
    @State private var board = "all"
    @State private var kinds: Set<String> = []
    @State private var query = ""
    @State private var limit = 60
    @State private var customFrom = Calendar.current.date(byAdding: .day, value: -29, to: .now) ?? .now
    @State private var customTo = Date.now

    static let kindsList: [(id: String, label: LocalizedStringResource, icon: String)] = [
        ("done", "Finished", "circle-check"), ("moved", "Moved", "arrow-right"), ("comment", "Comments", "message-square"),
        ("assigned", "Assigned", "user"), ("due", "Due Dates", "calendar"), ("created", "Created", "plus"), ("other", "Other", "pencil"),
    ]

    private var me: String? { AccountStore.shared.me?.id ?? AppState.shared.home?.me.id }

    /// [from, to) in ms for the range picked (Custom includes both days).
    private var span: (from: Double, to: Double) {
        let cal = Calendar.current
        let now = Date()
        let end = cal.startOfDay(for: now).addingTimeInterval(86400)
        switch range {
        case "year": return ((cal.date(from: cal.dateComponents([.year], from: now)) ?? now).timeIntervalSince1970 * 1000, end.timeIntervalSince1970 * 1000)
        case "custom":
            let (lo, hi) = customFrom <= customTo ? (customFrom, customTo) : (customTo, customFrom)
            return (cal.startOfDay(for: lo).timeIntervalSince1970 * 1000, (cal.startOfDay(for: hi).timeIntervalSince1970 + 86400) * 1000)
        default: return ((cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now).timeIntervalSince1970 * 1000, end.timeIntervalSince1970 * 1000)
        }
    }

    private var boardNames: [String: String] {
        Dictionary((AppState.shared.home?.boards.map { ($0.id, $0.name) } ?? []) + AppState.shared.boards.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    }

    private var filtered: Bool { person != "all" || board != "all" || scope != "all" || !kinds.isEmpty || !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let names = boardNames
        let s = span
        let end = min(s.to, Date().timeIntervalSince1970 * 1000 + 10 * 60e3)
        let base = store.entries.filter { e in
            guard e.at >= s.from, e.at < end else { return false }
            if board != "all", e.task.boardId != board { return false }
            if person != "all", e.userId != person { return false }
            if scope == "mine", let me, !e.task.assigneeIds.contains(me) { return false }
            if scope == "following", let me, !e.task.followers.contains(me) { return false }
            return TeamFormat.matches(query, [e.task.title, e.task.key, names[e.task.boardId] ?? "", ActivityStore.name(e.userId), e.changeText].joined(separator: " "))
        }
        let counts = Dictionary(grouping: base, by: \.kind).mapValues(\.count)
        let list = kinds.isEmpty ? base : base.filter { kinds.contains($0.kind) }
        let days = ActivityStore.days(list)
        List {
            Section {
                controls(list: list, counts: counts)
            } header: {
                Text(summaryText(list.count)).textCase(nil)
            }
            if let r = store.recap {
                Section { ActivityRecapCard(recap: r, count: list.count) }
            }
            if store.loading && store.entries.isEmpty {
                Section {
                    ForEach(0..<6, id: \.self) { _ in
                        ActivityRowContent(entry: nil).redacted(reason: .placeholder)
                    }
                }
                .cellBackground()
            } else if list.isEmpty {
                Section {
                    EmptyState(filtered ? String(localized: "No Updates Match") : String(localized: "No Activity Here"), icon: "inbox",
                               message: filtered ? String(localized: "Try fewer filters or another search.") : String(localized: "Comments, moves, and edits show up here as your team works.")) {
                        if filtered { Button("Clear Filters") { clear() }.buttonStyle(.bordered) }
                    }
                }
                .listRowBackground(Color.clear)
            }
            ForEach(shown(days)) { d in
                Section {
                    ForEach(d.rows) { row in ActivityRow(row: row, boardNames: names) }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(dayTitle(d.iso)).font(.headline).foregroundStyle(Palette.ink)
                        Text(daySummary(d)).font(.footnote).foregroundStyle(Palette.secondary)
                    }
                    .textCase(nil)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                .cellBackground()
            }
            if days.reduce(0, { $0 + $1.rows.count }) > limit {
                Section {
                    Button("Show More") { limit += 60 }.frame(maxWidth: .infinity)
                }
                .cellBackground()
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .navigationTitle("Activity")
        .searchable(text: $query, prompt: Text("Search updates"))
        .toolbar { filterMenu(counts: counts) }
        .refreshable { await load(force: true) }
        .task(id: "\(s.from)|\(s.to)") { await load(force: false) }
        .task { await loadStatus() }
        .onChange(of: query) { limit = 60 }
        .workspaceRootToolbar(.activity)
    }

    // MARK: controls

    @ViewBuilder private func controls(list: [ActivityStore.Entry], counts: [String: Int]) -> some View {
        Picker("Range", selection: $range) {
            Text("This Month").tag("month")
            Text("This Year").tag("year")
            Text("Custom").tag("custom")
        }
        .pickerStyle(.segmented)
        .listRowSeparator(.hidden)
        .accessibilityIdentifier("activity.range")
        if range == "custom" {
            DatePicker("From", selection: $customFrom, in: ...Date.now, displayedComponents: .date)
            DatePicker("To", selection: $customTo, in: ...Date.now, displayedComponents: .date)
        }
        Picker("Show", selection: $scope) {
            Text("All").tag("all")
            Text("My Tasks").tag("mine")
            Text("Following").tag("following")
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("activity.scope")
        if store.truncated {
            Label("Showing the newest \(store.entries.count) updates in this range.", lucide: "info").font(.footnote).foregroundStyle(Palette.secondary)
        }
        if store.keniOn {
            Button {
                Task { await summarise(list) }
            } label: {
                HStack(spacing: 8) {
                    if store.recapBusy { ProgressView().controlSize(.small) } else { KeniMark(size: 20) }
                    Text(store.recapBusy ? "Summarising…" : "Summarise with Keni AI").foregroundStyle(Palette.ink)
                }
            }
            .disabled(list.isEmpty || store.recapBusy)
            .accessibilityIdentifier("activity.summarise")
        }
    }

    private func filterMenu(counts: [String: Int]) -> some ToolbarContent {
        let active = (person != "all" ? 1 : 0) + (board != "all" ? 1 : 0) + kinds.count
        return ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker(selection: $person) {
                    Text("Everyone").tag("all")
                    ForEach(AccountStore.shared.members) { Text($0.name).tag($0.id) }
                } label: { Label("Person", lucide: "user") }
                .pickerStyle(.menu)
                Picker(selection: $board) {
                    Text("All Boards").tag("all")
                    ForEach(AppState.shared.boards) { Text($0.name).tag($0.id) }
                } label: { Label("Board", lucide: "columns-3") }
                .pickerStyle(.menu)
                Section("Kinds") {
                    ForEach(Self.kindsList, id: \.id) { k in
                        Toggle(isOn: Binding(get: { kinds.contains(k.id) }, set: { on in if on { kinds.insert(k.id) } else { kinds.remove(k.id) } })) {
                            Label { Text(verbatim: "\(String(localized: k.label)) (\(counts[k.id] ?? 0))") } icon: { Image(lucide: k.icon) }
                        }.toggleStyle(TaskeniSwitchStyle())
                    }
                }
                if filtered {
                    Button(role: .destructive) { clear() } label: { Label("Clear Filters", lucide: "x") }
                }
            } label: {
                Label(active > 0 ? String(localized: "Filters, \(active) on") : String(localized: "Filters"), lucide: "funnel")
            }
            .badge(active)
            .menuActionDismissBehavior(.disabled)
            .accessibilityIdentifier("activity.filters")
        }
    }

    private func clear() {
        person = "all"; board = "all"; scope = "all"; kinds = []; query = ""; limit = 60
    }

    // MARK: text

    private func summaryText(_ n: Int) -> String {
        if store.loading && store.entries.isEmpty { return String(localized: "Loading updates…") }
        let when: String = switch range {
        case "year": String(localized: "this year")
        case "custom": String(localized: "from \(customFrom.formatted(.dateTime.month(.abbreviated).day())) to \(customTo.formatted(.dateTime.month(.abbreviated).day()))")
        default: String(localized: "this month")
        }
        return n == 1 ? String(localized: "1 update \(when)") : String(localized: "\(n) updates \(when)")
    }

    private func dayTitle(_ iso: String) -> String {
        let today = DueText.local(.now)
        if iso == today { return String(localized: "Today") }
        if iso == DueText.add(-1, to: today) { return String(localized: "Yesterday") }
        guard let d = DueText.date(iso) else { return iso }
        return d.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.wide).month(.wide).day())
    }

    private func daySummary(_ d: ActivityStore.Day) -> String {
        let parts: [(String, (Int) -> String)] = [
            ("done", { String(localized: "\($0) finished") }), ("moved", { String(localized: "\($0) moved") }),
            ("comment", { $0 == 1 ? String(localized: "1 comment") : String(localized: "\($0) comments") }), ("created", { String(localized: "\($0) new") }),
            ("assigned", { String(localized: "\($0) reassigned") }), ("due", { $0 == 1 ? String(localized: "1 due date") : String(localized: "\($0) due dates") }),
        ]
        let text = parts.compactMap { k, f in d.counts[k].map(f) }.joined(separator: " · ")
        let total = d.counts.values.reduce(0, +)
        return text.isEmpty ? (total == 1 ? String(localized: "1 update") : String(localized: "\(total) updates")) : text
    }

    private var scopeText: String {
        [person == "all" ? "Everyone" : ActivityStore.name(person), board == "all" ? "All boards" : (boardNames[board] ?? ""),
         ["all": "all tasks", "mine": "only my tasks", "following": "only tasks I follow"][scope] ?? "",
         kinds.isEmpty ? "" : "kinds: " + kinds.sorted().joined(separator: ", "),
         query.isEmpty ? "" : "search: " + query.trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func shown(_ days: [ActivityStore.Day]) -> [ActivityStore.Day] {
        var left = limit
        var out: [ActivityStore.Day] = []
        for var d in days {
            if left <= 0 { break }
            let n = d.rows.count
            d.rows = Array(d.rows.prefix(left))
            out.append(d)
            left -= n
        }
        return out
    }

    // MARK: loading

    private func load(force: Bool) async {
        #if DEBUG
        if AppState.shared.isDemo { ActivityDemo.prepare(store); return }
        #endif
        let s = span
        await store.load(from: s.from, to: s.to, force: force)
    }

    private func loadStatus() async {
        #if DEBUG
        if AppState.shared.isDemo { return }
        #endif
        await store.loadStatus()
    }

    private func summarise(_ list: [ActivityStore.Entry]) async {
        #if DEBUG
        if AppState.shared.isDemo { await ActivityDemo.summarise(store, scope: scopeText); return }
        #endif
        await store.summarise(list, scope: scopeText)
    }
}

// MARK: - Rows

/// An update (or a burst of them) as a list row. Tapping opens the task at that update.
private struct ActivityRow: View {
    let row: ActivityStore.Row
    let boardNames: [String: String]

    var body: some View {
        if row.items.count > 1, let first = row.items.first {
            DisclosureGroup {
                ForEach(row.items) { e in
                    Button { ActivityRow.open(e) } label: {
                        HStack(alignment: .firstTextBaseline) {
                            ActivityChangeText(entry: e).font(.subheadline)
                            Spacer()
                            Text(e.date.formatted(date: .omitted, time: .shortened)).font(.footnote).foregroundStyle(Palette.secondary)
                        }
                        .frame(minHeight: 36)
                    }
                    .buttonStyle(.plain)
                }
            } label: {
                Button { ActivityRow.open(first) } label: {
                    ActivityRowContent(entry: first, boardName: boardNames[first.task.boardId], burst: row.items.count)
                }
                .buttonStyle(.plain)
            }
            .tint(Palette.secondary)
            .accessibilityValue(String(localized: "Made \(row.items.count) changes"))
        } else if let e = row.items.first {
            Button { ActivityRow.open(e) } label: {
                ActivityRowContent(entry: e, boardName: boardNames[e.task.boardId])
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .trailing) {
                if e.kind == "comment" {
                    Button { AppState.shared.router.openTask(e.task.key, focus: "c-" + e.id) } label: { Label("Reply", lucide: "message-square") }
                        .tint(Palette.swipeInfo)
                }
            }
            .accessibilityAction(named: e.kind == "comment" ? "Reply" : "Open the task") { ActivityRow.open(e) }
        }
    }

    @MainActor static func open(_ e: ActivityStore.Entry) {
        let focus = e.kind == "comment" ? "c-" + e.id : e.kind == "due" ? "tf-due" : e.kind == "assigned" ? "tf-assignees" : "a-" + e.id
        AppState.shared.router.openTask(e.task.key, focus: focus)
    }
}

/// Person, task and what changed.
private struct ActivityRowContent: View {
    let entry: ActivityStore.Entry?
    var boardName: String? = nil
    var burst = 1

    var body: some View {
        let name = entry.map { ActivityStore.name($0.userId) } ?? "Someone on the team"
        HStack(alignment: .top, spacing: 12) {
            Avatar(name: name, color: entry.flatMap { AccountStore.shared.users[$0.userId]?.color }, size: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry?.task.title ?? "A task on a board").font(.taskNameSmall).foregroundStyle(Palette.ink)
                Text("\(entry?.task.key ?? "TSK-1") · \(boardName ?? "Board")").font(.footnote).foregroundStyle(Palette.secondary)
                Group {
                    if burst > 1 {
                        Text("\(TeamFormat.first(name)) made \(burst) changes")
                    } else if let entry {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(TeamFormat.first(name)).fontWeight(.semibold)
                            ActivityChangeText(entry: entry)
                        }
                    } else {
                        Text("moved this to In progress")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Palette.ink)
                if let entry, entry.kind == "comment", let body = entry.body {
                    Text(body).font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            Text(entry.map { $0.date.formatted(date: .omitted, time: .shortened) } ?? "9:41 AM")
                .font(.footnote).foregroundStyle(Palette.secondary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the task")
    }
}

/// What changed, in words: "moved To do → In progress", "finished", "set the due date to Nov 8".
private struct ActivityChangeText: View {
    let entry: ActivityStore.Entry
    var body: some View {
        switch entry.kind {
        case "moved":
            Text("\(entry.label?.lowercased() ?? String(localized: "moved")) \(entry.from.map { "\($0) → " } ?? "")\(entry.to ?? "")")
        case "done":
            Text("finished").foregroundStyle(Palette.success).fontWeight(.medium)
        case "comment":
            Text("commented")
        case "due":
            Text(entry.label.map { $0.prefix(1).lowercased() + $0.dropFirst() } ?? String(localized: "set the due date to \(entry.due ?? "")"))
        default:
            Text(entry.label.map { $0.prefix(1).lowercased() + $0.dropFirst() } ?? "")
        }
    }
}

/// Keni AI's recap of the updates in view.
private struct ActivityRecapCard: View {
    let recap: ActivityStore.Recap
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader("Keni's Recap", icon: "keni-ai") {
                Button { Motion.perform { ActivityStore.shared.recap = nil } } label: {
                    Image(lucide: "x", size: 16).frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Close the recap")
            }
            if recap.points.isEmpty { Text("Nothing stands out in these updates.").foregroundStyle(Palette.secondary) }
            ForEach(Array(recap.points.enumerated()), id: \.offset) { _, p in
                VStack(alignment: .leading, spacing: 4) {
                    Text("• \(p.text)").font(.subheadline).foregroundStyle(Palette.ink)
                    let keys = p.refs.prefix(4).compactMap { ActivityStore.shared.task($0) }
                    if !keys.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(keys, id: \.id) { t in
                                Button(t.key) { AppState.shared.router.openTask(t.key) }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .accessibilityLabel(String(localized: "Open \(t.key), \(t.title)"))
                            }
                        }
                        .padding(.leading, 12)
                    }
                }
            }
            TeamCaption("Written by Keni AI from the \(min(200, count)) most recent updates in view (\(recap.scope)). Check before acting on it.")
        }
        .padding(.vertical, 6)
    }
}
