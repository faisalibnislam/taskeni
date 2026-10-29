import SwiftUI
import TaskeniKit

/// Home's cards about your own work (web: features/home/MyHome.jsx), below At a glance and Your
/// tasks, in pairs that sit side by side when there's room: My week ahead + New for me, Waiting on
/// me + Done lately, My track record + My time this week, My boards + Following. The data comes in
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
                pair { WeekAheadCard(d: d, state: state) } and: { NewForMeCard(d: d, state: state) }
                pair { WaitingOnMeCard(d: d) } and: { DoneLatelyCard(d: d) }
                pair { TrackRecordCard(store: store) } and: { MyTimeCard(d: d, state: state) }
                pair { MyBoardsCard(d: d) } and: { FollowingCard(d: d) }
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
private struct HomeCard<Content: View>: View {
    let title: String
    var note: String? = nil
    var trailing: AnyView? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TKCardHead(title: title, note: note) { trailing ?? AnyView(EmptyView()) }
                .padding(.bottom, 2)
            content()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.borderSubtle))
        .tkShadow(.xs)
    }
}

private struct EmptyLine: View {
    let text: String
    var body: some View { Text(text).font(TK.Font.bodySm).foregroundStyle(TK.ink3).padding(.vertical, 14) }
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
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.title).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                    Text(detail).font(TK.Font.meta).foregroundStyle(tone).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                right()
            }
            .padding(.vertical, 9)
            .padding(.leading, 12)
            .padding(.trailing, 10)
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
                VStack(spacing: 6) { content() }
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: maxHeight)
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 6) { content() }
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

private struct MyTaskSetSheet: View {
    @Environment(Router.self) private var router
    @Environment(\.tkDismiss) private var dismiss
    let set: MyTaskSet
    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(set.tasks) { t in
                    Button { dismiss(); router.openTask(t.key) } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(t.title).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                                Text([t.board, t.list, t.key].filter { !$0.isEmpty }.joined(separator: " · ")).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if let due = t.dueDate { TKDueBadge(due: due, today: AppState.shared.today, done: t.done) }
                        }
                        .padding(.vertical, 10).padding(.horizontal, 12)
                        .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                    }
                    .buttonStyle(TKPressStyle())
                }
            }
            .padding(16)
        }
        .frame(maxHeight: 520)
        .fixedSize(horizontal: false, vertical: true)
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
                 note: total > 0 ? plural(total, "task is", "tasks are") + " due in the next 7 days." : "Nothing of yours is due in the next 7 days.",
                 trailing: d.overdue.isEmpty ? nil : AnyView(
                    TKButton("\(d.overdue.count) overdue", icon: "triangle-alert", variant: .subtle, size: .sm) { open = MyTaskSet(title: "Your overdue tasks", tasks: d.overdue) }
                        .foregroundStyle(TK.danger))) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(d.week.enumerated()), id: \.element.iso) { i, x in
                    Button {
                        open = MyTaskSet(title: "Due " + (i == 0 ? "today" : i == 1 ? "tomorrow" : dow(x.iso) + " " + DueTimePanel.short(x.iso)), tasks: x.tasks)
                    } label: {
                        VStack(spacing: 6) {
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
                        .padding(.vertical, 6)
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

// MARK: - New for me

private struct NewForMeCard: View {
    @Environment(Router.self) private var router
    let d: MyHomeData
    @Bindable var state: AppState
    @State private var read: Set<String> = []

    var body: some View {
        let isRead = { (n: MyHomeData.Fresh) in n.read || read.contains(n.id) || state.inbox?.items.first { $0.id == n.id }?.read == true }
        let unread = d.fresh.filter { !isRead($0) }
        HomeCard(title: "New for me",
                 note: d.lastHomeAt.map { "Assigned to you, mentions, comments and nudges since your last visit, " + RelTime.text($0) + "." } ?? "Assigned to you, mentions, comments and nudges.",
                 trailing: unread.isEmpty ? nil : AnyView(TKButton("Mark \(unread.count) read", icon: "check", variant: .subtle, size: .sm) {
                     let ids = unread.map(\.id)
                     read.formUnion(ids)
                     state.markRead(ids)
                 })) {
            CardList {
                ForEach(d.fresh.prefix(12)) { n in
                    Button {
                        read.insert(n.id)
                        if !isRead(n) { state.markRead([n.id]) }
                        router.openTask(n.task.key, focus: n.focus)
                    } label: {
                        HStack(spacing: 10) {
                            if let a = n.actor { Avatar(name: a.name, color: a.color, image: a.avatar, size: 28) } else { TKIcon("bell", size: 16).frame(width: 28) }
                            VStack(alignment: .leading, spacing: 3) {
                                Text((n.actor.map { String($0.name.split(separator: " ").first ?? "") + " " } ?? "") + n.text + " “" + n.task.title + "”")
                                    .font(TK.Font.of(13, isRead(n) ? .regular : .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                                Text("\(n.label) · \(n.task.board) · \(RelTime.text(n.at))").font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if !isRead(n) { Circle().fill(TK.unread).frame(width: 8, height: 8).accessibilityLabel("Unread") }
                        }
                        .padding(.vertical, 9).padding(.leading, 12).padding(.trailing, 10)
                        .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKPressStyle())
                }
                if d.fresh.isEmpty { EmptyLine(text: "Nothing new since you were last here.") }
            }
        }
    }
}

// MARK: - Waiting on me

private struct WaitingOnMeCard: View {
    let d: MyHomeData
    @State private var tab: String?

    var body: some View {
        let current = tab ?? (!d.blocking.isEmpty || d.review.isEmpty ? "blocking" : "review")
        HomeCard(title: "Waiting on me", note: "Work others can’t start until yours is done, and tasks you asked for that wait for your sign-off.",
                 trailing: AnyView(TKSegmented(options: [("blocking", "Holding up \(d.blocking.count)"), ("review", "To sign off \(d.review.count)")],
                                               selection: Binding(get: { current }, set: { tab = $0 }), size: .sm))) {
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
            return n > u ? "More than your usual \(u)." : n < u ? "Fewer than your usual \(u)." : "About your usual week."
        }()
        HomeCard(title: "Done lately", note: "Finished in the last 7 days. \(vs) “Usual” is your middle week of the 7 before.") {
            HStack(alignment: .bottom, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(n)").font(TK.Font.of(44, .light, .largeTitle).monospacedDigit()).tracking(-1.7).foregroundStyle(TK.ink)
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
            .padding(.bottom, 14)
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
                 note: "Your tasks due in the last \(period): how many you finished on time, and what is overdue now. Only you see this here.",
                 trailing: AnyView(TKSegmented(options: TeamStore.periods.map { ($0.days, $0.label) }, selection: $store.days, size: .sm))) {
            if let r = store.record {
                let look = Band.look(r.band)
                HStack(spacing: 14) {
                    Text(r.rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                        .font(TK.Font.of(44, .light, .largeTitle).monospacedDigit()).tracking(-1.7)
                        .foregroundStyle(look.ink)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Band.label(r.band)).font(TK.Font.label).foregroundStyle(TK.ink)
                        Text("\(r.reason) · \(Band.rule(r.band))").font(TK.Font.meta).foregroundStyle(TK.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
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
            Text("\(n)").font(TK.Font.of(24, .light, .title2).monospacedDigit()).tracking(-0.7).foregroundStyle(danger && n > 0 ? TK.danger : TK.ink)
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
        HomeCard(title: "My time this week", note: tm.total > 0 ? fmtMinutes(Double(tm.total)) + " logged since Monday." : "No time logged since Monday.") {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(tm.days) { x in
                    VStack(spacing: 5) {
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
                VStack(spacing: 6) {
                    ForEach(tm.boards.prefix(4)) { b in
                        Button { router.openBoard(b.id) } label: {
                            HStack(spacing: 10) {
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
            .padding(.top, 10)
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
        HomeCard(title: "My boards", note: "The \(plural(d.boards.count, "board", "boards")) you’re on or have open work on, with how each is doing.") {
            CardList {
                ForEach(d.boards) { b in
                    Button { router.openBoard(b.id) } label: {
                        HStack(spacing: 10) {
                            BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(b.name).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                                Text((b.mineOpen > 0 ? "\(b.mineOpen) of yours open" + (b.mineOverdue > 0 ? ", \(b.mineOverdue) overdue" : "") : "Nothing of yours open") + " · \(b.open) open in all")
                                    .font(TK.Font.meta).foregroundStyle(b.mineOverdue > 0 ? TK.danger : TK.ink3).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            HealthTag(status: b.status)
                        }
                        .padding(.vertical, 9).padding(.leading, 12).padding(.trailing, 10)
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
        HomeCard(title: "Following", note: "Changes in the last 14 days on tasks you follow but aren’t assigned to.") {
            CardList {
                ForEach(d.following.prefix(n)) { x in
                    Button { router.openTask(x.task.key, focus: x.focus) } label: {
                        HStack(spacing: 10) {
                            if let w = x.who { Avatar(name: w.name, color: w.color, image: w.avatar, size: 28) }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(Text(x.who.map { String($0.name.split(separator: " ").first ?? "") } ?? "Someone").fontWeight(.medium)) \(x.text)")
                                    .font(TK.Font.bodySm).foregroundStyle(TK.ink).lineLimit(1)
                                Text("\(x.task.title) · \(RelTime.text(x.at))").font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 9).padding(.leading, 12).padding(.trailing, 10)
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
