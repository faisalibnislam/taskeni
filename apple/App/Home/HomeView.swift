import SwiftUI
import TaskeniKit
import UserNotifications

/// Home: what's overdue, due today, and coming up for me, and how my boards are moving.
struct HomeView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    var showsAccountButton = true
    @State private var showAllLater = false
    @State private var notifStatus: UNAuthorizationStatus?
    @AppStorage("notifCardDismissed") private var notifCardDismissed = false
    @Environment(\.horizontalSizeClass) private var hSize

    private var h: HomeData? { state.home }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    header(proxy: proxy)
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                if let error = state.homeError, h == nil {
                    Section {
                        EmptyState(icon: "wifi.exclamationmark", title: "Couldn't load your work", message: error, actionTitle: "Try again") {
                            Task { await state.refreshHome() }
                        }
                        .listRowBackground(Color.clear)
                    }
                } else if let h {
                    content(h)
                } else {
                    Section { ForEach(0..<5, id: \.self) { _ in SkeletonRow() } }
                }
            }
            .groupedList()
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .refreshable { await state.refreshHome() }
        }
        .navigationTitle(greeting)
        .largeTitle()
        .toolbar {
            ToolbarItem(placement: .trailingBar) {
                Button { router.showAssistant = true } label: { KeniMark(size: Platform.toolbarTileSize) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ask Keni AI")
            }
            // The mark is its own tile, not inside the toolbar's glass pill (like the account photo).
            .sharedBackgroundVisibility(.hidden)
            if showsAccountButton {
                ToolbarItem(placement: .trailingBar) {
                    Button { router.showSettings = true } label: {
                        Avatar(name: h?.me.name ?? state.linkInfo?.userName ?? "You", color: h?.me.color ?? "teal", image: h?.me.avatar, size: 36)
                            .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Account and settings")
                }
                // The photo is its own round button, not inside the toolbar's glass pill.
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .sheet(isPresented: Binding(get: { router.showSettings }, set: { router.showSettings = $0 })) {
            NavigationStack { SettingsView(state: state, isSheet: true) }
        }
        .task { if state.home == nil { await state.refreshHome() } }
        .task { notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let first = (h?.me.name ?? state.linkInfo?.userName ?? "").split(separator: " ").first.map(String.init)
        let part = hour < 5 ? "Good evening" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        return first.map { "\(part), \($0)" } ?? part
    }

    // MARK: header

    @ViewBuilder
    private func header(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.geist(.subheadline))
                    .foregroundStyle(Theme.ink2)
                Spacer()
                if let ws = h?.workspace.name ?? state.linkInfo?.workspaceName {
                    HStack(spacing: 5) {
                        Image(systemName: "building.2").imageScale(.small)
                        Text(ws).lineLimit(1)
                    }
                    .font(.geist(.caption).weight(.medium))
                    .foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.line))
                }
            }
            HStack(spacing: 10) {
                StatCard(value: h?.counts.overdue, label: "Overdue", tone: .of("red"), icon: "exclamationmark.circle") {
                    withAnimation { proxy.scrollTo("overdue", anchor: .top) }
                }
                StatCard(value: h?.counts.today, label: "Today", tone: .of("gray"), icon: "sun.max") {
                    withAnimation { proxy.scrollTo("today", anchor: .top) }
                }
                StatCard(value: h?.counts.upcoming, label: "Next 7 days", tone: .of("blue"), icon: "calendar") {
                    withAnimation { proxy.scrollTo("upcoming", anchor: .top) }
                }
            }
            if let done = h?.counts.doneToday, done > 0 {
                Label(done == 1 ? "1 task done today" : "\(done) tasks done today", systemImage: "checkmark.seal.fill")
                    .font(.geist(.footnote).weight(.medium))
                    .foregroundStyle(Theme.success)
            }
            if notifStatus == .notDetermined && !notifCardDismissed && h != nil {
                NotificationsCard {
                    Task {
                        await PushRegistrar.shared.enable()
                        notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    }
                } dismiss: {
                    withAnimation { notifCardDismissed = true }
                }
            }
            if !state.isOnline {
                Label("Offline. Showing what was last loaded.", systemImage: "wifi.slash")
                    .font(.geist(.footnote))
                    .foregroundStyle(Theme.ink2)
            } else if let error = state.homeError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.geist(.footnote))
                    .foregroundStyle(Theme.danger)
            }
        }
    }

    // MARK: lists

    @ViewBuilder
    private func content(_ h: HomeData) -> some View {
        let nothing = h.overdue.isEmpty && h.dueToday.isEmpty && h.upcoming.isEmpty
        if !h.overdue.isEmpty {
            Section {
                rows(h.overdue)
            } header: { SectionLabel(title: "Overdue", count: h.counts.overdue, color: Theme.danger) }
                .id("overdue")
        }
        Section {
            if h.dueToday.isEmpty {
                Label(nothing ? "Nothing due. Add something with the + button." : "Nothing else due today.", systemImage: "sun.max")
                    .font(.geist(.subheadline))
                    .foregroundStyle(Theme.ink2)
            } else {
                rows(h.dueToday)
            }
        } header: { SectionLabel(title: "Today", count: h.counts.today, color: Theme.warning) }
            .id("today")
        if !h.upcoming.isEmpty {
            Section {
                rows(h.upcoming)
            } header: { SectionLabel(title: "Next 7 days", count: h.counts.upcoming, color: Theme.info) }
                .id("upcoming")
        }
        if !h.later.isEmpty {
            Section {
                rows(showAllLater ? h.later : Array(h.later.prefix(4)))
                if h.later.count > 4 {
                    Button(showAllLater ? "Show fewer" : "Show all \(h.later.count)") {
                        withAnimation { showAllLater.toggle() }
                    }
                    .font(.geist(.subheadline).weight(.medium))
                    .foregroundStyle(Theme.ink2)
                }
            } header: { SectionLabel(title: "Later and no date", count: h.counts.later, color: Theme.ink3) }
        }
        if !h.boards.isEmpty {
            // A grid that fits the screen (two across on iPhone, more on iPad): nothing scrolls
            // sideways or gets cut off at the section's edges.
            let shown = Array(h.boards.prefix(hSize == .regular ? 8 : 6))
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 12)], alignment: .leading, spacing: 12) {
                    ForEach(shown) { b in
                        Button { router.openBoard(b.id) } label: { BoardGlanceCard(board: b) }
                            .buttonStyle(PressableCardStyle())
                    }
                }
                .padding(.vertical, 2)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                HStack {
                    SectionLabel(title: "Your boards", count: h.boards.count, color: Theme.ink3)
                    Spacer()
                    if h.boards.count > shown.count || !router.usesSidebar {
                        Button("See all") { router.section = .boards }
                            .font(.geist(.subheadline).weight(.medium))
                            .foregroundStyle(Theme.ink2)
                            .textCase(nil)
                    }
                }
            }
        }
        // How the team is doing (the web app's Home analytics); Reports from here on iPhone.
        Section {
            TeamAnalyticsView(embedded: true)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            if !router.usesSidebar {
                NavigationLink { ReportsView() } label: { Label("Reports", systemImage: "chart.bar.xaxis") }
                    .cardRow()
            }
        }
    }

    private func rows(_ tasks: [TaskSummary]) -> some View {
        ForEach(tasks) { task in
            Button { router.openTask(task.key) } label: {
                TaskRow(task: task, today: state.today) { state.toggleDone(task) }
            }
            .buttonStyle(.plain)
            .cardRow()
            .taskActions(task, state: state)
        }
    }
}

struct SectionLabel: View {
    let title: String
    let count: Int?
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.geist(.footnote).weight(.semibold))
                .foregroundStyle(Theme.ink2)
                .textCase(.uppercase)
                .tracking(0.6)
            if let count { Text("\(count)").font(.geist(.footnote).monospacedDigit()).foregroundStyle(Theme.ink3) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct StatCard: View {
    let value: Int?
    let label: String
    let tone: Tone
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.geist(.footnote).weight(.semibold))
                    .foregroundStyle(tone.fg)
                // Until Home loads, a placeholder block instead of a dash.
                Text(value.map(String.init) ?? "00")
                    .font(.display(34))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .redacted(reason: value == nil ? .placeholder : [])
                Text(label)
                    .font(.geist(.caption).weight(.medium))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value ?? 0) \(label)")
        .accessibilityAddTraits(.isButton)
        .animation(.snappy, value: value)
    }
}

struct BoardGlanceCard: View {
    let board: HomeData.BoardGlance
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                BoardTile(id: board.id, icon: board.icon, colorHex: board.colorHex, size: 34)
                Spacer(minLength: 4)
                if board.overdue > 0 {
                    Text("\(board.overdue) late")
                        .font(.geist(.caption2).weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.danger.opacity(0.12)))
                } else if board.private {
                    Image(systemName: "lock.fill").font(.geist(.caption)).foregroundStyle(Theme.ink3).accessibilityLabel("Private")
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(board.name)
                    .font(.geist(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(board.open == 1 ? "1 open task" : "\(board.open) open tasks")
                    .font(.geist(.caption))
                    .foregroundStyle(Theme.ink3)
            }
            // How much of the board's recent work is done.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.muted)
                    Capsule().fill(Theme.success).frame(width: max(board.progress > 0 ? 6 : 0, geo.size.width * board.progress))
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(board.name), \(board.open) open\(board.overdue > 0 ? ", \(board.overdue) overdue" : ""), \(Int((board.progress * 100).rounded()))% done")
        .accessibilityHint("Opens the board")
    }
}

/// Cards that dip slightly when pressed.
struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(Theme.muted).frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.muted).frame(height: 12)
                RoundedRectangle(cornerRadius: 4).fill(Theme.muted).frame(width: 140, height: 10)
            }
        }
        .padding(.vertical, 6)
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }
}

/// Asks for notifications in context, before the system prompt.
struct NotificationsCard: View {
    let enable: () -> Void
    let dismiss: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "bell.badge.fill")
                .font(.geist(.title3))
                .foregroundStyle(Tone.of("peach").fg)
                .frame(width: 40, height: 40)
                .background(Tone.of("peach").bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                Text("Know when someone needs you").font(.geist(.subheadline).weight(.semibold)).foregroundStyle(Theme.ink)
                Text("Get a notification for mentions, new assignments, and reminders. Nothing else.")
                    .font(.geist(.footnote)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Turn on", action: enable)
                        .font(.geist(.footnote).weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Theme.action, in: Capsule())
                        .foregroundStyle(Theme.onAction)
                    Button("Not now", action: dismiss)
                        .font(.geist(.footnote).weight(.medium))
                        .foregroundStyle(Theme.ink2)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .card()
    }
}
