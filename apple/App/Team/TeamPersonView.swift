import SwiftUI
import TaskeniKit

/// A person's 1:1 page (src/app-view/features/team/PersonPage.jsx), for owners and admins: their
/// track record for the period, their standup, every open task (reassign it, or nudge them), where
/// their work sits by board, and private notes only you can read.
struct TeamPersonView: View {
    let userId: String
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @Bindable private var store = TeamStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let s = store.screen {
                    if !s.manager || store.person(userId) == nil {
                        TKEmptyState(icon: "users", title: store.person(userId) == nil && s.manager ? "This person isn't on the workspace" : "Only owners and admins can open 1:1 pages",
                                     message: "Go back to the Team page to see everyone.")
                            .tkCard()
                    } else {
                        header(s)
                        RecordCard(userId: userId)
                        if hSize == .regular {
                            HStack(alignment: .top, spacing: 16) {
                                VStack(spacing: 16) { work }.frame(maxWidth: .infinity)
                                NotesCard(userId: userId).frame(maxWidth: .infinity)
                            }
                        } else {
                            work
                            NotesCard(userId: userId)
                        }
                    }
                } else if let error = store.error {
                    TKEmptyState(icon: "cloud-off", title: "Couldn't load this page", message: error, actionTitle: "Try again") { Task { await store.load() } }.tkCard()
                } else {
                    HStack(spacing: 8) { TKSpinner(); Text("Loading…").font(TK.Font.bodySm).foregroundStyle(TK.ink3) }.padding(.vertical, 32)
                }
            }
            // The same margins as the other iPad pages (32pt, 20 at the top); it sat 16pt from
            // the sidebar and ran almost to the screen's edge.
            .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
            .padding(.top, hSize == .regular ? 20 : 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 1360)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(store.profile(userId).name)
        .toolbarTitleDisplayMode(.inline)
        .tkPage()
        .refreshable { await store.load() }
        .task { await store.load(force: false) }
    }

    @ViewBuilder private var work: some View {
        StandupPanel(userId: userId)
        OpenWorkCard(userId: userId)
        ByBoardCard(userId: userId)
    }

    private func header(_ s: TeamScreen) -> some View {
        let p = store.profile(userId)
        let r = store.record(userId)
        let role = store.person(userId)?.role ?? "member"
        let roleLabel = role == "owner" ? "Owner" : role == "admin" ? "Admin" : role == "guest" ? "Guest" : "Member"
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                Avatar(name: p.name, color: p.color, image: p.avatar, size: 48)
                VStack(alignment: .leading, spacing: 8) {
                    Text(p.name).tkPageTitle().foregroundStyle(TK.ink).lineLimit(2).accessibilityAddTraits(.isHeader)
                    if let r { BandTag(band: r.band) }
                }
            }
            Text(([p.detail, roleLabel].compactMap { $0 }.filter { !$0.isEmpty } + [r?.reason].compactMap { $0 }).joined(separator: " · "))
                .font(TK.Font.bodySm).foregroundStyle(TK.ink2).fixedSize(horizontal: false, vertical: true)
            TKSegmented(options: TeamStore.periods.map { ($0.days, $0.label) }, selection: $store.days, size: .sm, fullWidth: hSize != .regular)
        }
    }
}

// MARK: - Track record

private struct RecordCard: View {
    let userId: String

    var body: some View {
        let store = TeamStore.shared
        let r = store.record(userId)
        let blocked = store.standup(userId)?.blocked.count ?? 0
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                TKSectionTitle(text: "Last \(store.periodLabel)")
                if let r { Text("\(Band.label(r.band)): \(Band.rule(r.band).lowercased())").font(TK.Font.meta).foregroundStyle(TK.ink3) }
            }
            .padding(.bottom, 12)
            if let r {
                let ratio = r.estimated > 0 ? r.logged / r.estimated : nil
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                    stat("On time", r.rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—", "\(r.onTime) of \(r.due) due")
                    stat("Finished late", "\(r.late)", "Counts against on time")
                    stat("Overdue now", "\(r.overdueNow)", "\(r.missed) due in this period", tone: r.overdueNow >= 3 ? TK.danger : nil)
                    stat("Open", "\(r.open)", "\(blocked) blocked")
                    stat("Finished", "\(r.done)", "In the last \(store.periodLabel)")
                    stat("Time vs estimate", ratio.map { "\(($0 * 10).rounded() / 10)×" } ?? "—",
                         ratio == nil ? "No estimated tasks with time" : "\(fmtMinutes(r.logged)) of \(fmtMinutes(r.estimated))",
                         tone: (ratio ?? 0) > 1.25 ? TK.warning : nil)
                }
            } else {
                TKSpinner()
            }
        }
        .tkCard()
    }

    private func stat(_ label: String, _ value: String, _ sub: String, tone: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(TK.Font.meta).foregroundStyle(TK.ink3)
            Text(value).font(TK.Font.displaySm).tracking(-1.2).monospacedDigit().foregroundStyle(tone ?? TK.ink).lineLimit(1).minimumScaleFactor(0.7)
            Text(sub).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tkRow(radius: TK.R.xxl)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Standup

private struct StandupPanel: View {
    let userId: String
    @Environment(Router.self) private var router

    var body: some View {
        let store = TeamStore.shared
        let st = store.standup(userId)
        let inTheWay = Array(NSOrderedSet(array: (st?.blocked ?? []) + (st?.overdue ?? []))) as? [String] ?? []
        VStack(alignment: .leading, spacing: 12) {
            TKSectionTitle(text: "Standup")
            column(store.screen?.standup.sinceLabel ?? "Yesterday", store.tasks(st?.done ?? []), none: "Nothing finished")
            column("Today", store.tasks(st?.dueToday ?? []), none: "Nothing due today")
            column("In the way", store.tasks(inTheWay), none: "Nothing")
        }
        .tkCard()
    }

    private func column(_ label: String, _ tasks: [TeamScreen.TaskRow], none: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(TK.Font.meta).foregroundStyle(TK.ink3)
            if tasks.isEmpty { Text(none).font(TK.Font.meta).foregroundStyle(TK.ink3) }
            ForEach(tasks.prefix(5)) { t in
                Button { router.openTask(t.key) } label: {
                    Text(t.title).lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .font(TK.Font.bodySm).foregroundStyle(TK.ink).buttonStyle(.plain)
            }
            if tasks.count > 5 { Text("+\(tasks.count - 5) more").font(TK.Font.meta).foregroundStyle(TK.ink3) }
        }
    }
}

// MARK: - Open work

private struct OpenWorkCard: View {
    let userId: String
    @State private var filter = "open"
    @State private var reassigning: TeamScreen.TaskRow?
    @State private var limit = 25

    var body: some View {
        let store = TeamStore.shared
        let st = store.standup(userId)
        let today = store.screen?.today ?? ""
        let open = store.tasks(st?.open ?? [])
        let lists: [String: [TeamScreen.TaskRow]] = [
            "open": open,
            "overdue": open.filter { ($0.dueDate ?? "9999") < today },
            "blocked": store.tasks(st?.blocked ?? []),
            "nodate": open.filter { $0.dueDate == nil },
        ]
        let shown = lists[filter] ?? open
        let first = store.profile(userId).name.split(separator: " ").first.map(String.init) ?? ""
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "Open work")
            ScrollView(.horizontal) {
                TKSegmented(options: [("open", "All \(lists["open"]!.count)"), ("overdue", "Overdue \(lists["overdue"]!.count)"),
                                      ("blocked", "Blocked \(lists["blocked"]!.count)"), ("nodate", "No date \(lists["nodate"]!.count)")],
                            selection: Binding(get: { filter }, set: { filter = $0; limit = 25 }), size: .sm)
            }
            .scrollIndicators(.hidden)
            .padding(.bottom, 12)
            .tkEdgeFade()
            LazyVStack(spacing: 8) {
                ForEach(shown.prefix(limit)) { t in
                    TeamTaskLine(task: t) {
                        TKIconButton(icon: "user", label: "Reassign \(t.key)", size: .sm) { reassigning = t }
                        TKIconButton(icon: "bell", label: "Nudge \(first) about this", size: .sm) { store.nudge(t) }
                            .disabled(userId == store.screen?.me)
                    }
                }
                if shown.isEmpty { Text("Nothing here.").font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 12) }
                if shown.count > limit {
                    TKButton("Show \(min(25, shown.count - limit)) more", variant: .subtle, size: .sm) { limit += 25 }.frame(maxWidth: .infinity)
                }
            }
        }
        .tkCard()
        .tkSheet(item: $reassigning, title: { "Reassign \($0.key)" }) { t in
            TKPersonPicker(people: store.everyone.filter { $0.id != userId }) { p in store.reassign(t, from: userId, to: p.id) }
        }
    }
}

// MARK: - By board

private struct ByBoardCard: View {
    let userId: String
    @Environment(Router.self) private var router

    var body: some View {
        let store = TeamStore.shared
        let open = store.tasks(store.standup(userId)?.open ?? [])
        let counts = Dictionary(grouping: open, by: \.boardId).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
        let peak = max(1, counts.first?.1 ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: "By board")
            if counts.isEmpty { Text("No open work.").font(TK.Font.meta).foregroundStyle(TK.ink3) }
            ForEach(counts, id: \.0) { id, n in
                let b = store.board(id)
                Button { router.openBoard(id) } label: {
                    HStack(spacing: 12) {
                        BoardTile(id: id, icon: b?.icon, colorHex: b?.colorHex, size: 20)
                        Text(store.boardName(id)).font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(1).frame(width: 120, alignment: .leading)
                        TKBar(fraction: Double(n) / Double(peak), color: TK.data[1])
                        Text("\(n)").font(TK.Font.labelSm).monospacedDigit().foregroundStyle(TK.ink).frame(width: 28, alignment: .trailing)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(store.boardName(id)): \(n) open")
            }
        }
        .tkCard()
    }
}

// MARK: - 1:1 notes

private struct NotesCard: View {
    let userId: String
    @State private var notes: [TeamNote]?
    @State private var draft = ""
    @State private var editing: (id: String, body: String)?
    @State private var deleting: TeamNote?
    @State private var busy = false

    var body: some View {
        let first = TeamStore.shared.profile(userId).name.split(separator: " ").first.map(String.init) ?? "them"
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TKIcon("lock", size: 13).foregroundStyle(TK.ink3)
                TKSectionTitle(text: "1:1 notes")
            }
            .padding(.bottom, 4)
            Text("Only you can read these, not \(first) or anyone else on the workspace.").font(TK.Font.meta).foregroundStyle(TK.ink3).padding(.bottom, 12)
            TKTextArea(placeholder: "Talking points, how \(first) is doing, what you agreed…", text: $draft, maxLength: 5000)
            HStack {
                Spacer()
                TKButton("Add note", variant: .primary, size: .sm, loading: busy) {
                    let body = draft
                    run({ _ = try await $0.addTeamNote(userId, body: body) }) { draft = "" }
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 8)
            VStack(spacing: 8) {
                if notes == nil { TKSpinner().frame(maxWidth: .infinity).padding(.vertical, 8) }
                if notes?.isEmpty == true { Text("No notes yet.").font(TK.Font.meta).foregroundStyle(TK.ink3).frame(maxWidth: .infinity, alignment: .leading) }
                ForEach(notes ?? []) { n in note(n) }
            }
            .padding(.top, 12)
        }
        .tkCard()
        .task(id: userId) { await reload() }
        .tkConfirm(isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                   title: "Delete this note?", message: "It can't be brought back.", confirmTitle: "Delete note", destructive: true) {
            if let n = deleting { run({ _ = try await $0.removeTeamNote(n.id) }) {} }
        }
    }

    private func note(_ n: TeamNote) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text(Date(timeIntervalSince1970: n.createdAt / 1000).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
                     + (n.updatedAt > n.createdAt + 60_000 ? " · edited" : ""))
                    .font(TK.Font.meta).foregroundStyle(TK.ink3)
                Spacer()
                TKIconButton(icon: "pencil", label: "Edit this note", size: .sm) { editing = (n.id, n.body) }
                TKIconButton(icon: "trash", label: "Delete this note", size: .sm) { deleting = n }
            }
            if let e = editing, e.id == n.id {
                TKTextArea(placeholder: "", text: Binding(get: { editing?.body ?? "" }, set: { editing?.body = $0 }), maxLength: 5000)
                HStack(spacing: 8) {
                    Spacer()
                    TKButton("Cancel", variant: .subtle, size: .sm) { editing = nil }
                    TKButton("Save", variant: .primary, size: .sm, loading: busy) {
                        let body = e.body
                        run({ _ = try await $0.updateTeamNote(n.id, body: body) }) { editing = nil }
                    }
                    .disabled((editing?.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } else {
                Text(n.body).font(TK.Font.bodySm).foregroundStyle(TK.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 8)
        .tkRow(radius: TK.R.xl)
    }

    private func reload() async {
        guard let api = AppState.shared.session.api() else { return }
        notes = (try? await api.teamNotes(userId)) ?? notes ?? []
    }

    private func run(_ work: @escaping @Sendable (TaskeniAPI) async throws -> Void, done: @escaping () -> Void) {
        guard let api = AppState.shared.session.api() else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await work(api)
                done()
                await reload()
            } catch {
                Haptics.warning()
                AppState.shared.toast = ToastMessage(text: "Couldn't save the note. \(AppState.shared.message(for: error))", isError: true)
            }
        }
    }
}
