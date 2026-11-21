import SwiftUI
import TaskeniKit

// Home's cards about your own work (GET /home/mine): week ahead, waiting on me, done lately,
// track record, my time this week, my boards and following.

// MARK: - My week ahead

struct HomeWeekCard: View {
    let d: MyHomeData
    let openSet: (HomeTaskSet) -> Void

    var body: some View {
        let peak = max(1, d.week.map(\.tasks.count).max() ?? 1)
        VStack(alignment: .leading, spacing: 12) {
            HomeCardHeader(String(localized: "My Week Ahead"), note: String(localized: "Next 7 days")) {
                if !d.overdue.isEmpty {
                    Button {
                        openSet(HomeTaskSet(title: String(localized: "Your Overdue Tasks"), source: .fixed(d.overdue.map(HomeFormat.summary))))
                    } label: {
                        Label(String(localized: "\(d.overdue.count) overdue"), lucide: "triangle-alert")
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(Palette.danger)
                    .frame(minHeight: Metrics.touch)
                }
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(d.week.enumerated()), id: \.element.id) { i, day in
                    HomeDayBar(index: i, day: day, peak: peak) {
                        openSet(HomeTaskSet(title: Self.title(i, day.iso), source: .fixed(day.tasks.map(HomeFormat.summary))))
                    }
                }
            }
            .frame(minHeight: 170, alignment: .bottom)
        }
        .card()
        .homeCardID("home.week")
    }

    static func title(_ i: Int, _ iso: String) -> String {
        switch i {
        case 0: String(localized: "Due Today")
        case 1: String(localized: "Due Tomorrow")
        default: String(localized: "Due \(HomeFormat.weekday(iso)) \(DueText.short(iso))")
        }
    }
}

private struct HomeDayBar: View {
    let index: Int
    let day: MyHomeData.Day
    let peak: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .caption) private var barMax: CGFloat = 100

    var body: some View {
        let n = day.tasks.count
        Button(action: action) {
            VStack(spacing: 6) {
                Text(n == 0 ? " " : "\(n)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.ink)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(index == 0 ? Palette.accent : day.weekend ? Palette.track : Palette.data[1])
                    .frame(maxWidth: 24)
                    .frame(height: max(n == 0 ? 3 : 8, CGFloat(n) / CGFloat(peak) * barMax))
                Text(index == 0 ? String(localized: "Today") : HomeFormat.weekday(day.iso))
                    .font(.caption2.weight(index == 0 ? .semibold : .regular))
                    .foregroundStyle(index == 0 ? Palette.ink : Palette.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(HomeFormat.dayOfMonth(day.iso)).font(.caption2).foregroundStyle(Palette.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: Metrics.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(n == 0)
        .accessibilityLabel("\(HomeWeekCard.title(index, day.iso)): \(n)")
        .accessibilityIdentifier("home.week.day\(index)")
    }
}

// MARK: - Waiting on me

struct HomeWaitingCard: View {
    let d: MyHomeData
    @State private var tab: String?

    var body: some View {
        let current = tab ?? (!d.blocking.isEmpty || d.review.isEmpty ? "blocking" : "review")
        let today = AppState.shared.today
        VStack(alignment: .leading, spacing: 12) {
            HomeCardHeader(String(localized: "Waiting on Me"), info: String(localized: "Work others can't start until yours is done, and tasks waiting for your sign-off."))
            Picker("Show", selection: Binding(get: { current }, set: { tab = $0 })) {
                Text("Holding Up \(d.blocking.count)").tag("blocking")
                Text("To Sign Off \(d.review.count)").tag("review")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if current == "blocking" {
                if d.blocking.isEmpty {
                    HomeCardEmpty(text: String(localized: "None of your tasks is holding anyone up."))
                } else {
                    HomeRows(data: d.blocking) { b in
                        let late = (b.task.dueDate.flatMap { DueText.days(from: today, to: $0) } ?? 0) < 0
                        HomeLinkRow(action: { AppState.shared.router.openTask(b.task.key) }) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.task.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                                Text(holding(b)).font(.footnote).foregroundStyle(late ? Palette.danger : Palette.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            AvatarStack(names: Array(Set(b.waiting.flatMap(\.assigneeIds))).sorted().compactMap(HomeFormat.fullName), size: 22)
                        }
                    }
                }
            } else if d.review.isEmpty {
                HomeCardEmpty(text: String(localized: "Nothing you asked for is waiting in review."))
            } else {
                HomeRows(data: d.review) { t in
                    HomeLinkRow(action: { AppState.shared.router.openTask(t.key) }) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                            Text([t.list, t.board, t.updatedAt.map { String(localized: "moved \(RelTime.text($0))") }].compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(Palette.secondary)
                        }
                    }
                }
            }
        }
        .card()
        .homeCardID("home.waiting")
    }

    private func holding(_ b: MyHomeData.Blocking) -> String {
        let keys = b.waiting.map { $0.key.isEmpty ? $0.title : $0.key }.formatted(.list(type: .and))
        let names = Array(Set(b.waiting.flatMap(\.assigneeIds))).sorted().compactMap(HomeFormat.firstName)
        return names.isEmpty ? String(localized: "Holding up \(keys)") : String(localized: "Holding up \(keys) for \(names.formatted(.list(type: .and)))")
    }
}

// MARK: - Done lately

struct HomeDoneCard: View {
    let d: MyHomeData
    let openSet: (HomeTaskSet) -> Void

    var body: some View {
        let done = d.done
        let note: String = {
            guard let u = done.usual else { return String(localized: "Last 7 days") }
            if done.count > u { return String(localized: "Last 7 days · above usual (\(u))") }
            if done.count < u { return String(localized: "Last 7 days · below usual (\(u))") }
            return String(localized: "Last 7 days · about usual")
        }()
        VStack(alignment: .leading, spacing: 12) {
            HomeCardHeader(String(localized: "Done Lately"), note: note, info: String(localized: "“Usual” is your middle week of the 7 before."))
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(done.count)").font(.bigNumber(.largeTitle)).monospacedDigit().foregroundStyle(Palette.ink)
                    Text(done.count == 1 ? String(localized: "task this week") : String(localized: "tasks this week"))
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                HomeMiniBars(values: done.weeks.map(\.n), height: 52)
                    .accessibilityLabel("Done per week")
                    .accessibilityValue(done.weeks.map { String($0.n) }.joined(separator: ", "))
            }
            if done.tasks.isEmpty {
                HomeCardEmpty(text: String(localized: "Nothing finished in the last 7 days yet."))
            } else {
                HomeRows(data: Array(done.tasks.prefix(4))) { t in
                    HomeLinkRow(action: { AppState.shared.router.openTask(t.key) }) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                            Text([t.board, t.completedAt.map { String(localized: "done \(RelTime.text($0))") }].compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(Palette.secondary)
                        }
                    }
                }
                if done.tasks.count > 4 {
                    Button(String(localized: "Show All \(done.tasks.count)")) {
                        openSet(HomeTaskSet(title: String(localized: "Done Lately"), source: .fixed(done.tasks.map(HomeFormat.summary))))
                    }
                    .buttonStyle(.borderless)
                    .frame(minHeight: Metrics.touch)
                }
            }
        }
        .card()
        .homeCardID("home.done")
    }
}

/// Small bars, the last in ink (this week), the rest in a data colour.
struct HomeMiniBars: View {
    let values: [Int]
    var height: CGFloat = 52

    var body: some View {
        let peak = max(1, values.max() ?? 1)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(i == values.count - 1 ? Palette.accent : Palette.data[1])
                    .frame(width: 8, height: max(3, CGFloat(v) / CGFloat(peak) * height))
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityElement(children: .ignore)
    }
}

// MARK: - My track record

struct HomeRecordCard: View {
    let record: TeamScreen.Record?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let store = MyHomeStore.shared
        let period = TeamStore.periods.first { $0.days == store.days }?.label ?? "30 days"
        VStack(alignment: .leading, spacing: 12) {
            HomeCardHeader(String(localized: "My Track Record"), note: String(localized: "Last \(period) · only you"),
                           info: String(localized: "Your tasks due in this period: how many were finished on time, and what is overdue now.")) {
                Menu {
                    Picker("Period", selection: Binding(get: { store.days }, set: { store.days = $0 })) {
                        ForEach(TeamStore.periods, id: \.days) { Text($0.label).tag($0.days) }
                    }
                } label: {
                    Label(period, lucide: "calendar")
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .frame(minHeight: Metrics.touch)
                .accessibilityLabel("Period")
                .accessibilityValue(period)
            }
            if let r = record {
                let band = HomeFormat.band(r.band)
                HStack(alignment: .center, spacing: 14) {
                    Text(r.rate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "–")
                        .font(.bigNumber(.largeTitle))
                        .monospacedDigit()
                        .foregroundStyle(band.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(band.label).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                        Text("\(r.reason) · \(band.rule)").font(.footnote).foregroundStyle(Palette.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                let stats = [(r.due, String(localized: "due"), false), (r.onTime, String(localized: "on time"), false),
                             (r.late, String(localized: "finished late"), true), (r.overdueNow, String(localized: "overdue now"), true),
                             (r.done, String(localized: "done"), false)]
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 140 : 64), alignment: .topLeading)], alignment: .leading, spacing: 10) {
                    ForEach(stats, id: \.1) { n, label, danger in
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(n)").font(.title3.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(danger && n > 0 ? Palette.danger : Palette.ink)
                            Text(label).font(.caption).foregroundStyle(Palette.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    if store.recordLoading { ProgressView() }
                    Text(store.recordLoading ? String(localized: "Working out your record…") : String(localized: "Your record isn't available right now."))
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .frame(minHeight: 60)
            }
        }
        .card()
        .homeCardID("home.record")
    }
}

// MARK: - My time this week

struct HomeTimeCard: View {
    let t: MyHomeData.Time

    var body: some View {
        let peak = max(60, t.days.map(\.min).max() ?? 60)
        let today = DueText.local(.now)
        VStack(alignment: .leading, spacing: 12) {
            HomeCardHeader(String(localized: "My Time This Week"),
                           note: t.total > 0 ? String(localized: "\(HomeFormat.minutes(t.total)) since Monday") : String(localized: "None since Monday"))
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(t.days) { day in
                    VStack(spacing: 4) {
                        Text(day.min > 0 ? HomeFormat.minutes(day.min) : " ").font(.caption2).monospacedDigit().foregroundStyle(Palette.secondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(day.iso == today ? Palette.accent : Palette.data[2])
                            .frame(maxWidth: 24)
                            .frame(height: max(3, CGFloat(day.min) / CGFloat(peak) * 70))
                        Text(day.iso == today ? String(localized: "Today") : HomeFormat.weekday(day.iso))
                            .font(.caption2).foregroundStyle(day.iso == today ? Palette.ink : Palette.secondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(HomeFormat.weekday(day.iso)): \(HomeFormat.minutes(day.min))")
                }
            }
            if !t.boards.isEmpty {
                HomeRows(data: Array(t.boards.prefix(4))) { b in
                    HomeLinkRow(action: { AppState.shared.router.openBoard(b.id) }) {
                        BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 26)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(b.name).font(.subheadline).foregroundStyle(Palette.ink).lineLimit(1)
                                Spacer()
                                Text(HomeFormat.minutes(b.min)).font(.subheadline).monospacedDigit().foregroundStyle(Palette.secondary)
                            }
                            ProgressView(value: Double(b.min), total: Double(max(t.total, 1)))
                                .tint(Palette.accent)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Group {
                if t.estN > 0 {
                    let ratio = Double(t.logged) / Double(max(t.est, 1))
                    Text("On the \(t.estN == 1 ? String(localized: "1 task") : String(localized: "\(t.estN) tasks")) you finished in 30 days with an estimate, you logged \(Text(HomeFormat.minutes(t.logged)).foregroundStyle(ratio > 1.25 ? Palette.warning : Palette.ink)) against \(HomeFormat.minutes(t.est)) estimated (\(ratio.formatted(.percent.precision(.fractionLength(0))))).")
                } else {
                    Text("Estimate a task and log time on it to compare the two here.")
                }
            }
            .font(.footnote)
            .foregroundStyle(Palette.secondary)
        }
        .card()
        .homeCardID("home.time")
    }
}

// MARK: - My boards

struct HomeBoardsCard: View {
    let boards: [MyHomeData.Board]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HomeCardHeader(String(localized: "My Boards"))
            if boards.isEmpty {
                HomeCardEmpty(text: String(localized: "You aren't on any boards yet."), icon: "columns-3")
            } else {
                HomeRows(data: boards) { b in
                    let health = HomeFormat.health(b.status)
                    HomeLinkRow(action: { AppState.shared.router.openBoard(b.id) }) {
                        BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(b.name).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
                                Spacer(minLength: 8)
                                HomeTag(text: health.label, ink: health.ink, fill: health.fill)
                            }
                            Text(detail(b)).font(.footnote).foregroundStyle(b.mineOverdue > 0 ? Palette.danger : Palette.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .card()
        .homeCardID("home.boards")
    }

    private func detail(_ b: MyHomeData.Board) -> String {
        let all = String(localized: "\(b.open) open in all")
        guard b.mineOpen > 0 else { return String(localized: "Nothing of yours open · \(all)") }
        let mine = b.mineOverdue > 0 ? String(localized: "\(b.mineOpen) of yours open, \(b.mineOverdue) overdue") : String(localized: "\(b.mineOpen) of yours open")
        return "\(mine) · \(all)"
    }
}

// MARK: - Following

struct HomeFollowingCard: View {
    let items: [MyHomeData.Follow]
    @State private var limit = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HomeCardHeader(String(localized: "Following"), note: String(localized: "Last 14 days"), info: String(localized: "Tasks you follow but aren't assigned to."))
            if items.isEmpty {
                HomeCardEmpty(text: String(localized: "Nothing new on the tasks you follow."), icon: "eye")
            } else {
                HomeRows(data: Array(items.prefix(limit))) { x in
                    HomeLinkRow(action: { AppState.shared.router.openTask(x.task.key, focus: x.focus) }) {
                        Avatar(name: x.who?.name ?? "?", color: x.who?.color, image: x.who?.avatar, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(x.who?.name.split(separator: " ").first.map(String.init) ?? "") \(x.text)")
                                .font(.subheadline).foregroundStyle(Palette.ink)
                            Text("\(x.task.title) · \(RelTime.text(x.at))").font(.footnote).foregroundStyle(Palette.secondary).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if items.count > limit {
                    Button("Show More") { Motion.perform { limit += 12 } }
                        .buttonStyle(.borderless)
                        .frame(minHeight: Metrics.touch)
                }
            }
        }
        .card()
        .homeCardID("home.following")
    }
}
