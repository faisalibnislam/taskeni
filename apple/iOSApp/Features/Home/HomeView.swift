import SwiftUI
import TaskeniKit

/// Home: the web's Home cards rebuilt natively. A lazy column of cards on the page colour, two
/// across where the width allows (iPad), one column at accessibility text sizes. On iPhone the
/// workspace pages (Team, Reports, Activity, Analytics) close the page.
struct HomeView: View {
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var notificationsUndecided = false
    @State private var openSet: HomeTaskSet?
    @AppStorage("notifCardDismissed") private var notificationsDismissed = false

    var body: some View {
        let state = AppState.shared
        // The width is read, never written to state (writing geometry into state inside the
        // TabView breaks the search tab).
        GeometryReader { geo in
            let wide = !typeSize.isAccessibilitySize && geo.size.width >= 720
            ScrollView {
                content(state: state, wide: wide)
                    .padding(.horizontal, hSize == .regular ? 24 : Metrics.pageMargin)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 1120)
                    .frame(maxWidth: .infinity)
            }
            .refreshable { await state.refreshAll() }
        }
        .background(Palette.background)
        .navigationTitle("Home")
        .navigationBarTitleDisplayMode(.large)
        .rootToolbar()
        .sheet(item: $openSet) { HomeTaskSetSheet(set: $0) }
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
    private func content(state: AppState, wide: Bool) -> some View {
        let home = state.home
        LazyVStack(alignment: .leading, spacing: 16) {
            if let error = state.homeError, home == nil {
                EmptyState(String(localized: "Couldn't load your work"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await state.refreshHome() } }
                        .buttonStyle(.borderedProminent)
                .foregroundStyle(Palette.onAccent)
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
                HomePair(wide: wide) {
                    HomeGlanceCard(counts: home?.counts) { openSet = $0 }
                } right: {
                    HomeTasksCard(home: home)
                }
                HomeInboxCard(digest: state.homeInbox)
                if home != nil { mine(wide: wide) }
                if hSize != .regular {
                    HomeWorkspaceCard()
                }
            }
        }
        .motion(Motion.standard, value: notificationsDismissed)
    }

    @ViewBuilder
    private func mine(wide: Bool) -> some View {
        if let d = HomeMine.data {
            HomePair(wide: wide) {
                HomeWeekCard(d: d) { openSet = $0 }
            } right: {
                HomeWaitingCard(d: d)
            }
            HomePair(wide: wide) {
                HomeDoneCard(d: d) { openSet = $0 }
            } right: {
                HomeRecordCard(record: HomeMine.record)
            }
            HomePair(wide: wide) {
                HomeTimeCard(t: d.time)
            } right: {
                HomeBoardsCard(boards: d.boards)
            }
            HomeFollowingCard(items: d.following)
        } else {
            HomePair(wide: wide) {
                HomeLoadingCard()
            } right: {
                HomeLoadingCard()
            }
        }
    }
}

/// Two cards side by side (equal heights) when wide, else one above the other.
private struct HomePair<Left: View, Right: View>: View {
    let wide: Bool
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right

    var body: some View {
        if wide {
            HStack(alignment: .top, spacing: 16) {
                left.modifier(HomeFillHeight())
                right.modifier(HomeFillHeight())
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            left
            right
        }
    }
}

/// A card's shape while its data loads.
private struct HomeLoadingCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Loading this card").font(.headline)
            Text("A line of details about your work").font(.subheadline)
            Text("Another line of details").font(.subheadline)
        }
        .redacted(reason: .placeholder)
        .frame(minHeight: 140, alignment: .top)
        .card()
        .accessibilityLabel("Loading")
    }
}

/// A card stretched to its row's height: the same surface continues under it.
private struct HomeFillHeight: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}
