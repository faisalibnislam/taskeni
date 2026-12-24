import SwiftUI
import TaskeniKit

/// Activities (features/activity/ActivityPage.jsx): every update on the boards I can open, newest
/// first, for this month, this year or a custom range, with filters and Keni AI's recap. The app
/// holds the last 60 days; a longer range loads from the server.
struct ActivitiesScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var ui = WorkUI.shared
    @State private var menus = WorkMenuState()
    @State private var remote: (range: ActivityRange, data: JSONValue)?
    @State private var failed: String?
    @State private var tries = 0
    @State private var keni = false
    @State private var busy = false
    @State private var recap: Recap?

    private struct Recap { let points: KeniPoints; let count: Int; let scope: String }

    var body: some View {
        let s = engine.state
        let f = ui.activity
        let range = ActivityRange(f)
        let far = range.from < engine.cutoff
        let older = far ? (remote?.range == range ? remote?.data : nil) : nil
        let loading = far && older == nil && failed == nil
        let base = ActivityModel.entries(s, f, range, remote: far ? older ?? .null : nil)
        let searched = ActivityModel.search(base, f.q, s)
        let counts = ActivityModel.counts(searched)
        let list = f.kinds.isEmpty ? searched : searched.filter { f.kinds.contains($0.kind) }
        let days = ActivityModel.days(list)
        let filtered = f.person != "all" || f.board != "all" || f.scope != "all" || !f.kinds.isEmpty || !f.q.trimmingCharacters(in: .whitespaces).isEmpty
        Page {
            FlexWrap(spacing: 16) {
                Text("Activities").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                if keni {
                    TKButton("Summarise", icon: "keni-ai", variant: .keni, size: .sm, loading: busy) { summarise(list, scope(f, s)) }.disabled(list.isEmpty)
                }
            }
            Text(loading ? "Loading older updates…" : "\(list.count) \(list.count == 1 ? "update" : "updates") \(range.label)")
                .tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.top, 8).padding(.bottom, 16)

            ranges(range, loading: loading, older: older)
            filters(f, s)
            chips(f, counts, filtered)

            if let recap { recapCard(recap) }
            if let failed, far {
                TKErrorState(title: "Couldn’t load older updates", description: failed, action: ("Try again", { tries += 1 })).padding(.bottom, 20)
            }
            if list.isEmpty, !loading, failed == nil || !far {
                DashedEmpty(title: filtered ? "No updates match" : "No activity here",
                            text: filtered ? "Try fewer filters or another search." : "Comments, moves, and edits show up here as your team works.")
            }
            LazyVStack(alignment: .leading, spacing: 24) { ForEach(ActivityModel.shown(days, limit: f.limit)) { day($0) } }
            if days.reduce(0, { $0 + $1.rows.count }) > f.limit {
                TKButton("Show more", size: .sm) { ui.activity.limit += 60 }.frame(maxWidth: .infinity).padding(.top, 20)
            }
        }
        .workMenus(menus)
        .onAppear { ui.bind(s) }
        .task(id: s.currentWorkspaceId) { for await on in engine.workKeniOn() { keni = on } }
        .task(id: "\(far)|\(range.from)|\(range.to)|\(tries)|\(s.currentWorkspaceId ?? "")") { if far { await load(range) } }
    }

    // MARK: range and filters

    private func ranges(_ range: ActivityRange, loading: Bool, older: JSONValue?) -> some View {
        FlexWrap(spacing: 8) {
            TKSegmented(options: [("month", "This month", nil), ("year", "This year", nil), ("custom", "Custom", nil)],
                        selection: Binding { range.kind } set: { set(\.range, $0) }, size: .sm)
            if range.kind == "custom" {
                HStack(spacing: 8) {
                    ActivityDateField(label: "From", iso: range.fromISO) { set(\.from, $0) }
                    Text("to").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                    ActivityDateField(label: "To", iso: range.toISO) { set(\.to, $0) }
                }
            }
            if loading { ProgressView().controlSize(.small).accessibilityLabel(Text("Loading")) }
            if older?["truncated"].bool == true {
                Text("Showing the newest \(older?["activity"].array.count ?? 0) updates in this range.").tkFont(.meta).foregroundStyle(TK.textTertiary)
            }
        }
        .padding(.bottom, 12)
        .accessibilityElement(children: .contain).accessibilityLabel(Text("Date range"))
    }

    private func filters(_ f: ActivityFilter, _ s: AppState) -> some View {
        FlexWrap(spacing: 8) {
            TKSearchField(placeholder: "Search tasks, people, boards, comments", text: Binding { f.q } set: { set(\.q, $0) }).flex(1, basis: 240)
            TKSegmented(options: [("all", "All", nil), ("mine", "My tasks", nil), ("following", "Following", nil)], selection: Binding { f.scope } set: { set(\.scope, $0) }, size: .sm)
            FilterSelect(label: "Person", options: people(s), value: f.person, search: "Search people", width: 170) { set(\.person, $0) }
            FilterSelect(label: "Board", options: boards(s), value: f.board, width: 190) { set(\.board, $0) }
        }
        .padding(.bottom, 12)
    }

    /// Only the kinds there are (and the ones picked).
    private func chips(_ f: ActivityFilter, _ counts: [String: Int], _ filtered: Bool) -> some View {
        FlexWrap(spacing: 8) {
            ForEach(ActivityModel.kinds.filter { counts[$0.id] != nil || f.kinds.contains($0.id) }) { k in
                let on = f.kinds.contains(k.id)
                KindChip(icon: k.icon, label: k.label, count: counts[k.id] ?? 0, on: on, radius: 8) {
                    set(\.kinds, on ? f.kinds.filter { $0 != k.id } : f.kinds + [k.id])
                }
                .flex(1)
            }
            if filtered { TKButton("Clear filters", variant: .subtle, size: .sm) { ui.activity.clear() } }
        }
        .padding(.bottom, 20)
        .accessibilityElement(children: .contain).accessibilityLabel(Text("Kinds of update"))
    }

    private func set<V>(_ key: WritableKeyPath<ActivityFilter, V>, _ v: V) { ui.activity[keyPath: key] = v; ui.activity.limit = 60 }

    private func people(_ s: AppState) -> [FilterOption] {
        [FilterOption(value: "all", label: "Everyone")] + (s.workspace?.strings("memberIds") ?? [])
            .compactMap { id in s.users[id].map { FilterOption(value: id, label: $0.string("name")) } }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    private func boards(_ s: AppState) -> [FilterOption] {
        [FilterOption(value: "all", label: "All boards")] + FilterOption.boards(T.visibleBoards(s, s.userId).filter { !$0.bool("archived") })
    }

    /// What's in view, in words, for Keni AI and under its recap.
    private func scope(_ f: ActivityFilter, _ s: AppState) -> String {
        let q = f.q.trimmingCharacters(in: .whitespaces)
        return WorkText.join([
            f.person == "all" ? "Everyone" : s.users[f.person]?.string("name"), f.board == "all" ? "All boards" : s.boards[f.board]?.string("name") ?? "All boards",
            ["mine": "only my tasks", "following": "only tasks I follow"][f.scope] ?? "all tasks",
            f.kinds.isEmpty ? nil : "kinds: " + ActivityModel.kinds.filter { f.kinds.contains($0.id) }.map(\.label).joined(separator: ", "),
            q.isEmpty ? nil : "search: " + q,
        ])
    }

    // MARK: updates

    private func day(_ d: ActivityModel.Day) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FlexWrap(spacing: 12) {
                Text(ActivityModel.dayLabel(d.id)).tkFont(.label).foregroundStyle(TK.textPrimary)
                Text(d.summary).tkFont(.meta).foregroundStyle(TK.textSecondary)
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 8) { ForEach(d.rows) { ActivityRow(row: $0, open: open) } }
        }
    }

    /// Opens a task at the update. An older finished one isn't in the app yet, so its board's older
    /// tasks load first (`openAny`).
    private func open(_ t: Doc, _ focus: String) {
        WorkUI.shared.setFocus(t.id, focus)
        if engine.state.tasks[t.id] != nil { router.openTask(t.id, engine); return }
        toasts.push(Toast(title: "Opening an older task…"))
        Task {
            await engine.loadOlderTasks(board: t.string("boardId"), until: t.id)
            if engine.state.tasks[t.id] != nil { router.openTask(t.id, engine) }
            else { toasts.push(Toast(tone: .error, title: "Couldn’t open that task", description: "Check your connection and try again.")) }
        }
    }

    private func load(_ range: ActivityRange) async {
        failed = nil
        guard let ws = engine.state.currentWorkspaceId else { return }
        // The sample workspace has no server to ask, so older ranges are empty there, as on the web.
        if engine.isDemo { remote = (range, .null); return }
        let args: [String: JSONValue] = ["wsId": .string(ws), "from": .number(range.from), "to": .number(range.to)]
        do {
            remote = (range, try await engine.query("app:activityRange", args))
            for await data in engine.watch("app:activityRange", args) { remote = (range, data) }
        } catch { if !Task.isCancelled { failed = WorkText.error(error) } }
    }

    // MARK: Keni AI

    private func summarise(_ list: [ActivityModel.Entry], _ scope: String) {
        guard !busy, let ws = engine.state.currentWorkspaceId else { return }
        busy = true
        let s = engine.state
        let recent = Array(list.prefix(200))
        let iso = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let lines = recent.map { e in
            "[\(e.task.id)] \(Date(timeIntervalSince1970: e.at / 1000).formatted(iso)) \(s.users[e.userId]?.string("name") ?? "Someone"): \(e.text.prefix(240)) — "
                + "\(e.task.string("key")) \(e.task.string("title")) (\(s.boards[e.task.string("boardId")]?.string("name") ?? ""))"
        }
        var seen = Set<String>()
        let ids = recent.map(\.task.id).filter { seen.insert($0).inserted }
        Task {
            defer { busy = false }
            do {
                if engine.isDemo { throw KitClient.Failure.function(Engine.demoNote) }
                let r = try await engine.action("ai:activityRecap", ["wsId": .string(ws), "scope": .string(scope), "lines": .strings(lines), "ids": .strings(ids)])
                withAnimation(TKMotion.normal) { recap = Recap(points: KeniPoints(r, refs: "refs"), count: recent.count, scope: scope) }
            } catch { toasts.push(Toast(tone: .error, title: "Couldn’t write the recap", description: WorkText.error(error))) }
        }
    }

    private func recapCard(_ r: Recap) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TKIcon("keni-ai", size: 15)
                Text("KENI’S RECAP").tkFont(.section).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                TKIconButton("x", label: "Close the recap", size: .sm) { withAnimation(TKMotion.normal) { recap = nil } }
            }
            .padding(.bottom, 8)
            if r.points.points.isEmpty {
                Text("Nothing stands out in these updates.").tkFont(.bodySm).foregroundStyle(TK.textPrimary)
            } else {
                KeniPointsList(result: r.points, ink: TK.textSecondary) { router.openTask($0, engine) }
            }
            Text("Written by Keni AI from the \(r.count) most recent updates in view (\(r.scope)). Check before acting on it.")
                .tkFont(.meta).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
        .padding(.vertical, 16).padding(.horizontal, 20)
        .background(TK.hero, in: .rect(cornerRadius: 8))
        .padding(.bottom, 20)
    }
}

/// A small date field for the custom range: the date, and a calendar on tap (never past today).
private struct ActivityDateField: View {
    let label: String
    let iso: String
    let set: (String) -> Void
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 12) {
                Text(T.fromISO(iso).formatted(.dateTime.month(.twoDigits).day(.twoDigits).year())).tkFont(.control(16, .regular)).monospacedDigit().lineLimit(1)
                TKIcon("calendar", size: 14)
            }
            .foregroundStyle(TK.textPrimary).padding(.horizontal, 8).frame(minHeight: 28)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderDefault, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text(label)).accessibilityValue(Text(T.fmtLong(iso)))
        .tkPopover(isPresented: $open, width: 300) {
            TKDatePicker(value: iso, shortcuts: false) { set(min($0, T.todayISO())); open = false }
        }
    }
}
