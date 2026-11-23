import Charts
import SwiftUI
import TaskeniKit

/// Team monitoring (owners and admins; members see their own record): People, Today, Boards and
/// Insights, for a period and a set of boards, with Keni AI's briefing. Tapping a person opens
/// their 1:1 page (`Route.person`).
struct TeamView: View {
    @State private var query = ""
    @State private var showBoards = false
    @Environment(\.dynamicTypeSize) private var type

    private var store: TeamStore { .shared }
    private var router: Router { AppState.shared.router }

    var body: some View {
        TeamPage(maxWidth: 1360) {
            content
        }
        .navigationTitle("Team")
        .toolbar { TeamFilterMenu(showBoards: $showBoards) }
        .safeAreaBar(edge: .top) {
            if store.screen?.manager == true { tabPicker }
        }
        .searchable(text: $query, prompt: Text("Search people"))
        .refreshable { await TeamActions.load(force: true) }
        .task(id: AccountStore.shared.wsId) { await TeamActions.load(force: false) }
        #if DEBUG
        // `--team-tab today|boards|insights` (with `--demo-data`): opens a tab for screenshots.
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if AppState.shared.isDemo, let i = args.firstIndex(of: "--team-tab"), i + 1 < args.count { router.teamTab = args[i + 1] }
        }
        #endif
        .sheet(isPresented: $showBoards) {
            TeamBoardsSheet(boards: TeamFilterMenu.boardItems, selected: store.boards) { store.boards = $0 }
        }
        .workspaceRootToolbar(.team)
    }

    private var tab: Binding<String> {
        Binding(get: { router.teamTab }, set: { new in Motion.perform { router.teamTab = new } })
    }

    @ViewBuilder private var tabOptions: some View {
        Text("People").tag("people")
        Text("Today").tag("today")
        Text("Boards").tag("boards")
        Text("Insights").tag("insights")
    }

    private var tabPicker: some View {
        Group {
            if type.isAccessibilitySize {
                Picker("Section", selection: tab) { tabOptions }.pickerStyle(.menu)
            } else {
                Picker("Section", selection: tab) { tabOptions }.pickerStyle(.segmented)
            }
        }
        .labelsHidden()
        .padding(.horizontal, Metrics.pageMargin)
        .padding(.bottom, 8)
        .frame(maxWidth: 600)
        .accessibilityIdentifier("team.tabs")
    }

    @ViewBuilder private var content: some View {
        if let screen = store.screen {
            if screen.manager {
                header(screen)
                if let b = store.briefing { TeamBriefingCard(briefing: b) }
                switch router.teamTab {
                case "today": TeamTodayTab(screen: screen, query: query)
                case "boards": TeamBoardsTab(screen: screen)
                case "insights": TeamInsightsTab(screen: screen)
                default: TeamPeopleTab(screen: screen, query: query)
                }
            } else {
                TeamMemberCard(screen: screen)
            }
        } else if let error = store.error {
            EmptyState(String(localized: "Couldn't Load the Team Page"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await TeamActions.load(force: true) } }.buttonStyle(.bordered)
            }
            .frame(minHeight: 400)
        } else {
            TeamSkeleton()
        }
    }

    private func header(_ screen: TeamScreen) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                scopeText
                Spacer(minLength: 8)
                if screen.aiOn { TeamBriefButton() }
            }
            VStack(alignment: .leading, spacing: 8) {
                scopeText
                if screen.aiOn { TeamBriefButton() }
            }
        }
    }

    private var scopeText: some View {
        Text("Last \(store.periodLabel) · \(TeamBoardsSheet.label(store.boards, names: TeamFilterMenu.boardNames))")
            .font(.subheadline)
            .foregroundStyle(Palette.secondary)
    }
}

// MARK: - Toolbar, briefing, loading

/// The period and the boards the Team pages cover, in one toolbar menu.
struct TeamFilterMenu: ToolbarContent {
    @Binding var showBoards: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker("Period", selection: Binding(get: { TeamStore.shared.days }, set: { TeamStore.shared.days = $0 })) {
                    ForEach(TeamStore.periods, id: \.days) { p in Text("Last \(p.label)").tag(p.days) }
                }
                Button { showBoards = true } label: {
                    Label("Boards: \(TeamBoardsSheet.label(TeamStore.shared.boards, names: Self.boardNames))", lucide: "columns-3")
                }
            } label: {
                Label("Period and Boards", lucide: "sliders-horizontal")
            }
            .accessibilityIdentifier("team.filters")
        }
    }

    static var boardItems: [TeamBoardsSheet.Item] {
        let state = AppState.shared
        let fromScreen = TeamStore.shared.screen?.boards.map { TeamBoardsSheet.Item(id: $0.id, name: $0.name, icon: $0.icon, color: $0.colorHex) } ?? []
        let fromHome = state.boards.map { TeamBoardsSheet.Item(id: $0.id, name: $0.name, icon: $0.icon, color: $0.colorHex) }
        var seen = Set<String>()
        return (fromHome + fromScreen).filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static var boardNames: [String: String] {
        Dictionary(boardItems.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    }
}

private struct TeamBriefButton: View {
    var body: some View {
        let busy = TeamStore.shared.briefingBusy
        Button {
            Task { await TeamActions.brief() }
        } label: {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.small) } else { KeniMark(size: 18) }
                Text(busy ? "Writing…" : "Brief Me")
            }
            .frame(minHeight: 32)
        }
        .buttonStyle(.bordered)
        .disabled(busy)
        .accessibilityIdentifier("team.brief")
    }
}

/// Keni AI's briefing: points with links to the people and boards they mention.
struct TeamBriefingCard: View {
    let briefing: TeamBriefing

    var body: some View {
        let store = TeamStore.shared
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Keni's Briefing", icon: "keni-ai") {
                Button { Motion.perform { TeamStore.shared.clearBriefing() } } label: {
                    Image(lucide: "x", size: 16).frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Close the briefing")
            }
            if briefing.points.isEmpty {
                Text("Nothing stands out right now.").foregroundStyle(Palette.secondary)
            }
            ForEach(Array(briefing.points.enumerated()), id: \.offset) { _, p in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(Palette.secondary)
                        Text(p.text).font(.body).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    let refs = p.refs.prefix(5).compactMap { ref -> (String, String, Bool)? in
                        if store.person(ref) != nil { return (ref, TeamFormat.first(store.profile(ref).name), true) }
                        if let b = store.board(ref) { return (ref, b.name, false) }
                        return nil
                    }
                    if !refs.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(refs, id: \.0) { id, name, isPerson in
                                Button(name) {
                                    if isPerson { AppState.shared.router.openPerson(id) } else { AppState.shared.router.openBoard(id) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .padding(.leading, 16)
                    }
                }
            }
            TeamCaption("Written by Keni AI from the numbers on this page. Check before acting on it.")
        }
        .card()
    }
}

private struct TeamSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ProgressView()
                Text("Working out everyone's track record…").font(.subheadline).foregroundStyle(Palette.secondary)
            }
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: 12) {
                    Circle().fill(Palette.raised).frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Someone on the team").font(.subheadline)
                        Text("80% on time · 1 overdue").font(.footnote)
                    }
                    Spacer()
                }
                .redacted(reason: .placeholder)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// A member's own record (members don't see the team).
private struct TeamMemberCard: View {
    let screen: TeamScreen
    var body: some View {
        let store = TeamStore.shared
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Your Track Record")
            TeamCaption("Last \(store.periodLabel)")
            if let r = store.record(screen.me) {
                let p = store.profile(screen.me)
                HStack(spacing: 12) {
                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(TeamBand.label(r.band)).font(.headline)
                        Text(r.reason).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    TeamBandTag(band: r.band)
                }
            } else {
                TeamEmptyLine("Nothing due in this period yet.")
            }
        }
        .card()
    }
}

// MARK: - People

private struct TeamPeopleTab: View {
    let screen: TeamScreen
    let query: String
    @State private var showNew = false

    var body: some View {
        let shown = screen.records.filter { r in
            let p = TeamStore.shared.person(r.userId)
            return TeamFormat.matches(query, (p?.name ?? "") + " " + (p?.title ?? ""))
        }
        let by = Dictionary(grouping: shown, by: \.band)
        VStack(alignment: .leading, spacing: 4) {
            CardHeader("People")
            TeamCaption("Tasks due in the last \(TeamStore.shared.periodLabel). Each person's own tasks: how many were finished on time, and what is overdue now. Tasks with no due date don't count.")
        }
        .padding(.horizontal, 4)
        TeamBandCard(band: "great", records: by["great"] ?? [], query: query, columns: true)
        TeamPair {
            TeamBandCard(band: "track", records: by["track"] ?? [], query: query)
        } trailing: {
            TeamBandCard(band: "support", records: by["support"] ?? [], query: query)
        }
        if let fresh = by["new"], !fresh.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DisclosureGroup(isExpanded: $showNew.motion()) {
                    VStack(spacing: 0) {
                        ForEach(fresh) { r in
                            TeamDivider()
                            TeamPersonRow(record: r)
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Not enough to judge · \(fresh.count)").font(.headline).foregroundStyle(Palette.ink)
                            Text(TeamBand.rule("new")).font(.footnote).foregroundStyle(Palette.secondary)
                        }
                        Spacer(minLength: 4)
                        AvatarStack(names: fresh.prefix(4).map { TeamStore.shared.profile($0.userId).name }, size: 24)
                    }
                    .frame(minHeight: Metrics.touch)
                }
                .tint(Palette.secondary)
            }
            .card()
        }
        if screen.truncated {
            Label("This workspace has more tasks than one read covers, so the oldest may be missing. Pick fewer boards or a shorter period for exact numbers.", lucide: "triangle-alert")
                .font(.footnote)
                .foregroundStyle(Palette.warning)
        }
    }
}

/// One band ("Doing great"): its rule, its people and "Show more".
private struct TeamBandCard: View {
    let band: String
    let records: [TeamScreen.Record]
    let query: String
    var columns = false
    @State private var limit: Int?
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let start = band == "great" ? 6 : 8
        let n = limit ?? start
        let shown = Array(records.prefix(n))
        let look = TeamBand.look(band)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(look.bar).frame(width: 8, height: 8)
                Text(TeamBand.label(band)).font(.headline).foregroundStyle(Palette.ink)
                Text("\(records.count)").font(.headline).foregroundStyle(Palette.secondary).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(TeamBand.rule(band)).font(.footnote).foregroundStyle(Palette.secondary).padding(.top, 2).padding(.bottom, 6)
            if records.isEmpty {
                TeamEmptyLine(!query.isEmpty ? String(localized: "No one here matches.") : band == "support" ? String(localized: "No one needs support right now.") : String(localized: "No one here."))
            } else if columns && hSize == .regular && !type.isAccessibilitySize {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], spacing: 0) {
                    ForEach(shown) { r in
                        VStack(spacing: 0) { TeamDivider(); TeamPersonRow(record: r) }
                    }
                }
            } else {
                ForEach(shown) { r in
                    TeamDivider()
                    TeamPersonRow(record: r)
                }
            }
            if records.count > n {
                TeamDivider()
                TeamMoreButton(String(localized: "Show \(min(20, records.count - n)) More of \(records.count - n)")) { limit = n + 20 }
            }
        }
        .card()
        .onChange(of: query) { limit = nil }
    }
}

/// A person in the ranking: photo, name, why they're in their band and their on-time rate.
struct TeamPersonRow: View {
    let record: TeamScreen.Record
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let p = TeamStore.shared.profile(record.userId)
        let rate = record.rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
        Button {
            AppState.shared.router.openPerson(record.userId)
        } label: {
            HStack(spacing: 12) {
                Avatar(name: p.name, color: p.color, image: p.avatar, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                    Text(record.reason).font(.footnote).foregroundStyle(Palette.secondary).lineLimit(type.isAccessibilitySize ? nil : 2)
                    if type.isAccessibilitySize { rateView(rate) }
                }
                Spacer(minLength: 8)
                if !type.isAccessibilitySize { rateView(rate) }
                Image(lucide: "chevron-right", size: 14).foregroundStyle(Palette.tertiary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.teamRow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(p.name), \(record.reason)")
        .accessibilityValue(record.rate == nil ? "" : String(localized: "\(rate) on time, \(record.onTime) of \(record.due)"))
        .accessibilityHint(String(localized: "Opens \(p.name)'s 1:1 page"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("team.person.\(record.userId)")
    }

    private func rateView(_ rate: String) -> some View {
        VStack(alignment: type.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
            Text(rate).font(.bigNumber(.title3)).monospacedDigit()
                .foregroundStyle(record.overdueNow >= 3 ? Palette.danger : Palette.ink)
            Text(record.due > 0 ? String(localized: "\(record.onTime) of \(record.due)") : String(localized: "on time"))
                .font(.caption).foregroundStyle(Palette.secondary)
        }
    }
}

// MARK: - Today

private struct TeamTodayTab: View {
    let screen: TeamScreen
    let query: String

    var body: some View {
        TeamPair {
            TeamStandupCard(screen: screen, query: query)
        } trailing: {
            TeamDeadlinesCard(screen: screen)
        }
        TeamPair {
            TeamStuckCard(screen: screen)
        } trailing: {
            TeamMissingCard(screen: screen)
        }
    }
}

private struct TeamStandupCard: View {
    let screen: TeamScreen
    let query: String
    @AppStorage("team.standupEveryone") private var everyone = false
    @State private var limit = 10

    var body: some View {
        let store = TeamStore.shared
        let rows = screen.standup.rows.filter { r in
            let news = !(r.done.isEmpty && r.dueToday.isEmpty && r.overdue.isEmpty && r.blocked.isEmpty)
            return (everyone || !query.isEmpty || news) && TeamFormat.matches(query, store.profile(r.userId).name)
        }
        .sorted { ($0.blocked.count, $0.overdue.count) > ($1.blocked.count, $1.overdue.count) }
        VStack(alignment: .leading, spacing: 0) {
            CardHeader("Standup") {
                Menu {
                    Picker("Show", selection: $everyone) {
                        Text("Only People with News").tag(false)
                        Text("Everyone").tag(true)
                    }
                } label: {
                    Text(everyone ? "Everyone" : "With News").font(.subheadline)
                }
                .menuIndicator(.visible)
                .frame(minHeight: Metrics.touch)
            }
            TeamCaption("\(screen.standup.sinceLabel) done, due today, and what's in the way, for each person.").padding(.bottom, 6)
            if rows.isEmpty {
                TeamEmptyLine(query.isEmpty ? String(localized: "Quiet day: nothing finished, due or stuck yet.") : String(localized: "No one matches."))
            }
            ForEach(rows.prefix(limit), id: \.userId) { r in
                TeamDivider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        TeamPersonButton(userId: r.userId)
                        Spacer()
                        if !r.overdue.isEmpty {
                            Text("\(r.overdue.count) overdue").font(.footnote.weight(.semibold)).foregroundStyle(Palette.danger)
                        }
                    }
                    TeamStandupLine(label: screen.standup.sinceLabel, ids: r.done, empty: String(localized: "Nothing finished"))
                    TeamStandupLine(label: String(localized: "Today"), ids: r.dueToday + r.overdue, empty: String(localized: "Nothing due"))
                    if !r.blocked.isEmpty {
                        TeamStandupLine(label: String(localized: "In the way"), ids: r.blocked, empty: "", tone: Palette.warning)
                    }
                }
                .padding(.vertical, 6)
            }
            if rows.count > limit {
                TeamDivider()
                TeamMoreButton(String(localized: "Show \(min(10, rows.count - limit)) More")) { limit += 10 }
            }
        }
        .card()
    }
}

/// "Today: Write the launch brief, Review pricing +1 more".
struct TeamStandupLine: View {
    let label: String
    let ids: [String]
    let empty: String
    var tone: Color = Palette.secondary
    var max = 2
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let tasks = TeamStore.shared.tasks(ids)
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            Text(label).font(.footnote.weight(.semibold)).foregroundStyle(tone)
                .frame(width: type.isAccessibilitySize ? nil : 86, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                if tasks.isEmpty {
                    Text(empty).font(.footnote).foregroundStyle(Palette.tertiary).frame(minHeight: 28, alignment: .leading)
                }
                ForEach(tasks.prefix(max)) { t in
                    Button { AppState.shared.router.openTask(t.key) } label: {
                        Text(t.title).font(.footnote).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(label): \(t.title)")
                }
                if tasks.count > max {
                    Text("+\(tasks.count - max) more").font(.caption).foregroundStyle(Palette.secondary)
                }
            }
        }
    }
}

private struct TeamDeadlinesCard: View {
    let screen: TeamScreen
    @State private var picked: String?
    @State private var open: TeamTaskSet?

    var body: some View {
        let store = TeamStore.shared
        let days = screen.deadlines.days
        VStack(alignment: .leading, spacing: 8) {
            CardHeader("Deadlines") {
                if !screen.deadlines.overdue.isEmpty {
                    Button {
                        open = TeamTaskSet(title: String(localized: "Overdue"), tasks: store.tasks(screen.deadlines.overdue))
                    } label: {
                        Label("\(screen.deadlines.overdue.count) Overdue", lucide: "triangle-alert").font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .tint(Palette.danger)
                }
            }
            TeamCaption("Due in the next 2 weeks. Tap a day to see its tasks.")
            Chart(days) { d in
                BarMark(x: .value("Day", d.iso), y: .value("Due", d.tasks.count))
                    .foregroundStyle(d.iso == days.first?.iso ? Palette.ink : d.weekend ? Palette.tertiary.opacity(0.5) : Palette.data[1])
                    .cornerRadius(4)
                    .annotation(position: .top, spacing: 2) {
                        if !d.tasks.isEmpty { Text("\(d.tasks.count)").font(.caption2).monospacedDigit().foregroundStyle(Palette.secondary) }
                    }
                    .accessibilityLabel(d.iso == days.first?.iso ? String(localized: "Today") : "\(d.dow) \(AClock.short(d.iso))")
                    .accessibilityValue(String(localized: "\(d.tasks.count) due"))
            }
            .chartXAxis {
                AxisMarks(values: days.map(\.iso)) { v in
                    AxisValueLabel {
                        if let iso = v.as(String.self), let d = days.first(where: { $0.iso == iso }) {
                            VStack(spacing: 0) {
                                Text(iso == days.first?.iso ? String(localized: "Now") : String(d.dow.prefix(2)))
                                Text("\(d.day)").monospacedDigit()
                            }
                            .font(.caption2)
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .chartXSelection(value: $picked)
            .frame(height: 180)
            .onChange(of: picked) { _, iso in
                guard let iso, let d = days.first(where: { $0.iso == iso }), !d.tasks.isEmpty else { return }
                open = TeamTaskSet(title: iso == days.first?.iso ? String(localized: "Due Today") : String(localized: "Due \(AClock.short(iso))"), tasks: store.tasks(d.tasks))
                picked = nil
            }
        }
        .card()
        .sheet(item: $open) { TeamTaskSetSheet(set: $0, today: screen.today) }
    }
}

private struct TeamStuckCard: View {
    let screen: TeamScreen
    @State private var tab = "blocked"

    var body: some View {
        let store = TeamStore.shared
        VStack(alignment: .leading, spacing: 8) {
            CardHeader("Blocked and in Review")
            TeamCaption("Work waiting on other work or on a sign-off. Nudge notifies the assignee.")
            Picker("Show", selection: $tab) {
                Text("Blocked \(screen.blocked.count)").tag("blocked")
                Text("In Review \(screen.review.count)").tag("review")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            VStack(spacing: 0) {
                if tab == "blocked" {
                    if screen.blocked.isEmpty { TeamEmptyLine("Nothing is blocked.") }
                    ForEach(screen.blocked, id: \.task) { x in
                        if let t = store.task(x.task) {
                            TeamTaskLine(t, detail: String(localized: "Waiting on \(x.on.map(\.key).joined(separator: ", ")) · \(store.boardName(t.boardId)) · since \(RelTime.text(x.since))"), today: screen.today) {
                                TeamStuckTrailing(task: t)
                            }
                            TeamDivider()
                        }
                    }
                } else {
                    if screen.review.isEmpty { TeamEmptyLine("Nothing is waiting in a review list.") }
                    ForEach(screen.review, id: \.task) { x in
                        if let t = store.task(x.task) {
                            let age = x.days < 1 ? String(localized: "under a day") : x.days == 1 ? String(localized: "1 day") : String(localized: "\(x.days) days")
                            TeamTaskLine(t, detail: String(localized: "\(x.list) for \(age) · \(store.boardName(t.boardId))"), detailTone: x.days >= 5 ? Palette.danger : Palette.secondary, today: screen.today) {
                                TeamStuckTrailing(task: t)
                            }
                            TeamDivider()
                        }
                    }
                }
            }
        }
        .card()
    }
}

private struct TeamStuckTrailing: View {
    let task: TeamScreen.TaskRow
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if !type.isAccessibilitySize {
            AvatarStack(names: task.assigneeIds.map { TeamStore.shared.profile($0).name }, size: 22)
        }
        TeamNudgeButton(task: task)
    }
}

private struct TeamMissingCard: View {
    let screen: TeamScreen
    @State private var tab = "unassigned"
    @State private var limit = 20
    @State private var assigning: TeamScreen.TaskRow?
    @State private var dating: TeamScreen.TaskRow?

    var body: some View {
        let store = TeamStore.shared
        let ids = tab == "unassigned" ? screen.missing.unassigned : screen.missing.noDue
        let tasks = store.tasks(ids)
        VStack(alignment: .leading, spacing: 8) {
            CardHeader("Missing Details")
            TeamCaption("Open tasks with no owner or no due date.")
            Picker("Show", selection: $tab) {
                Text("No One \(screen.missing.unassigned.count)").tag("unassigned")
                Text("No Date \(screen.missing.noDue.count)").tag("nodate")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: tab) { limit = 20 }
            VStack(spacing: 0) {
                if tasks.isEmpty {
                    TeamEmptyLine(tab == "unassigned" ? String(localized: "Every open task has someone.") : String(localized: "Every assigned task has a due date."))
                }
                ForEach(tasks.prefix(limit)) { t in
                    let p = Palette.priority(t.priority)
                    TeamTaskLine(t, detail: "\(t.key) · \(store.boardName(t.boardId))" + (t.priority == "none" ? "" : " · " + String(localized: "\(p.label) priority")), today: screen.today) {
                        if tab == "unassigned" {
                            Button { assigning = t } label: { Image(lucide: "user-plus", size: 18).frame(minWidth: Metrics.touch, minHeight: Metrics.touch) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(String(localized: "Assign \(t.key)"))
                        } else {
                            Button { dating = t } label: { Image(lucide: "calendar", size: 18).frame(minWidth: Metrics.touch, minHeight: Metrics.touch) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(String(localized: "Set a due date for \(t.key)"))
                        }
                    }
                    TeamDivider()
                }
                if tasks.count > limit {
                    TeamMoreButton(String(localized: "Show \(min(20, tasks.count - limit)) More of \(tasks.count - limit)")) { limit += 20 }
                }
            }
        }
        .card()
        .sheet(item: $assigning) { t in
            PeoplePickerSheet(title: String(localized: "Assign \(t.key)"), people: store.everyone, selected: [], multiple: false) { ids in
                if let to = ids.first { TeamActions.reassign(t, from: nil, to: to) }
            }
        }
        .sheet(item: $dating) { t in
            DatePickerSheet(title: String(localized: "Due Date for \(t.key)"), day: nil, today: screen.today, allowsTime: false) { day, _ in
                if let day { TeamActions.setDue(t, day) }
            }
        }
    }
}

// MARK: - Boards

private struct TeamBoardsTab: View {
    let screen: TeamScreen
    var body: some View {
        TeamBoardsTableCard(screen: screen)
        TeamGridCard(screen: screen)
    }
}

private struct TeamBoardsTableCard: View {
    let screen: TeamScreen
    @AppStorage("team.boardSort") private var sort = "health"

    private static let sorts: [(String, LocalizedStringKey)] = [
        ("health", "Health"), ("name", "Name"), ("open", "Open"), ("overdue", "Overdue"), ("done", "Done, 14 Days"),
        ("blocked", "Blocked"), ("review", "In Review"), ("unassigned", "No One"),
    ]

    var body: some View {
        let boards = screen.boards.sorted { a, b in
            switch sort {
            case "name": return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            case "open": return a.open > b.open
            case "overdue": return a.overdue > b.overdue
            case "done": return a.doneRecent > b.doneRecent
            case "blocked": return a.blocked > b.blocked
            case "review": return a.review > b.review
            case "unassigned": return a.unassigned > b.unassigned
            default: return (TeamHealth.look(a.status).rank, -a.overdue) < (TeamHealth.look(b.status).rank, -b.overdue)
            }
        }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("All Boards").font(.headline).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                Menu {
                    Picker("Sort By", selection: $sort) {
                        ForEach(Self.sorts, id: \.0) { Text($0.1).tag($0.0) }
                    }
                } label: {
                    Label("Sort Boards", lucide: "arrow-up-down").labelStyle(.iconOnly)
                        .frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                }
                .accessibilityLabel("Sort boards")
            }
            if boards.isEmpty { TeamEmptyLine("No boards yet.") }
            ForEach(boards) { b in
                TeamDivider()
                Button { AppState.shared.router.openBoard(b.id) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 32)
                        VStack(alignment: .leading, spacing: 4) {
                            ViewThatFits(in: .horizontal) {
                                HStack { name(b); TeamHealthTag(status: b.status) }
                                VStack(alignment: .leading, spacing: 4) { name(b); TeamHealthTag(status: b.status) }
                            }
                            Text(stats(b)).font(.footnote).foregroundStyle(Palette.secondary).monospacedDigit()
                            if !b.why.isEmpty {
                                Text(b.why.joined(separator: " · ")).font(.footnote).foregroundStyle(b.status == "risk" ? Palette.danger : Palette.warning)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(lucide: "chevron-right", size: 14).foregroundStyle(Palette.tertiary).padding(.top, 8)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.teamRow)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens the board")
            }
        }
        .card()
    }

    private func name(_ b: TeamScreen.Board) -> some View {
        Text(b.name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
    }

    private func stats(_ b: TeamScreen.Board) -> String {
        [String(localized: "\(b.open) open"), String(localized: "\(b.overdue) overdue"), String(localized: "\(b.doneRecent) done"),
         String(localized: "\(b.blocked) blocked"), String(localized: "\(b.review) in review"), String(localized: "\(b.unassigned) with no one")]
            .joined(separator: " · ")
    }
}

/// People × boards: how many open tasks each person has on each board; a red corner marks
/// overdue work.
private struct TeamGridCard: View {
    let screen: TeamScreen
    @State private var open: TeamTaskSet?

    var body: some View {
        let openTasks = screen.tasks.filter { !$0.done }
        let boards = screen.boards.filter { $0.open > 0 }
        let people = screen.people.map { p in (p, openTasks.filter { $0.assigneeIds.contains(p.id) }) }
            .filter { !$0.1.isEmpty }
            .sorted { $0.1.count > $1.1.count }
            .prefix(60)
        let peak = max(1, people.flatMap { p in boards.map { b in p.1.filter { $0.boardId == b.id }.count } }.max() ?? 1)
        VStack(alignment: .leading, spacing: 8) {
            CardHeader("People × Boards")
            TeamCaption("Open tasks. Red corners have overdue work.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(boards) { b in
                    HStack(spacing: 6) {
                        BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 20)
                        Text(b.name).font(.footnote).foregroundStyle(Palette.secondary)
                    }
                }
            }
            .accessibilityHidden(true)
            if people.isEmpty || boards.isEmpty {
                TeamEmptyLine("No open work on these boards.")
            } else {
                HStack(alignment: .top, spacing: 0) {
                    // Frozen names.
                    VStack(alignment: .leading, spacing: 4) {
                        Color.clear.frame(height: 44)
                        ForEach(Array(people), id: \.0.id) { p, _ in
                            Button { AppState.shared.router.openPerson(p.id) } label: {
                                Text(TeamFormat.first(p.name)).font(.footnote.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(1)
                                    .frame(width: 88, height: 40, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(String(localized: "Opens \(p.name)'s 1:1 page"))
                        }
                    }
                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .bottom, spacing: 4) {
                                ForEach(boards) { b in
                                    Button { AppState.shared.router.openBoard(b.id) } label: {
                                        BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 28)
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(b.name)
                                    .accessibilityHint("Opens the board")
                                    .help(b.name)
                                }
                                Text("Open").font(.caption.weight(.semibold)).foregroundStyle(Palette.secondary).frame(width: 44, height: 44)
                            }
                            ForEach(Array(people), id: \.0.id) { p, mine in
                                HStack(spacing: 4) {
                                    ForEach(boards) { b in
                                        let here = mine.filter { $0.boardId == b.id }
                                        let late = here.contains { ($0.dueDate ?? "9999") < screen.today }
                                        Button {
                                            open = TeamTaskSet(title: String(localized: "\(TeamFormat.first(p.name)) on \(b.name)"), tasks: here)
                                        } label: {
                                            Text(here.isEmpty ? "" : "\(here.count)").font(.footnote.weight(.medium)).monospacedDigit()
                                                .foregroundStyle(Palette.inkFixed)
                                                .frame(width: 44, height: 40)
                                                .background(Palette.data[1].opacity(here.isEmpty ? 0.08 : 0.25 + Double(here.count) / Double(peak) * 0.75), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                .overlay(alignment: .topTrailing) {
                                                    if late { TeamCorner().fill(Palette.danger).frame(width: 10, height: 10).padding(2) }
                                                }
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(here.isEmpty)
                                        .accessibilityLabel("\(p.name), \(b.name): \(here.count) open" + (late ? String(localized: ", some overdue") : ""))
                                    }
                                    Text("\(mine.count)").font(.footnote.weight(.semibold)).monospacedDigit().frame(width: 44, height: 40)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .card()
        .sheet(item: $open) { TeamTaskSetSheet(set: $0, today: screen.today) }
    }
}

private struct TeamCorner: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Insights

private struct TeamInsightsTab: View {
    let screen: TeamScreen
    var body: some View {
        TeamTimeCard(screen: screen)
        AnalyticsCards(showsScope: false)
    }
}

/// Logged time against estimates, per person.
private struct TeamTimeCard: View {
    let screen: TeamScreen
    var body: some View {
        let rows = screen.records.filter { $0.estimated > 0 }.sorted { $0.logged / $0.estimated > $1.logged / $1.estimated }
        let top = max(1.5, rows.map { $0.logged / $0.estimated }.max() ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            CardHeader("Logged Time vs Estimate")
            TeamCaption("Finished in the last \(TeamStore.shared.periodLabel): tasks with an estimate and logged time. The line marks the estimate.").padding(.bottom, 6)
            if rows.isEmpty { TeamEmptyLine("No finished tasks with both an estimate and logged time in this period.") }
            ForEach(rows) { r in
                let p = TeamStore.shared.profile(r.userId)
                let ratio = r.logged / r.estimated
                TeamDivider()
                Button { AppState.shared.router.openPerson(r.userId) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Avatar(name: p.name, color: p.color, image: p.avatar, size: 24)
                            Text(p.name).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(TeamFormat.minutes(r.logged)) / \(TeamFormat.minutes(r.estimated))").font(.footnote).monospacedDigit()
                                .foregroundStyle(ratio > 1.25 ? Palette.warning : Palette.secondary)
                        }
                        TeamBar(fraction: ratio / top, color: ratio > 1.25 ? Palette.data[3] : Palette.data[1], marker: 1 / top)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.teamRow)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(p.name)
                .accessibilityValue(String(localized: "Logged \(TeamFormat.minutes(r.logged)) of \(TeamFormat.minutes(r.estimated)) estimated"))
                .accessibilityAddTraits(.isButton)
            }
        }
        .card()
    }
}

// MARK: - Workspace pages' root toolbar

extension View {
    /// On iPad the workspace pages are sidebar tabs, so they get the root toolbar (Keni AI, New
    /// Task, your account) like every tab's first page. On iPhone they're pushed from Home.
    func workspaceRootToolbar(_ section: AppSection) -> some View { modifier(TeamRootToolbar(section: section)) }
}

private struct TeamRootToolbar: ViewModifier {
    let section: AppSection
    func body(content: Content) -> some View {
        if AppState.shared.router.wide {
            content.rootToolbar(section)
        } else {
            content
        }
    }
}
