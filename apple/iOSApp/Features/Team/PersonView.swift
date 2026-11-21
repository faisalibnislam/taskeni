import SwiftUI
import TaskeniKit

/// A teammate's 1:1 page (owners and admins): their track record, standup, open work, work by
/// board, and private 1:1 notes. Reassign and nudge from their tasks.
struct PersonView: View {
    let userId: String
    @State private var showBoards = false

    private var store: TeamStore { .shared }

    var body: some View {
        let name = store.person(userId)?.name ?? store.profile(userId).name
        TeamPage(maxWidth: 1360) {
            content
        }
        .navigationTitle(name)
        .toolbar { TeamFilterMenu(showBoards: $showBoards) }
        .refreshable { await TeamActions.load(force: true) }
        .task { await TeamActions.load(force: false) }
        .sheet(isPresented: $showBoards) {
            TeamBoardsSheet(boards: TeamFilterMenu.boardItems, selected: store.boards) { store.boards = $0 }
        }
    }

    @ViewBuilder private var content: some View {
        if let screen = store.screen {
            if !screen.manager {
                EmptyState(String(localized: "Only Owners and Admins Can Open 1:1 Pages"), icon: "lock").frame(minHeight: 400)
            } else if store.person(userId) == nil {
                EmptyState(String(localized: "This Person Isn't on the Workspace"), icon: "user", message: String(localized: "Go back to the Team page to see everyone.")).frame(minHeight: 400)
            } else {
                PersonHeader(userId: userId, screen: screen)
                if let r = store.record(userId) { PersonRecordCard(record: r) }
                TeamPair {
                    PersonStandupCard(userId: userId, screen: screen)
                    PersonOpenWorkCard(userId: userId, screen: screen)
                    PersonByBoardCard(userId: userId, screen: screen)
                } trailing: {
                    PersonNotesCard(userId: userId)
                }
            }
        } else if let error = store.error {
            EmptyState(String(localized: "Couldn't Load This Page"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await TeamActions.load(force: true) } }.buttonStyle(.bordered)
            }
            .frame(minHeight: 400)
        } else {
            ProgressView("Loading…").frame(maxWidth: .infinity, minHeight: 300)
        }
    }
}

private struct PersonHeader: View {
    let userId: String
    let screen: TeamScreen
    @Environment(\.dynamicTypeSize) private var type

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
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            Avatar(name: p.name, color: p.color, image: p.avatar, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                if let band = store.record(userId)?.band { TeamBandTag(band: band) }
                Text(line).font(.subheadline).foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }
}

private struct PersonRecordCard: View {
    let record: TeamScreen.Record
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let store = TeamStore.shared
        let r = record
        let ratio = r.estimated > 0 ? r.logged / r.estimated : nil
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Last \(store.periodLabel)")
            Text("\(TeamBand.label(r.band)): \(TeamBand.rule(r.band).lowercased())").font(.subheadline).foregroundStyle(Palette.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 320 : 150), spacing: 10)], spacing: 10) {
                TeamStat(label: String(localized: "On time"), value: r.rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—", detail: String(localized: "\(r.onTime) of \(r.due) due"))
                TeamStat(label: String(localized: "Finished late"), value: "\(r.late)", detail: String(localized: "Counts against on time"))
                TeamStat(label: String(localized: "Overdue now"), value: "\(r.overdueNow)", detail: String(localized: "\(r.missed) due in this period"), tone: r.overdueNow >= 3 ? Palette.danger : Palette.ink)
                TeamStat(label: String(localized: "Open"), value: "\(r.open)", detail: String(localized: "\(store.standup(r.userId)?.blocked.count ?? 0) blocked"))
                TeamStat(label: String(localized: "Finished"), value: "\(r.done)", detail: String(localized: "In the last \(store.periodLabel)"))
                TeamStat(label: String(localized: "Time vs estimate"), value: ratio.map { String(format: "%.1f×", $0) } ?? "—",
                         detail: ratio == nil ? String(localized: "No estimated tasks with time") : String(localized: "\(TeamFormat.minutes(r.logged)) of \(TeamFormat.minutes(r.estimated))"),
                         tone: (ratio ?? 0) > 1.25 ? Palette.warning : Palette.ink)
            }
        }
        .card()
    }
}

private struct PersonStandupCard: View {
    let userId: String
    let screen: TeamScreen

    var body: some View {
        let s = TeamStore.shared.standup(userId)
        let way = NSOrderedSet(array: (s?.blocked ?? []) + (s?.overdue ?? [])).array.compactMap { $0 as? String }
        VStack(alignment: .leading, spacing: 6) {
            CardHeader("Standup")
            TeamStandupLine(label: screen.standup.sinceLabel, ids: s?.done ?? [], empty: String(localized: "Nothing finished"), max: 5)
            TeamDivider()
            TeamStandupLine(label: String(localized: "Today"), ids: s?.dueToday ?? [], empty: String(localized: "Nothing due today"), max: 5)
            TeamDivider()
            TeamStandupLine(label: String(localized: "In the way"), ids: way, empty: String(localized: "Nothing"), tone: way.isEmpty ? Palette.secondary : Palette.warning, max: 5)
        }
        .card()
    }
}

private struct PersonOpenWorkCard: View {
    let userId: String
    let screen: TeamScreen
    @State private var filter = "all"
    @State private var limit = 25
    @State private var reassigning: TeamScreen.TaskRow?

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
        VStack(alignment: .leading, spacing: 8) {
            CardHeader("Open Work")
            ScrollView(.horizontal) {
                Picker("Show", selection: $filter) {
                    Text("All \(mine.count)").tag("all")
                    Text("Overdue \(overdue.count)").tag("overdue")
                    Text("Blocked \(blocked.count)").tag("blocked")
                    Text("No Date \(noDate.count)").tag("nodate")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .scrollIndicators(.hidden)
            .onChange(of: filter) { limit = 25 }
            VStack(spacing: 0) {
                if shown.isEmpty { TeamEmptyLine("Nothing here.") }
                ForEach(shown.prefix(limit)) { t in
                    TeamTaskLine(t, today: screen.today) {
                        Button { reassigning = t } label: {
                            Image(lucide: "user-plus", size: 18).frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(String(localized: "Reassign \(t.key)"))
                        TeamNudgeButton(task: t, disabled: isMe)
                    }
                    TeamDivider()
                }
                if shown.count > limit {
                    TeamMoreButton(String(localized: "Show \(min(25, shown.count - limit)) More")) { limit += 25 }
                }
            }
        }
        .card()
        .sheet(item: $reassigning) { t in
            PeoplePickerSheet(title: String(localized: "Reassign \(t.key)"), people: store.everyone.filter { $0.id != userId }, selected: [], multiple: false) { ids in
                if let to = ids.first { TeamActions.reassign(t, from: userId, to: to) }
            }
        }
    }
}

private struct PersonByBoardCard: View {
    let userId: String
    let screen: TeamScreen

    var body: some View {
        let store = TeamStore.shared
        let mine = screen.tasks.filter { !$0.done && $0.assigneeIds.contains(userId) }
        let groups = Dictionary(grouping: mine, by: \.boardId).map { (id: $0.key, count: $0.value.count) }.sorted { $0.count > $1.count }
        let peak = max(1, groups.map(\.count).max() ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            CardHeader("By Board").padding(.bottom, 6)
            if groups.isEmpty { TeamEmptyLine("No open work.") }
            ForEach(groups, id: \.id) { g in
                let b = store.board(g.id)
                TeamDivider()
                Button { AppState.shared.router.openBoard(g.id) } label: {
                    HStack(spacing: 12) {
                        BoardTile(id: g.id, icon: b?.icon, color: b?.colorHex, size: 28)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(store.boardName(g.id)).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
                                Spacer()
                                Text("\(g.count)").font(.subheadline).monospacedDigit().foregroundStyle(Palette.secondary)
                            }
                            TeamBar(fraction: Double(g.count) / Double(peak))
                        }
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.teamRow)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "\(store.boardName(g.id)): \(g.count) open"))
                .accessibilityAddTraits(.isButton)
            }
        }
        .card()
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
        VStack(alignment: .leading, spacing: 10) {
            CardHeader("1:1 Notes", icon: "lock")
            TeamCaption("Only you can read these, not \(first) or anyone else on the workspace.")
            TextField("Talking points, how \(first) is doing, what you agreed…", text: $draft, axis: .vertical)
                .lineLimit(3...8)
                .focused($focused)
                .padding(12)
                .background(Palette.raised, in: ConcentricRectangle())
                .onChange(of: draft) { if draft.count > 5000 { draft = String(draft.prefix(5000)) } }
                .accessibilityIdentifier("person.noteField")
            HStack {
                Spacer()
                Button {
                    Task { await add() }
                } label: {
                    Text("Add Note").frame(minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                .accessibilityIdentifier("person.addNote")
            }
            if let notes {
                if notes.isEmpty { TeamEmptyLine("No notes yet.") }
                ForEach(notes) { n in
                    TeamDivider()
                    noteRow(n)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: Metrics.touch)
            }
        }
        .card()
        .task(id: userId) { await load() }
        .confirmationDialog("Delete This Note?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { n in
            Button("Delete Note", role: .destructive) { Task { await remove(n) } }
        } message: { _ in
            Text("It can't be brought back.")
        }
    }

    @ViewBuilder private func noteRow(_ n: TeamNote) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(stamp(n)).font(.footnote).foregroundStyle(Palette.secondary)
                Spacer()
                if editing != n.id {
                    Menu {
                        Button { editText = n.body; editing = n.id } label: { Label("Edit", lucide: "pencil") }
                        Button(role: .destructive) { deleting = n } label: { Label("Delete", lucide: "trash") }
                    } label: {
                        Image(lucide: "ellipsis", size: 18).frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                    }
                    .accessibilityLabel("Note actions")
                }
            }
            if editing == n.id {
                TextField("Note", text: $editText, axis: .vertical)
                    .lineLimit(3...10)
                    .padding(12)
                    .background(Palette.raised, in: ConcentricRectangle())
                HStack {
                    Spacer()
                    Button("Cancel") { editing = nil }.buttonStyle(.bordered)
                    Button("Save") { Task { await save(n) } }
                        .buttonStyle(.borderedProminent)
                        .disabled(editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                }
            } else {
                Text(n.body).font(.body).foregroundStyle(Palette.ink).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: editing == n.id ? .contain : .combine)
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
        guard !body.isEmpty else { return }
        saving = true
        defer { saving = false }
        #if DEBUG
        if AppState.shared.isDemo {
            let all = [TeamDemo.makeNote(body)] + (notes ?? [])
            TeamDemo.setNotes(userId, all)
            Motion.perform { notes = all }
            draft = ""
            focused = false
            Haptics.success()
            return
        }
        #endif
        await run {
            _ = try await $0.addTeamNote(userId, body: body)
            draft = ""
            focused = false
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
            Haptics.warning()
            AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't save the note. \(AppState.shared.message(for: error))"), isError: true)
        }
    }
}
