import SwiftUI
import TaskeniKit

/// Team analytics, as on the web's Home: every board at a glance, team overview, team insights,
/// the productivity deep dive, team signals and who has what, for all boards or a chosen few.
///
/// `TeamAnalyticsView()` is a full screen (scrolls, pulls to refresh). `TeamAnalyticsView(embedded: true)`
/// is the same cards stacked, for the bottom of Home's list (put it in a row with clear background
/// and zero insets).
struct TeamAnalyticsView: View {
    var embedded = false
    @Environment(Router.self) private var router
    @State private var store = AnalyticsStore()
    @AppStorage("analyticsScope") private var scopeRaw = ""
    @State private var taskSet: AnalyticsTaskSet?
    @State private var person: AccountStore.Profile?
    @State private var pickingScope = false

    private var scope: Set<String> {
        let ids = Set(scopeRaw.split(separator: ",").map(String.init))
        let live = Set(store.visibleBoards.map(\.id))
        return store.loaded ? ids.intersection(live) : ids
    }

    var body: some View {
        Group {
            if embedded {
                content.padding(.vertical, 8)
            } else {
                ScrollView {
                    content.padding(16).frame(maxWidth: 1100)
                        .frame(maxWidth: .infinity)
                }
                .background(Theme.background)
                .refreshable { await store.load() }
                .navigationTitle("Team analytics")
                .inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .trailingBar) {
                        Button { Task { await store.load() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                            .disabled(store.loading)
                    }
                }
            }
        }
        // Loads once the workspace is known (right after launch it may not be yet).
        .task(id: AccountStore.shared.wsId) { if !store.loaded { await store.load() } }
        .sheet(item: $taskSet) { set in
            AnalyticsTaskList(set: set, boards: Dictionary(store.boards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), today: AppState.shared.today) { key in
                router.openTask(key)
            }
            .presentationCornerRadius(TK.R.dialog)
        }
        .sheet(item: $person) { p in
            PersonScorecardView(person: p, analytics: store.snapshot(scope: scope, today: AppState.shared.today)) { key in
                router.openTask(key)
            }
            .presentationCornerRadius(TK.R.dialog)
        }
        .tkSheet(isPresented: $pickingScope, title: "Boards") {
            TeamBoardPicker(selection: Binding(get: { scope }, set: { scopeRaw = $0.sorted().joined(separator: ",") }))
        }
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            scopeBar
            if let error = store.error, !store.loaded {
                EmptyState(icon: "wifi.exclamationmark", title: "Couldn't load team analytics", message: error, actionTitle: "Try again") {
                    Task { await store.load() }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else if !store.loaded {
                HStack(spacing: 12) {
                    TKSpinner().foregroundStyle(TK.ink3)
                    Text("Working out the numbers…").font(TK.Font.body).foregroundStyle(Theme.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 32)
            } else {
                let a = store.snapshot(scope: scope, today: AppState.shared.today)
                let show: (String, [AData.Task]) -> Void = { title, tasks in taskSet = AnalyticsTaskSet(title: title, tasks: tasks) }
                BoardsGlanceCard(a: a, show: show) { router.openBoard($0) }
                TeamOverviewCard(a: a, show: show)
                TeamInsightsCard(a: a, show: show)
                ProductivityCard(a: a, show: show)
                TeamSignalsCard(a: a, show: show)
                PeopleLoadCard(a: a, show: show) { p in if Self.canSeeScorecard(p.id) { person = p } }
            }
        }
    }

    /// "TEAM ANALYTICS for [All boards]", as on the web's Home.
    private var scopeBar: some View {
        HStack(spacing: 8) {
            WebSectionTitle(text: "Team analytics", color: Theme.ink2)
            Text("for").font(TK.Font.secondary).foregroundStyle(Theme.ink3)
            Button { pickingScope = true } label: {
                HStack(spacing: 8) {
                    TKIcon("layout-grid", size: 14)
                    Text(scopeLabel).lineLimit(1)
                    TKIcon("chevron-down", size: 13).foregroundStyle(TK.ink3)
                }
                .font(TK.Font.secondaryMedium)
            }
            .buttonStyle(WebButtonStyle(kind: .outline, height: 30))
            .accessibilityLabel("Boards: \(scopeLabel)")
            .accessibilityHint("Choose which boards the analytics cover")
            Spacer(minLength: 0)
        }
    }

    private var scopeLabel: String {
        let s = scope
        if s.isEmpty { return "All boards" }
        if s.count == 1, let b = store.visibleBoards.first(where: { s.contains($0.id) }) { return b.name }
        return "\(s.count) boards"
    }

    /// Scorecards are for yourself, or for everyone if you're an owner or admin (as on the web).
    static func canSeeScorecard(_ id: String) -> Bool {
        AccountStore.shared.me?.id == id || AccountStore.shared.canManage
    }
}

