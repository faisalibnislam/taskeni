import SwiftUI
import TaskeniKit

/// Home's cards about your own work (web: features/home/MyHome.jsx), below At a glance, Your tasks
/// and Inbox, in pairs that sit side by side when there's room: My week ahead + Waiting on me, Done
/// lately + My track record, My time this week + My boards, then Following. The data comes in
/// one call (GET /home/mine); the track record is GET /team (members get their own record).
@MainActor
@Observable
final class MyHomeStore {
    static let shared = MyHomeStore()
    private(set) var data: MyHomeData?
    private(set) var record: TeamScreen.Record?
    private(set) var recordLoading = false
    var days = 30 {
        didSet { Task { await loadRecord() } }
    }

    func load() async {
        guard let api = AppState.shared.session.api() else { return }
        let offset = TimeZone.current.secondsFromGMT() / 60
        if let d = try? await api.myHome(today: DueText.local(.now), offsetMinutes: offset) { data = d }
    }

    func loadRecord() async {
        guard let api = AppState.shared.session.api() else { return }
        recordLoading = true
        defer { recordLoading = false }
        if let s = try? await api.team(days: days) { record = s.records.first { $0.userId == s.me } }
    }

    func reset() {
        data = nil
        record = nil
    }
}

struct MyHomeCards: View {
    @Bindable var state: AppState
    let width: CGFloat
    @State private var store = MyHomeStore.shared

    var body: some View {
        VStack(spacing: 16) {
            if let d = store.data {
                pair { WeekAheadCard(d: d, state: state) } and: { WaitingOnMeCard(d: d) }
                pair { DoneLatelyCard(d: d) } and: { TrackRecordCard(store: store) }
                pair { MyTimeCard(d: d, state: state) } and: { MyBoardsCard(d: d) }
                pair { FollowingCard(d: d) } and: { Color.clear.frame(height: 0) }
            } else {
                ForEach(0..<2, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 12) {
                        TKSkeleton(width: 140, height: 12)
                        TKSkeleton(height: 120, radius: TK.R.xl)
                    }
                    .tkCard(padding: 18)
                }
            }
        }
        .task(id: state.home?.today) {
            await store.load()
            if store.record == nil { await store.loadRecord() }
        }
    }

    /// minmax(440px, 1fr) on the web: two across when both fit, else stacked.
    @ViewBuilder private func pair<A: View, B: View>(@ViewBuilder _ a: () -> A, @ViewBuilder and b: () -> B) -> some View {
        if width >= 440 * 2 + 16 {
            HStack(alignment: .top, spacing: 16) {
                a().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                b().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            a()
            b()
        }
    }
}

// MARK: - pieces

/// The web's `card`: white, 8pt corners, hairline, 18×20 padding; stretches to its pair's height.
private struct HomeCard<Trailing: View, Content: View>: View {
    let title: String
    var note: String? = nil
    var info: String? = nil
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(title: String, note: String? = nil, info: String? = nil,
         @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.note = note
        self.info = info
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: title, note: note, info: info, trailing: trailing)
                .padding(.bottom, 2)
            content()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay { RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.borderSubtle) }
        .tkShadow(.xs, fill: TK.surface, radius: TK.R.card)
    }
}

extension HomeCard where Trailing == EmptyView {
    init(title: String, note: String? = nil, info: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, note: note, info: info, trailing: { EmptyView() }, content: content)
    }
}

private struct EmptyLine: View {
    let text: String
    var body: some View { Text(text).font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 16) }
}

/// A task in a card: title and a detail line on the row tint; tap opens it.
private struct HomeTaskRow<Right: View>: View {
    @Environment(Router.self) private var router
    let t: MyHomeData.TaskRow
    let detail: String
    var tone: Color = TK.ink3
    var focus: String? = nil
    @ViewBuilder var right: () -> Right

    var body: some View {
        Button { router.openTask(t.key, focus: focus) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.title).font(TK.Font.taskTitleSmMedium).foregroundStyle(TK.ink).lineLimit(2)
                    Text(detail).font(TK.Font.meta).foregroundStyle(tone).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                right()
            }
            .padding(.vertical, 8)
            .padding(.leading, 12)
            .padding(.trailing, 12)
            .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
    }
}

extension HomeTaskRow where Right == EmptyView {
    init(t: MyHomeData.TaskRow, detail: String, tone: Color = TK.ink3, focus: String? = nil) {
        self.init(t: t, detail: detail, tone: tone, focus: focus) { EmptyView() }
    }
}

/// The cards' lists scroll inside them (max 330pt) on iPad, as on the web; on a phone they lay out
/// in full so a swipe always moves the page.
private struct CardList<Content: View>: View {
    var maxHeight: CGFloat = 330
    @ViewBuilder let content: () -> Content
    @Environment(\.horizontalSizeClass) private var hSize
    var body: some View {
        if hSize == .regular {
            ScrollView {
                VStack(spacing: 8) { content() }
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: maxHeight)
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 8) { content() }
        }
    }
}

private func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) " + (n == 1 ? one : many) }

private func dow(_ iso: String) -> String { ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][DueTimePanel.weekday(iso)] }

private struct People: View {
    let ids: [String]
    var body: some View {
        let ps = ids.compactMap { AccountStore.shared.users[$0] }
        if !ps.isEmpty {
            AvatarStack(names: ps.map(\.name), people: ps.map { Person(id: $0.id, name: $0.name, color: $0.color ?? "gray", avatar: $0.avatar) }, size: 20)
        }
    }
}

/// A list of tasks in a sheet (the web's TaskListDialog, simply).
private struct MyTaskSet: Identifiable {
    let id = UUID()
    let title: String
    let tasks: [MyHomeData.TaskRow]
}

/// The web's TaskListDialog: count chips, By board when the tasks span boards, search past six,
/// and rows with a done checkbox, the board's icon, board · list · key, priority, due date and people.
private struct MyTaskSetSheet: View {
    @Environment(Router.self) private var router
    @Environment(\.tkDismiss) private var dismiss
    let set: MyTaskSet
    @State private var group = "none"
    @State private var query = ""
    @State private var done: [String: Bool] = [:]

    private static let prioRank = ["urgent": 0, "high": 1, "medium": 2, "low": 3, "none": 4]

    var body: some View {
        let today = AppState.shared.today
        let tasks = set.tasks
        let isDone = { (t: MyHomeData.TaskRow) in done[t.id] ?? t.done }
        let words = query.lowercased().split(separator: " ")
        let list = tasks
            .filter { t in words.allSatisfy { w in [t.title, t.key, t.board, t.list].joined(separator: " ").lowercased().contains(w) } }
            .sorted { a, b in
                if isDone(a) != isDone(b) { return !isDone(a) }
                if (a.dueDate ?? "9999") != (b.dueDate ?? "9999") { return (a.dueDate ?? "9999") < (b.dueDate ?? "9999") }
                return (Self.prioRank[a.priority ?? "none"] ?? 4) < (Self.prioRank[b.priority ?? "none"] ?? 4)
            }
        let boards = Set(tasks.map(\.boardId)).count
        let overdue = tasks.filter { !isDone($0) && ($0.dueDate ?? "9999") < today }.count
        let doneN = tasks.filter(isDone).count
        let groups: [(id: String, row: MyHomeData.TaskRow?, items: [MyHomeData.TaskRow])] = group == "board"
            ? Array(NSOrderedSet(array: list.map(\.boardId))).compactMap { $0 as? String }.map { id in (id, list.first { $0.boardId == id }, list.filter { $0.boardId == id }) }
            : [("all", nil, list)]
        VStack(alignment: .leading, spacing: 12) {
            FlowLayout(spacing: 8, lineSpacing: 6) {
                chip(tasks.count, tasks.count == 1 ? "task" : "tasks")
                chip(boards, boards == 1 ? "board" : "boards")
                if overdue > 0 { chip(overdue, "overdue", danger: true) }
                if doneN > 0 { chip(doneN, "done") }
                if boards > 1 { TKSegmented(options: [("none", "All"), ("board", "By board")], selection: $group, size: .sm) }
            }
            if tasks.count > 6 { TKSearchField(placeholder: "Search \(tasks.count) tasks", text: $query) }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if list.isEmpty {
                        VStack(spacing: 8) {
                            TKIcon("circle-check", size: 22).foregroundStyle(TK.ink3)
                            Text(tasks.isEmpty ? "No tasks here." : "No task matches “\(query.trimmingCharacters(in: .whitespaces))”.").font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 28)
                    }
                    ForEach(groups, id: \.id) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            if let b = g.row {
                                HStack(spacing: 8) {
                                    BoardTile(id: b.boardId, icon: b.boardIcon, colorHex: b.boardColorHex, size: 16)
                                    Text(b.board).font(TK.Font.label).foregroundStyle(TK.ink)
                                    Text("\(g.items.count)").font(TK.Font.meta).foregroundStyle(TK.ink3)
                                }
                                .padding(.vertical, 4)
                                .accessibilityAddTraits(.isHeader)
                            }
                            ForEach(g.items) { t in line(t, done: isDone(t), today: today) }
                        }
                    }
                }
                .padding(.bottom, 4)
            }
            .frame(maxHeight: 460)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 20)
    }

    private func chip(_ n: Int, _ label: String, danger: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(n)").monospacedDigit().foregroundStyle(danger ? TK.danger : TK.ink)
            Text(label).foregroundStyle(danger ? TK.danger : TK.ink2)
        }
        .font(TK.Font.labelSm)
        .padding(.horizontal, 12)
        .frame(minHeight: 26)
        .background(danger ? TK.dangerSubtle : TK.muted, in: Capsule())
    }

    /// Marks a task done or not, with Undo, and puts it back (saying so) if the change fails.
    private func setDone(_ t: MyHomeData.TaskRow, _ value: Bool) {
        let app = AppState.shared
        done[t.id] = value
        Task {
            do {
                guard let api = app.session.api() else { return }
                _ = try await api.setDone(t.key, value)
                app.toast = ToastMessage(text: value ? "Completed \(t.key)" : "Reopened \(t.key)", undoTitle: "Undo",
                                         undo: { setDone(t, !value) })
                await app.refreshHome()
            } catch {
                done[t.id] = !value
                app.toast = ToastMessage(text: app.message(for: error), isError: true)
            }
        }
    }

    private func line(_ t: MyHomeData.TaskRow, done: Bool, today: String) -> some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                setDone(t, !done)
            } label: {
                Circle()
                    .fill(done ? TK.success : TK.surface)
                    .overlay { Circle().strokeBorder(done ? TK.success : TK.borderStrong, lineWidth: 1.5) }
                    .overlay { if done { TKIcon("check", size: 12, weight: 2).foregroundStyle(.white) } }
                    .frame(width: 20, height: 20)
                    .frame(width: 32, height: 32)
                    .tkHitArea(6)
                    .tkHitArea(6)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, -8)
            .accessibilityLabel(done ? "Mark \(t.title) not done" : "Mark \(t.title) done")
            Button { dismiss(); router.openTask(t.key) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).font(TK.Font.taskTitleSmMedium).foregroundStyle(done ? TK.ink3 : TK.ink).lineLimit(2)
                        HStack(spacing: 8) {
                            BoardTile(id: t.boardId, icon: t.boardIcon, colorHex: t.boardColorHex, size: 14)
                            Text([t.board, t.list, t.key].filter { !$0.isEmpty }.joined(separator: " · ")).lineLimit(1)
                        }
                        .font(TK.Font.meta).foregroundStyle(TK.ink3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let p = t.priority, p != "none" {
                        Circle().fill(TK.priority(p).dot).frame(width: 7, height: 7).accessibilityLabel("\(p.capitalized) priority")
                    }
                    if let due = t.dueDate { TKDueBadge(due: due, today: today, done: done) } else { Text("No date").font(TK.Font.meta).foregroundStyle(TK.ink3) }
                    if t.assigneeIds.isEmpty {
                        TKIcon("user", size: 11).foregroundStyle(TK.ink3)
                            .frame(width: 22, height: 22)
                            .overlay { Circle().strokeBorder(TK.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [2, 2])) }
                            .accessibilityLabel("No one assigned")
                    } else {
                        People(ids: t.assigneeIds)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
    }
}

// MARK: - My week ahead

private struct WeekAheadCard: View {
    let d: MyHomeData
    @Bindable var state: AppState
    @State private var open: MyTaskSet?

    var body: some View {
        let total = d.week.reduce(0) { $0 + $1.tasks.count }
        let peak = max(1, d.week.map(\.tasks.count).max() ?? 1)
        HomeCard(title: "My week ahead",
                 note: "Next 7 days",
                 trailing: {
                    if !d.overdue.isEmpty {
                        TKButton("\(d.overdue.count) overdue", icon: "triangle-alert", variant: .subtle, size: .sm) { open = MyTaskSet(title: "Your overdue tasks", tasks: d.overdue) }
                            .foregroundStyle(TK.danger)
                    }
                 }) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(d.week.enumerated()), id: \.element.iso) { i, x in
                    Button {
                        open = MyTaskSet(title: "Due " + (i == 0 ? "today" : i == 1 ? "tomorrow" : dow(x.iso) + " " + DueTimePanel.short(x.iso)), tasks: x.tasks)
                    } label: {
                        VStack(spacing: 8) {
                            Text(x.tasks.isEmpty ? " " : "\(x.tasks.count)").font(TK.Font.labelSm.monospacedDigit()).foregroundStyle(TK.ink)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(i == 0 ? TK.ink : x.weekend ? TK.stateNeutral : TK.data[1])
                                .frame(maxWidth: 40)
                                .frame(height: max(x.tasks.isEmpty ? 2 : 6, CGFloat(x.tasks.count) / CGFloat(peak) * 110))
                                .padding(.horizontal, 4)
                            Text(i == 0 ? "Today" : dow(x.iso)).font(TK.Font.meta).foregroundStyle(i == 0 ? TK.ink : TK.ink3).lineLimit(1).minimumScaleFactor(0.8)
                            Text("\(DueTimePanel.parts(x.iso)?.d ?? 0)").font(TK.Font.meta).foregroundStyle(TK.ink3)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKPressStyle())
                    .disabled(x.tasks.isEmpty)
                    .accessibilityLabel((i == 0 ? "Today" : dow(x.iso) + " " + DueTimePanel.short(x.iso)) + ": \(x.tasks.count) due")
                }
            }
            .frame(minHeight: 180, alignment: .bottom)
        }
        .tkSheet(item: $open, title: { $0.title }) { MyTaskSetSheet(set: $0) }
    }
}

// MARK: - Waiting on me

private struct WaitingOnMeCard: View {
    let d: MyHomeData
    @State private var tab: String?

    var body: some View {
        let current = tab ?? (!d.blocking.isEmpty || d.review.isEmpty ? "blocking" : "review")
        HomeCard(title: "Waiting on me", info: "Work others can’t start until yours is done, and tasks waiting for your sign-off.",
                 trailing: {
                    TKSegmented(options: [("blocking", "Holding up \(d.blocking.count)"), ("review", "To sign off \(d.review.count)")],
                                selection: Binding(get: { current }, set: { tab = $0 }), size: .sm)
                 }) {
            CardList {
                if current == "blocking" {
                    ForEach(d.blocking) { x in
                        let people = Array(Set(x.waiting.flatMap(\.assigneeIds)))
                        let names = people.compactMap { AccountStore.shared.users[$0]?.name.split(separator: " ").first.map(String.init) }
                        HomeTaskRow(t: x.task,
                                    detail: "Holding up " + x.waiting.map { $0.key.isEmpty ? $0.title : $0.key }.joined(separator: ", ") + (names.isEmpty ? "" : " for " + names.joined(separator: ", ")),
                                    tone: (x.task.dueDate ?? "9999") < AppState.shared.today ? TK.danger : TK.ink3) { People(ids: people) }
                    }
                    if d.blocking.isEmpty { EmptyLine(text: "None of your tasks is holding anyone up.") }
                } else {
                    ForEach(d.review) { t in
                        HomeTaskRow(t: t, detail: "\(t.list) · \(t.board) · moved \(RelTime.text(t.updatedAt ?? 0))") { People(ids: t.assigneeIds) }
                    }
                    if d.review.isEmpty { EmptyLine(text: "Nothing you asked for is waiting in review.") }
                }
            }
        }
    }
}

// MARK: - Done lately

private struct DoneLatelyCard: View {
    let d: MyHomeData

    var body: some View {
        let n = d.done.count
        let peak = max(1, d.done.weeks.map(\.n).max() ?? 1)
        let vs: String = {
            guard let u = d.done.usual else { return "" }
            return n > u ? "above usual (\(u))" : n < u ? "below usual (\(u))" : "about usual"
        }()
        HomeCard(title: "Done lately", note: "Last 7 days" + (vs.isEmpty ? "" : " · " + vs), info: "“Usual” is your middle week of the 7 before.") {
            HStack(alignment: .bottom, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(n)").font(TK.Font.display.monospacedDigit()).tracking(-1.7).foregroundStyle(TK.ink)
                    Text(n == 1 ? "task this week" : "tasks this week").font(TK.Font.meta).foregroundStyle(TK.ink3)
                }
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(d.done.weeks.enumerated()), id: \.offset) { i, w in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(i == 7 ? TK.ink : TK.data[2])
                            .frame(height: max(3, CGFloat(w.n) / CGFloat(peak) * 52))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 52, alignment: .bottom)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Tasks finished each week, the last 8 weeks: " + d.done.weeks.map { "\($0.n)" }.joined(separator: ", "))
            }
            .padding(.bottom, 16)
            CardList(maxHeight: 220) {
                ForEach(d.done.tasks.prefix(12)) { t in HomeTaskRow(t: t, detail: "\(t.board) · done \(RelTime.text(t.completedAt ?? 0))") }
                if n == 0 { EmptyLine(text: "Nothing finished in the last 7 days yet.") }
            }
        }
    }
}

// MARK: - My track record

private struct TrackRecordCard: View {
    @Bindable var store: MyHomeStore

    var body: some View {
        let period = TeamStore.periods.first { $0.days == store.days }?.label ?? "30 days"
        HomeCard(title: "My track record",
                 note: "Last \(period) · only you", info: "Your tasks due in this period: how many were finished on time, and what is overdue now.",
                 trailing: { TKSegmented(options: TeamStore.periods.map { ($0.days, $0.label) }, selection: $store.days, size: .sm) }) {
            if let r = store.record {
                let look = Band.look(r.band)
                HStack(spacing: 16) {
                    Text(r.rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                        .font(TK.Font.display.monospacedDigit()).tracking(-1.7)
                        .foregroundStyle(look.ink)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Band.label(r.band)).font(TK.Font.label).foregroundStyle(TK.ink)
                        Text("\(r.reason) · \(Band.rule(r.band))").font(TK.Font.meta).foregroundStyle(TK.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .background(look.fill, in: RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
                .padding(.bottom, 16)
                HStack(alignment: .top, spacing: 12) {
                    stat(r.due, "due")
                    stat(r.onTime, "on time")
                    stat(r.late, "finished late", danger: true)
                    stat(r.overdueNow, "overdue now", danger: true)
                    stat(r.done, "done")
                }
            } else {
                HStack(spacing: 8) {
                    TKSpinner(size: 16)
                    Text(store.recordLoading ? "Working out your record…" : "Your record isn't available right now.")
                }
                .font(TK.Font.bodySm).foregroundStyle(TK.ink3)
                .padding(.vertical, 20)
            }
        }
    }

    private func stat(_ n: Int, _ label: String, danger: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(n)").font(TK.Font.title.monospacedDigit()).tracking(-0.7).foregroundStyle(danger && n > 0 ? TK.danger : TK.ink)
            Text(label).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(2).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - My time this week

private struct MyTimeCard: View {
    @Environment(Router.self) private var router
    let d: MyHomeData
    @Bindable var state: AppState

    var body: some View {
        let tm = d.time
        let peak = max(60, tm.days.map(\.min).max() ?? 60)
        let today = DueText.local(.now)
        let ratio = tm.est > 0 ? Double(tm.logged) / Double(tm.est) : 0
        HomeCard(title: "My time this week", note: tm.total > 0 ? fmtMinutes(Double(tm.total)) + " since Monday" : "None since Monday") {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(tm.days) { x in
                    VStack(spacing: 4) {
                        Text(x.min > 0 ? fmtMinutes(Double(x.min)) : " ").font(TK.Font.meta.monospacedDigit()).foregroundStyle(TK.ink2).lineLimit(1).minimumScaleFactor(0.7)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(x.iso == today ? TK.ink : TK.data[2])
                            .frame(maxWidth: 40)
                            .frame(height: max(2, CGFloat(x.min) / CGFloat(peak) * 70))
                            .padding(.horizontal, 4)
                        Text(dow(x.iso)).font(TK.Font.meta).foregroundStyle(x.iso == today ? TK.ink : TK.ink3)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 120, alignment: .bottom)
            .padding(.bottom, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time logged each day this week: " + tm.days.map { fmtMinutes(Double($0.min)) }.joined(separator: ", "))
            if !tm.boards.isEmpty {
                VStack(spacing: 8) {
                    ForEach(tm.boards.prefix(4)) { b in
                        Button { router.openBoard(b.id) } label: {
                            HStack(spacing: 12) {
                                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 18)
                                Text(b.name).font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                TKBar(fraction: Double(b.min) / Double(max(1, tm.total)), color: TK.data[2]).frame(maxWidth: .infinity)
                                Text(fmtMinutes(Double(b.min))).font(TK.Font.meta.monospacedDigit()).foregroundStyle(TK.ink3).frame(width: 48, alignment: .trailing)
                            }
                            .padding(4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(TKPressStyle())
                    }
                }
                .padding(.bottom, 12)
            }
            Spacer(minLength: 0)
            Group {
                if tm.estN > 0 {
                    Text("On the \(plural(tm.estN, "task", "tasks")) you finished in 30 days with an estimate, you logged \(Text(fmtMinutes(Double(tm.logged))).fontWeight(.medium).foregroundColor(ratio > 1.25 ? TK.warning : TK.ink)) against \(Text(fmtMinutes(Double(tm.est))).fontWeight(.medium).foregroundColor(TK.ink)) estimated (\(Int((ratio * 100).rounded()))%).")
                } else {
                    Text("Estimate a task and log time on it to compare the two here.")
                }
            }
            .font(TK.Font.bodySm).foregroundStyle(TK.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        }
    }
}

// MARK: - My boards

private struct MyBoardsCard: View {
    @Environment(Router.self) private var router
    let d: MyHomeData

    var body: some View {
        HomeCard(title: "My boards") {
            CardList {
                ForEach(d.boards) { b in
                    Button { router.openBoard(b.id) } label: {
                        HStack(spacing: 12) {
                            BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(b.name).font(TK.Font.secondaryMedium).foregroundStyle(TK.ink).lineLimit(2)
                                Text((b.mineOpen > 0 ? "\(b.mineOpen) of yours open" + (b.mineOverdue > 0 ? ", \(b.mineOverdue) overdue" : "") : "Nothing of yours open") + " · \(b.open) open in all")
                                    .font(TK.Font.meta).foregroundStyle(b.mineOverdue > 0 ? TK.danger : TK.ink3).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            HealthTag(status: b.status)
                        }
                        .padding(.vertical, 8).padding(.leading, 12).padding(.trailing, 12)
                        .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKPressStyle())
                }
                if d.boards.isEmpty { EmptyLine(text: "You aren’t on any boards yet.") }
            }
        }
    }
}

// MARK: - Following

private struct FollowingCard: View {
    @Environment(Router.self) private var router
    let d: MyHomeData
    @State private var n = 12

    var body: some View {
        HomeCard(title: "Following", note: "Last 14 days", info: "Tasks you follow but aren’t assigned to.") {
            CardList {
                ForEach(d.following.prefix(n)) { x in
                    Button { router.openTask(x.task.key, focus: x.focus) } label: {
                        HStack(spacing: 12) {
                            if let w = x.who { Avatar(name: w.name, color: w.color, image: w.avatar, size: 28) }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(Text(x.who.map { String($0.name.split(separator: " ").first ?? "") } ?? "Someone").fontWeight(.medium)) \(x.text)")
                                    .font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(1)
                                Text("\(x.task.title) · \(RelTime.text(x.at))").font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 8).padding(.leading, 12).padding(.trailing, 12)
                        .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKPressStyle())
                }
                if d.following.isEmpty { EmptyLine(text: "Nothing new on the tasks you follow.") }
                if d.following.count > n {
                    TKButton("Show more", variant: .subtle, size: .sm) { n += 12 }.padding(.vertical, 4)
                }
            }
        }
    }
}

// MARK: - Inbox (Home's top row)

/// Home's Inbox card (web: MyHome.jsx → HomeInbox): the latest in the Inbox, one row per task, unread
/// first. A row opens the task at that update and reads it; the header goes to the Inbox.
struct HomeInboxCard: View {
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @Bindable var state: AppState

    var body: some View {
        let groups = Self.groups(state.inbox?.items ?? [])
        let unread = groups.filter(\.unread).count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                WebSectionTitle(text: "Inbox").lineLimit(1)
                if unread > 0 {
                    Text("\(unread)")
                        .font(TK.Font.caption.monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 20, minHeight: 18)
                        .background(TK.unread, in: Capsule())
                        .accessibilityLabel("\(unread) unread")
                }
                Spacer(minLength: 4)
                TKButton("Open Inbox", iconRight: "arrow-right", variant: .subtle, size: .sm) { router.go(.inbox) }
            }
            .frame(minHeight: 30)
            .padding(.bottom, 16)
            if state.inbox == nil {
                ForEach(0..<3, id: \.self) { _ in TKSkeleton(height: 58, radius: 7).padding(.bottom, 8) }
            } else if groups.isEmpty {
                // As on the web: a soft success tile and one line, centred.
                VStack(spacing: 12) {
                    TKIcon("circle-check", size: 24)
                        .foregroundStyle(TK.success)
                        .frame(width: 48, height: 48)
                        .background(TK.successSubtle, in: Circle())
                    Text("You’re all caught up").font(TK.Font.bodyMedium).foregroundStyle(TK.ink)
                }
                .frame(maxWidth: .infinity, maxHeight: hSize == .compact ? nil : .infinity)
                .padding(.top, hSize == .compact ? 4 : 28)
                .padding(.bottom, hSize == .compact ? 12 : 28)
            } else {
                VStack(spacing: 8) {
                    ForEach(groups.prefix(5)) { g in
                        let n = g.items.first { !$0.read } ?? g.items[0]
                        Button { open(g) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                if let t = g.task {
                                    Text(t.title).font(TK.Font.taskTitleSmMedium).foregroundStyle(TK.ink).lineLimit(2)
                                }
                                InboxUpdate(state: state, n: n, task: g.task, compact: true) { open(g) }
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(TK.row, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(TKPressStyle())
                    }
                    if groups.count > 5 {
                        Button { router.go(.inbox) } label: {
                            Text("\(groups.count - 5) more in your inbox").font(TK.Font.meta).foregroundStyle(TK.ink2).padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(TK.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(TK.borderSubtle) }
    }

    static func groups(_ items: [NotificationItem]) -> [InboxView.Group] {
        var order: [String] = []
        var by: [String: InboxView.Group] = [:]
        for n in items where !n.isArchived {
            let key = n.task?.id ?? n.id
            if by[key] == nil { order.append(key); by[key] = InboxView.Group(id: key, task: n.task, items: []) }
            by[key]!.items.append(n)
        }
        var out = order.compactMap { by[$0] }
        for i in out.indices { out[i].items.sort { $0.at > $1.at } }
        return out.sorted { a, b in a.unread != b.unread ? a.unread : a.items[0].at > b.items[0].at }
    }

    private func open(_ g: InboxView.Group) {
        let n = g.items.first { !$0.read } ?? g.items[0]
        let unread = g.items.filter { !$0.read }.map(\.id)
        if !unread.isEmpty { state.setInboxFlag(.read, ids: unread, value: true) }
        if let t = n.task ?? g.task { router.openTask(t.key, focus: InboxView.focus(n)) }
        else if n.kind == "team" { if let a = n.actor { router.openPerson(a.id) } else { router.go(.team) } }
        else { router.go(.inbox) }
    }
}
