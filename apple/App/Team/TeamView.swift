import SwiftUI
import TaskeniKit

/// Team monitoring (src/app-view/features/team/TeamPage.jsx) for owners and admins: Keni's briefing,
/// then four tabs, each count flagging what needs a look there:
///   People (people needing support): the watch on each person, Doing great across the full width,
///     then On track beside Needs support (stacked in that order on a phone).
///   Today (blocked work): standup, deadlines, blocked and in review, missing details.
///   Boards (boards at risk): every board, then people × boards.
///   Insights: logged time against estimates, then team analytics.
/// Members who reach it see only their own track record.
struct TeamView: View {
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var store = TeamStore.shared
    @State private var pickingBoards = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                content
            }
            .padding(.horizontal, TK.pagePad)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 1360)
            .frame(maxWidth: .infinity)
        }
        .tkPage()
        .tkTopBar(if: !router.usesSidebar)
        .refreshable { await store.load() }
        .task(id: AccountStore.shared.wsId) { await store.load(force: false) }
        .tkSheet(isPresented: $pickingBoards, title: "Boards") {
            TeamBoardPicker(selection: Binding(get: { Set(store.boards) }, set: { store.boards = $0.sorted() }))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Team monitoring").font(TK.Font.titleLg).tracking(-1.3).foregroundStyle(TK.ink).accessibilityAddTraits(.isHeader)
                Text(store.screen?.manager == false ? "Your own track record."
                     : "How each person and board is doing. Only owners and admins see this page; alerts and a Monday digest come to you too.")
                    .font(TK.Font.bodySm).foregroundStyle(TK.ink2).fixedSize(horizontal: false, vertical: true)
            }
            if store.screen?.manager != false {
                let controls = HStack(spacing: 8) {
                    Button { pickingBoards = true } label: {
                        HStack(spacing: 6) {
                            TKIcon("columns-3", size: 14)
                            Text(scopeLabel).lineLimit(1)
                            Spacer(minLength: 0)
                            TKIcon("chevron-down", size: 12).foregroundStyle(TK.ink3)
                        }
                        .font(TK.Font.of(14, .medium, .subheadline))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .frame(maxWidth: hSize == .regular ? 220 : .infinity)
                    }
                    .buttonStyle(TKButtonStyle(variant: .secondary))
                    .accessibilityLabel("Boards: \(scopeLabel)")
                    if store.screen?.aiOn == true {
                        TKButton("Brief me", icon: "keni-ai", variant: .keni, loading: store.briefingBusy) {
                            Task { await store.brief() }
                        }
                        .disabled(store.screen == nil)
                    }
                    if hSize == .regular { Spacer(minLength: 0) }
                }
                let period = TKSegmented(options: TeamStore.periods.map { ($0.days, $0.label) }, selection: $store.days, size: .sm, fullWidth: hSize != .regular)
                if hSize == .regular {
                    HStack(spacing: 8) { period; controls }
                } else {
                    period
                    controls
                }
            }
        }
    }

    private var scopeLabel: String {
        let n = store.boards.count
        if n == 0 { return "All boards" }
        if n == 1 { return store.boardName(store.boards[0]).isEmpty ? "1 board" : store.boardName(store.boards[0]) }
        return "\(n) boards"
    }

    @ViewBuilder private var content: some View {
        if let s = store.screen {
            if !s.manager {
                MemberRecordCard(screen: s)
            } else {
                if store.briefing != nil { BriefingCard() }
                @Bindable var router = router
                TKTabs(items: [
                    .init(value: "people", label: "People", count: s.records.filter { $0.band == "support" }.count),
                    .init(value: "today", label: "Today", count: s.blocked.count),
                    .init(value: "boards", label: "Boards", count: s.boards.filter { $0.status == "risk" }.count),
                    .init(value: "insights", label: "Insights"),
                ], selection: $router.teamTab)
                switch router.teamTab {
                case "today":
                    pair { StandupCard(screen: s) } and: { DeadlinesCard(screen: s) }
                    pair { StuckCard(screen: s) } and: { MissingCard(screen: s) }
                case "boards":
                    BoardsTableCard(screen: s)
                    GridCard(screen: s)
                case "insights":
                    TimeEstimateCard(screen: s)
                    TeamAnalyticsView(embedded: true)
                default:
                    RankingCard(screen: s)
                }
            }
        } else if let error = store.error {
            TKEmptyState(icon: "cloud-off", title: "Couldn't load the Team page", message: error, actionTitle: "Try again") { Task { await store.load() } }
                .tkCard()
        } else {
            TeamSkeleton()
        }
    }

    /// Two cards side by side on iPad, stacked on iPhone (the web's `pair` grid).
    @ViewBuilder private func pair<A: View, B: View>(@ViewBuilder _ a: () -> A, @ViewBuilder and b: () -> B) -> some View {
        if hSize == .regular {
            HStack(alignment: .top, spacing: 16) { a().frame(maxWidth: .infinity); b().frame(maxWidth: .infinity) }
        } else {
            a()
            b()
        }
    }
}

private struct TeamSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) { TKSpinner(size: 14); Text("Working out everyone's track record…").font(TK.Font.bodySm).foregroundStyle(TK.ink3) }
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: 10) {
                    TKSkeleton(width: 28, height: 28, radius: 14)
                    VStack(alignment: .leading, spacing: 6) { TKSkeleton(width: 140, height: 10); TKSkeleton(width: 90, height: 9) }
                    Spacer()
                    TKSkeleton(width: 36, height: 18)
                }
                .padding(12)
                .tkRow()
            }
        }
        .tkCard()
    }
}

// MARK: - Member view

private struct MemberRecordCard: View {
    let screen: TeamScreen
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "Your track record", note: "The Team page is for workspace owners and admins. Here is how your own work looks over the last 30 days.")
            if let r = screen.records.first {
                let p = TeamStore.shared.profile(r.userId)
                HStack(spacing: 12) {
                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 36)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Band.label(r.band)).font(TK.Font.label).foregroundStyle(TK.ink)
                        Text(r.reason).font(TK.Font.meta).foregroundStyle(TK.ink3)
                    }
                    Spacer()
                    BandTag(band: r.band)
                }
            }
        }
        .tkCard()
    }
}

// MARK: - Keni's briefing

private struct BriefingCard: View {
    @Environment(Router.self) private var router
    var body: some View {
        let store = TeamStore.shared
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TKIcon("keni-ai", size: 15)
                TKSectionTitle(text: "Keni's briefing")
                Spacer()
                TKIconButton(icon: "x", label: "Close the briefing", size: .sm) { tkWithAnimation { store.clearBriefing() } }
            }
            let points = store.briefing?.points ?? []
            if points.isEmpty { Text("Nothing stands out right now.").font(TK.Font.bodySm).foregroundStyle(TK.ink) }
            ForEach(points, id: \.self) { p in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").font(TK.Font.bodySm).foregroundStyle(TK.ink)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.text).font(TK.Font.bodySm).foregroundStyle(TK.ink).fixedSize(horizontal: false, vertical: true)
                        if !p.refs.isEmpty {
                            HStack(spacing: 10) {
                                ForEach(p.refs.prefix(5), id: \.self) { id in
                                    if store.person(id) != nil {
                                        Button(store.profile(id).name.split(separator: " ").first.map(String.init) ?? "") { router.openPerson(id) }
                                    } else if let b = store.board(id) {
                                        Button(b.name) { router.openBoard(id) }
                                    }
                                }
                            }
                            .font(TK.Font.meta).foregroundStyle(TK.ink2).underline()
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Text("Written by Keni AI from the numbers on this page. Check before acting on it.").font(TK.Font.meta).foregroundStyle(TK.ink2)
        }
        .tkCard(fill: TK.hero)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - People ranking

private struct RankingCard: View {
    let screen: TeamScreen
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var query = ""
    @State private var showNew = false
    @State private var limits: [String: Int] = [:]

    var body: some View {
        let store = TeamStore.shared
        let words = query.lowercased().split(separator: " ")
        let shown = screen.records.filter { r in
            let p = store.profile(r.userId)
            let hay = (p.name + " " + (p.detail ?? "")).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        let fresh = shown.filter { $0.band == "new" }
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "People", note: "Judged on each person's own tasks due in the last \(store.periodLabel): how many were finished on time, and what is overdue now. Tasks with no due date don't count.")
            if screen.records.count > 8 {
                TKSearchField(placeholder: "Search \(screen.records.count) people", text: $query).padding(.bottom, 14)
            }
            // Doing great across the full width first, then On track beside Needs support.
            VStack(alignment: .leading, spacing: 18) {
                band("great", shown, wide: true, empty: !words.isEmpty)
                if hSize == .regular {
                    HStack(alignment: .top, spacing: 14) {
                        band("track", shown, empty: !words.isEmpty).frame(maxWidth: .infinity, alignment: .topLeading)
                        band("support", shown, empty: !words.isEmpty).frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    band("track", shown, empty: !words.isEmpty)
                    band("support", shown, empty: !words.isEmpty)
                }
            }
            if !fresh.isEmpty {
                Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.top, 14)
                Button { tkWithAnimation { showNew.toggle() } } label: {
                    HStack(spacing: 10) {
                        TKIcon(showNew ? "chevron-up" : "chevron-down", size: 14).foregroundStyle(TK.ink3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Band.label("new")).font(TK.Font.label).foregroundStyle(TK.ink)
                            Text("\(fresh.count) · \(Band.rule("new").lowercased())").font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        PeopleStack(ids: fresh.map(\.userId), size: 24, max: 4)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)
                .accessibilityValue(showNew ? "Expanded" : "Collapsed")
                if showNew {
                    LazyVStack(spacing: 6) { ForEach(fresh) { r in TeamPersonRow(record: r) { router.openPerson(r.userId) } } }
                }
            }
            if screen.truncated {
                Text("This workspace has more tasks than one read covers, so the oldest may be missing. Pick fewer boards or a shorter period for exact numbers.")
                    .font(TK.Font.meta).foregroundStyle(TK.warning).padding(10)
                    .background(TK.warningSubtle, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous)).padding(.top, 12)
            }
        }
        .tkCard()
        .onChange(of: query) { limits = [:] }
    }

    /// One band: its colour, name and count, its rule, then its people (two across when `wide` on iPad).
    private func band(_ b: String, _ shown: [TeamScreen.Record], wide: Bool = false, empty: Bool) -> some View {
        let list = shown.filter { $0.band == b }
        let limit = limits[b] ?? (wide ? 6 : 8)
        let cols = wide && hSize == .regular ? [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)] : [GridItem(.flexible())]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(Band.look(b).bar).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                Text(Band.label(b)).font(TK.Font.label).foregroundStyle(TK.ink)
                Text("\(list.count)").font(TK.Font.meta).foregroundStyle(TK.ink3).monospacedDigit()
            }
            .padding(.bottom, 4)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(Band.rule(b)).font(TK.Font.meta).foregroundStyle(TK.ink3).padding(.bottom, 10)
            LazyVGrid(columns: cols, alignment: .leading, spacing: 6) {
                ForEach(list.prefix(limit)) { r in TeamPersonRow(record: r) { router.openPerson(r.userId) } }
            }
            if list.isEmpty {
                Text(empty ? "No one here matches." : b == "support" ? "No one needs support right now." : "No one here.")
                    .font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 14)
            }
            if list.count > limit {
                TKButton("Show \(min(20, list.count - limit)) more of \(list.count - limit)", variant: .subtle, size: .sm) { limits[b] = limit + 20 }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
    }
}

// MARK: - Standup

private struct StandupCard: View {
    let screen: TeamScreen
    @Environment(Router.self) private var router
    @State private var everyone = false
    @State private var query = ""
    @State private var limit = 10

    var body: some View {
        let store = TeamStore.shared
        let words = query.lowercased().split(separator: " ")
        let rows = screen.standup.rows.filter { r in
            let busy = !r.done.isEmpty || !r.dueToday.isEmpty || !r.overdue.isEmpty || !r.blocked.isEmpty
            let name = store.profile(r.userId).name.lowercased()
            return (everyone || !words.isEmpty || busy) && words.allSatisfy { name.contains($0) }
        }
        .sorted { ($0.blocked.count, $0.overdue.count) > ($1.blocked.count, $1.overdue.count) }
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "Standup", note: "\(screen.standup.sinceLabel) done, due today, and what's in the way, for each person.") {
                TKButton(everyone ? "Only people with news" : "Everyone", variant: .subtle, size: .sm) { everyone.toggle() }
            }
            TKSearchField(placeholder: "Search \(screen.standup.rows.count) people", text: $query).padding(.bottom, 10)
            LazyVStack(spacing: 6) {
                ForEach(rows.prefix(limit), id: \.userId) { r in row(r) }
                if rows.isEmpty {
                    Text(words.isEmpty ? "Quiet day: nothing finished, due or stuck yet." : "No one matches.").font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 14)
                }
                if rows.count > limit {
                    TKButton("Show \(min(10, rows.count - limit)) more", variant: .subtle, size: .sm) { limit += 10 }.frame(maxWidth: .infinity)
                }
            }
        }
        .tkCard()
    }

    private func row(_ r: TeamScreen.StandupRow) -> some View {
        let store = TeamStore.shared
        let p = store.profile(r.userId)
        return VStack(alignment: .leading, spacing: 8) {
            Button { router.openPerson(r.userId) } label: {
                HStack(spacing: 8) {
                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 24)
                    Text(p.name).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                    Spacer(minLength: 4)
                    if !r.overdue.isEmpty { Text("\(r.overdue.count) overdue").font(TK.Font.meta).foregroundStyle(TK.danger) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            column(screen.standup.sinceLabel, store.tasks(r.done), empty: "Nothing finished")
            column("Today", store.tasks(r.dueToday + r.overdue), empty: "Nothing due")
            if !r.blocked.isEmpty { column("In the way", store.tasks(r.blocked), empty: "", tone: TK.warning) }
        }
        .padding(10)
        .tkRow()
    }

    private func column(_ label: String, _ tasks: [TeamScreen.TaskRow], empty: String, tone: Color = TK.ink) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(TK.Font.meta).foregroundStyle(TK.ink3).frame(width: 84, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                if tasks.isEmpty { Text(empty).font(TK.Font.meta).foregroundStyle(TK.ink3) }
                ForEach(tasks.prefix(2)) { t in
                    Button(t.title) { router.openTask(t.key) }
                        .font(TK.Font.bodySm).foregroundStyle(tone).lineLimit(1).buttonStyle(.plain)
                }
                if tasks.count > 2 { Text("+\(tasks.count - 2) more").font(TK.Font.meta).foregroundStyle(TK.ink3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Deadlines

private struct DeadlinesCard: View {
    let screen: TeamScreen
    @State private var open: TaskSet?

    var body: some View {
        let store = TeamStore.shared
        let days = screen.deadlines.days
        let total = days.reduce(0) { $0 + $1.tasks.count }
        let peak = max(1, days.map(\.tasks.count).max() ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "Deadlines", note: "\(total) open \(total == 1 ? "task is" : "tasks are") due in the next 2 weeks.") {
                if !screen.deadlines.overdue.isEmpty {
                    TKButton("\(screen.deadlines.overdue.count) overdue", icon: "triangle-alert", variant: .destructiveSubtle, size: .sm) {
                        open = TaskSet(title: "Overdue", tasks: store.tasks(screen.deadlines.overdue))
                    }
                }
            }
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(days.enumerated()), id: \.element.iso) { i, d in
                    Button {
                        open = TaskSet(title: i == 0 ? "Due today" : "Due \(AClock.short(d.iso))", tasks: store.tasks(d.tasks))
                    } label: {
                        VStack(spacing: 5) {
                            Text(d.tasks.isEmpty ? " " : "\(d.tasks.count)").font(TK.Font.of(11, .medium, .caption2)).monospacedDigit()
                                .foregroundStyle(TK.ink)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(i == 0 ? TK.ink : d.weekend ? TK.border : TK.data[1])
                                .frame(width: 14, height: max(d.tasks.isEmpty ? 2 : 6, CGFloat(d.tasks.count) / CGFloat(peak) * 120))
                            Text(i == 0 ? "Now" : String(d.dow.prefix(2))).font(TK.Font.of(10, .regular, .caption2)).foregroundStyle(i == 0 ? TK.ink : TK.ink3).lineLimit(1)
                            Text("\(d.day)").font(TK.Font.of(10, .regular, .caption2)).foregroundStyle(TK.ink3).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity, minHeight: 180, alignment: .bottom)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(d.tasks.isEmpty)
                    .accessibilityLabel("\(i == 0 ? "Today" : "\(d.dow) \(AClock.short(d.iso))"): \(d.tasks.count) due")
                }
            }
        }
        .tkCard()
        .tkSheet(item: $open, title: { $0.title }) { TaskSetList(set: $0) }
    }
}

// MARK: - Blocked and in review

private struct StuckCard: View {
    let screen: TeamScreen
    @State private var tab = "blocked"

    var body: some View {
        let store = TeamStore.shared
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "Blocked and in review", note: "Work waiting on other work, or on someone's sign-off. Nudge sends the assignee a notification.")
            TKSegmented(options: [("blocked", "Blocked \(screen.blocked.count)"), ("review", "In review \(screen.review.count)")], selection: $tab, size: .sm, fullWidth: true)
                .padding(.bottom, 10)
            LazyVStack(spacing: 6) {
                if tab == "blocked" {
                    ForEach(screen.blocked, id: \.task) { x in
                        if let t = store.task(x.task) {
                            TeamTaskLine(task: t, detail: "Waiting on \(x.on.map(\.key).joined(separator: ", ")) · \(store.boardName(t.boardId)) · since \(Date(timeIntervalSince1970: x.since / 1000).formatted(.relative(presentation: .named)))", showsDue: false) {
                                PeopleStack(ids: t.assigneeIds)
                                NudgeButton(task: t)
                            }
                        }
                    }
                    if screen.blocked.isEmpty { empty("Nothing is blocked.") }
                } else {
                    ForEach(screen.review, id: \.task) { x in
                        if let t = store.task(x.task) {
                            TeamTaskLine(task: t, detail: "\(x.list) for \(x.days == 0 ? "under a day" : x.days == 1 ? "1 day" : "\(x.days) days") · \(store.boardName(t.boardId))",
                                         detailTone: x.days >= 5 ? TK.danger : TK.ink3, showsDue: false) {
                                PeopleStack(ids: t.assigneeIds)
                                NudgeButton(task: t)
                            }
                        }
                    }
                    if screen.review.isEmpty { empty("Nothing is waiting in a review list.") }
                }
            }
        }
        .tkCard()
    }

    private func empty(_ s: String) -> some View { Text(s).font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 14) }
}

// MARK: - Missing details

private struct MissingCard: View {
    let screen: TeamScreen
    @State private var tab = "unassigned"
    @State private var limit = 20
    @State private var assigning: TeamScreen.TaskRow?
    @State private var dating: TeamScreen.TaskRow?

    var body: some View {
        let store = TeamStore.shared
        let ids = tab == "unassigned" ? screen.missing.unassigned : screen.missing.noDue
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "Missing details", note: "Open tasks nobody owns, or with no due date. Fix them here; the assignee is notified.")
            TKSegmented(options: [("unassigned", "No one \(screen.missing.unassigned.count)"), ("nodue", "No date \(screen.missing.noDue.count)")],
                        selection: Binding(get: { tab }, set: { tab = $0; limit = 20 }), size: .sm, fullWidth: true)
                .padding(.bottom, 10)
            LazyVStack(spacing: 6) {
                ForEach(store.tasks(Array(ids.prefix(limit)))) { t in
                    TeamTaskLine(task: t, detail: [t.key, store.boardName(t.boardId), t.priority != "none" ? "\(t.priority) priority" : ""].filter { !$0.isEmpty }.joined(separator: " · ")) {
                        if tab == "unassigned" {
                            TKButton("Assign", icon: "user", variant: .secondary, size: .sm) { assigning = t }
                        } else {
                            TKButton("Set date", icon: "calendar", variant: .secondary, size: .sm) { dating = t }
                        }
                    }
                }
                if ids.isEmpty {
                    Text(tab == "unassigned" ? "Every open task has someone." : "Every assigned task has a due date.").font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 14)
                }
                if ids.count > limit {
                    TKButton("Show \(min(20, ids.count - limit)) more of \(ids.count - limit)", variant: .subtle, size: .sm) { limit += 20 }.frame(maxWidth: .infinity)
                }
            }
        }
        .tkCard()
        .tkSheet(item: $assigning, title: { "Assign \($0.key)" }) { t in
            TKPersonPicker(people: store.everyone) { p in store.reassign(t, from: nil, to: p.id) }
        }
        .tkSheet(item: $dating, title: { "Due date for \($0.key)" }) { t in
            TKDatePicker(today: screen.today) { iso in store.setDue(t, iso) }
        }
    }
}

// MARK: - People × boards

private struct GridCard: View {
    let screen: TeamScreen
    @Environment(Router.self) private var router
    @State private var query = ""
    @State private var open: TaskSet?
    private let cell: CGFloat = 40
    private let rowH: CGFloat = 30

    var body: some View {
        let store = TeamStore.shared
        let words = query.lowercased().split(separator: " ")
        // Open tasks per person per board, from each person's open work.
        let rows: [(id: String, open: [TeamScreen.TaskRow])] = screen.standup.rows
            .map { ($0.userId, store.tasks($0.open)) }
            .filter { !$0.1.isEmpty }
            .filter { r in words.allSatisfy { store.profile(r.0).name.lowercased().contains($0) } }
            .sorted { $0.1.count > $1.1.count }
        let boards = screen.boards.filter { $0.open > 0 }
        let peak = max(1, rows.flatMap { r in boards.map { b in r.open.filter { $0.boardId == b.id }.count } }.max() ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "People × boards", note: "Open tasks for each person on each board. Red corners have overdue work; any cell opens its tasks.")
            TKSearchField(placeholder: "Search \(rows.count) people", text: $query).padding(.bottom, 12)
            if boards.isEmpty {
                Text("No open work on these boards.").font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 14)
            } else {
                HStack(alignment: .top, spacing: 6) {
                    // Names stay put; the cells scroll sideways under the board names.
                    VStack(alignment: .leading, spacing: 3) {
                        Color.clear.frame(height: 96)
                        ForEach(rows.prefix(60), id: \.id) { r in
                            let p = store.profile(r.id)
                            Button { router.openPerson(r.id) } label: {
                                HStack(spacing: 6) {
                                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 20)
                                    Text(p.name.split(separator: " ").first.map(String.init) ?? p.name).font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(1)
                                }
                                .frame(width: 96, height: rowH, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .bottom, spacing: 3) {
                                ForEach(boards) { b in
                                    Button { router.openBoard(b.id) } label: {
                                        Text(b.name).font(TK.Font.meta).foregroundStyle(TK.ink2).lineLimit(1)
                                            .fixedSize()
                                            .frame(width: 92, alignment: .leading)
                                            .rotationEffect(.degrees(-90), anchor: .center)
                                            .frame(width: cell, height: 96, alignment: .bottom)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Text("Open").font(TK.Font.meta).foregroundStyle(TK.ink3).frame(width: 36, height: 96, alignment: .bottom)
                            }
                            ForEach(rows.prefix(60), id: \.id) { r in
                                HStack(spacing: 3) {
                                    ForEach(boards) { b in
                                        let tasks = r.open.filter { $0.boardId == b.id }
                                        let overdue = tasks.filter { ($0.dueDate ?? "9999") < screen.today }.count
                                        gridCell(tasks.count, overdue: overdue, peak: peak) {
                                            open = TaskSet(title: "\(store.profile(r.id).name.split(separator: " ").first ?? "") on \(b.name)", tasks: tasks)
                                        }
                                        .accessibilityLabel("\(store.profile(r.id).name), \(b.name): \(tasks.count) open\(overdue > 0 ? ", \(overdue) overdue" : "")")
                                    }
                                    Text("\(r.open.count)").font(TK.Font.labelSm).monospacedDigit().foregroundStyle(TK.ink).frame(width: 36, height: rowH, alignment: .trailing)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .tkCard()
        .tkSheet(item: $open, title: { $0.title }) { TaskSetList(set: $0) }
    }

    @ViewBuilder private func gridCell(_ n: Int, overdue: Int, peak: Int, action: @escaping () -> Void) -> some View {
        if n == 0 {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(TK.page).frame(width: cell, height: rowH)
        } else {
            let mix = 0.18 + Double(n) / Double(peak) * 0.62
            Button(action: action) {
                Text("\(n)").font(TK.Font.labelSm).monospacedDigit()
                    .foregroundStyle(mix > 0.55 ? TK.inkFixed : TK.ink)
                    .frame(width: cell, height: rowH)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(TK.page)
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(TK.data[1].opacity(mix)))
                    }
                    .overlay(alignment: .topTrailing) {
                        if overdue > 0 {
                            Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 9, y: 0)); p.addLine(to: CGPoint(x: 9, y: 9)) }
                                .fill(TK.stateDanger).frame(width: 9, height: 9)
                                .clipShape(UnevenRoundedRectangle(topTrailingRadius: 6))
                        }
                    }
            }
            .buttonStyle(TKPressStyle())
        }
    }
}

// MARK: - Every board

private struct BoardsTableCard: View {
    let screen: TeamScreen
    @Environment(Router.self) private var router
    @State private var sort = "health"
    @State private var sorting = false

    private static let sorts: [(String, String)] = [("health", "Health"), ("name", "Name"), ("open", "Open"), ("overdue", "Overdue"), ("done", "Done, 14 days"), ("blocked", "Blocked"), ("review", "In review"), ("unassigned", "No one")]

    var body: some View {
        let rows = screen.boards.sorted(by: order)
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "All boards", note: "\(rows.count) boards. Health follows the same rules as Every board at a glance.") {
                Button { sorting = true } label: {
                    HStack(spacing: 5) {
                        TKIcon("sliders-horizontal", size: 13)
                        Text(Self.sorts.first { $0.0 == sort }?.1 ?? "Health")
                    }
                    .font(TK.Font.of(12, .medium, .caption))
                    .padding(.horizontal, 10)
                    .frame(minHeight: 28)
                }
                .buttonStyle(TKButtonStyle(variant: .secondary, radius: TK.R.md))
                .accessibilityLabel("Sort boards")
            }
            LazyVStack(spacing: 6) {
                ForEach(rows) { b in
                    Button { router.openBoard(b.id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 22)
                                Text(b.name).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                                Spacer(minLength: 6)
                                HealthTag(status: b.status)
                            }
                            HStack(spacing: 0) {
                                stat(b.open, "open")
                                stat(b.overdue, "overdue", danger: true)
                                stat(b.doneRecent, "done")
                                stat(b.blocked, "blocked")
                                stat(b.review, "review")
                                stat(b.unassigned, "no one")
                            }
                            Text(b.why.joined(separator: " · ")).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(2)
                        }
                        .padding(10)
                        .tkRow()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKPressStyle())
                }
            }
        }
        .tkCard()
        .tkSheet(isPresented: $sorting, title: "Sort boards") {
            VStack(spacing: 0) {
                ForEach(Self.sorts, id: \.0) { s in SortRow(title: s.1, checked: sort == s.0) { sort = s.0 } }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 20)
        }
    }

    /// A menu row that closes the sheet it's in.
    private struct SortRow: View {
        let title: String
        let checked: Bool
        let pick: () -> Void
        @Environment(\.tkDismiss) private var dismiss
        var body: some View { TKMenuRow(title: title, checked: checked) { pick(); dismiss() } }
    }

    private func stat(_ n: Int, _ label: String, danger: Bool = false) -> some View {
        VStack(spacing: 1) {
            Text("\(n)").font(TK.Font.of(14, .medium, .subheadline)).monospacedDigit().foregroundStyle(danger && n > 0 ? TK.danger : n > 0 ? TK.ink : TK.ink3)
            Text(label).font(TK.Font.of(10, .regular, .caption2)).foregroundStyle(TK.ink3).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private func order(_ a: TeamScreen.Board, _ b: TeamScreen.Board) -> Bool {
        switch sort {
        case "name": return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        case "open": return a.open > b.open
        case "overdue": return a.overdue > b.overdue
        case "done": return a.doneRecent > b.doneRecent
        case "blocked": return a.blocked > b.blocked
        case "review": return a.review > b.review
        case "unassigned": return a.unassigned > b.unassigned
        default: return (Health.look(a.status).rank, -a.overdue) < (Health.look(b.status).rank, -b.overdue)
        }
    }
}

// MARK: - Logged time vs estimate

private struct TimeEstimateCard: View {
    let screen: TeamScreen
    @Environment(Router.self) private var router

    var body: some View {
        let store = TeamStore.shared
        let rows = screen.records.filter { $0.estimated > 0 }.map { ($0, $0.logged / $0.estimated) }.sorted { $0.1 > $1.1 }
        let top = max(1.5, rows.map(\.1).max() ?? 1.5)
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "Logged time vs estimate", note: "Tasks finished in the last \(store.periodLabel) that had an estimate and logged time. The line marks the estimate.")
            if rows.isEmpty {
                Text("No finished tasks with both an estimate and logged time in this period.").font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 14)
            }
            LazyVStack(spacing: 2) {
                ForEach(rows, id: \.0.userId) { r, ratio in
                    let p = store.profile(r.userId)
                    let over = ratio > 1.25
                    Button { router.openPerson(r.userId) } label: {
                        HStack(spacing: 10) {
                            Avatar(name: p.name, color: p.color, image: p.avatar, size: 20)
                            Text(p.name).font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(1).frame(width: 96, alignment: .leading)
                            TKBar(fraction: ratio / top, color: over ? TK.stateWarning : TK.data[2], marker: 1 / top)
                            Text("\(fmtMinutes(r.logged)) / \(fmtMinutes(r.estimated))").font(TK.Font.meta).monospacedDigit()
                                .foregroundStyle(over ? TK.warning : TK.ink2).frame(width: 78, alignment: .trailing)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(p.name): \(fmtMinutes(r.logged)) logged of \(fmtMinutes(r.estimated)) estimated")
                }
            }
        }
        .tkCard()
    }
}

// MARK: - Board filter

/// Which boards the Team page covers (none ticked = all), from the boards you can see.
struct TeamBoardPicker: View {
    @Binding var selection: Set<String>
    @State private var query = ""

    var body: some View {
        let boards = (AppState.shared.home?.boards ?? []).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let shown = query.isEmpty ? boards : boards.filter { $0.name.lowercased().contains(query.lowercased()) }
        VStack(spacing: 8) {
            TKSearchField(placeholder: "Find a board", text: $query).padding(.horizontal, 16).padding(.top, 8)
            ScrollView {
                LazyVStack(spacing: 0) {
                    TKMenuRow(icon: "layout-grid", title: "All boards", detail: "\(boards.count) boards", checked: selection.isEmpty) { selection = [] }
                    ForEach(shown) { b in
                        Button {
                            Haptics.select()
                            if selection.contains(b.id) { selection.remove(b.id) } else { selection.insert(b.id) }
                        } label: {
                            HStack(spacing: 10) {
                                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 24)
                                Text(b.name).font(TK.Font.of(14, .regular, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                                Spacer()
                                if selection.contains(b.id) { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 46)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(TKRowPressStyle())
                        .accessibilityAddTraits(selection.contains(b.id) ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 20)
            }
            .frame(maxHeight: 460)
        }
    }
}
