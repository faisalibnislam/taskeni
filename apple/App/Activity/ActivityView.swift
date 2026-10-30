import SwiftUI
import TaskeniKit

/// Activities (web: features/activity/ActivityPage.jsx): every update on the boards you can open,
/// newest first, for This month (the default), This year or a custom range, from the server's
/// app.activityRange (same rows the web reads).
///
///   - Each line leads with the task and says what changed: list moves as chips ("To do → In
///     progress"), "Due Nov 8", "Finished"; comments show their first lines and Reply.
///   - Filters: All / My tasks / Following, person, board, kinds (with counts), search.
///   - One person's changes on one task within an hour fold into "made N changes".
///   - Each day's header sums it up ("12 finished · 8 moved · 5 comments · 3 new").
///   - Keni AI can recap the updates in view (ai.activityRecap).
struct ActivityView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @State private var store = ActivityStore.shared
    @AppStorage("actRange") private var range = "month"
    @AppStorage("actScope") private var scope = "all"
    @State private var person = "all"
    @State private var board = "all"
    @State private var showFilters = false
    @State private var kinds: Set<String> = []
    @State private var query = ""
    @State private var limit = 60
    @State private var customFrom = DueText.add(-29, to: DueText.local(.now))
    @State private var customTo = DueText.local(.now)
    @State private var picking: String?

    static let kindsList: [(id: String, label: String, icon: String)] = [
        ("done", "Finished", "circle-check"), ("moved", "Moved", "arrow-right"), ("comment", "Comments", "message-square"),
        ("assigned", "Assigned", "user"), ("due", "Due dates", "calendar"), ("created", "Created", "plus"), ("other", "Other", "pencil"),
    ]
    private static let summary: [(String, String, String?)] = [("done", "finished", nil), ("moved", "moved", nil), ("comment", "comment", "comments"), ("created", "new", nil), ("assigned", "reassigned", nil), ("due", "due date", "due dates")]

    private var me: String? { AccountStore.shared.me?.id ?? state.home?.me.id }

    /// [from, to) in ms for the range picked (Custom includes both days).
    private var span: (from: Double, to: Double) {
        let cal = Calendar.current
        let now = Date()
        let end = cal.startOfDay(for: now).addingTimeInterval(86400)
        switch range {
        case "year": return (cal.date(from: cal.dateComponents([.year], from: now))!.timeIntervalSince1970 * 1000, end.timeIntervalSince1970 * 1000)
        case "custom":
            let (lo, hi) = customFrom <= customTo ? (customFrom, customTo) : (customTo, customFrom)
            return (Self.localStart(lo) * 1000, (Self.localStart(hi) + 86400) * 1000)
        default: return (cal.date(from: cal.dateComponents([.year, .month], from: now))!.timeIntervalSince1970 * 1000, end.timeIntervalSince1970 * 1000)
        }
    }

    static func localStart(_ iso: String) -> TimeInterval {
        guard let p = DueTimePanel.parts(iso) else { return 0 }
        return Calendar.current.date(from: DateComponents(year: p.y, month: p.m, day: p.d))?.timeIntervalSince1970 ?? 0
    }

    /// Updates in scope (range, scope, person, board), before kinds and search.
    private var base: [ActivityStore.Entry] {
        let s = span
        let end = min(s.to, Date().timeIntervalSince1970 * 1000 + 10 * 60e3)
        return store.entries.filter { e in
            guard e.at >= s.from, e.at < end else { return false }
            if board != "all", e.task.boardId != board { return false }
            if person != "all", e.userId != person { return false }
            if scope == "mine", let me, !e.task.assigneeIds.contains(me) { return false }
            if scope == "following", let me, !e.task.followers.contains(me) { return false }
            return true
        }
    }

    private var words: [String] { query.lowercased().split(separator: " ").map(String.init) }
    private var filtered: Bool { person != "all" || board != "all" || scope != "all" || !kinds.isEmpty || !words.isEmpty }

    var body: some View {
        let b = base
        let searched = words.isEmpty ? b : b.filter { e in let h = hay(e); return words.allSatisfy { h.contains($0) } }
        let counts = Dictionary(grouping: searched, by: \.kind).mapValues(\.count)
        let list = kinds.isEmpty ? searched : searched.filter { kinds.contains($0.kind) }
        let days = ActivityStore.days(list)
        ScrollView {
            // Lazy at the top too: a lazy stack inside a plain one builds every row up front.
            LazyVStack(alignment: .leading, spacing: 0) {
                header(list)
                controls(counts: counts)
                if let r = store.recap { recapCard(r, count: list.count) }
                if store.loading && store.entries.isEmpty {
                    VStack(spacing: 8) { ForEach(0..<6, id: \.self) { _ in TKSkeleton(height: 54, radius: TK.R.xxl) } }
                } else if list.isEmpty {
                    TKEmptyState(icon: "inbox", title: filtered ? "No updates match" : "No activity here",
                                 message: filtered ? "Try fewer filters or another search." : "Comments, moves, and edits show up here as your team works.")
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(shown(days)) { d in
                        VStack(alignment: .leading, spacing: 10) {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .firstTextBaseline, spacing: 10) { dayTitle(d); daySummary(d) }
                                VStack(alignment: .leading, spacing: 2) { dayTitle(d); daySummary(d) }
                            }
                            LazyVStack(spacing: 8) {
                                ForEach(d.rows) { row in ActivityRowView(row: row) }
                            }
                        }
                    }
                }
                if days.reduce(0, { $0 + $1.rows.count }) > limit {
                    TKButton("Show more", variant: .secondary, size: .sm) { limit += 60 }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 18)
                }
            }
            .padding(.horizontal, router.usesSidebar ? 32 : TK.pagePad)
            .padding(.top, router.usesSidebar ? 20 : 4)
            .padding(.bottom, 120)
            .frame(maxWidth: 960, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await store.load(from: span.from, to: span.to, force: true) }
        .tkPage()
        .tkTopBar(if: !router.usesSidebar)
        .task(id: "\(span.from)|\(span.to)") { await store.load(from: span.from, to: span.to) }
        .task { await store.loadStatus() }
        .onChange(of: kinds) { _, _ in limit = 60 }
        .tkSheet(isPresented: $showFilters, title: "Filters") {
            PeopleBoardFilterSheet(person: $person, board: $board,
                                   people: AccountStore.shared.members.map { Person(id: $0.id, name: $0.name, color: $0.color ?? "gray", avatar: $0.avatar) },
                                   boards: (state.home?.boards ?? []).map { ($0.id, $0.name) },
                                   peopleTitle: "Person", anyone: "Everyone")
        }
        .tkSheet(item: Binding(get: { picking.map(PickDay.init) }, set: { picking = $0?.id }), title: { $0.id == "from" ? "From" : "To" }) { p in
            DueTimePanel(today: DueText.local(.now), value: p.id == "from" ? customFrom : customTo, shortcuts: false, onSelect: { iso in
                let today = DueText.local(.now)
                if p.id == "from" { customFrom = min(iso, today) } else { customTo = min(iso, today) }
            })
        }
    }

    private struct PickDay: Identifiable { let id: String }

    private func hay(_ e: ActivityStore.Entry) -> String {
        [e.task.title, e.task.key, boardName(e.task.boardId), ActivityStore.name(e.userId), e.changeText].joined(separator: " ").lowercased()
    }

    private func boardName(_ id: String) -> String { state.home?.boards.first { $0.id == id }?.name ?? "" }

    /// Show rows up to the limit, keeping whole days' summaries.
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

    private func header(_ list: [ActivityStore.Entry]) -> some View {
        let rangeLabel = range == "year" ? "this year" : range == "custom" ? "from \(DueTimePanel.short(min(customFrom, customTo))) to \(DueTimePanel.short(max(customFrom, customTo)))" : "this month"
        // As on the web: Summarise right after the title, in Keni yellow; the count underneath.
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text("Activities")
                    .font(router.usesSidebar ? TK.Font.of(30, .light, .title) : TK.Font.titleLg)
                    .tracking(router.usesSidebar ? -1.1 : -0.6)
                    .foregroundStyle(TK.ink)
                    .accessibilityAddTraits(.isHeader)
                if !router.usesSidebar { Spacer(minLength: 8) }  // iPhone: the button at the far right
                if store.keniOn {
                    TKButton(store.recapBusy ? "Summarising…" : "Summarise", icon: "keni-ai", variant: .keni, size: .sm) {
                        Task { await store.summarise(list, scope: scopeText) }
                    }
                    .fixedSize()
                    .disabled(list.isEmpty || store.recapBusy)
                }
            }
            Text(store.loading && store.entries.isEmpty ? "Loading updates…" : "\(list.count) \(list.count == 1 ? "update" : "updates") \(rangeLabel)")
                .font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 16)
    }

    private var scopeText: String {
        [person == "all" ? "Everyone" : ActivityStore.name(person), board == "all" ? "All boards" : boardName(board),
         ["all": "all tasks", "mine": "only my tasks", "following": "only tasks I follow"][scope] ?? "",
         kinds.isEmpty ? "" : "kinds: " + Self.kindsList.filter { kinds.contains($0.id) }.map(\.label).joined(separator: ", "),
         words.isEmpty ? "" : "search: " + query.trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func controls(counts: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TKSegmented(options: [("month", "This month"), ("year", "This year"), ("custom", "Custom")], selection: $range, size: .sm)
                if store.loading { TKSpinner(size: 14).foregroundStyle(TK.ink3) }
            }
            if range == "custom" {
                HStack(spacing: 6) {
                    dateButton("from", customFrom)
                    Text("to").font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                    dateButton("to", customTo)
                }
            }
            if store.truncated {
                Text("Showing the newest \(store.entries.count) updates in this range.").font(TK.Font.meta).foregroundStyle(TK.ink3)
            }
            // As in the Inbox: whose tasks, then search with Filter (person and board in a sheet), then kinds.
            TKSegmented(options: [("all", "All"), ("mine", "My tasks"), ("following", "Following")], selection: $scope, size: .sm)
            let sheetCount = (person != "all" ? 1 : 0) + (board != "all" ? 1 : 0)
            HStack(spacing: 8) {
                TKSearchField(placeholder: "Search", text: $query)
                TKButton(sheetCount > 0 ? "Filter · \(sheetCount)" : "Filter", icon: "funnel", variant: .secondary,
                         size: router.usesSidebar ? .md : .lg) { showFilters = true }
                    .fixedSize()
                    .accessibilityValue(sheetCount > 0 ? "\(sheetCount) on" : "Off")
            }
            // One row of kinds that scrolls sideways, as in the Inbox.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.kindsList.filter { (counts[$0.id] ?? 0) > 0 || kinds.contains($0.id) }, id: \.id) { k in
                        TKChip(label: k.label, icon: k.icon, count: counts[k.id] ?? 0, on: kinds.contains(k.id)) {
                            if kinds.contains(k.id) { kinds.remove(k.id) } else { kinds.insert(k.id) }
                        }
                    }
                    if filtered {
                        TKButton("Clear filters", variant: .subtle, size: .sm) {
                            person = "all"; board = "all"; scope = "all"; kinds = []; query = ""; limit = 60
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
            .tkEdgeFade()
        }
        .padding(.bottom, 20)
    }

    private func dateButton(_ which: String, _ iso: String) -> some View {
        Button { picking = which } label: {
            HStack(spacing: 6) {
                TKIcon("calendar", size: 13).foregroundStyle(TK.ink3)
                Text(DueText.date(iso).map { $0.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).month(.abbreviated).day().year()) } ?? iso)
            }
            .font(TK.Font.bodySm).foregroundStyle(TK.ink)
            .padding(.horizontal, 8)
            .tkControlHeight(30)
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(TK.border))
        }
        .buttonStyle(TKPressStyle())
        .accessibilityLabel(which == "from" ? "From" : "To")
    }

    private func dayTitle(_ d: ActivityStore.Day) -> some View {
        let today = DueText.local(.now)
        let label = d.iso == today ? "Today" : d.iso == DueText.add(-1, to: today) ? "Yesterday"
            : (DueText.date(d.iso).map { $0.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.wide).month(.wide).day()) } ?? d.iso)
        return Text(label).font(TK.Font.label).foregroundStyle(TK.ink).accessibilityAddTraits(.isHeader)
    }

    private func daySummary(_ d: ActivityStore.Day) -> some View {
        let parts = Self.summary.compactMap { k, one, many -> String? in
            guard let n = d.counts[k], n > 0 else { return nil }
            return "\(n) " + (n == 1 || many == nil ? one : many!)
        }
        return Text(parts.isEmpty ? "\(d.counts.values.reduce(0, +)) updates" : parts.joined(separator: " · "))
            .font(TK.Font.meta).foregroundStyle(TK.ink2)
    }

    private func recapCard(_ r: ActivityStore.Recap, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TKIcon("keni-ai", size: 15)
                TKSectionTitle(text: "Keni's recap").frame(maxWidth: .infinity, alignment: .leading)
                TKIconButton(icon: "x", label: "Close the recap", variant: .subtle, size: .sm) { store.recap = nil }
            }
            if r.points.isEmpty {
                Text("Nothing stands out in these updates.").font(TK.Font.bodySm).foregroundStyle(TK.ink)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(r.points.indices, id: \.self) { i in
                        let p = r.points[i]
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("•").foregroundStyle(TK.ink2)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.text).font(TK.Font.bodySm).foregroundStyle(TK.ink).fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 6) {
                                    ForEach(p.refs.prefix(4), id: \.self) { id in
                                        if let t = store.task(id) {
                                            Button { router.openTask(t.key) } label: { Text(t.key).underline().font(TK.Font.meta).foregroundStyle(TK.ink2) }
                                                .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Text("Written by Keni AI from the \(min(200, count)) most recent updates in view (\(r.scope)). Check before acting on it.")
                .font(TK.Font.meta).foregroundStyle(TK.ink2).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(TK.hero, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
        .padding(.bottom, 20)
    }
}

/// One line (or a folded burst) on the Activities page.
struct ActivityRowView: View {
    @Environment(Router.self) private var router
    let row: ActivityStore.Row
    @State private var open = false

    var body: some View {
        let e = row.items[0]
        let t = e.task
        let burst = row.items.count > 1
        let p = AccountStore.shared.users[e.userId]
        HStack(alignment: .top, spacing: 10) {
            Avatar(name: p?.name ?? "Someone", color: p?.color ?? "gray", image: p?.avatar, size: 28)
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { title(t); meta(t) }
                    VStack(alignment: .leading, spacing: 2) { title(t); meta(t) }
                }
                FlowLayout(spacing: 6, lineSpacing: 4) {
                    Text(p?.name ?? "Someone").font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink)
                    if burst {
                        Button { tkWithAnimation(TK.Motion.normal) { open.toggle() } } label: {
                            HStack(spacing: 4) {
                                Text("made \(row.items.count) changes")
                                TKIcon(open ? "chevron-up" : "chevron-down", size: 13)
                            }
                            .font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Made \(row.items.count) changes")
                        .accessibilityValue(open ? "Shown" : "Hidden")
                    } else {
                        ActivityChange(e: e)
                    }
                }
                if burst && open {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(row.items) { x in
                            Button { go(x) } label: {
                                HStack(spacing: 8) {
                                    Text(x.date.formatted(date: .omitted, time: .shortened)).font(TK.Font.meta).foregroundStyle(TK.ink3).frame(width: 62, alignment: .leading)
                                    ActivityChange(e: x)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) { Rectangle().fill(TK.borderSubtle).frame(width: 2) }
                    .padding(.top, 2)
                }
                if e.kind == "comment" {
                    HStack(alignment: .bottom, spacing: 10) {
                        Text(e.body ?? "")
                            .font(TK.Font.bodySm).foregroundStyle(TK.ink)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(TK.page, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                        TKButton("Reply", icon: "message-square", variant: .subtle, size: .sm) {
                            router.openTask(t.key, focus: "c-" + e.id)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(e.date.formatted(date: .omitted, time: .shortened)).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).strokeBorder(TK.borderSubtle))
        .contentShape(Rectangle())
        .onTapGesture { go(e) }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Open the task") { go(e) }
    }

    private func title(_ t: ActivityStore.TaskStub) -> some View {
        Text(t.title).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(2)
    }

    private func meta(_ t: ActivityStore.TaskStub) -> some View {
        Text(t.key + (AppState.shared.home?.boards.first { $0.id == t.boardId }.map { " · " + $0.name } ?? ""))
            .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
    }

    /// Opens the task at this update: its comment, Due date, Assignees, or the History entry.
    private func go(_ e: ActivityStore.Entry) {
        let focus = e.kind == "comment" ? "c-" + e.id : e.kind == "due" ? "tf-due" : e.kind == "assigned" ? "tf-assignees" : "a-" + e.id
        router.openTask(e.task.key, focus: focus)
    }
}

/// The change in words: chips for list moves, "Due Nov 8", "Finished".
struct ActivityChange: View {
    let e: ActivityStore.Entry

    var body: some View {
        switch e.kind {
        case "comment": Text("commented").font(TK.Font.bodySm).foregroundStyle(TK.ink2)
        case "moved":
            HStack(spacing: 5) {
                if let l = e.label { Text(l).font(TK.Font.bodySm).foregroundStyle(TK.ink2) }
                if let f = e.from { chip(f); TKIcon("arrow-right", size: 12).foregroundStyle(TK.ink3) }
                if let t = e.to { chip(t) }
            }
        case "done": Text("Finished").font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.success)
        case "due":
            if let d = e.due { HStack(spacing: 5) { Text("Due").font(TK.Font.bodySm).foregroundStyle(TK.ink2); chip(d) } }
            else { Text(e.label ?? "").font(TK.Font.bodySm).foregroundStyle(TK.ink2) }
        default: Text(e.label ?? "").font(TK.Font.bodySm).foregroundStyle(TK.ink2).lineLimit(2)
        }
    }

    private func chip(_ s: String) -> some View {
        Text(s).font(TK.Font.labelSm).foregroundStyle(TK.ink).lineLimit(1)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .frame(maxWidth: 180)
            .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.sm, style: .continuous))
            .fixedSize()
    }
}
