import SwiftUI
import TaskeniKit
import UserNotifications

/// Home, as in the web app (src/app-view/generated/ScrHome.jsx): "At a glance" (the gauge of my
/// assigned tasks, overdue and due-soon counts) next to "Your tasks" (one task at a time as a
/// card, or a list), then the team's analytics. Side by side when there's room, stacked on iPhone.
struct WebHomeView: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var notifStatus: UNAuthorizationStatus?
    @AppStorage("notifCardDismissed") private var notifCardDismissed = false
    @State private var width: CGFloat = 0

    private var h: HomeData? { state.home }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error = state.homeError, h == nil {
                    EmptyState(icon: "wifi.exclamationmark", title: "Couldn't load your work", message: error, actionTitle: "Try again") {
                        Task { await state.refreshHome() }
                    }
                } else {
                    if !state.isOnline {
                        Label("Offline. Showing what was last loaded.", systemImage: "wifi.slash")
                            .font(.geist(.footnote)).foregroundStyle(Theme.ink2)
                    }
                    if notifStatus == .notDetermined && !notifCardDismissed && h != nil {
                        NotificationsCard {
                            Task {
                                await PushRegistrar.shared.enable()
                                notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                            }
                        } dismiss: { withAnimation { notifCardDismissed = true } }
                    }
                    // flex: 1 1 270px and 2 1 340px on the web: side by side when both fit.
                    if width >= 270 + 16 + 340 {
                        HStack(alignment: .top, spacing: 16) {
                            GlanceCard(state: state).frame(width: 270 + (width - 16 - 610) / 3)
                            YourTasksCard(state: state).frame(maxWidth: .infinity)
                        }
                    } else {
                        GlanceCard(state: state)
                        YourTasksCard(state: state)
                    }
                    TeamAnalyticsView(embedded: true)
                    if !router.usesSidebar {
                        NavigationLink { ReportsView() } label: {
                            HStack {
                                Image(systemName: "chart.bar")
                                Text("Reports")
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink3)
                            }
                            .font(.geist(size: 14, weight: .medium, relativeTo: .subheadline))
                            .foregroundStyle(Theme.ink)
                            .padding(14)
                            .webPanel()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, hSize == .regular ? 20 : 8)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .refreshable { await state.refreshAll() }
        .toolbar(router.usesSidebar ? .hidden : .automatic, for: .navigationBar)
        .navigationTitle("Home")
        .inlineTitle()
        .toolbar {
            if !router.usesSidebar {
                ToolbarItem(placement: .trailingBar) {
                    Button { router.showAssistant = true } label: { KeniMark(size: Platform.toolbarTileSize) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ask Keni AI")
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .trailingBar) {
                    Button { router.showSettings = true } label: {
                        Avatar(name: h?.me.name ?? state.linkInfo?.userName ?? "You", color: h?.me.color ?? "peach", image: h?.me.avatar, size: 36)
                            .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Account and settings")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .sheet(isPresented: Binding(get: { router.showSettings }, set: { router.showSettings = $0 })) {
            NavigationStack { SettingsView(state: state, isSheet: true) }
        }
        .task { if state.home == nil { await state.refreshHome() } }
        .task { notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    }
}

// MARK: - At a glance

/// The sage "At a glance" card: my assigned tasks as a gauge, then Overdue and Due in 7 days.
private struct GlanceCard: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router

    var body: some View {
        let c = state.home?.counts
        let open = c.map { $0.overdue + $0.today + $0.upcoming + $0.later } ?? 0
        let total = c?.assigned ?? (open + (c?.doneToday ?? 0))
        let done = c?.assignedDone ?? (c?.doneToday ?? 0)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                WebSectionTitle(text: "At a glance")
                Spacer()
                Button {
                    router.assistantQuestion = "Catch me up: what changed on my boards since I last looked?"
                    router.showAssistant = true
                } label: {
                    HStack(spacing: 6) {
                        KeniMark(size: 14)
                        Text("Catch me up").lineLimit(1).fixedSize()
                    }
                    .font(.geist(size: 13, weight: .medium, relativeTo: .footnote))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .frame(minHeight: 28)
            .padding(.leading, 2)

            Button { router.section = .myTasks; if !router.usesSidebar { router.homePath = [] } } label: {
                VStack(spacing: 2) {
                    WebChip(text: "Assigned to you", fill: Web.heroWell)
                    Gauge(done: done, total: total)
                        .frame(maxWidth: 320)
                    HStack {
                        Text("▾ \(done) done")
                        Spacer()
                        Text("▴ \(max(0, total - done)) open")
                    }
                    .font(.geist(size: 13, relativeTo: .footnote))
                    .padding(.horizontal, 4)
                    .padding(.top, -6)
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.top, 12)
                .padding(.bottom, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Assigned to you: \(done) of \(total) done")
            .redacted(reason: state.home == nil ? .placeholder : [])

            VStack(spacing: 6) {
                stat("Overdue", icon: "exclamationmark.triangle", value: c?.overdue)
                stat("Due in 7 days", icon: "calendar", value: c.map { $0.today + $0.upcoming })
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(Web.hero, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func stat(_ label: String, icon: String, value: Int?) -> some View {
        Button { router.section = .myTasks } label: {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: icon).font(.system(size: 12))
                    WebChip(text: label)
                }
                Spacer(minLength: 4)
                Text(value.map { "\($0) \($0 == 1 ? "task" : "tasks")" } ?? "– tasks")
                    .font(.geist(size: 15, relativeTo: .subheadline))
            }
            .foregroundStyle(Theme.ink)
            .padding(10)
            .background(Web.heroWell, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
    }
}

/// The web's radial gauge: a 220° arc from the lower left, the done share in ink, white dots at the
/// start and at the head, and the percentage in the middle.
private struct Gauge: View {
    let done: Int
    let total: Int

    private var pct: Double { total > 0 ? Double(done) / Double(total) : 0 }

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 240
            ZStack {
                arc(0, 1, k).stroke(Theme.ink.opacity(0.14), style: StrokeStyle(lineWidth: 22 * k, lineCap: .round))
                arc(0, max(0.001, pct), k).stroke(Theme.ink, style: StrokeStyle(lineWidth: 22 * k, lineCap: .round))
                dot(polar(0, k), k)
                dot(polar(max(0.001, pct), k), k)
                VStack(spacing: 4) {
                    Text("\(Int((pct * 100).rounded()))%")
                        .font(.geist(size: 60 * min(1, k * 1.05), weight: .light, relativeTo: .largeTitle))
                        .tracking(-3 * k)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("\(done) of \(total) done")
                        .font(.geist(size: 14, relativeTo: .subheadline))
                }
                .position(x: geo.size.width / 2, y: geo.size.height * 0.4 + 34 * k)
            }
        }
        .aspectRatio(240 / 164, contentMode: .fit)
        .animation(.snappy, value: done)
    }

    private func polar(_ t: Double, _ k: CGFloat) -> CGPoint {
        let a = (200 - 220 * t) * .pi / 180
        return CGPoint(x: (120 + 88 * cos(a)) * k, y: (116 - 88 * sin(a)) * k)
    }

    private func arc(_ t0: Double, _ t1: Double, _ k: CGFloat) -> Path {
        Path { p in
            p.addArc(center: CGPoint(x: 120 * k, y: 116 * k), radius: 88 * k,
                     startAngle: .degrees(-(200 - 220 * t0)), endAngle: .degrees(-(200 - 220 * t1)), clockwise: false)
        }
    }

    private func dot(_ p: CGPoint, _ k: CGFloat) -> some View {
        Circle().fill(Theme.card).frame(width: 15 * k, height: 15 * k).position(p)
    }
}

// MARK: - Your tasks

/// "Your tasks": All, Overdue, Due soon or No date, as a stack of cards (one at a time, with the
/// next two peeking behind) or as a list of tickets.
private struct YourTasksCard: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @AppStorage("homeDueTab") private var tab = "all"
    @AppStorage("homeDueView") private var view = "focus"
    @State private var index = 0

    private var list: [TaskSummary] {
        guard let h = state.home else { return [] }
        let soon = h.dueToday + h.upcoming
        let none = h.later.filter { $0.dueDate == nil }
        switch tab {
        case "overdue": return h.overdue
        case "soon": return soon
        case "none": return none
        default: return h.overdue + soon + none
        }
    }

    var body: some View {
        let tasks = list
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                WebSectionTitle(text: "Your tasks")
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    viewButton("focus", "Cards", icon: "square.grid.2x2")
                    viewButton("list", "List", icon: "list.bullet")
                }
                .padding(2)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                Button { router.section = .myTasks } label: {
                    HStack(spacing: 4) { Text("See all"); Image(systemName: "arrow.right").font(.system(size: 11, weight: .medium)) }
                }
                .buttonStyle(WebButtonStyle(kind: .subtle, height: 30))
            }
            .frame(minHeight: 30)
            .padding(.bottom, 14)

            WebSegmented(options: [("all", "All"), ("overdue", "Overdue"), ("soon", "Due soon"), ("none", "No date")], selection: $tab)
                .padding(.bottom, 12)
                .onChange(of: tab) { _, _ in index = 0 }

            if state.home == nil {
                ForEach(0..<3, id: \.self) { _ in SkeletonRow() }
                    .padding(.bottom, 16)
            } else if tasks.isEmpty {
                EmptyState(icon: "calendar", title: emptyTitle, message: emptyBody)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 16)
            } else if view == "list" {
                VStack(spacing: 6) {
                    ForEach(tasks.prefix(20)) { t in Ticket(task: t, today: state.today, state: state) }
                }
                .padding(.bottom, 20)
            } else {
                focus(tasks)
                    .padding(.bottom, 16)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.borderSubtle))
    }

    private var emptyTitle: String {
        switch tab {
        case "overdue": return "Nothing overdue"
        case "soon": return "Nothing due this week"
        case "none": return "Everything has a date"
        default: return "Nothing assigned to you"
        }
    }

    private var emptyBody: String {
        switch tab {
        case "overdue": return "Every task assigned to you is still inside its due date."
        case "none": return "Every open task assigned to you carries a due date."
        default: return "Tasks assigned to you show up here, overdue first."
        }
    }

    private func viewButton(_ key: String, _ label: String, icon: String) -> some View {
        let on = view == key
        return Button { withAnimation(.snappy(duration: 0.2)) { view = key } } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11))
                WebChip(text: label, color: on ? Theme.ink : Theme.ink2)
            }
            .foregroundStyle(on ? Theme.ink : Theme.ink2)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(on ? Theme.card : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private func focus(_ tasks: [TaskSummary]) -> some View {
        let i = min(index, tasks.count - 1)
        let cur = tasks[i]
        let look = DueLook(cur, today: state.today)
        VStack(spacing: 6) {
            ZStack(alignment: .top) {
                if i + 2 < tasks.count {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DueLook(tasks[i + 2], today: state.today).fill).opacity(0.7)
                        .frame(height: 200).padding(.horizontal, 28)
                }
                if i + 1 < tasks.count {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DueLook(tasks[i + 1], today: state.today).fill)
                        .frame(height: 200).padding(.horizontal, 14).padding(.top, 12)
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        WebChip(text: look.chip, fill: Web.pastelWell, color: Web.onPastel)
                        Spacer()
                        WebChip(text: "\(i + 1) of \(tasks.count)", color: Web.onPastel).padding(.trailing, 4)
                        step("chevron.left", label: "Previous task", enabled: i > 0) { index = i - 1 }
                        step("chevron.right", label: "Next task", enabled: i < tasks.count - 1) { index = i + 1 }
                    }
                    Spacer(minLength: 8)
                    Button { router.openTask(cur.key) } label: {
                        Text(cur.title)
                            .font(.geist(size: 28, weight: .light, relativeTo: .title))
                            .tracking(-1.1)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(Web.onPastel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    Text([cur.board, cur.dueDate.map { "due " + DueLook.short($0) }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.geist(size: 13, relativeTo: .footnote))
                        .foregroundStyle(Web.onPastel2)
                        .lineLimit(1)
                        .padding(.top, 6)
                    HStack(spacing: 8) {
                        Button { state.toggleDone(cur) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold))
                                Text("Mark done").textCase(.uppercase)
                            }
                            .font(.geist(size: 12, weight: .medium, relativeTo: .caption))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(Web.onPastel, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(PressableCardStyle())
                        Button { router.openTask(cur.key) } label: {
                            Text("Open").textCase(.uppercase)
                                .font(.geist(size: 12, weight: .medium, relativeTo: .caption))
                                .foregroundStyle(Web.onPastel)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 36)
                                .background(Web.pastelWell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(PressableCardStyle())
                    }
                    .padding(.top, 12)
                }
                .padding(.vertical, 14)
                .padding(.leading, 16)
                .padding(.trailing, 14)
                .frame(height: 204)
                .background(look.fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: Color(hex: 0x1B1A14).opacity(0.1), radius: 12, y: 10)
                .padding(.top, 24)
                .taskActions(cur, state: state)
                .gesture(DragGesture(minimumDistance: 30).onEnded { g in
                    if g.translation.width < -40, i < tasks.count - 1 { withAnimation(.snappy) { index = i + 1 } }
                    if g.translation.width > 40, i > 0 { withAnimation(.snappy) { index = i - 1 } }
                })
            }
            .frame(height: 228)
            .animation(.snappy, value: i)
            VStack(spacing: 6) {
                ForEach(Array(tasks.enumerated().dropFirst(i + 1).prefix(2)), id: \.element.id) { j, t in
                    Button { withAnimation(.snappy) { index = j } } label: {
                        HStack(spacing: 10) {
                            Circle().fill(DueLook(t, today: state.today).ink).frame(width: 8, height: 8)
                            Text(t.title).font(.geist(size: 13, relativeTo: .footnote)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer(minLength: 4)
                            WebChip(text: t.dueDate.map(DueLook.short) ?? "No date", color: Theme.ink2)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .background(Web.row, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
        }
    }

    private func step(_ icon: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .medium))
                .foregroundStyle(Web.onPastel)
                .frame(width: 28, height: 28)
                .background(Web.pastelWell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// A list row in "Your tasks" (List view): the date block in the task's colour, then the title.
private struct Ticket: View {
    let task: TaskSummary
    let today: String
    @Bindable var state: AppState
    @Environment(Router.self) private var router

    var body: some View {
        let look = DueLook(task, today: today)
        let parts = task.dueDate.map { DueLook.short($0).split(separator: " ").map(String.init) }
        HStack(spacing: 0) {
            Button { router.openTask(task.key) } label: {
                HStack(spacing: 0) {
                    VStack(spacing: 3) {
                        if let parts, parts.count > 1 {
                            Text(parts[1]).font(.geist(size: 24, weight: .light, relativeTo: .title3)).tracking(-1)
                        }
                        Text(parts?.first ?? "No date").font(.geist(size: 9.5, weight: .medium, relativeTo: .caption2)).textCase(.uppercase)
                    }
                    .foregroundStyle(Web.onPastel)
                    .frame(width: 58)
                    .frame(maxHeight: .infinity)
                    .background(look.fill)
                    Rectangle().fill(Color.clear).frame(width: 1)
                        .overlay(Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 3])).foregroundStyle(Theme.ink.opacity(0.2)))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(task.title).font(.geist(size: 13.5, weight: .medium, relativeTo: .subheadline)).foregroundStyle(Theme.ink).lineLimit(1)
                        WebChip(text: "\(task.board) · \(look.chip)", color: Theme.ink2).lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 6) {
                Button { state.toggleDone(task) } label: {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 26, height: 26)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.ink.opacity(0.2)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mark done")
                Text(Avatar.initialsOf(task.assignees.first ?? ""))
                    .font(.geist(size: 10, weight: .medium, relativeTo: .caption2))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 26, height: 26)
                    .background(Theme.muted, in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(.trailing, 10)
        }
        .frame(minHeight: 54)
        .background(Web.row)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .taskActions(task, state: state)
    }
}

/// How a task's due date looks: the card fill, the dot ink and the chip ("Overdue · 3 days").
struct DueLook {
    let fill: Color
    let ink: Color
    let chip: String

    init(_ t: TaskSummary, today: String) {
        guard let due = t.dueDate, let d = DueLook.date(due), let now = DueLook.date(today) else {
            fill = Web.muted; ink = Web.stone; chip = "No due date"; return
        }
        let diff = Calendar.current.dateComponents([.day], from: d, to: now).day ?? 0
        if diff > 0 {
            fill = Web.coral; ink = Web.coralInk; chip = "Overdue · \(diff) \(diff == 1 ? "day" : "days")"
        } else if diff == 0 {
            fill = Web.yellow; ink = Web.yellowInk; chip = "Due today"
        } else {
            fill = Web.blue; ink = Web.blueInk; chip = "Due in \(-diff) \(diff == -1 ? "day" : "days")"
        }
    }

    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(_ s: String) -> Date? { parser.date(from: String(s.prefix(10))) }

    /// "Oct 10" (the web's fmtShort).
    static func short(_ s: String) -> String {
        guard let d = date(s) else { return s }
        return d.formatted(.dateTime.month(.abbreviated).day())
    }
}
