import SwiftUI
import TaskeniKit

/// Home: the web's Home cards in an adaptive grid. On a wide window At a glance, Your tasks and
/// Inbox share the first row and the cards about your own work follow three across; two across on
/// a medium window, one when narrow or at the largest text sizes. Rows of cards share a height.
struct HomeView: View {
    @State private var notificationsUndecided = false
    @State private var openSet: HomeTaskSet?
    @AppStorage("notifCardDismissed") private var notificationsDismissed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The cards below the first row, in the web's order.
    enum Mine: CaseIterable, Identifiable {
        case week, waiting, done, record, time, boards, following
        var id: Self { self }
    }

    /// How many cards a row holds for the window's width. Kept as state and changed only when the
    /// count changes, so a live resize doesn't rebuild the page on every frame.
    @State private var columns = 1

    var body: some View {
        let state = AppState.shared
        ScrollView {
            content(state: state, columns: columns)
                .padding(Metrics.pageMargin)
                .frame(maxWidth: 1560)
                .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: Int.self) { [accessible = typeSize.isAccessibilitySize] proxy in
            HomeFormat.columns(width: proxy.size.width - 2 * Metrics.pageMargin, accessibility: accessible)
        } action: { columns = $0 }
        .background(Palette.background)
        .navigationTitle("Home")
        .navigationSubtitle(DayClock.shared.day.formatted(.dateTime.weekday(.wide).month(.wide).day()))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    Task { await state.refreshAll() }
                } label: {
                    Label("Refresh", lucide: "refresh-cw")
                }
                .help("Refresh (⌘R)")
                .disabled(state.isLoadingHome)
                .accessibilityIdentifier("home.refresh")
            }
        }
        .sheet(item: $openSet) { HomeTaskSetSheet(set: $0) }
        .debugModal(delay: 1.5) { if $0 == "home.taskSet" { openSet = HomeTaskSet(title: String(localized: "Overdue"), source: .overdue) } }
        .task {
            if state.home == nil { await state.refreshHome() }
            notificationsUndecided = await HomeNotifications.undecided()
        }
        .task(id: state.home?.today) {
            let store = MyHomeStore.shared
            await store.load()
            if store.record == nil { await store.loadRecord() }
        }
    }

    @ViewBuilder
    private func content(state: AppState, columns: Int) -> some View {
        let home = state.home
        LazyVStack(alignment: .leading, spacing: 16) {
            if let error = state.homeError, home == nil {
                EmptyState(String(localized: "Couldn't Load Your Work"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await state.refreshHome() } }
                        .buttonStyle(.prominent)
                }
                .frame(minHeight: 360)
                .accessibilityIdentifier("home.error")
            } else {
                if notificationsUndecided, !notificationsDismissed, home != nil {
                    HomeNotificationsCard {
                        Task { notificationsUndecided = await HomeNotifications.undecided() }
                    }
                    .transition(.opacity)
                }
                if !state.isOnline || !state.pending.isEmpty {
                    HomePendingCard(pending: state.pending, online: state.isOnline)
                }
                top(state: state, columns: columns)
                if home != nil { mine(columns: columns) }
            }
        }
        .motion(Motion.standard, value: notificationsDismissed)
    }

    /// At a glance, Your tasks and Inbox.
    @ViewBuilder
    private func top(state: AppState, columns: Int) -> some View {
        let glance = HomeGlanceCard(counts: state.home?.counts) { openSet = $0 }
        let tasks = HomeTasksCard(home: state.home)
        let inbox = HomeInboxCard(digest: state.homeInbox)
        switch columns {
        case 3:
            HStack(alignment: .top, spacing: 16) {
                glance.frame(width: 300)
                tasks
                inbox
            }
            .fixedSize(horizontal: false, vertical: true)
        case 2:
            HStack(alignment: .top, spacing: 16) {
                glance.frame(width: 290)
                tasks
            }
            .fixedSize(horizontal: false, vertical: true)
            inbox
        default:
            glance
            tasks
            inbox
        }
    }

    @ViewBuilder
    private func mine(columns: Int) -> some View {
        if let d = HomeMine.data {
            let rows = Array(Mine.allCases).homeChunks(columns)
            // Each row is known by its first card, so the cards keep their identity (and state)
            // when the column count changes.
            ForEach(rows, id: \.first) { row in
                HStack(alignment: .top, spacing: 16) {
                    ForEach(row) { card($0, d: d) }
                    // A short last row keeps the column widths.
                    ForEach(0..<(columns - row.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack(alignment: .top, spacing: 16) {
                ForEach(0..<columns, id: \.self) { _ in HomeLoadingCard() }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func card(_ kind: Mine, d: MyHomeData) -> some View {
        switch kind {
        case .week: HomeWeekCard(d: d) { openSet = $0 }
        case .waiting: HomeWaitingCard(d: d)
        case .done: HomeDoneCard(d: d) { openSet = $0 }
        case .record: HomeRecordCard(record: HomeMine.record)
        case .time: HomeTimeCard(t: d.time)
        case .boards: HomeBoardsCard(boards: d.boards)
        case .following: HomeFollowingCard(items: d.following)
        }
    }
}

extension Array {
    /// The array in runs of `size` (the last one shorter).
    func homeChunks(_ size: Int) -> [[Element]] {
        let n = Swift.max(1, size)
        return stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) }
    }
}
