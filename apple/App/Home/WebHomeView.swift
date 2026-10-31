import SwiftUI
import TaskeniKit
import UserNotifications

/// Home: what needs you first. A short summary (overdue, today, the next 7 days) with Catch me up,
/// then the next tasks themselves, then quieter context: notification education, progress, the
/// inbox and the rest of Home's cards. On iPad the tasks and the context sit side by side when
/// the page is wide enough.
struct WebHomeView: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @State private var notifStatus: UNAuthorizationStatus?
    @AppStorage("notifCardDismissed") private var notifCardDismissed = false
    @State private var width: CGFloat = 0

    private var h: HomeData? { state.home }
    /// Two columns once the page itself (not the window) is wide enough for both.
    private var wide: Bool { width >= 700 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let error = state.homeError, h == nil {
                    TKEmptyState(icon: "cloud-off", title: "Couldn't load your work", message: error, actionTitle: "Try again") {
                        Task { await state.refreshHome() }
                    }
                } else {
                    if !state.isOnline {
                        Label("Offline. Showing what was last loaded.", systemImage: "icloud.slash")
                            .font(TK.Font.subheadline).foregroundStyle(TK.ink2)
                    }
                    HomeSummary(state: state).clampWidth()
                    if wide {
                        HStack(alignment: .top, spacing: 20) {
                            VStack(alignment: .leading, spacing: 20) {
                                UpNext(state: state)
                                notifications
                            }
                            .frame(maxWidth: .infinity)
                            VStack(alignment: .leading, spacing: 20) {
                                ProgressCard(state: state)
                                HomeInboxCard(state: state)
                            }
                            .frame(width: min(400, max(300, width * 0.38)))
                        }
                    } else {
                        UpNext(state: state).clampWidth()
                        notifications.clampWidth()
                        ProgressCard(state: state).clampWidth()
                        HomeInboxCard(state: state).clampWidth()
                    }
                    if h != nil { MyHomeCards(state: state, width: width).clampWidth() }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .padding(.horizontal, router.usesSidebar ? 24 : 16)
            // Exactly the screen's width: a card that wants more (big text) can't widen the page.
            .containerRelativeFrame(.horizontal)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .refreshable { await state.refreshAll() }
        .tkSubtitle(state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "")
        .tkRootPage("Home")
        .task { if state.home == nil { await state.refreshHome() } }
        .task { notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    }

    /// Notification education, only while the choice is still open: one compact row, and the
    /// system prompt only after Turn On.
    @ViewBuilder private var notifications: some View {
        if notifStatus == .notDetermined && !notifCardDismissed && h != nil {
            NotificationsCard {
                Task {
                    await PushRegistrar.shared.enable()
                    notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                }
            } dismiss: { tkWithAnimation { notifCardDismissed = true } }
        }
    }
}

// MARK: - Summary

/// Today's date with Catch me up, then three counts that open My Tasks. Overdue is tinted only
/// when there is something overdue; every count says what it is in words.
private struct HomeSummary: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let c = state.home?.counts
        // At accessibility text sizes the row stacks, so nothing is squeezed or cut.
        let stack = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        VStack(alignment: .leading, spacing: 10) {
            stack {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(TK.Font.subheadlineMedium)
                    .foregroundStyle(TK.ink2)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                Button {
                    router.assistantQuestion = "Catch me up: what changed on my boards since I last looked?"
                    router.showAssistant = true
                } label: {
                    HStack(spacing: 6) {
                        KeniMark(size: 18)
                        Text("Catch me up")
                    }
                    .font(TK.Font.footnoteMedium)
                    .foregroundStyle(TK.inkFixed)
                    .padding(.leading, 6)
                    .padding(.trailing, 12)
                    .frame(minHeight: 32)
                    .background(TK.keniYellow, in: Capsule())
                    .overlay(Capsule().strokeBorder(TK.inkFixed.opacity(0.1)))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableCardStyle())
                .accessibilityIdentifier("home.catchMeUp")
            }
            let tiles = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            tiles {
                tile("Overdue", c?.overdue, alert: (c?.overdue ?? 0) > 0)
                tile("Today", c?.today)
                tile("Next 7 days", c?.upcoming)
            }
            .redacted(reason: c == nil ? .placeholder : [])
        }
    }

    private func tile(_ label: String, _ n: Int?, alert: Bool = false) -> some View {
        Button { router.openMyTasks() } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(n.map(String.init) ?? "0")
                    .font(TK.Font.title2.monospacedDigit())
                    .foregroundStyle(alert ? TK.danger : TK.ink)
                    .contentTransition(.numericText())
                Text(label)
                    .font(TK.Font.footnote)
                    .foregroundStyle(alert ? TK.danger : TK.ink2)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(alert ? TK.dangerSubtle : TK.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(n ?? 0) \((n ?? 0) == 1 ? "task" : "tasks")")
        .accessibilityHint("Opens My Tasks")
    }
}

// MARK: - Up next

/// The next tasks assigned to me, as list rows (or the card deck), filtered by All, Overdue,
/// Due soon or No date from the section's menu.
private struct UpNext: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @AppStorage("homeDueTab") private var tab = "all"
    @AppStorage("homeUpNextView") private var view = "list"

    private static let tabs = [("all", "All"), ("overdue", "Overdue"), ("soon", "Due Soon"), ("none", "No Date")]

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
        if view == "cards" {
            VStack(alignment: .leading, spacing: 10) {
                header
                YourTasksCard(state: state, tab: $tab)
            }
        } else {
            let tasks = list
            VStack(alignment: .leading, spacing: 8) {
                header
                VStack(spacing: 0) {
                    if state.home == nil {
                        ForEach(0..<3, id: \.self) { _ in
                            HStack(spacing: 12) { TKSkeleton(width: 22, height: 22, radius: 11); TKSkeleton(height: 12) }
                                .padding(.horizontal, 16).padding(.vertical, 18)
                        }
                    } else if tasks.isEmpty {
                        Text(empty).font(TK.Font.subheadline).foregroundStyle(TK.ink2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    } else {
                        ForEach(Array(tasks.prefix(6).enumerated()), id: \.element.id) { i, t in
                            if i > 0 { Divider().overlay(TK.borderSubtle).padding(.leading, 50) }
                            MyTaskRow(task: t, today: state.today) { state.toggleDone(t) }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(TK.surface)
                                .taskActions(t, state: state)
                        }
                        Divider().overlay(TK.borderSubtle)
                        Button { router.openMyTasks() } label: {
                            HStack {
                                Text(tasks.count > 6 ? "All my tasks (\(tasks.count))" : "All my tasks")
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(TK.ink3)
                            }
                            .font(TK.Font.body)
                            .foregroundStyle(TK.ink)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(TKRowPressStyle(radius: 0))
                        .accessibilityIdentifier("home.allMyTasks")
                    }
                }
                .background(TK.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Up Next").font(TK.Font.title3).foregroundStyle(TK.ink).accessibilityAddTraits(.isHeader)
            if tab != "all" {
                Text(Self.tabs.first { $0.0 == tab }?.1 ?? "").font(TK.Font.subheadline).foregroundStyle(TK.ink2)
            }
            Spacer()
            Menu {
                Picker("Show", selection: $tab) {
                    ForEach(Self.tabs, id: \.0) { Text($0.1).tag($0.0) }
                }
                Picker("View", selection: $view) {
                    Label("List", systemImage: "list.bullet").tag("list")
                    Label("Cards", systemImage: "rectangle.stack").tag("cards")
                }
            } label: {
                Image(systemName: tab == "all" ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(TK.ink2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Filter Up Next")
            .padding(.vertical, -10)
        }
    }

    private var empty: String {
        switch tab {
        case "overdue": return "Nothing overdue."
        case "soon": return "Nothing due this week."
        case "none": return "Every open task has a date."
        default: return "Nothing assigned to you."
        }
    }
}

// MARK: - Progress

/// The assigned-work gauge, smaller and below the work itself.
private struct ProgressCard: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router

    var body: some View {
        let c = state.home?.counts
        let open = c.map { $0.overdue + $0.today + $0.upcoming + $0.later } ?? 0
        let total = c?.assigned ?? (open + (c?.doneToday ?? 0))
        let done = c?.assignedDone ?? (c?.doneToday ?? 0)
        Button { router.openMyTasks() } label: {
            HStack(spacing: 16) {
                Gauge(done: done, total: total, compact: true)
                    .frame(width: 120)
                    .dynamicTypeSize(...DynamicTypeSize.large)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Progress").font(TK.Font.headline).foregroundStyle(TK.ink)
                    Text("\(done) of \(total) assigned tasks done").font(TK.Font.subheadline).foregroundStyle(TK.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(max(0, total - done)) open").font(TK.Font.subheadline).foregroundStyle(TK.ink2)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Web.hero, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .redacted(reason: state.home == nil ? .placeholder : [])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress: \(done) of \(total) assigned tasks done")
        .accessibilityHint("Opens My Tasks")
    }
}

/// The web's radial gauge: a 220° arc from the lower left, the done share in ink, white dots at the
/// start and at the head, and the percentage in the middle.
private struct Gauge: View {
    let done: Int
    let total: Int
    /// Small (the Progress card): the percentage only; the card says "x of y done" beside it.
    var compact = false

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
                    if !compact {
                        Text("\(done) of \(total) done")
                            .font(.geist(size: 14, relativeTo: .subheadline))
                    }
                }
                .position(x: geo.size.width / 2, y: geo.size.height * (compact ? 0.62 : 0.4) + (compact ? 0 : 34 * k))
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
    @Environment(\.horizontalSizeClass) private var hSize
    @Bindable var state: AppState
    @Binding var tab: String
    @Environment(Router.self) private var router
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

    var body: some View {
        let tasks = list
        VStack(alignment: .leading, spacing: 0) {
            if state.home == nil {
                ForEach(0..<3, id: \.self) { _ in SkeletonRow() }
            } else if tasks.isEmpty {
                TKEmptyState(icon: "calendar", title: emptyTitle, message: emptyBody)
                    .frame(maxWidth: .infinity)
            } else {
                focus(tasks)
            }
        }
        .onChange(of: tab) { _, _ in index = 0 }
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
        if UIAccessibility.isReduceMotionEnabled {
            withAnimation(.linear(duration: 0.12)) { fade = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                land()
                withAnimation(.linear(duration: 0.12)) { fade = 1 }
                finishFlip(count: n)
            }
            return
        }
        withAnimation(.timingCurve(0.4, 0, 0.6, 1, duration: 0.38)) {
            if next { turn = 90; lift = -24; size = 0.92 } else { lift = 14; size = 0.96 }
            fade = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.38) {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                land()
                if next { turn = 0; lift = -12; size = 0.95; fade = 0.4 } else { turn = 90; lift = -26; size = 0.92; fade = 0 }
            }
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: next ? 0.3 : 0.32)) { turn = 0; lift = 0; size = 1; fade = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { finishFlip(count: n) }
        }
    }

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
        VStack(spacing: 6) {
            ZStack(alignment: .top) {
                if n > 2 {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DueLook(at(2), today: state.today).fill).opacity(0.7)
                        .frame(height: 200).padding(.horizontal, 28)
                }
                if n > 1 {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DueLook(at(1), today: state.today).fill)
                        .frame(height: 200).padding(.horizontal, 14).padding(.top, 12)
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        WebChip(text: look.chip, fill: Web.pastelWell, color: Web.onPastel)
                        Spacer()
                        WebChip(text: "\(i + 1) of \(tasks.count)", color: Web.onPastel).padding(.trailing, 4)
                        step("chevron-left", label: "Previous task", enabled: n > 1) { flip(false, count: n) }
                        step("chevron-right", label: "Next task", enabled: n > 1) { flip(true, count: n) }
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
                                TKIcon("check", size: 14)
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
                // The shadow comes from the card's shape alone, so flipping doesn't re-render its content off-screen.
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(look.fill)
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
            VStack(spacing: 6) {
                // The next two, round the deck.
                ForEach(Array((0..<min(2, n - 1)).map { k in ((i + 1 + k) % n, at(k + 1)) }), id: \.1.id) { j, t in
                    Button { withAnimation(.snappy) { index = j } } label: {
                        HStack(spacing: 10) {
                            Circle().fill(DueLook(t, today: state.today).ink).frame(width: 8, height: 8)
                            Text(t.title).font(.geist(size: 13, relativeTo: .footnote)).foregroundStyle(Theme.ink).lineLimit(2)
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

    var body: some View {
        let look = DueLook(task, today: today)
        let parts = task.dueDate.map { DueLook.short($0).split(separator: " ").map(String.init) }
        HStack(spacing: 0) {
            Button { router.openTask(task.key) } label: {
                HStack(spacing: 0) {
                    // A calendar tile in the task's due colour: day over month, or a quiet icon with no date.
                    VStack(spacing: 1) {
                        if let parts, parts.count > 1 {
                            Text(parts[1]).font(.custom(Geist.name(.medium), fixedSize: 21)).monospacedDigit().tracking(-0.6)
                            Text(parts[0]).font(.custom(Geist.name(.medium), fixedSize: 11)).textCase(.uppercase).tracking(0.4)
                        } else {
                            TKIcon("calendar", size: 18).opacity(0.55)
                        }
                    }
                    .foregroundStyle(Web.onPastel)
                    .frame(width: 50, height: 50)
                    .background(look.fill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .padding(.leading, 8)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(task.dueDate.map { "Due " + DueLook.short($0) } ?? "No due date")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(task.title).font(.geist(size: 13.5, weight: .medium, relativeTo: .subheadline)).foregroundStyle(Theme.ink).lineLimit(2)
                        WebChip(text: "\(task.board) · \(look.chip)", color: Theme.ink2).lineLimit(2)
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
                    TKIcon("check", size: 13)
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
        .frame(minHeight: 66)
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
