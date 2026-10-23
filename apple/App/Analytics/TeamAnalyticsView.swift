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
        }
        .sheet(item: $person) { p in
            PersonScorecardView(person: p, analytics: store.snapshot(scope: scope, today: AppState.shared.today)) { key in
                router.openTask(key)
            }
        }
        .sheet(isPresented: $pickingScope) {
            AnalyticsScopePicker(boards: store.visibleBoards, selection: Binding(
                get: { scope },
                set: { scopeRaw = $0.sorted().joined(separator: ",") }
            ))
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
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Working out the numbers…").font(.subheadline).foregroundStyle(Theme.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 30)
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

    private var scopeBar: some View {
        HStack(spacing: 8) {
            if embedded {
                Text("Team analytics").font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Text("Team analytics for").font(.subheadline).foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 4)
            Button { pickingScope = true } label: {
                HStack(spacing: 4) {
                    Text(scopeLabel).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Boards: \(scopeLabel)")
            .accessibilityHint("Choose which boards the analytics cover")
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

/// Which boards the analytics cover: a searchable checklist (none ticked = all boards).
struct AnalyticsScopePicker: View {
    let boards: [AData.Board]
    @Binding var selection: Set<String>
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var shown: [AData.Board] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? boards : boards.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { selection = [] } label: {
                        HStack {
                            Text("All boards").foregroundStyle(Theme.ink)
                            Spacer()
                            if selection.isEmpty { Image(systemName: "checkmark").foregroundStyle(Theme.ink) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection.isEmpty ? .isSelected : [])
                    if !query.isEmpty && !shown.isEmpty {
                        Button("Add \(shown.count) shown") { selection.formUnion(shown.map(\.id)) }
                    }
                }
                .cardRow()
                Section {
                    ForEach(shown) { b in
                        Button {
                            if selection.contains(b.id) { selection.remove(b.id) } else { selection.insert(b.id) }
                        } label: {
                            HStack(spacing: 10) {
                                BoardTile(id: b.id, icon: b.icon, colorHex: b.color, size: 26)
                                Text(b.name).foregroundStyle(Theme.ink)
                                Spacer()
                                if selection.contains(b.id) { Image(systemName: "checkmark").foregroundStyle(Theme.ink) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection.contains(b.id) ? .isSelected : [])
                    }
                } footer: {
                    Text(selection.isEmpty ? "Showing all \(boards.count) boards." : "\(selection.count) of \(boards.count) boards.")
                }
                .cardRow()
            }
            .groupedList()
            .searchable(text: $query, prompt: "Find a board")
            .navigationTitle("Boards")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") { selection = [] }.disabled(selection.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 460)
        #endif
    }
}
