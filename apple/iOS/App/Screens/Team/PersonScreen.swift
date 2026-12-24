import SwiftUI
import TaskeniKit

/// A person's 1:1 page (features/team/PersonPage.jsx), for owners and admins: their record for the
/// period, their standup, every open task (reassign or nudge), where their work sits, and private
/// notes only the writer can read.
struct PersonScreen: View {
    let userId: String
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var ui = TeamUI.shared
    @State private var retry = 0

    var body: some View {
        let s = engine.state
        let onTeam = s.workspace?.strings("memberIds").contains(userId) == true
        let allowed = TeamUI.isManager(s) && s.users[userId] != nil && onTeam
        Page {
            TKButton("Team", icon: "arrow-left", variant: .subtle, size: .sm, action: back).padding(.bottom, 12)
            if allowed, let u = s.users[userId] {
                content(TeamPerson(id: userId, u), s)
            } else {
                TKEmptyState(icon: "users", title: s.users[userId] != nil ? "Only owners and admins can open 1:1 pages" : "This person isn’t on the workspace",
                             description: "Go back to the Team page to see everyone.")
            }
        }
        .following(ui.ranking, "team:ranking", ui.rankingArgs(s), on: allowed, retry: retry)
    }

    private func back() {
        if router.stack.count > 1, case .team = router.stack[router.stack.count - 2] { router.back() } else { router.go(.team(nil)) }
    }

    @ViewBuilder private func content(_ person: TeamPerson, _ s: AppState) -> some View {
        let x = ui.index(s)
        let record = ui.records.first { $0.userId == userId }
        let row = x.standups.rows.first { $0.id == userId }
        header(person, record, s)
        TeamRecordCard(record: record, loading: ui.ranking.phase == .loading, failure: ui.ranking.failure, days: ui.days, blocked: row?.blocked.count ?? 0) { retry += 1 }
            .padding(.bottom, 16)
        TeamGrid(minimum: 440, stretch: false) {
            VStack(spacing: 16) {
                standup(row, x.standups.since)
                TeamOpenWork(index: x, person: person, row: row)
                byBoard(row?.open ?? [], x)
            }
            TeamNotesCard(person: person)
        }
    }

    private func header(_ person: TeamPerson, _ record: TeamRecord?, _ s: AppState) -> some View {
        let role = switch T.roleOf(s, person.id) { case "owner": "Owner"; case "admin": "Admin"; case "guest": "Guest"; default: "Member" }
        return TeamFlex(spacing: 16) {
            TKAvatar(person, size: .xl, square: person.id == s.userId)
            VStack(alignment: .leading, spacing: 4) {
                FlowRow(spacing: 8) {
                    Text(person.name).tkLine(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                    if let record { TeamPill(record.band) }
                    TeamPinButton(on: engine.teamWatch.people.contains(person.id), name: person.name) { engine.toggleTeamWatch(person: person.id) }
                }
                Text(([person.title, role].filter { !$0.isEmpty } + (record.map { [$0.reason] } ?? [])).joined(separator: " · "))
                    .tkLine(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .teamFlex(basis: 260, grow: 1)
            TeamPeriodSwitch(ui: ui)
        }
        .padding(.bottom, 16)
    }

    private func standup(_ row: TeamIndex.StandupRow?, _ since: String) -> some View {
        var seen = Set<String>()
        let inTheWay = ((row?.blocked ?? []) + (row?.overdue ?? [])).filter { seen.insert($0.id).inserted }
        return VStack(alignment: .leading, spacing: 12) {
            TeamTitle("Standup")
            TeamGrid(minimum: 150, spacing: 12) {
                column(since, row?.done ?? [], "Nothing finished")
                column("Today", row?.dueToday ?? [], "Nothing due today")
                column("In the way", inTheWay, "Nothing")
            }
        }
        .teamCard()
    }

    private func column(_ label: String, _ tasks: [TeamTask], _ none: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TeamMeta(label)
            TeamTaskChips(tasks: tasks, empty: none, limit: 5, spacing: 4)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func byBoard(_ open: [TeamTask], _ x: TeamIndex) -> some View {
        let counts = Dictionary(grouping: open, by: \.boardId).mapValues(\.count)
        // Boards in the order their soonest task comes, most open first.
        var seen = Set<String>()
        let rows = open.teamSorted { ($0.due ?? "9999").teamCompare($1.due ?? "9999") }.map(\.boardId).filter { seen.insert($0).inserted }
            .compactMap { id in x.state.boards[id].map { (board: $0, n: counts[id] ?? 0) } }.teamSorted { Double($1.n - $0.n) }
        let most = Double(max(1, rows.first?.n ?? 1))
        return VStack(alignment: .leading, spacing: 0) {
            TeamTitle("By board").padding(.bottom, 12)
            if rows.isEmpty { TeamMeta("No open work.") }
            ForEach(rows, id: \.board.id) { r in
                Button { router.go(.board(r.board.id, view: nil)) } label: {
                    HStack(spacing: 12) {
                        TKBoardIcon(board: r.board, size: .xs).frame(width: 20, alignment: .leading)
                        HStack(spacing: 12) {
                            Text(r.board.string("name")).tkLine(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(width: 160, alignment: .leading)
                            TeamBar(share: Double(r.n) / most, color: TeamInk.data[1], height: 8, track: TK.surfacePage)
                        }
                        Text("\(r.n)").tkLine(.labelSm).monospacedDigit().foregroundStyle(TK.textPrimary).frame(width: 32, alignment: .trailing)
                    }
                    .padding(8).frame(minHeight: 36).contentShape(.rect)
                }
                .buttonStyle(TeamRowStyle())
                .accessibilityLabel(Text("\(r.board.string("name")): \(r.n) open"))
            }
        }
        .teamCard()
    }
}

/// The period in six figures.
struct TeamRecordCard: View {
    let record: TeamRecord?
    let loading: Bool
    let failure: String?
    let days: Int
    let blocked: Int
    let retry: () -> Void

    var body: some View {
        let period = TeamPeriod.label(days)
        VStack(alignment: .leading, spacing: 12) {
            TeamFlex(spacing: 8, alignment: .bottom) {
                TeamTitle("Last " + period)
                if let r = record { TeamMeta(r.band.label + ": " + r.band.rule.lowercased()) }
            }
            if let r = record {
                let ratio = r.estimated > 0 ? r.logged / r.estimated : nil
                TeamFlex(alignment: .top, stretch: true) {
                    stat("On time", r.percent, "\(r.onTime) of \(r.due) due")
                    stat("Finished late", "\(r.late)", "Counts against on time")
                    stat("Overdue now", "\(r.overdueNow)", "\(r.missed) due in this period", ink: r.overdueNow >= 3 ? TK.textDanger : TK.textPrimary)
                    stat("Open", "\(r.open)", "\(blocked) blocked")
                    stat("Finished", "\(r.done)", "In the last " + period)
                    stat("Time vs estimate", ratio.map { TeamMath.tenth($0) + "×" } ?? "—",
                         ratio == nil ? "No estimated tasks with time" : TeamMath.minutes(r.logged) + " of " + TeamMath.minutes(r.estimated),
                         ink: (ratio ?? 0) > 1.25 ? TK.textWarning : TK.textPrimary)
                }
            } else if let failure {
                TKErrorState(title: "Couldn’t load the track record", description: failure, action: ("Try again", retry))
            } else if loading {
                TeamLoading()
            } else {
                TeamMeta("Nothing due yet")
            }
        }
        .teamCard()
    }

    private func stat(_ label: String, _ value: String, _ sub: String, ink: Color = TK.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TeamMeta(label)
            Text(value).tkLine(TKType(size: 30, weight: .light, lineHeight: 1, tracking: -0.04, relativeTo: .title)).monospacedDigit().foregroundStyle(ink)
            TeamMeta(sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).teamRow()
        .accessibilityElement(children: .combine)
        .teamFlex(basis: 140, grow: 1)
    }
}

/// Every open task they have, soonest first, to hand over or nudge about.
struct TeamOpenWork: View {
    let index: TeamIndex
    let person: TeamPerson
    let row: TeamIndex.StandupRow?
    @State private var filter = "open"

    var body: some View {
        let open = (row?.open ?? []).teamSorted { ($0.due ?? "9999").teamCompare($1.due ?? "9999") }
        let lists = ["open": open, "overdue": open.filter(index.isOverdue), "blocked": row?.blocked ?? [], "nodate": open.filter { $0.due == nil }]
        let shown = lists[filter] ?? open
        let n = { (k: String) in lists[k]?.count ?? 0 }
        VStack(alignment: .leading, spacing: 12) {
            let tabs = TKSegmented(options: [("open", "All \(n("open"))", nil), ("overdue", "Overdue \(n("overdue"))", nil), ("blocked", "Blocked \(n("blocked"))", nil), ("nodate", "No date \(n("nodate"))", nil)],
                                   selection: $filter, size: .sm)
            TeamFlex {
                TeamTitle("Open work").frame(maxWidth: .infinity, alignment: .leading).teamFlex(basis: 0, grow: 1)
                // Wider than the card (large text): it scrolls.
                ViewThatFits(in: .horizontal) { tabs; ScrollView(.horizontal) { tabs }.scrollIndicators(.hidden) }
            }
            if shown.isEmpty {
                TeamMeta("Nothing here.").padding(.vertical, 12)
            } else {
                TeamScroll(maxHeight: 560) { ForEach(shown) { TeamPersonTask(index: index, task: $0, person: person) } }
            }
        }
        .teamCard()
    }
}

struct TeamPersonTask: View {
    let index: TeamIndex
    let task: TeamTask
    let person: TeamPerson
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let mine = person.id == engine.state.userId
        TeamControlRow(spacing: 8) {
            Button { router.go(.task(task.id)) } label: {
                TeamTaskText(title: task.title, detail: "\(task.key) · \(index.boardName(task.boardId)) · \(index.listName(task.listId))")
            }
            .buttonStyle(.plain)
        } controls: {
            if let due = engine.state.tasks[task.id].flatMap({ dueInfo($0) }) { TKDueBadge(date: due.label, status: due.status, size: .sm).fixedSize() } else { TeamMeta("No date").fixedSize() }
            TeamSelect(options: index.people.filter { $0.id != person.id }.map { .init(id: $0.id, label: $0.name) }, value: nil, placeholder: "Reassign",
                       label: "Reassign \(task.title)", searchPlaceholder: "Search people", searchable: true) { engine.teamReassign(task.id, from: person.id, to: $0) }
                .frame(minWidth: 128, maxWidth: textSize.isAccessibilitySize ? 220 : 128)
            TKIconButton("bell", label: "Nudge \(person.first) about this", size: .sm) { engine.teamNudge(task.id, toasts: toasts) }.disabled(mine).opacity(mine ? 0.45 : 1)
        }
        .padding(.vertical, 8).padding(.leading, 12).padding(.trailing, 8).teamRow(6)
        .teamTaskMenu(task.id)
    }
}

/// 1:1 notes: only the writer can read them (convex/team.ts).
struct TeamNotesCard: View {
    let person: TeamPerson
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var query = ServerQuery()
    @State private var retry = 0
    @State private var draft = ""
    @State private var editing: (id: String, body: String)?
    @State private var busy = false
    @State private var confirm: TKConfirm?

    var body: some View {
        let ws = JSONValue.string(engine.state.currentWorkspaceId ?? "")
        let notes = query.value?.array.compactMap(TeamNote.init) ?? []
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) { TKIcon("lock", size: 13).foregroundStyle(TK.textTertiary); TeamTitle("1:1 notes") }.padding(.bottom, 4)
            TeamMeta("Only you can read these, not \(person.first) or anyone else on the workspace.").fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
            TKTextArea(placeholder: "Talking points, how \(person.first) is doing, what you agreed…", text: $draft, rows: 3, maxLength: 5000)
            TKButton("Add note", variant: .primary, size: .sm) {
                run("team:addNote", ["wsId": ws, "subjectId": .string(person.id), "body": .string(draft)]) { draft = "" }
            }
            .disabled(blank(draft) || busy).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 8)
            VStack(alignment: .leading, spacing: 8) {
                if let why = query.failure {
                    TKErrorState(title: "Couldn’t load your notes", description: why, action: ("Try again", { retry += 1 }))
                } else if query.value == nil {
                    TeamLoading()
                } else if notes.isEmpty && !engine.isDemo {
                    TeamMeta("No notes yet.")
                } else if !notes.isEmpty {
                    TeamScroll(maxHeight: 460, cutBottom: false, bottom: 4) { ForEach(notes) { note($0) } }
                }
            }
            .padding(.top, 12)
        }
        .teamCard()
        .following(query, "team:notes", ["wsId": ws, "subjectId": .string(person.id)], retry: retry)
        .tkConfirm($confirm)
    }

    private func note(_ n: TeamNote) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TeamMeta(n.when + (n.edited ? " · edited" : "")).frame(maxWidth: .infinity, alignment: .leading)
                TKIconButton("pencil", label: "Edit this note", size: .sm) { editing = (n.id, n.body) }
                TKIconButton("trash", label: "Delete this note", size: .sm) {
                    confirm = TKConfirm(title: "Delete this note?", message: "It can’t be brought back.", action: "Delete note") { run("team:removeNote", ["id": .string(n.id)]) }
                }
            }
            if let e = editing, e.id == n.id {
                TKTextArea(placeholder: "Edit this note", text: Binding(get: { editing?.body ?? "" }, set: { editing = (n.id, $0) }), rows: 3, maxLength: 5000)
                HStack(spacing: 8) {
                    Spacer()
                    TKButton("Cancel", variant: .subtle, size: .sm) { editing = nil }
                    TKButton("Save", variant: .primary, size: .sm) { run("team:updateNote", ["id": .string(n.id), "body": .string(e.body)]) { editing = nil } }
                        .disabled(blank(e.body) || busy)
                }
                .padding(.top, 4)
            } else {
                Text(n.body).tkLine(.bodySm).foregroundStyle(TK.textPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).teamRow(6)
    }

    private func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func run(_ name: String, _ args: [String: JSONValue], then: @escaping () -> Void = {}) {
        // The sample workspace keeps no notes; the web demo takes the text and says nothing.
        if engine.isDemo { then(); return }
        busy = true
        Task {
            defer { busy = false }
            do { try await engine.mutation(name, args); then() } catch {
                toasts.push(Toast(tone: .error, title: "Couldn’t save the note", description: error.localizedDescription))
            }
        }
    }
}
