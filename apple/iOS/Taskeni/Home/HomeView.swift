import SwiftUI
import TaskeniKit
import UserNotifications

/// Home: what's overdue, due today, and coming up for me, and how my boards are moving.
struct HomeView: View {
    @Bindable var state: AppState
    var showsAccountButton = true
    @State private var showSettings = false
    @State private var showAllLater = false
    @State private var notifStatus: UNAuthorizationStatus?
    @AppStorage("notifCardDismissed") private var notifCardDismissed = false

    private var h: HomeData? { state.home }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    header(proxy: proxy)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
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
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .refreshable { await state.refreshHome() }
        }
        .navigationTitle(greeting)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if showsAccountButton {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Avatar(name: h?.me.name ?? state.linkInfo?.userName ?? "You", color: h?.me.color ?? "teal", image: h?.me.avatar, size: 32)
                    }
                    .accessibilityLabel("Account and settings")
                }
            }
        }
        .sheet(isPresented: $showSettings) {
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
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                Spacer()
                if let ws = h?.workspace.name ?? state.linkInfo?.workspaceName {
                    HStack(spacing: 5) {
                        Image(systemName: "building.2").imageScale(.small)
                        Text(ws).lineLimit(1)
                    }
                    .font(.caption.weight(.medium))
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
                StatCard(value: h?.counts.today, label: "Today", tone: .of("yellow"), icon: "sun.max") {
                    withAnimation { proxy.scrollTo("today", anchor: .top) }
                }
                StatCard(value: h?.counts.upcoming, label: "Next 7 days", tone: .of("blue"), icon: "calendar") {
                    withAnimation { proxy.scrollTo("upcoming", anchor: .top) }
                }
            }
            if let done = h?.counts.doneToday, done > 0 {
                Label(done == 1 ? "1 task done today" : "\(done) tasks done today", systemImage: "checkmark.seal.fill")
                    .font(.footnote.weight(.medium))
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
                    .font(.footnote)
                    .foregroundStyle(Theme.ink2)
            } else if let error = state.homeError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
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
                    .font(.subheadline)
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
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.ink2)
                }
            } header: { SectionLabel(title: "Later and no date", count: h.counts.later, color: Theme.ink3) }
        }
        if !h.boards.isEmpty {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(h.boards) { b in
                            Button { state.openBoard(b.id) } label: { BoardGlanceCard(board: b) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: { SectionLabel(title: "Your boards", count: nil, color: Theme.ink3) }
        }
    }

    private func rows(_ tasks: [TaskSummary]) -> some View {
        ForEach(tasks) { task in
            Button { state.openTask(task.key) } label: {
                TaskRow(task: task, today: state.today) { state.toggleDone(task) }
            }
            .buttonStyle(.plain)
            .listRowBackground(Theme.card)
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
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.ink2)
                .textCase(.uppercase)
                .tracking(0.6)
            if let count { Text("\(count)").font(.footnote.monospacedDigit()).foregroundStyle(Theme.ink3) }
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
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(tone.fg)
                Text(value.map(String.init) ?? "–")
                    .font(.display(34))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        let tone = Tone.hashed(board.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.footnote)
                    .foregroundStyle(tone.fg)
                    .frame(width: 30, height: 30)
                    .background(tone.bg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Spacer()
                ProgressRing(value: board.progress, size: 32, line: 3.5)
            }
            HStack(spacing: 4) {
                Text(board.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                if board.private { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Theme.ink3) }
            }
            Text(board.overdue > 0 ? "\(board.open) open · \(board.overdue) overdue" : "\(board.open) open")
                .font(.caption)
                .foregroundStyle(board.overdue > 0 ? Theme.danger : Theme.ink3)
        }
        .padding(14)
        .frame(width: 170, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the board")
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
                .font(.title3)
                .foregroundStyle(Tone.of("peach").fg)
                .frame(width: 40, height: 40)
                .background(Tone.of("peach").bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                Text("Know when someone needs you").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text("Get a notification for mentions, new assignments, and reminders. Nothing else.")
                    .font(.footnote).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Turn on", action: enable)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Theme.action, in: Capsule())
                        .foregroundStyle(Theme.onAction)
                    Button("Not now", action: dismiss)
                        .font(.footnote.weight(.medium))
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
