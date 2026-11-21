import SwiftUI
import TaskeniKit
import UserNotifications

/// Home, as in the web app (src/app-view/generated/ScrHome.jsx): "At a glance" (the gauge of my
/// assigned tasks, overdue and due-soon counts) next to "Your tasks" (one task at a time as a
/// card, or a list). Side by side when there's room, stacked on iPhone. Team analytics moved to the
/// Team page (TeamView), as on the web.
struct WebHomeView: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var notifStatus: UNAuthorizationStatus?
    @AppStorage("notifCardDismissed") private var notifCardDismissed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var h: HomeData? { state.home }

    // The page's width, less its side margins, picks the layout. Read with a GeometryReader around
    // the scroll view, not written to state: the content's width depends on the layout it picks (at
    // the largest text sizes on iPad that looped forever), and a geometry-driven state write inside
    // the TabView breaks the iOS 26 Search tab (its field never appeared).
    var body: some View {
        GeometryReader { geo in
            page(width: max(0, geo.size.width - (hSize == .regular ? 64 : 32)))
        }
        .navigationTitle("Home")
        .tkPage()
        .tkRootToolbar()
        .task { if state.home == nil { await state.refreshHome() } }
        .task { notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    }

    private func page(width: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error = state.homeError, h == nil {
                    TKEmptyState(icon: "cloud-off", title: "Couldn't load your work", message: error, actionTitle: "Try again") {
                        Task { await state.refreshHome() }
                    }
                } else {
                    if !state.isOnline {
                        HStack(spacing: 8) { TKIcon("cloud-off", size: 14); Text("Offline. Showing what was last loaded.") }
                            .font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                    }
                    if notifStatus == .notDetermined && !notifCardDismissed && h != nil {
                        NotificationsCard {
                            Task {
                                await PushRegistrar.shared.enable()
                                notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                            }
                        } dismiss: { tkWithAnimation(TK.Motion.normal) { notifCardDismissed = true } }
                    }
                    // flex: 1 1 270px and 2 1 340px on the web: side by side when both fit.
                    // The web's top row wraps: At a glance (1 1 270), Your tasks (2 1 340) and Inbox (1.3 1 300)
                    // side by side when all fit, Inbox on its own row below the first two otherwise.
                    // Accessibility text sizes stack the cards in one column: side by side they had no room,
                    // and measuring the two-column row at those sizes hung the iPad at launch.
                    if typeSize.isAccessibilitySize {
                        GlanceCard(state: state)
                        YourTasksCard(state: state)
                        HomeInboxCard(state: state)
                    } else if width >= 270 + 340 + 300 + 32 {
                        let spare = width - 32 - 910
                        HStack(alignment: .top, spacing: 16) {
                            GlanceCard(state: state).frame(width: 270 + spare / 4.3).frame(maxHeight: .infinity)
                            YourTasksCard(state: state).frame(width: 340 + spare * 2 / 4.3)
                            HomeInboxCard(state: state).frame(maxWidth: .infinity, maxHeight: 460)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else if width >= 270 + 16 + 340 {
                        // Both cards as tall as the taller; At a glance keeps its stats at the bottom.
                        HStack(alignment: .top, spacing: 16) {
                            GlanceCard(state: state).frame(width: 270 + (width - 16 - 610) / 3).frame(maxHeight: .infinity)
                            YourTasksCard(state: state).frame(maxWidth: .infinity)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        HomeInboxCard(state: state)
                    } else {
                        GlanceCard(state: state)
                        YourTasksCard(state: state)
                        HomeInboxCard(state: state)
                    }
                    if h != nil { MyHomeCards(state: state, width: width) }
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, hSize == .regular ? 20 : 8)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .tkBarScroll()
        .refreshable { await state.refreshAll() }
    }
}

// MARK: - At a glance

/// The sage "At a glance" card: my assigned tasks as a gauge, then Overdue and Due in 7 days.
private struct GlanceCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        let c = state.home?.counts
        let open = c.map { $0.overdue + $0.today + $0.upcoming + $0.later } ?? 0
        let total = c?.assigned ?? (open + (c?.doneToday ?? 0))
        let done = c?.assignedDone ?? (c?.doneToday ?? 0)
        VStack(alignment: .leading, spacing: 8) {
            // At accessibility text sizes the button goes under the title: beside it, the title
            // broke a letter at a time ("At a / glanc / e").
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                // Catch me up in Keni yellow: at the far right on iPhone, right after the title on iPad.
                WebSectionTitle(text: "At a glance")
                if hSize == .compact && !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                TKButton("Catch me up", icon: "keni-ai", variant: .keni, size: .sm) {
                    router.assistantQuestion = "Catch me up: what changed on my boards since I last looked?"
                    router.showAssistant = true
                }
                .fixedSize()
                if hSize != .compact && !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            .frame(minHeight: 28)
            // The title lines up with the other cards' titles (18pt in from the card's edge, 16 down).
            .padding(.leading, 8)
            .padding(.trailing, 4)
            .padding(.top, 4)

            Button { router.openMyTasks() } label: {
                VStack(spacing: 2) {
                    WebChip(text: "Assigned to you", fill: Web.heroWell)
                    Gauge(done: done, total: total)
                        .frame(maxWidth: 320)
                    HStack {
                        Text("▾ \(done) done").monospacedDigit()
                        Spacer()
                        Text("▴ \(max(0, total - done)) open").monospacedDigit()
                    }
                    .font(TK.Font.secondary)
                    .padding(.horizontal, 4)
                    .padding(.top, -8)
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Assigned to you: \(done) of \(total) done")
            .redacted(reason: state.home == nil ? .placeholder : [])
            Spacer(minLength: 0)

            VStack(spacing: 8) {
                stat("Overdue", icon: "triangle-alert", value: c?.overdue)
                stat("Due in 7 days", icon: "calendar", value: c.map { $0.today + $0.upcoming })
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Web.hero, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func stat(_ label: String, icon: String, value: Int?) -> some View {
        Button { router.openMyTasks() } label: {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    TKIcon(icon, size: 13)
                    WebChip(text: label)
                }
                Spacer(minLength: 4)
                Text(value.map { "\($0) \($0 == 1 ? "task" : "tasks")" } ?? "– tasks").monospacedDigit()
                    .font(TK.Font.body)
            }
            .foregroundStyle(Theme.ink)
            .padding(12)
            .background(Web.heroWell, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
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

    @State private var settled = false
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
                        .font(TK.Font.body)
                        .monospacedDigit()
                }
                .position(x: geo.size.width / 2, y: geo.size.height * 0.4 + 34 * k)
            }
        }
        .aspectRatio(240 / 164, contentMode: .fit)
        // Later changes sweep the arc; the first value (Home opening) appears as it is.
        .tkAnimation(settled ? TK.Motion.spring : .linear(duration: 0), value: done)
        .task { try? await Task.sleep(for: .milliseconds(600)); settled = true }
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
    @Environment(\.horizontalSizeClass) private var hSize
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @AppStorage("homeDueTab") private var tab = "all"
    @AppStorage("homeDueView") private var view = "focus"
    @State private var index = 0
    /// The deck's flip (the web's tk-deck-* keyframes): the front card's turn, lift, size and fade.
    @State private var flipping = false
    /// A tap that lands mid-flip runs as soon as the flip ends, instead of being dropped.
    @State private var queued: Bool?
    @State private var turn: Double = 0
    @State private var lift: CGFloat = 0
    @State private var size: CGFloat = 1
    @State private var fade: Double = 1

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

    private var viewSwitch: some View {
        TKSegmented(options: [("focus", "Cards"), ("list", "List")], selection: $view, size: .sm, icons: ["layout-grid", "list"])
            .fixedSize(horizontal: hSize != .compact, vertical: true)
    }

    private var seeAll: some View {
        Button { router.openMyTasks() } label: {
            HStack(spacing: 4) { Text("See all"); TKIcon("arrow-right", size: 13) }
        }
        .buttonStyle(WebButtonStyle(kind: .subtle, height: 30))
        .fixedSize()
    }

    var body: some View {
        let tasks = list
        VStack(alignment: .leading, spacing: 0) {
            // iPhone: title and See all, then Cards/List full width. Wider: one row when it fits.
            if hSize == .compact {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 4) {
                        WebSectionTitle(text: "Your tasks").lineLimit(1)
                        Spacer(minLength: 4)
                        seeAll
                    }
                    viewSwitch
                }
                .padding(.bottom, 16)
            } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    WebSectionTitle(text: "Your tasks").lineLimit(1).fixedSize()
                    Spacer(minLength: 4)
                    viewSwitch
                    seeAll
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 4) {
                        WebSectionTitle(text: "Your tasks").lineLimit(1)
                        Spacer(minLength: 4)
                        seeAll
                    }
                    viewSwitch
                }
            }
            .frame(minHeight: 30)
            .padding(.bottom, 16)
            }

            WebSegmented(options: [("all", "All"), ("overdue", "Overdue"), ("soon", "Due soon"), ("none", "No date")], selection: $tab)
                .padding(.bottom, 12)
                .onChange(of: tab) { _, _ in index = 0 }

            if state.home == nil {
                ForEach(0..<3, id: \.self) { _ in SkeletonRow() }
                    .padding(.bottom, 16)
            } else if tasks.isEmpty {
                TKEmptyState(icon: "calendar", title: emptyTitle, message: emptyBody)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 16)
            } else if view == "list" {
                VStack(spacing: 8) {
                    ForEach(tasks.prefix(20)) { t in Ticket(task: t, today: state.today, state: state) }
                }
                .padding(.bottom, 20)
            } else {
                focus(tasks)
                    .padding(.bottom, 16)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.borderSubtle) }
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

    /// The deck goes round: after the last card comes the first. Next flips the front card to the
    /// back of the stack; Previous brings the last one back to the front.
    private func flip(_ next: Bool, count n: Int) {
        guard n > 1 else { return }
        if flipping { queued = next; return }
        flipping = true
        Haptics.select()
        let land = { index = ((min(index, n - 1) + (next ? 1 : -1)) % n + n) % n }
        // Each half starts when the one before has actually finished (not after a timer), so a
        // slow frame can't let the second half start early.
        if UIAccessibility.isReduceMotionEnabled {
            withAnimation(Self.deckFade, completionCriteria: .logicallyComplete) { fade = 0 } completion: {
                land()
                withAnimation(Self.deckFade, completionCriteria: .logicallyComplete) { fade = 1 } completion: { finishFlip(count: n) }
            }
            return
        }
        withAnimation(Self.deckAway, completionCriteria: .logicallyComplete) {
            if next { turn = 90; lift = -24; size = 0.92 } else { lift = 14; size = 0.96 }
            fade = 0
        } completion: {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                land()
                if next { turn = 0; lift = -12; size = 0.95; fade = 0.4 } else { turn = 90; lift = -26; size = 0.92; fade = 0 }
            }
            withAnimation(Self.deckBack(next), completionCriteria: .logicallyComplete) { turn = 0; lift = 0; size = 1; fade = 1 } completion: {
                finishFlip(count: n)
            }
        }
    }

    /// The deck's flip: the front card tips away about its bottom edge (ease in-out), then the new
    /// front card settles (the kit's ease-out). With Reduce Motion, a quick fade out and in.
    private static let deckAway = Animation.timingCurve(0.4, 0, 0.6, 1, duration: 0.38)
    private static func deckBack(_ next: Bool) -> Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: next ? 0.3 : 0.32) }
    private static let deckFade = Animation.linear(duration: 0.12)

    private func finishFlip(count n: Int) {
        flipping = false
        if let next = queued {
            queued = nil
            flip(next, count: n)
        }
    }

    @ViewBuilder
    private func focus(_ tasks: [TaskSummary]) -> some View {
        let n = tasks.count
        let i = min(index, n - 1)
        let at = { (k: Int) in tasks[((i + k) % n + n) % n] }
        let cur = tasks[i]
        let look = DueLook(cur, today: state.today)
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                if n > 2 {
                    RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).fill(DueLook(at(2), today: state.today).fill).opacity(0.7)
                        .frame(height: 200).padding(.horizontal, 28)
                }
                if n > 1 {
                    RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).fill(DueLook(at(1), today: state.today).fill)
                        .frame(height: 200).padding(.horizontal, 16).padding(.top, 12)
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        WebChip(text: look.chip, fill: Web.pastelWell, color: Web.onPastel)
                        Spacer()
                        WebChip(text: "\(i + 1) of \(tasks.count)", color: Web.onPastel).padding(.trailing, 4)
                        step("chevron-left", label: "Previous task", enabled: n > 1) { flip(false, count: n) }
                        step("chevron-right", label: "Next task", enabled: n > 1) { flip(true, count: n) }
                    }
                    Spacer(minLength: 8)
                    Button { router.openTask(cur.key) } label: {
                        Text(cur.title)
                            .font(TK.Font.displaySm)
                            .tracking(-1.1)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(Web.onPastel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .tkZoomSource(cur.key)
                    Text([cur.board, cur.dueDate.map { "due " + DueLook.short($0) }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(TK.Font.secondary)
                        .foregroundStyle(Web.onPastel2)
                        .lineLimit(1)
                        .padding(.top, 8)
                    HStack(spacing: 8) {
                        Button { state.toggleDone(cur) } label: {
                            HStack(spacing: 8) {
                                TKIcon("check", size: 14)
                                Text("Mark done")
                            }
                            .font(TK.Font.label)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: hSize == .compact ? TK.Phone.control : 36)
                            .background(Web.onPastel, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        }
                        .buttonStyle(PressableCardStyle())
                        Button { router.openTask(cur.key) } label: {
                            Text("Open")
                                .font(TK.Font.label)
                                .foregroundStyle(Web.onPastel)
                                .padding(.horizontal, 16)
                                .frame(minHeight: hSize == .compact ? TK.Phone.control : 36)
                                .background(Web.pastelWell, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        }
                        .buttonStyle(PressableCardStyle())
                    }
                    .padding(.top, 12)
                }
                .padding(.vertical, 16)
                .padding(.leading, 16)
                .padding(.trailing, 16)
                .frame(height: 204)
                // The shadow comes from the card's shape alone, so flipping doesn't re-render its content off-screen.
                .background {
                    RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).fill(look.fill)
                        .shadow(color: Color(hex: 0x1B1A14).opacity(0.1), radius: 12, y: 10)
                }
                .rotation3DEffect(.degrees(turn), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
                .scaleEffect(size, anchor: .bottom)
                .offset(y: lift)
                .opacity(fade)
                .padding(.top, 24)
                // Sideways drags flip the deck, so the card keeps only press-and-hold, not swipe actions.
                .taskActions(cur, state: state, swipes: false)
                .gesture(DragGesture(minimumDistance: 30).onEnded { g in
                    if g.translation.width < -40 { flip(true, count: n) }
                    if g.translation.width > 40 { flip(false, count: n) }
                })
            }
            .frame(height: 228)
            VStack(spacing: 8) {
                // The next two, round the deck.
                ForEach(Array((0..<min(2, n - 1)).map { k in ((i + 1 + k) % n, at(k + 1)) }), id: \.1.id) { j, t in
                    Button { tkWithAnimation(TK.Motion.spring) { index = j } } label: {
                        HStack(spacing: 12) {
                            Circle().fill(DueLook(t, today: state.today).ink).frame(width: 8, height: 8)
                            Text(t.title).font(TK.Font.taskTitleSm).foregroundStyle(Theme.ink).lineLimit(2)
                            Spacer(minLength: 4)
                            WebChip(text: t.dueDate.map(DueLook.short) ?? "No date", color: Theme.ink2)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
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
        // The flip animates itself; no second animation wrapped round it.
        Button(action: action) {
            TKIcon(icon, size: 15)
                .foregroundStyle(Web.onPastel)
                .frame(width: 28, height: 28)
                .background(Web.pastelWell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .tkHitArea(8)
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

    /// The date strip grows with the text size, as its day and month do.
    @ScaledMetric(relativeTo: .title3) private var stripWidth: CGFloat = 58

    var body: some View {
        let look = DueLook(task, today: today)
        let parts = task.dueDate.map { DueLook.short($0).split(separator: " ").map(String.init) }
        HStack(spacing: 0) {
            Button { router.openTask(task.key) } label: {
                HStack(spacing: 0) {
                    // The date strip in the task's due colour (day over month, or a quiet icon with no
                    // date), flush with the ticket's left edge and clipped by its corner, as on the web.
                    VStack(spacing: 1) {
                        if let parts, parts.count > 1 {
                            Text(parts[1]).font(.geist(size: 21, weight: .medium, relativeTo: .title3)).monospacedDigit().tracking(-0.6)
                            Text(parts[0]).font(.geist(size: 11, weight: .medium, relativeTo: .caption2)).textCase(.uppercase).tracking(0.4)
                        } else {
                            TKIcon("calendar", size: 18).opacity(0.55)
                        }
                    }
                    .foregroundStyle(Web.onPastel)
                    .frame(width: stripWidth)
                    .frame(maxHeight: .infinity)
                    .background(look.fill)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(task.dueDate.map { "Due " + DueLook.short($0) } ?? "No due date")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(task.title).font(TK.Font.taskTitleSmMedium).foregroundStyle(Theme.ink).lineLimit(2)
                        WebChip(text: "\(task.board) · \(look.chip)", color: Theme.ink2).lineLimit(2)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .tkZoomSource(task.key)
            HStack(spacing: 8) {
                Button { state.toggleDone(task) } label: {
                    TKIcon("check", size: 13)
                        .foregroundStyle(Theme.ink)
                        .frame(width: 26, height: 26)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(Theme.ink.opacity(0.2)) }
                        // A 44pt target around the 26pt square.
                        .tkHitArea(9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mark done")
                if let who = task.assignees.first {
                    Avatar(name: who, color: "gray", size: 26).accessibilityHidden(true)
                }
            }
            .padding(.trailing, 12)
        }
        .frame(minHeight: 66)
        .background(Web.row)
        .clipShape(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
        .taskActions(task, state: state, radius: TK.R.xxl)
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
