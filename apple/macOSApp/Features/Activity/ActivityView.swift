import SwiftUI
import TaskeniKit

/// Activity: every update on the boards you can open, newest first, by day, for this month, this
/// year or a custom range. Range, scope and filters are in the toolbar; search and kinds sit above
/// the list. One person's changes to one task within an hour fold together. Keni AI can recap
/// what's in view. Selecting an update shows its task in the panel at that update; double-click
/// opens the task.
struct ActivityView: View {
    @State private var store = ActivityStore.shared
    @AppStorage("actRange") private var range = "month"
    @AppStorage("actScope") private var scope = "all"
    @State private var person = "all"
    @State private var board = "all"
    @State private var kinds: Set<String> = []
    @State private var query = ""
    /// `query` once typing pauses: what the feed is filtered by.
    @State private var words = ""
    @State private var derived = ActivityDerived()
    @State private var limit = 60
    @State private var customFrom = Calendar.current.date(byAdding: .day, value: -29, to: .now) ?? .now
    @State private var customTo = Date.now
    @State private var selection: String?
    @Environment(Router.self) private var router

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
        // To the minute, so the cache key holds still between keystrokes and selections.
        let end = min(s.to, (Date().timeIntervalSince1970 / 60).rounded(.down) * 60e3 + 10 * 60e3)
        let feed = derived.feed(ActivityDerived.Key(entries: store.entries, from: s.from, to: end, board: board, person: person,
                                                    scope: scope, me: me, kinds: kinds, words: words, names: names))
        let counts = feed.counts
        let list = feed.list
        let days = feed.days
        let shownDays = shown(days)
        let byId = feed.byId
        List(selection: $selection) {
            if let r = store.recap {
                Section { ActivityRecapCard(recap: r, count: list.count) }
            }
            if store.loading && store.entries.isEmpty {
                Section {
                    ForEach(0..<6, id: \.self) { _ in
                        ActivityRowContent(entry: nil).redacted(reason: .placeholder)
                    }
                }
            }
            ForEach(shownDays) { d in
                Section {
                    ForEach(d.rows) { row in
                        ActivityRow(row: row, boardNames: names)
                    }
                } header: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(dayTitle(d.iso)).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text(daySummary(d)).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                }
            }
            if days.reduce(0, { $0 + $1.rows.count }) > limit {
                Button("Show More") { limit += 60 }
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity)
                    .selectionDisabled()
            }
        }
        .listStyle(.inset)
        .accessibilityIdentifier("activity.list")
        .scrollContentBackground(.hidden)
        .background(Palette.surface)
        .overlay {
            if !(store.loading && store.entries.isEmpty) && list.isEmpty {
                EmptyState(filtered ? String(localized: "No Updates Match") : String(localized: "No Activity Here"), icon: "inbox",
                           message: filtered ? String(localized: "Try fewer filters or another search.") : String(localized: "Comments, moves, and edits show up here as your team works.")) {
                    if filtered { Button("Clear Filters") { clear() } }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header(list: list, counts: counts)
        }
        .onChange(of: selection) { _, id in
            if let id, let e = byId[id] { router.openTask(e.task.key, focus: ActivityRow.focus(e)) }
        }
        .navigationTitle("Activity")
        .navigationSubtitle(summaryText(list.count))
        .toolbar { toolbar(list: list, counts: counts) }
        .task(id: "\(s.from)|\(s.to)") { await load(force: false) }
        .task { await loadStatus() }
        .onChange(of: query) { limit = 60 }
        // The search filters 150 ms after the last keystroke, not on every one.
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces)
            if q.isEmpty { words = q; return }
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { words = q }
        }
        .workspaceActions(WorkspaceActions(
            refresh: { Task { await load(force: true) } },
            summarise: store.keniOn && !list.isEmpty && !store.recapBusy ? { Task { await summarise(list) } } : nil,
            period: WorkspaceFilter([(id: "month", title: String(localized: "This Month")), (id: "year", title: String(localized: "This Year")),
                                     (id: "custom", title: String(localized: "Custom"))], selection: $range),
            show: WorkspaceFilter([(id: "all", title: String(localized: "All Tasks")), (id: "mine", title: String(localized: "My Tasks")),
                                   (id: "following", title: String(localized: "Tasks I Follow"))], selection: $scope),
            person: WorkspaceFilter([(id: "all", title: String(localized: "Everyone"))] + AccountStore.shared.members.map { (id: $0.id, title: $0.name) },
                                    selection: $person),
            board: WorkspaceFilter([(id: "all", title: String(localized: "All Boards"))] + AppState.shared.boards.map { (id: $0.id, title: $0.name) },
                                   selection: $board),
            clearFilters: filtered ? { clear() } : nil))
    }

    // MARK: header and toolbar

    private func header(list: [ActivityStore.Entry], counts: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField("Search updates", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                    .accessibilityIdentifier("activity.search")
                if range == "custom" {
                    DatePicker("From", selection: $customFrom, in: ...Date.now, displayedComponents: .date)
                        .fixedSize()
                    DatePicker("To", selection: $customTo, in: ...Date.now, displayedComponents: .date)
                        .fixedSize()
                }
                Spacer()
                if store.truncated {
                    Label(String(localized: "Showing the newest \(store.entries.count) updates in this range."), lucide: "info")
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Self.kindsList, id: \.id) { k in
                        let n = counts[k.id] ?? 0
                        if n > 0 || kinds.contains(k.id) {
                            ActivityKindChip(icon: k.icon, title: String(localized: k.label), count: n, on: kinds.contains(k.id)) {
                                if kinds.contains(k.id) { kinds.remove(k.id) } else { kinds.insert(k.id) }
                            }
                            .accessibilityIdentifier("activity.kind.\(k.id)")
                        }
                    }
                    if filtered {
                        Button("Clear Filters") { clear() }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Palette.background)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ToolbarContentBuilder
    private func toolbar(list: [ActivityStore.Entry], counts: [String: Int]) -> some ToolbarContent {
        let active = (person != "all" ? 1 : 0) + (board != "all" ? 1 : 0) + (scope != "all" ? 1 : 0)
        ToolbarItemGroup(placement: .automatic) {
            Picker("Range", selection: $range) {
                Text("This Month").tag("month")
                Text("This Year").tag("year")
                Text("Custom").tag("custom")
            }
            .pickerStyle(.menu)
            .fixedSize()
            .help("Range")
            .accessibilityIdentifier("activity.range")
            Menu {
                Picker(selection: $scope) {
                    Text("All Tasks").tag("all")
                    Text("My Tasks").tag("mine")
                    Text("Tasks I Follow").tag("following")
                } label: { Label("Show", lucide: "list-filter") }
                Picker(selection: $person) {
                    Text("Everyone").tag("all")
                    Divider()
                    ForEach(AccountStore.shared.members) { Text($0.name).tag($0.id) }
                } label: { Label("Person", lucide: "user") }
                Picker(selection: $board) {
                    Text("All Boards").tag("all")
                    Divider()
                    ForEach(AppState.shared.boards) { Text($0.name).tag($0.id) }
                } label: { Label("Board", lucide: "columns-3") }
                if filtered {
                    Divider()
                    Button("Clear Filters") { clear() }
                }
            } label: {
                Label(active > 0 ? String(localized: "Filters, \(active) On") : String(localized: "Filters"), lucide: "funnel")
                    .labelStyle(.titleAndIcon)
            }
            .help("Filter by whose tasks, person and board")
            .accessibilityIdentifier("activity.filters")
            if store.keniOn {
                Button {
                    Task { await summarise(list) }
                } label: {
                    Label {
                        Text(store.recapBusy ? "Summarising…" : "Summarise")
                    } icon: {
                        if store.recapBusy { ProgressView().controlSize(.small) } else { Image(lucide: "keni-ai") }
                    }
                    .labelStyle(.titleAndIcon)
                }
                .disabled(list.isEmpty || store.recapBusy)
                .help("Keni AI recaps the updates in view")
                .accessibilityIdentifier("activity.summarise")
            }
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

// MARK: - The filtered feed

/// The feed filtered, counted by kind, grouped into days and indexed, for the last inputs. Body
/// runs on every selection and keystroke; this recomputes only when the entries or a filter
/// change. Comparing the entries is cheap while the store hasn't reloaded (the arrays share
/// their storage).
@MainActor
final class ActivityDerived {
    struct Key: Equatable {
        var entries: [ActivityStore.Entry]
        var from: Double
        var to: Double
        var board: String
        var person: String
        var scope: String
        var me: String?
        var kinds: Set<String>
        var words: String
        var names: [String: String]
    }

    struct Feed {
        var list: [ActivityStore.Entry] = []
        var counts: [String: Int] = [:]
        var days: [ActivityStore.Day] = []
        var byId: [String: ActivityStore.Entry] = [:]
    }

    private var key: Key?
    private var value = Feed()

    func feed(_ k: Key) -> Feed {
        if k != key {
            key = k
            value = Self.compute(k)
        }
        return value
    }

    static func compute(_ k: Key) -> Feed {
        let base = k.entries.filter { e in
            guard e.at >= k.from, e.at < k.to else { return false }
            if k.board != "all", e.task.boardId != k.board { return false }
            if k.person != "all", e.userId != k.person { return false }
            if k.scope == "mine", let me = k.me, !e.task.assigneeIds.contains(me) { return false }
            if k.scope == "following", let me = k.me, !e.task.followers.contains(me) { return false }
            guard !k.words.isEmpty else { return true }
            return TeamFormat.matches(k.words, [e.task.title, e.task.key, k.names[e.task.boardId] ?? "", ActivityStore.name(e.userId), e.changeText].joined(separator: " "))
        }
        let list = k.kinds.isEmpty ? base : base.filter { k.kinds.contains($0.kind) }
        return Feed(list: list,
                    counts: Dictionary(grouping: base, by: \.kind).mapValues(\.count),
                    days: ActivityStore.days(list),
                    byId: Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }))
    }
}

// MARK: - Rows

/// An update (or a burst of them) as a list row. Selecting it shows the task at that update.
private struct ActivityRow: View {
    let row: ActivityStore.Row
    let boardNames: [String: String]
    @Environment(Router.self) private var router

    var body: some View {
        if row.items.count > 1, let first = row.items.first {
            DisclosureGroup {
                ForEach(row.items) { e in
                    HStack(alignment: .firstTextBaseline) {
                        ActivityChangeText(entry: e).font(.callout)
                        Spacer()
                        Text(e.date.formatted(date: .omitted, time: .shortened)).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    .padding(.vertical, 2)
                    .tag(e.id)
                    .modifier(ActivityOpen(entry: e))
                }
            } label: {
                ActivityRowContent(entry: first, boardName: boardNames[first.task.boardId], burst: row.items.count)
                    .tag(first.id)
                    .modifier(ActivityOpen(entry: first))
            }
        } else if let e = row.items.first {
            ActivityRowContent(entry: e, boardName: boardNames[e.task.boardId])
                .tag(e.id)
                .modifier(ActivityOpen(entry: e))
        }
    }

    /// Where the task opens: the comment, the due date, the assignees, or the history row.
    static func focus(_ e: ActivityStore.Entry) -> String {
        e.kind == "comment" ? "c-" + e.id : e.kind == "due" ? "tf-due" : e.kind == "assigned" ? "tf-assignees" : "a-" + e.id
    }
}

/// Double-click opens the task as a page; the context menu replies, opens or copies.
private struct ActivityOpen: ViewModifier {
    let entry: ActivityStore.Entry
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(entry.task.key, focus: ActivityRow.focus(entry)) })
            .contextMenu {
                if entry.kind == "comment" {
                    Button { router.openTask(entry.task.key, focus: "c-" + entry.id) } label: { Label("Reply", lucide: "message-square") }
                }
                Button("Show in Task Panel") { router.openTask(entry.task.key, focus: ActivityRow.focus(entry)) }
                Button("Open Task") { router.openTaskPage(entry.task.key, focus: ActivityRow.focus(entry)) }
                Divider()
                Button { Clipboard.copy(entry.task.key) } label: { Label("Copy Key", lucide: "copy") }
            }
            .accessibilityAction(named: entry.kind == "comment" ? "Reply" : "Open the task") { router.openTask(entry.task.key, focus: ActivityRow.focus(entry)) }
            .accessibilityIdentifier("activity.row.\(entry.id)")
    }
}

/// Person, task and what changed.
private struct ActivityRowContent: View {
    let entry: ActivityStore.Entry?
    var boardName: String? = nil
    var burst = 1

    var body: some View {
        let name = entry.map { ActivityStore.name($0.userId) } ?? "Someone on the team"
        HStack(alignment: .top, spacing: 10) {
            Avatar(name: name, color: entry.flatMap { AccountStore.shared.users[$0.userId]?.color }, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(entry?.task.title ?? "A task on a board").font(.taskNameSmall).foregroundStyle(Palette.ink)
                    Text("\(entry?.task.key ?? "TSK-1") · \(boardName ?? "Board")").font(.subheadline).foregroundStyle(Palette.secondary)
                }
                Group {
                    if burst > 1 {
                        Text("\(TeamFormat.first(name)) made \(burst) changes")
                    } else if let entry {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(TeamFormat.first(name)).fontWeight(.medium)
                            ActivityChangeText(entry: entry)
                        }
                    } else {
                        Text("moved this to In progress")
                    }
                }
                .font(.callout)
                .foregroundStyle(Palette.ink)
                if let entry, entry.kind == "comment", let body = entry.body {
                    Text(body).font(.callout).foregroundStyle(Palette.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            Text(entry.map { $0.date.formatted(date: .omitted, time: .shortened) } ?? "9:41 AM")
                .font(.subheadline).foregroundStyle(Palette.secondary).monospacedDigit()
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the task in the task panel")
    }
}

/// What changed, in words: "moved To do → In progress", "finished", "set the due date to Nov 8".
private struct ActivityChangeText: View {
    let entry: ActivityStore.Entry
    var body: some View {
        switch entry.kind {
        case "moved":
            HStack(spacing: 4) {
                Text(entry.label?.lowercased() ?? String(localized: "moved"))
                if let from = entry.from { ActivityChip(text: from); Text("→").foregroundStyle(Palette.secondary) }
                if let to = entry.to { ActivityChip(text: to) }
            }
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

/// A kind filter ("Moved 8"): a capsule that's filled when on.
private struct ActivityKindChip: View {
    let icon: String
    let title: String
    let count: Int
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Icon(icon, size: 11)
                Text(title)
                Text("\(count)").monospacedDigit().foregroundStyle(on ? Palette.onAccent.opacity(0.8) : Palette.secondary)
            }
            .font(.callout)
            .foregroundStyle(on ? Palette.onAccent : Palette.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(on ? Palette.accent : Palette.raised, in: Capsule())
            .overlay { Capsule().strokeBorder(on ? .clear : Palette.separator, lineWidth: 0.5) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(String(localized: "\(count) updates"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A list's name as a small chip in an update.
private struct ActivityChip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Palette.raised, in: Capsule())
            .overlay { Capsule().strokeBorder(Palette.separator, lineWidth: 0.5) }
    }
}

/// Keni AI's recap of the updates in view.
private struct ActivityRecapCard: View {
    let recap: ActivityStore.Recap
    let count: Int
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardHeader(String(localized: "Keni's Recap"), icon: "keni-ai") {
                Button { Motion.perform { ActivityStore.shared.recap = nil } } label: { Image(lucide: "x", size: 13) }
                    .buttonStyle(.icon)
                    .foregroundStyle(Palette.secondary)
                    .help("Close the recap")
                    .accessibilityLabel("Close the recap")
            }
            if recap.points.isEmpty { Text("Nothing stands out in these updates.").foregroundStyle(Palette.secondary) }
            ForEach(Array(recap.points.enumerated()), id: \.offset) { _, p in
                VStack(alignment: .leading, spacing: 4) {
                    Text("• \(p.text)").foregroundStyle(Palette.ink).textSelection(.enabled)
                    let keys = p.refs.prefix(4).compactMap { ActivityStore.shared.task($0) }
                    if !keys.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(keys, id: \.id) { t in
                                Button(t.key) { router.openTask(t.key) }
                                    .controlSize(.small)
                                    .help(t.title)
                                    .accessibilityLabel(String(localized: "Open \(t.key), \(t.title)"))
                            }
                        }
                        .padding(.leading, 12)
                    }
                }
            }
            TeamCaption(String(localized: "Written by Keni AI from the \(min(200, count)) most recent updates in view (\(recap.scope)). Check before acting on it."))
        }
        .padding(12)
        .background(Palette.raised, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .selectionDisabled()
    }
}
