import Charts
import SwiftUI
import TaskeniKit

/// Team monitoring (owners and admins; members see their own record): People, Today, Boards and
/// Insights for a period and a set of boards, with Keni AI's briefing. The tabs, the period and
/// the boards are in the toolbar. People is a sortable table; a person opens their 1:1 page.
struct TeamView: View {
    @State private var query = ""
    @State private var showScope = false
    @Environment(Router.self) private var router

    private var store: TeamStore { .shared }

    var body: some View {
        content
            .navigationTitle("Team")
            .navigationSubtitle(TeamView.scopeText)
            .toolbar {
                if store.screen?.manager == true {
                    ToolbarItem(placement: .principal) { tabPicker }
                }
                ToolbarItemGroup(placement: .automatic) {
                    BoardScopeButton(boards: BoardScopeButton.workspaceBoards, selected: store.boards, includesPeriod: true, open: $showScope) { TeamActions.setBoards($0) }
                    if store.screen?.manager == true, store.screen?.aiOn == true { TeamBriefButton() }
                }
            }
            .task(id: AccountStore.shared.wsId) { await TeamActions.load(force: false) }
            .workspaceActions(WorkspaceActions(
                refresh: { Task { await TeamActions.load(force: true) } },
                brief: store.screen?.manager == true && store.screen?.aiOn == true ? { Task { await TeamActions.brief() } } : nil,
                boards: { showScope = true },
                tab: store.screen?.manager == true ? tab : nil))
            #if DEBUG
            // `--team-tab today|boards|insights` (with `--demo-data`): opens a tab for screenshots.
            .onAppear {
                let args = ProcessInfo.processInfo.arguments
                if AppState.shared.isDemo, let i = args.firstIndex(of: "--team-tab"), i + 1 < args.count { router.teamTab = args[i + 1] }
            }
            #endif
    }

    static let tabs: [(id: String, title: String)] = [("people", String(localized: "People")), ("today", String(localized: "Today")),
                                                      ("boards", String(localized: "Boards")), ("insights", String(localized: "Insights"))]

    @MainActor static var scopeText: String {
        let names = Dictionary(BoardScopeButton.workspaceBoards.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return String(localized: "Last \(TeamStore.shared.periodLabel) · \(BoardScopeButton.label(TeamStore.shared.boards, names: names))")
    }

    private var tab: Binding<String> {
        // Instant, like Finder's and Mail's view switches (a whole-page cross-fade read as lag).
        Binding(get: { router.teamTab }, set: { router.teamTab = $0 })
    }

    private var tabPicker: some View {
        let screen = store.screen
        let support = screen?.records.filter { $0.band == "support" }.count ?? 0
        let blocked = screen?.blocked.count ?? 0
        let risk = screen?.boards.filter { $0.status == "risk" }.count ?? 0
        return Picker("Section", selection: tab) {
            Text("People").tag("people")
            Text("Today").tag("today")
            Text("Boards").tag("boards")
            Text("Insights").tag("insights")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help(String(localized: "\(support) need support · \(blocked) blocked · \(risk) boards at risk"))
        .accessibilityIdentifier("team.tabs")
    }

    @ViewBuilder private var content: some View {
        if let screen = store.screen {
            if screen.manager {
                switch router.teamTab {
                case "today":
                    WorkspacePageScaffold(maxWidth: 1360) {
                        briefing
                        TeamSearchField(query: $query, count: screen.standup.rows.count)
                        TeamTodayTab(screen: screen, query: query)
                    }
                case "boards":
                    TeamBoardsTab(screen: screen)
                case "insights":
                    WorkspacePageScaffold(maxWidth: 1360) {
                        briefing
                        TeamInsightsTab(screen: screen)
                    }
                default:
                    TeamPeopleTab(screen: screen, query: $query) { briefing }
                }
            } else {
                WorkspacePageScaffold { TeamMemberCard(screen: screen) }
            }
        } else if let error = store.error {
            EmptyState(String(localized: "Couldn't Load the Team Page"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await TeamActions.load(force: true) } }
            }
        } else {
            TeamSkeleton()
        }
    }

    @ViewBuilder private var briefing: some View {
        if let b = store.briefing { TeamBriefingCard(briefing: b) }
    }
}

/// "Search N people": filters People and the standup.
private struct TeamSearchField: View {
    @Binding var query: String
    let count: Int

    var body: some View {
        HStack {
            TextField(String(localized: "Search \(count) people"), text: $query)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                .accessibilityIdentifier("team.search")
            Spacer()
        }
    }
}

// MARK: - Briefing, loading, member record

private struct TeamBriefButton: View {
    var body: some View {
        let busy = TeamStore.shared.briefingBusy
        Button {
            Task { await TeamActions.brief() }
        } label: {
            Label {
                Text(busy ? "Writing…" : "Brief Me")
            } icon: {
                if busy { ProgressView().controlSize(.small) } else { Image(lucide: "keni-ai") }
            }
            .labelStyle(.titleAndIcon)
        }
        .disabled(busy)
        .help("Keni AI writes a briefing from the numbers on this page")
        .accessibilityIdentifier("team.brief")
    }
}

/// Keni AI's briefing: points with links to the people and boards they mention.
struct TeamBriefingCard: View {
    let briefing: TeamBriefing
    @Environment(Router.self) private var router

    var body: some View {
        let store = TeamStore.shared
        VStack(alignment: .leading, spacing: 10) {
            CardHeader(String(localized: "Keni's Briefing"), icon: "keni-ai") {
                Button { Motion.perform { TeamStore.shared.clearBriefing() } } label: { Image(lucide: "x", size: 13) }
                    .buttonStyle(.icon)
                    .foregroundStyle(Palette.secondary)
                    .help("Close the briefing")
                    .accessibilityLabel("Close the briefing")
            }
            if briefing.points.isEmpty {
                Text("Nothing stands out right now.").foregroundStyle(Palette.secondary)
            }
            ForEach(Array(briefing.points.enumerated()), id: \.offset) { _, p in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(Palette.secondary)
                        Text(p.text).foregroundStyle(Palette.ink).textSelection(.enabled)
                    }
                    let refs = p.refs.prefix(5).compactMap { ref -> (String, String, Bool)? in
                        if store.person(ref) != nil { return (ref, TeamFormat.first(store.profile(ref).name), true) }
                        if let b = store.board(ref) { return (ref, b.name, false) }
                        return nil
                    }
                    if !refs.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(refs, id: \.0) { id, name, isPerson in
                                Button(name) { if isPerson { router.openPerson(id) } else { router.openBoard(id) } }
                                    .controlSize(.small)
                            }
                        }
                        .padding(.leading, 14)
                    }
                }
            }
            TeamCaption(String(localized: "Written by Keni AI from the numbers on this page. Check before acting on it."))
        }
        .card()
    }
}

private struct TeamSkeleton: View {
    var body: some View {
        WorkspacePageScaffold {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Working out everyone's track record…").font(.callout).foregroundStyle(Palette.secondary)
                }
                ForEach(0..<5, id: \.self) { _ in
                    HStack(spacing: 12) {
                        Circle().fill(Palette.raised).frame(width: 28, height: 28)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Someone on the team").font(.callout)
                            Text("80% on time · 1 overdue").font(.subheadline)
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
}

/// A member's own record (members don't see the team).
private struct TeamMemberCard: View {
    let screen: TeamScreen
    var body: some View {
        let store = TeamStore.shared
        WorkspaceCard(String(localized: "Your Track Record"), caption: String(localized: "Last \(store.periodLabel)")) {
            if let r = store.record(screen.me) {
                let p = store.profile(screen.me)
                HStack(spacing: 12) {
                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(TeamBand.label(r.band)).font(.body.weight(.semibold))
                        Text(r.reason).foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    TeamBandTag(band: r.band)
                }
            } else {
                TeamEmptyLine(String(localized: "Nothing due in this period yet."))
            }
        }
        .frame(maxWidth: 640)
    }
}

// MARK: - People

/// A person's numbers as a table row.
struct TeamPersonRow: Identifiable, Hashable {
    let id: String
    let name: String
    let title: String
    let color: String
    let avatar: String?
    let band: String
    let bandRank: Int
    let reason: String
    let rate: Double
    let hasRate: Bool
    let due: Int
    let onTime: Int
    let late: Int
    let overdue: Int
    let open: Int
    let done: Int
    let logged: Double
    let estimated: Double
    var ratio: Double { estimated > 0 ? logged / estimated : -1 }

    @MainActor init(_ r: TeamScreen.Record) {
        let store = TeamStore.shared
        let p = store.profile(r.userId)
        id = r.userId
        name = p.name
        title = store.person(r.userId)?.title ?? p.detail ?? ""
        color = p.color
        avatar = p.avatar
        band = r.band
        bandRank = TeamBand.rank(r.band)
        reason = r.reason
        rate = r.rate ?? -1
        hasRate = r.rate != nil
        due = r.due
        onTime = r.onTime
        late = r.late
        overdue = r.overdueNow
        open = r.open
        done = r.done
        logged = r.logged
        estimated = r.estimated
    }
}

/// People: a tile per band (click to filter), then everyone in a sortable table. Double-click or
/// Return opens a person's 1:1 page.
private struct TeamPeopleTab<Header: View>: View {
    let screen: TeamScreen
    @Binding var query: String
    @ViewBuilder var header: Header
    @State private var band: String?
    @State private var selection: Set<String> = []
    @State private var sort: [KeyPathComparator<TeamPersonRow>] = [KeyPathComparator(\.bandRank), KeyPathComparator(\.name)]
    /// Column order, widths and visibility, kept in UserDefaults like the board table's
    /// (`@SceneStorage` never comes back: the app turns SwiftUI's scene restoration off).
    @State private var columns = TableColumnCustomization<TeamPersonRow>()
    @State private var columnsRestored = false
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 38
    @Environment(Router.self) private var router

    var body: some View {
        let all = screen.records.map(TeamPersonRow.init)
        let rows = all.filter { r in
            (band == nil || r.band == band) && TeamFormat.matches(query, r.name + " " + r.title)
        }
        .sorted(using: sort)
        WorkspacePageScaffold(maxWidth: 1360) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Tasks due in the last \(TeamStore.shared.periodLabel)").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        TeamCaption(String(localized: "Each person's own tasks: how many were finished on time, and what is overdue now. Tasks with no due date don't count."))
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 12) { tiles(all) }
                        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                            GridRow { bandTile("support", records: all.filter { $0.band == "support" }); bandTile("track", records: all.filter { $0.band == "track" }) }
                            GridRow { bandTile("great", records: all.filter { $0.band == "great" }); bandTile("new", records: all.filter { $0.band == "new" }) }
                        }
                    }
                    HStack(spacing: 10) {
                        TextField(String(localized: "Search \(all.count) people"), text: $query)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 280)
                            .accessibilityIdentifier("team.search")
                        if band != nil {
                            Button("Show Everyone") { Motion.perform { band = nil } }
                                .controlSize(.small)
                        }
                        Spacer()
                        Text(rows.count == 1 ? String(localized: "1 person") : String(localized: "\(rows.count) people"))
                            .font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    if screen.truncated {
                        Label(String(localized: "This workspace has more tasks than one read covers, so the oldest may be missing. Pick fewer boards or a shorter period for exact numbers."), lucide: "triangle-alert")
                            .font(.subheadline)
                            .foregroundStyle(Palette.warning)
                    }
                }
                table(rows)
                    .frame(height: 30 + CGFloat(max(rows.count, 2)) * rowHeight)
                    .scrollDisabled(true)
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5) }
        }
    }

    @ViewBuilder private func tiles(_ all: [TeamPersonRow]) -> some View {
        ForEach(["support", "track", "great", "new"], id: \.self) { b in
            bandTile(b, records: all.filter { $0.band == b }).frame(minWidth: 170)
        }
    }

    private func bandTile(_ b: String, records: [TeamPersonRow]) -> some View {
        let look = TeamBand.look(b)
        let on = band == b
        return Button {
            Motion.perform { band = on ? nil : b }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(look.bar).frame(width: 8, height: 8)
                    Text(TeamBand.label(b)).font(.callout.weight(.medium)).foregroundStyle(Palette.ink)
                    Spacer(minLength: 4)
                    Text("\(records.count)").font(.bigNumber(.title2)).monospacedDigit().foregroundStyle(b == "support" && !records.isEmpty ? Palette.danger : Palette.ink)
                }
                Text(TeamBand.rule(b)).font(.subheadline).foregroundStyle(Palette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !records.isEmpty {
                    AvatarStack(names: records.prefix(5).map(\.name), size: 18).padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
            .padding(12)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(on ? look.bar : Palette.separator, lineWidth: on ? 2 : 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TeamBand.label(b))
        .accessibilityValue(String(localized: "\(records.count) people. \(TeamBand.rule(b))"))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint("Shows only this group in the table")
        .accessibilityIdentifier("team.band.\(b)")
    }

    private func table(_ rows: [TeamPersonRow]) -> some View {
        Table(rows, selection: $selection, sortOrder: $sort, columnCustomization: $columns) {
            TableColumn("Person", value: \.name) { r in
                HStack(spacing: 8) {
                    Avatar(name: r.name, color: r.color, image: r.avatar, size: 22)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.name).fontWeight(.medium)
                        if !r.title.isEmpty { Text(r.title).font(.subheadline).foregroundStyle(Palette.secondary) }
                    }
                }
                .accessibilityIdentifier("team.person.\(r.id)")
            }
            .width(min: 150, ideal: 180)
            .customizationID("person")
            .disabledCustomizationBehavior(.visibility)
            TableColumn("Group", value: \.bandRank) { r in TeamBandTag(band: r.band) }
                .width(min: 100, ideal: 120)
                .customizationID("band")
            TableColumn("On Time", value: \.rate) { r in
                HStack(spacing: 6) {
                    Text(TeamFormat.percent(r.hasRate ? r.rate : nil)).monospacedDigit().fontWeight(.medium)
                        .foregroundStyle(r.overdue >= 3 ? Palette.danger : Palette.ink)
                    if r.due > 0 { Text("\(r.onTime) of \(r.due)").font(.subheadline).foregroundStyle(Palette.secondary).monospacedDigit() }
                }
            }
            .width(min: 90, ideal: 110)
            .customizationID("rate")
            TableColumn("Finished Late", value: \.late) { r in Text("\(r.late)").monospacedDigit() }
                .width(min: 60, ideal: 90)
                .customizationID("late")
            TableColumn("Overdue Now", value: \.overdue) { r in
                Text("\(r.overdue)").monospacedDigit().foregroundStyle(r.overdue >= 3 ? Palette.danger : Palette.ink)
            }
            .width(min: 60, ideal: 90)
            .customizationID("overdue")
            TableColumn("Open", value: \.open) { r in Text("\(r.open)").monospacedDigit() }
                .width(min: 44, ideal: 60)
                .customizationID("open")
            TableColumn("Finished", value: \.done) { r in Text("\(r.done)").monospacedDigit() }
                .width(min: 50, ideal: 70)
                .customizationID("done")
            TableColumn("Time vs Estimate", value: \.ratio) { r in
                if r.estimated > 0 {
                    Text("\(TeamFormat.minutes(r.logged)) / \(TeamFormat.minutes(r.estimated))").monospacedDigit()
                        .foregroundStyle(r.ratio > 1.25 ? Palette.warning : Palette.secondary)
                } else {
                    Text("—").foregroundStyle(Palette.tertiary)
                }
            }
            .width(min: 90, ideal: 120)
            .customizationID("time")
            TableColumn("Why", value: \.reason) { r in Text(r.reason).foregroundStyle(Palette.secondary).lineLimit(2) }
                .width(min: 120, ideal: 220)
                .customizationID("why")
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if let id = ids.first {
                Button("Open 1:1 Page") { router.openPerson(id) }
            }
        } primaryAction: { ids in
            if let id = ids.first { router.openPerson(id) }
        }
        .accessibilityIdentifier("team.people")
        .overlay {
            if rows.isEmpty {
                Text(query.isEmpty ? String(localized: "No one here.") : String(localized: "No one here matches."))
                    .foregroundStyle(Palette.secondary)
            }
        }
        .onAppear(perform: restoreColumns)
        .onChange(of: columns) { _, c in
            if let data = try? JSONEncoder().encode(c) { UserDefaults.standard.set(data, forKey: TeamColumns.key) }
        }
    }

    private func restoreColumns() {
        guard !columnsRestored else { return }
        columnsRestored = true
        if let data = UserDefaults.standard.data(forKey: TeamColumns.key),
           let c = try? JSONDecoder().decode(TableColumnCustomization<TeamPersonRow>.self, from: data) { columns = c }
    }
}

/// Where the People table keeps its columns.
enum TeamColumns {
    static let key = "team.people.columns"
}

// MARK: - Today

private struct TeamTodayTab: View {
    let screen: TeamScreen
    let query: String

    var body: some View {
        CardGrid(minimum: 440) {
            TeamStandupCard(screen: screen, query: query)
            TeamDeadlinesCard(screen: screen)
            TeamStuckCard(screen: screen)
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
        WorkspaceCard(String(localized: "Standup"), caption: String(localized: "\(screen.standup.sinceLabel) done, due today, and what's in the way, for each person.")) {
            Picker("Show", selection: $everyone) {
                Text("With News").tag(false)
                Text("Everyone").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("team.standup.show")
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if rows.isEmpty {
                    TeamEmptyLine(query.isEmpty ? String(localized: "Quiet day: nothing finished, due or stuck yet.") : String(localized: "No one matches."))
                }
                ForEach(rows.prefix(limit), id: \.userId) { r in
                    TeamDivider()
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            TeamPersonButton(userId: r.userId, size: 22)
                            Spacer()
                            if !r.overdue.isEmpty {
                                Text("\(r.overdue.count) overdue").font(.subheadline.weight(.medium)).foregroundStyle(Palette.danger)
                            }
                        }
                        TeamStandupLine(label: screen.standup.sinceLabel, ids: r.done, empty: String(localized: "Nothing finished"))
                        TeamStandupLine(label: String(localized: "Today"), ids: r.dueToday + r.overdue, empty: String(localized: "Nothing due"))
                        if !r.blocked.isEmpty {
                            TeamStandupLine(label: String(localized: "In the Way"), ids: r.blocked, empty: "", tone: Palette.warning)
                        }
                    }
                    .padding(.vertical, 8)
                }
                if rows.count > limit {
                    TeamDivider()
                    TeamMoreButton(String(localized: "Show \(min(10, rows.count - limit)) More")) { limit += 10 }
                }
            }
        }
    }
}

/// "Today: Write the launch brief, Review pricing +1 more".
struct TeamStandupLine: View {
    let label: String
    let ids: [String]
    let empty: String
    var tone: Color = Palette.secondary
    var max = 2
    @Environment(Router.self) private var router

    var body: some View {
        let tasks = TeamStore.shared.tasks(ids)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(.subheadline.weight(.medium)).foregroundStyle(tone)
                .frame(width: 84, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                if tasks.isEmpty {
                    Text(empty).font(.subheadline).foregroundStyle(Palette.tertiary)
                }
                ForEach(tasks.prefix(max)) { t in
                    Button { router.openTask(t.key) } label: {
                        Text(t.title).font(.subheadline).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(t.key) })
                    .contextMenu { WorkspaceTaskMenu(key: t.key) }
                    .accessibilityLabel("\(label): \(t.title)")
                }
                if tasks.count > max {
                    Text("+\(tasks.count - max) more").font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
        }
    }
}

private struct TeamDeadlinesCard: View {
    let screen: TeamScreen
    @State private var picked: String?
    @State private var open: TeamDaySet?
    @State private var showOverdue = false

    struct TeamDaySet: Identifiable { let id: String; let title: String; let tasks: [WorkspaceTask] }

    var body: some View {
        let store = TeamStore.shared
        let days = screen.deadlines.days
        WorkspaceCard(String(localized: "Deadlines"), caption: String(localized: "Due in the next 2 weeks. Click a day to see its tasks.")) {
            if !screen.deadlines.overdue.isEmpty {
                Button { showOverdue = true } label: {
                    Label(String(localized: "\(screen.deadlines.overdue.count) Overdue"), lucide: "triangle-alert")
                }
                .tint(Palette.danger)
                .foregroundStyle(Palette.danger)
                .debugModal(delay: 2) { if $0 == "team.taskSet" { showOverdue = true } }
                .popover(isPresented: $showOverdue, arrowEdge: .bottom) {
                    TaskSetPopover(title: String(localized: "Overdue"), tasks: store.tasks(screen.deadlines.overdue).map(WorkspaceTask.init), today: screen.today)
                }
                .accessibilityIdentifier("team.overdue")
            }
        } content: {
            Chart(days) { d in
                BarMark(x: .value("Day", d.iso), y: .value("Due", d.tasks.count))
                    .foregroundStyle(d.iso == days.first?.iso ? Palette.ink : d.weekend ? Palette.tertiary.opacity(0.5) : Palette.data[1])
                    .cornerRadius(3)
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
            .frame(height: 170)
            .accessibilityChartDescriptor(WorkspaceBarChart(title: String(localized: "Tasks due each day for the next 2 weeks"), x: String(localized: "Day"), y: String(localized: "Tasks due"),
                                                           bars: days.map { ($0.iso == days.first?.iso ? String(localized: "Today") : "\($0.dow) \(AClock.short($0.iso))", Double($0.tasks.count)) }))
            .onChange(of: picked) { _, iso in
                guard let iso, let d = days.first(where: { $0.iso == iso }), !d.tasks.isEmpty else { return }
                open = TeamDaySet(id: iso, title: iso == days.first?.iso ? String(localized: "Due Today") : String(localized: "Due \(AClock.short(iso))"),
                                  tasks: store.tasks(d.tasks).map(WorkspaceTask.init))
                picked = nil
            }
            .popover(item: $open, arrowEdge: .top) { set in TaskSetPopover(title: set.title, tasks: set.tasks, today: screen.today) }
            .accessibilityIdentifier("team.deadlines")
        }
    }
}

private struct TeamStuckCard: View {
    let screen: TeamScreen
    @State private var tab = "blocked"

    var body: some View {
        let store = TeamStore.shared
        WorkspaceCard(String(localized: "Blocked and in Review"), caption: String(localized: "Work waiting on other work or on a sign-off. Nudge notifies the assignee.")) {
            Picker("Show", selection: $tab) {
                Text("Blocked \(screen.blocked.count)").tag("blocked")
                Text("In Review \(screen.review.count)").tag("review")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        } content: {
            VStack(spacing: 0) {
                if tab == "blocked" {
                    if screen.blocked.isEmpty { TeamEmptyLine(String(localized: "Nothing is blocked.")) }
                    ForEach(screen.blocked, id: \.task) { x in
                        if let t = store.task(x.task) {
                            TeamDivider()
                            TeamTaskLine(t, detail: String(localized: "Waiting on \(x.on.map(\.key).joined(separator: ", ")) · \(store.boardName(t.boardId)) · since \(RelTime.text(x.since))"), today: screen.today) {
                                TeamStuckTrailing(task: t)
                            }
                        }
                    }
                } else {
                    if screen.review.isEmpty { TeamEmptyLine(String(localized: "Nothing is waiting in a review list.")) }
                    ForEach(screen.review, id: \.task) { x in
                        if let t = store.task(x.task) {
                            let age = x.days < 1 ? String(localized: "under a day") : x.days == 1 ? String(localized: "1 day") : String(localized: "\(x.days) days")
                            TeamDivider()
                            TeamTaskLine(t, detail: String(localized: "\(x.list) for \(age) · \(store.boardName(t.boardId))"), detailTone: x.days >= 5 ? Palette.danger : Palette.secondary, today: screen.today) {
                                TeamStuckTrailing(task: t)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct TeamStuckTrailing: View {
    let task: TeamScreen.TaskRow
    var body: some View {
        AvatarStack(names: task.assigneeIds.map { TeamStore.shared.profile($0).name }, size: 20)
        TeamNudgeButton(task: task)
    }
}

private struct TeamMissingCard: View {
    let screen: TeamScreen
    @State private var tab = "unassigned"
    @State private var limit = 20
    @State private var assigning: String?
    @State private var dating: String?

    var body: some View {
        let store = TeamStore.shared
        let ids = tab == "unassigned" ? screen.missing.unassigned : screen.missing.noDue
        let tasks = store.tasks(ids)
        WorkspaceCard(String(localized: "Missing Details"), caption: String(localized: "Open tasks with no owner or no due date.")) {
            Picker("Show", selection: $tab) {
                Text("No One \(screen.missing.unassigned.count)").tag("unassigned")
                Text("No Date \(screen.missing.noDue.count)").tag("nodate")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .onChange(of: tab) { limit = 20 }
        } content: {
            VStack(spacing: 0) {
                if tasks.isEmpty {
                    TeamEmptyLine(tab == "unassigned" ? String(localized: "Every open task has someone.") : String(localized: "Every assigned task has a due date."))
                }
                ForEach(tasks.prefix(limit)) { t in
                    let p = Palette.priority(t.priority)
                    TeamDivider()
                    TeamTaskLine(t, detail: "\(t.key) · \(store.boardName(t.boardId))" + (t.priority == "none" ? "" : " · " + String(localized: "\(p.label) priority")), today: screen.today) {
                        if tab == "unassigned" {
                            RowIconButton(icon: "user-plus", label: String(localized: "Assign \(t.key)")) { assigning = t.id }
                                .debugModal(delay: 2) { if $0 == "team.assign", DebugModal.once($0) { assigning = t.id } }
                                .popover(isPresented: Binding(get: { assigning == t.id }, set: { if !$0 { assigning = nil } }), arrowEdge: .trailing) {
                                    PersonPickerPopover(title: String(localized: "Assign \(t.key)"), people: store.everyone) { TeamActions.reassign(t, from: nil, to: $0.id) }
                                }
                        } else {
                            RowIconButton(icon: "calendar", label: String(localized: "Set a due date for \(t.key)")) { dating = t.id }
                                .debugModal(delay: 2) { if $0 == "team.due", DebugModal.once($0) { dating = t.id } }
                                .popover(isPresented: Binding(get: { dating == t.id }, set: { if !$0 { dating = nil } }), arrowEdge: .trailing) {
                                    DueDatePopover(title: String(localized: "Due Date for \(t.key)"), today: screen.today) { TeamActions.setDue(t, $0) }
                                }
                        }
                    }
                }
                if tasks.count > limit {
                    TeamDivider()
                    TeamMoreButton(String(localized: "Show \(min(20, tasks.count - limit)) More of \(tasks.count - limit)")) { limit += 20 }
                }
            }
        }
    }
}

// MARK: - Boards

/// A board's numbers as a table row.
private struct TeamBoardRow: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let color: String
    let status: String
    let rank: Int
    let open: Int
    let overdue: Int
    let done: Int
    let blocked: Int
    let review: Int
    let unassigned: Int
    let why: String

    init(_ b: TeamScreen.Board) {
        id = b.id; name = b.name; icon = b.icon; color = b.colorHex; status = b.status
        rank = TeamHealth.look(b.status).rank * 1000 - b.overdue
        open = b.open; overdue = b.overdue; done = b.doneRecent; blocked = b.blocked; review = b.review; unassigned = b.unassigned
        why = b.why.joined(separator: " · ")
    }
}

/// Boards: every board's health in a sortable table above the people × boards grid.
private struct TeamBoardsTab: View {
    let screen: TeamScreen
    @State private var selection: Set<String> = []
    @State private var sort: [KeyPathComparator<TeamBoardRow>] = [KeyPathComparator(\.rank)]
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 30
    @Environment(Router.self) private var router

    var body: some View {
        let rows = screen.boards.map(TeamBoardRow.init).sorted(using: sort)
        WorkspacePageScaffold(maxWidth: 1360) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("All Boards").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    TeamCaption(String(localized: "Health, open work and what's stuck on each board. Double-click a board to open it."))
                }
                Table(rows, selection: $selection, sortOrder: $sort) {
                    TableColumn("Board", value: \.name) { b in
                        HStack(spacing: 8) {
                            BoardTile(id: b.id, icon: b.icon, color: b.color, size: 20)
                            Text(b.name).fontWeight(.medium)
                        }
                    }
                    .width(min: 130, ideal: 150)
                    TableColumn("Health", value: \.rank) { b in TeamHealthTag(status: b.status) }
                        .width(min: 100, ideal: 120)
                    TableColumn("Open", value: \.open) { b in Text("\(b.open)").monospacedDigit() }
                        .width(min: 40, ideal: 56)
                    TableColumn("Overdue", value: \.overdue) { b in
                        Text("\(b.overdue)").monospacedDigit().foregroundStyle(b.overdue > 0 ? Palette.danger : Palette.ink)
                    }
                    .width(min: 50, ideal: 66)
                    TableColumn("Done, 14 Days", value: \.done) { b in Text("\(b.done)").monospacedDigit() }
                        .width(min: 60, ideal: 90)
                    TableColumn("Blocked", value: \.blocked) { b in Text("\(b.blocked)").monospacedDigit() }
                        .width(min: 50, ideal: 66)
                    TableColumn("In Review", value: \.review) { b in Text("\(b.review)").monospacedDigit() }
                        .width(min: 54, ideal: 72)
                    TableColumn("No One", value: \.unassigned) { b in Text("\(b.unassigned)").monospacedDigit() }
                        .width(min: 50, ideal: 66)
                    TableColumn("Why", value: \.why) { b in
                        Text(b.why).foregroundStyle(b.status == "risk" ? Palette.danger : b.status == "attention" ? Palette.warning : Palette.secondary)
                    }
                    .width(min: 120, ideal: 220)
                }
                .contextMenu(forSelectionType: String.self) { ids in
                    if let id = ids.first { Button("Open Board") { router.openBoard(id) } }
                } primaryAction: { ids in
                    if let id = ids.first { router.openBoard(id) }
                }
                .accessibilityIdentifier("team.boards")
                .overlay { if rows.isEmpty { Text("No boards yet.").foregroundStyle(Palette.secondary) } }
                .frame(height: 30 + CGFloat(max(rows.count, 2)) * rowHeight)
                .scrollDisabled(true)
                .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5) }
            }
            TeamGridCard(screen: screen)
        }
    }
}

/// People × boards: how many open tasks each person has on each board; a red corner marks
/// overdue work. Click a cell for its tasks.
private struct TeamGridCard: View {
    let screen: TeamScreen
    @State private var open: String?
    @Environment(Router.self) private var router

    var body: some View {
        let openTasks = screen.tasks.filter { !$0.done }
        let boards = screen.boards.filter { $0.open > 0 }
        let people = screen.people.map { p in (p, openTasks.filter { $0.assigneeIds.contains(p.id) }) }
            .filter { !$0.1.isEmpty }
            .sorted { $0.1.count > $1.1.count }
            .prefix(60)
        let peak = max(1, people.flatMap { p in boards.map { b in p.1.filter { $0.boardId == b.id }.count } }.max() ?? 1)
        WorkspaceCard(String(localized: "People × Boards"), caption: String(localized: "Open tasks. Red corners have overdue work. Click a number to see its tasks.")) {
            if people.isEmpty || boards.isEmpty {
                TeamEmptyLine(String(localized: "No open work on these boards."))
            } else {
                ScrollView(.horizontal) {
                    Grid(alignment: .center, horizontalSpacing: 4, verticalSpacing: 4) {
                        GridRow {
                            Color.clear.frame(width: 120, height: 1).gridCellUnsizedAxes(.vertical)
                            ForEach(boards) { b in
                                Button { router.openBoard(b.id) } label: {
                                    VStack(spacing: 3) {
                                        BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 22)
                                        Text(b.name).font(.caption2).foregroundStyle(Palette.secondary).lineLimit(1).frame(width: 64)
                                    }
                                }
                                .buttonStyle(.plain)
                                .help(String(localized: "Open \(b.name)"))
                                .accessibilityLabel(b.name)
                                .accessibilityHint("Opens the board")
                            }
                            Text("Open").font(.subheadline.weight(.medium)).foregroundStyle(Palette.secondary).frame(width: 52)
                        }
                        ForEach(Array(people), id: \.0.id) { p, mine in
                            GridRow {
                                Button { router.openPerson(p.id) } label: {
                                    HStack(spacing: 6) {
                                        Avatar(name: p.name, color: p.color, size: 20)
                                        Text(p.name).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(1)
                                    }
                                    .frame(width: 120, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(String(localized: "Opens \(p.name)'s 1:1 page"))
                                ForEach(boards) { b in
                                    cell(person: p, board: b, tasks: mine.filter { $0.boardId == b.id }, peak: peak)
                                }
                                Text("\(mine.count)").font(.callout.weight(.medium)).monospacedDigit().frame(width: 52)
                            }
                        }
                    }
                    .padding(.bottom, 4)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func cell(person p: TeamScreen.Person, board b: TeamScreen.Board, tasks here: [TeamScreen.TaskRow], peak: Int) -> some View {
        let late = here.contains { ($0.dueDate ?? "9999") < screen.today }
        let id = "\(p.id)|\(b.id)"
        return Button { open = id } label: {
            Text(here.isEmpty ? "" : "\(here.count)").font(.callout.weight(.medium)).monospacedDigit()
                .foregroundStyle(Palette.inkFixed)
                .frame(width: 64, height: 30)
                .background(Palette.data[1].opacity(here.isEmpty ? 0.08 : 0.25 + Double(here.count) / Double(peak) * 0.75), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if late { TeamCorner().fill(Palette.danger).frame(width: 9, height: 9).padding(2) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(here.isEmpty)
        .help(here.isEmpty ? "" : String(localized: "\(TeamFormat.first(p.name)) on \(b.name): \(here.count) open"))
        .accessibilityLabel("\(p.name), \(b.name): \(here.count) open" + (late ? String(localized: ", some overdue") : ""))
        .popover(isPresented: Binding(get: { open == id }, set: { if !$0 { open = nil } })) {
            TaskSetPopover(title: String(localized: "\(TeamFormat.first(p.name)) on \(b.name)"), tasks: here.map(WorkspaceTask.init), today: screen.today)
        }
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
    @Environment(Router.self) private var router

    var body: some View {
        let rows = screen.records.filter { $0.estimated > 0 }.sorted { $0.logged / $0.estimated > $1.logged / $1.estimated }
        let top = max(1.5, rows.map { $0.logged / $0.estimated }.max() ?? 1)
        WorkspaceCard(String(localized: "Logged Time vs Estimate"), caption: String(localized: "Finished in the last \(TeamStore.shared.periodLabel): tasks with an estimate and logged time. The line marks the estimate.")) {
            VStack(spacing: 0) {
                if rows.isEmpty { TeamEmptyLine(String(localized: "No finished tasks with both an estimate and logged time in this period.")) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 24)], spacing: 0) {
                    ForEach(rows) { r in
                        let p = TeamStore.shared.profile(r.userId)
                        let ratio = r.logged / r.estimated
                        Button { router.openPerson(r.userId) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 20)
                                    Text(p.name).font(.callout.weight(.medium)).foregroundStyle(Palette.ink)
                                    Spacer()
                                    Text("\(TeamFormat.minutes(r.logged)) / \(TeamFormat.minutes(r.estimated))").font(.subheadline).monospacedDigit()
                                        .foregroundStyle(ratio > 1.25 ? Palette.warning : Palette.secondary)
                                }
                                TeamBar(fraction: ratio / top, color: ratio > 1.25 ? Palette.data[3] : Palette.data[1], marker: 1 / top)
                            }
                            .padding(.vertical, 7)
                        }
                        .buttonStyle(.teamRow)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(p.name)
                        .accessibilityValue(String(localized: "Logged \(TeamFormat.minutes(r.logged)) of \(TeamFormat.minutes(r.estimated)) estimated"))
                        .accessibilityAddTraits(.isButton)
                    }
                }
            }
        }
    }
}

// MARK: - Chart descriptors

/// A bar chart's audio graph and VoiceOver summary (one series of named bars).
struct WorkspaceBarChart: AXChartDescriptorRepresentable {
    let title: String
    let x: String
    let y: String
    let bars: [(String, Double)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let peak = max(1, bars.map(\.1).max() ?? 1)
        let xAxis = AXCategoricalDataAxisDescriptor(title: x, categoryOrder: bars.map(\.0))
        let yAxis = AXNumericDataAxisDescriptor(title: y, range: 0...peak, gridlinePositions: []) { v in
            v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
        }
        let series = AXDataSeriesDescriptor(name: y, isContinuous: false, dataPoints: bars.map { AXDataPoint(x: $0.0, y: $0.1) })
        return AXChartDescriptor(title: title, summary: nil, xAxis: xAxis, yAxis: yAxis, additionalAxes: [], series: [series])
    }
}
