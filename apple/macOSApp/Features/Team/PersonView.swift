import SwiftUI
import TaskeniKit

/// A teammate's 1:1 page (owners and admins): their track record, standup, open work, work by
/// board, and private 1:1 notes. Reassign and nudge from their tasks.
struct PersonView: View {
    let userId: String

    @State private var showScope = false

    private var store: TeamStore { .shared }

    var body: some View {
        let name = store.person(userId)?.name ?? store.profile(userId).name
        WorkspacePageScaffold(maxWidth: 1360) {
            content
        }
        .navigationTitle(name)
        .navigationSubtitle(TeamView.scopeText)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                BoardScopeButton(boards: BoardScopeButton.workspaceBoards, selected: store.boards, includesPeriod: true, open: $showScope) { TeamActions.setBoards($0) }
            }
        }
        .task { await TeamActions.load(force: false) }
        .workspaceActions(WorkspaceActions(refresh: { Task { await TeamActions.load(force: true) } }, boards: { showScope = true }))
    }

    @ViewBuilder private var content: some View {
        if let screen = store.screen {
            if !screen.manager {
                EmptyState(String(localized: "Only Owners and Admins Can Open 1:1 Pages"), icon: "lock").frame(minHeight: 400)
            } else if store.person(userId) == nil {
                EmptyState(String(localized: "This Person Isn't on the Workspace"), icon: "user", message: String(localized: "Go back to the Team page to see everyone.")).frame(minHeight: 400)
            } else {
                PersonHeader(userId: userId)
                if let r = store.record(userId) { PersonRecordCard(record: r) }
                TeamPair(minColumn: 400) {
                    PersonStandupCard(userId: userId, screen: screen)
                    PersonOpenWorkCard(userId: userId, screen: screen)
                    PersonByBoardCard(userId: userId, screen: screen)
                } trailing: {
                    PersonNotesCard(userId: userId)
                }
            }
        } else if let error = store.error {
            EmptyState(String(localized: "Couldn't Load This Page"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await TeamActions.load(force: true) } }
            }
            .frame(minHeight: 400)
        } else {
            ProgressView("Loading…").frame(maxWidth: .infinity, minHeight: 300)
        }
    }
}

private struct PersonHeader: View {
    let userId: String

    var body: some View {
        let store = TeamStore.shared
        let p = store.profile(userId)
        let person = store.person(userId)
        let role: String = switch person?.role {
        case "owner": String(localized: "Owner")
        case "admin": String(localized: "Admin")
        case "guest": String(localized: "Guest")
        default: String(localized: "Member")
        }
        let line = [person?.title, role, store.record(userId)?.reason].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 14) {
            Avatar(name: p.name, color: p.color, image: p.avatar, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(p.name).font(.title2.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                    if let band = store.record(userId)?.band { TeamBandTag(band: band) }
                }
                Text(line).foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct PersonRecordCard: View {
    let record: TeamScreen.Record

    var body: some View {
        let store = TeamStore.shared
        let r = record
        let ratio = r.estimated > 0 ? r.logged / r.estimated : nil
        WorkspaceCard(String(localized: "Last \(store.periodLabel.localizedCapitalized)"), caption: "\(TeamBand.label(r.band)): \(TeamBand.rule(r.band).lowercased())") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                TeamStat(label: String(localized: "On Time"), value: TeamFormat.percent(r.rate), detail: String(localized: "\(r.onTime) of \(r.due) due"))
                TeamStat(label: String(localized: "Finished Late"), value: "\(r.late)", detail: String(localized: "Counts against on time"))
                TeamStat(label: String(localized: "Overdue Now"), value: "\(r.overdueNow)", detail: String(localized: "\(r.missed) due in this period"), tone: r.overdueNow >= 3 ? Palette.danger : Palette.ink)
                TeamStat(label: String(localized: "Open"), value: "\(r.open)", detail: String(localized: "\(store.standup(r.userId)?.blocked.count ?? 0) blocked"))
                TeamStat(label: String(localized: "Finished"), value: "\(r.done)", detail: String(localized: "In the last \(store.periodLabel)"))
                TeamStat(label: String(localized: "Time vs Estimate"), value: ratio.map { String(format: "%.1f×", $0) } ?? "—",
                         detail: ratio == nil ? String(localized: "No estimated tasks with time") : String(localized: "\(TeamFormat.minutes(r.logged)) of \(TeamFormat.minutes(r.estimated))"),
                         tone: (ratio ?? 0) > 1.25 ? Palette.warning : Palette.ink)
            }
        }
    }
}

private struct PersonStandupCard: View {
    let userId: String
    let screen: TeamScreen

    var body: some View {
        let s = TeamStore.shared.standup(userId)
        let way = NSOrderedSet(array: (s?.blocked ?? []) + (s?.overdue ?? [])).array.compactMap { $0 as? String }
        WorkspaceCard(String(localized: "Standup")) {
            VStack(alignment: .leading, spacing: 6) {
                TeamStandupLine(label: screen.standup.sinceLabel, ids: s?.done ?? [], empty: String(localized: "Nothing finished"), max: 5)
                TeamDivider()
                TeamStandupLine(label: String(localized: "Today"), ids: s?.dueToday ?? [], empty: String(localized: "Nothing due today"), max: 5)
                TeamDivider()
                TeamStandupLine(label: String(localized: "In the Way"), ids: way, empty: String(localized: "Nothing"), tone: way.isEmpty ? Palette.secondary : Palette.warning, max: 5)
            }
        }
    }
}

private struct PersonOpenWorkCard: View {
    let userId: String
    let screen: TeamScreen
    @State private var filter = "all"
    @State private var limit = 25
    @State private var reassigning: String?

    var body: some View {
        let store = TeamStore.shared
        let blockedIds = Set(screen.blocked.map(\.task))
        let mine = screen.tasks.filter { !$0.done && $0.assigneeIds.contains(userId) }
            .sorted { ($0.dueDate ?? "9999") < ($1.dueDate ?? "9999") }
        let overdue = mine.filter { ($0.dueDate ?? "9999") < screen.today }
        let blocked = mine.filter { blockedIds.contains($0.id) }
        let noDate = mine.filter { $0.dueDate == nil }
        let shown = switch filter {
        case "overdue": overdue
        case "blocked": blocked
        case "nodate": noDate
        default: mine
        }
        let isMe = userId == screen.me
        WorkspaceCard(String(localized: "Open Work")) {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Show", selection: $filter) {
                    Text("All \(mine.count)").tag("all")
                    Text("Overdue \(overdue.count)").tag("overdue")
                    Text("Blocked \(blocked.count)").tag("blocked")
                    Text("No Date \(noDate.count)").tag("nodate")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .onChange(of: filter) { limit = 25 }
                .accessibilityIdentifier("person.filter")
                VStack(spacing: 0) {
                    if shown.isEmpty { TeamEmptyLine(String(localized: "Nothing here.")) }
                    ForEach(shown.prefix(limit)) { t in
                        TeamDivider()
                        TeamTaskLine(t, today: screen.today) {
                            RowIconButton(icon: "user-plus", label: String(localized: "Reassign \(t.key)")) { reassigning = t.id }
                                .debugModal(delay: 2) { if $0 == "person.reassign", DebugModal.once($0) { reassigning = t.id } }
                                .popover(isPresented: Binding(get: { reassigning == t.id }, set: { if !$0 { reassigning = nil } }), arrowEdge: .trailing) {
                                    PersonPickerPopover(title: String(localized: "Reassign \(t.key)"), people: store.everyone.filter { $0.id != userId }) {
                                        TeamActions.reassign(t, from: userId, to: $0.id)
                                    }
                                }
                            TeamNudgeButton(task: t, disabled: isMe)
                        }
                    }
                    if shown.count > limit {
                        TeamDivider()
                        TeamMoreButton(String(localized: "Show \(min(25, shown.count - limit)) More")) { limit += 25 }
                    }
                }
            }
        }
    }
}

private struct PersonByBoardCard: View {
    let userId: String
    let screen: TeamScreen
    @Environment(Router.self) private var router

    var body: some View {
        let store = TeamStore.shared
        let mine = screen.tasks.filter { !$0.done && $0.assigneeIds.contains(userId) }
        let groups = Dictionary(grouping: mine, by: \.boardId).map { (id: $0.key, count: $0.value.count) }.sorted { $0.count > $1.count }
        let peak = max(1, groups.map(\.count).max() ?? 1)
        WorkspaceCard(String(localized: "By Board")) {
            VStack(spacing: 0) {
                if groups.isEmpty { TeamEmptyLine(String(localized: "No open work.")) }
                ForEach(groups, id: \.id) { g in
                    let b = store.board(g.id)
                    TeamDivider()
                    Button { router.openBoard(g.id) } label: {
                        HStack(spacing: 10) {
                            BoardTile(id: g.id, icon: b?.icon, color: b?.colorHex, size: 24)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(store.boardName(g.id)).font(.callout.weight(.medium)).foregroundStyle(Palette.ink)
                                    Spacer()
                                    Text("\(g.count)").monospacedDigit().foregroundStyle(Palette.secondary)
                                }
                                TeamBar(fraction: Double(g.count) / Double(peak))
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.teamRow)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "\(store.boardName(g.id)): \(g.count) open"))
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
    }
}

/// Private 1:1 notes: only their writer can read them.
private struct PersonNotesCard: View {
    let userId: String
    @State private var notes: [TeamNote]?
    @State private var draft = ""
    @State private var editing: String?
    @State private var editText = ""
    @State private var deleting: TeamNote?
    @State private var saving = false
    @FocusState private var focused: Bool

    var body: some View {
        let first = TeamFormat.first(TeamStore.shared.profile(userId).name)
        WorkspaceCard(String(localized: "1:1 Notes"), icon: "lock", caption: String(localized: "Only you can read these, not \(first) or anyone else on the workspace.")) {
            VStack(alignment: .leading, spacing: 10) {
                TextField(String(localized: "Talking points, how \(first) is doing, what you agreed…"), text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(3...10)
                    .focused($focused)
                    .padding(10)
                    .background(Palette.raised, in: ConcentricRectangle())
                    .onChange(of: draft) { if draft.count > 5000 { draft = String(draft.prefix(5000)) } }
                    .onKeyPress(.return, phases: .down) { press in
                        guard press.modifiers.contains(.command) else { return .ignored }
                        Task { await add() }
                        return .handled
                    }
                    .accessibilityIdentifier("person.noteField")
                HStack {
                    Text("⌘↩ adds the note").font(.subheadline).foregroundStyle(Palette.tertiary)
                    Spacer()
                    Button("Add Note") { Task { await add() } }
                        .buttonStyle(.prominent)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                        .accessibilityIdentifier("person.addNote")
                }
                if let notes {
                    if notes.isEmpty { TeamEmptyLine(String(localized: "No notes yet.")) }
                    ForEach(notes) { n in
                        TeamDivider()
                        noteRow(n)
                    }
                } else {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 28)
                }
            }
        }
        .task(id: userId) { await load() }
        .confirmationDialog("Delete this note?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { n in
            Button("Delete Note", role: .destructive) { Task { await remove(n) } }
        } message: { _ in
            Text("It can't be brought back.")
        }
    }

    @ViewBuilder private func noteRow(_ n: TeamNote) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(stamp(n)).font(.subheadline).foregroundStyle(Palette.secondary)
                Spacer()
                if editing != n.id {
                    Button { editText = n.body; editing = n.id } label: { Image(lucide: "pencil", size: 13) }
                        .buttonStyle(.icon)
                        .foregroundStyle(Palette.secondary)
                        .help("Edit this note")
                        .accessibilityLabel("Edit this note")
                    Button { deleting = n } label: { Image(lucide: "trash", size: 13) }
                        .buttonStyle(.icon)
                        .foregroundStyle(Palette.secondary)
                        .help("Delete this note")
                        .accessibilityLabel("Delete this note")
                }
            }
            if editing == n.id {
                TextField("Note", text: $editText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(3...12)
                    .padding(10)
                    .background(Palette.raised, in: ConcentricRectangle())
                HStack {
                    Spacer()
                    Button("Cancel", role: .cancel) { editing = nil }
                        .keyboardShortcut(.cancelAction)
                    Button("Save") { Task { await save(n) } }
                        .buttonStyle(.prominent)
                        .disabled(editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                }
            } else {
                Text(n.body).foregroundStyle(Palette.ink).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .contextMenu {
            Button("Edit") { editText = n.body; editing = n.id }
            Button { Clipboard.copy(n.body) } label: { Label("Copy", lucide: "copy") }
            Divider()
            Button("Delete…", role: .destructive) { deleting = n }
        }
        .accessibilityElement(children: editing == n.id ? .contain : .combine)
        // The body is selectable text (exposed as a value), so the row names it explicitly.
        .accessibilityLabel(editing == n.id ? Text("Editing note") : Text(verbatim: "\(stamp(n)). \(n.body)"))
        .accessibilityIdentifier("person.note.\(n.id)")
        .accessibilityActions {
            if editing != n.id {
                Button("Edit") { editText = n.body; editing = n.id }
                Button("Delete") { deleting = n }
            }
        }
    }

    private func stamp(_ n: TeamNote) -> String {
        let d = Date(timeIntervalSince1970: n.createdAt / 1000).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
        return n.updatedAt > n.createdAt + 60_000 ? String(localized: "\(d) · edited") : d
    }

    // MARK: server

    private func load() async {
        #if DEBUG
        if AppState.shared.isDemo { notes = TeamDemo.notes(userId); return }
        #endif
        guard let api = AppState.shared.session.api() else { notes = []; return }
        notes = (try? await api.teamNotes(userId)) ?? notes ?? []
    }

    private func add() async {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !saving else { return }
        saving = true
        defer { saving = false }
        #if DEBUG
        if AppState.shared.isDemo {
            let all = [TeamDemo.makeNote(body)] + (notes ?? [])
            TeamDemo.setNotes(userId, all)
            Motion.perform { notes = all }
            draft = ""
            return
        }
        #endif
        await run {
            _ = try await $0.addTeamNote(userId, body: body)
            draft = ""
        }
    }

    private func save(_ n: TeamNote) async {
        let body = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        saving = true
        defer { saving = false }
        #if DEBUG
        if AppState.shared.isDemo {
            let all = (notes ?? []).map { $0.id == n.id ? TeamDemo.edited($0, body: body) : $0 }
            TeamDemo.setNotes(userId, all)
            notes = all
            editing = nil
            return
        }
        #endif
        await run {
            _ = try await $0.updateTeamNote(n.id, body: body)
            editing = nil
        }
    }

    private func remove(_ n: TeamNote) async {
        #if DEBUG
        if AppState.shared.isDemo {
            let all = (notes ?? []).filter { $0.id != n.id }
            TeamDemo.setNotes(userId, all)
            Motion.perform { notes = all }
            return
        }
        #endif
        await run { _ = try await $0.removeTeamNote(n.id) }
    }

    private func run(_ work: (TaskeniAPI) async throws -> Void) async {
        guard let api = AppState.shared.session.api() else { return }
        do {
            try await work(api)
            await load()
        } catch {
            AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't save the note. \(AppState.shared.message(for: error))"), isError: true)
        }
    }
}
