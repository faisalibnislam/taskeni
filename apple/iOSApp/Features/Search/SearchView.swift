import SwiftUI
import TaskeniKit

/// The Search tab: before typing, recent searches, recent tasks and boards; with two or more
/// characters, matching tasks (debounced) from the server.
struct SearchView: View {
    @State private var query = ""
    @State private var phase: SearchPhase = .idle
    @AppStorage("recentSearches") private var recentRaw = ""
    @FocusState private var focused: Bool
    @Environment(\.horizontalSizeClass) private var hSize

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            if trimmed.count < 2 {
                start
            } else {
                results
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .overlay { overlay }
        .navigationTitle("Search")
        // The other tabs' toolbar (Keni AI, New Task, your account). The field stays pinned under
        // the bar: with `.automatic` iOS 26 hides it until you pull down, which a Search tab can't
        // afford, and a pinned field shows the title inline.
        .rootToolbar(.search)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Tasks, keys and comments"))
        .searchFocused($focused)
        .onSubmit(of: .search) { remember(trimmed) }
        .task(id: trimmed) { await run(trimmed) }
        // Opening a result keeps the search in Recent Searches.
        .onChange(of: AppState.shared.router.searchPath.count) { old, new in if new > old { remember(trimmed) } }
        .task {
            #if DEBUG
            // Screenshots: `--search-query <text>` (with `--demo-data`) starts with a search typed.
            let args = ProcessInfo.processInfo.arguments
            if AppState.shared.isDemo, query.isEmpty, let i = args.firstIndex(of: "--search-query"), i + 1 < args.count { query = args[i + 1] }
            #endif
            // On iPad the field takes focus when the tab opens.
            if hSize == .regular { focused = true }
        }
    }

    // MARK: - Start

    private var recent: [String] { recentRaw.split(separator: "\n").map(String.init) }

    @ViewBuilder private var start: some View {
        let state = AppState.shared
        if !recent.isEmpty {
            Section {
                ForEach(recent, id: \.self) { q in
                    Button { query = q } label: {
                        Label { Text(q).foregroundStyle(Palette.ink) } icon: { Icon("history", size: 18).foregroundStyle(Palette.secondary) }
                    }
                    .accessibilityHint("Searches again")
                }
                .onDelete { idx in
                    var r = recent
                    r.remove(atOffsets: idx)
                    recentRaw = r.joined(separator: "\n")
                }
            } header: {
                HStack {
                    Text("Recent Searches")
                    Spacer()
                    Button("Clear") { recentRaw = "" }
                        .font(.subheadline)
                        .textCase(nil)
                        .accessibilityLabel("Clear Recent Searches")
                }
            }
            .cellBackground()
        }
        let tasks = RecentTasks.list
        if !tasks.isEmpty {
            Section("Recent Tasks") {
                ForEach(tasks, id: \.key) { t in
                    NavigationLink(value: Route.task(t.key)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.title).font(.taskName).foregroundStyle(Palette.ink)
                            Text(t.detail).font(.footnote).foregroundStyle(Palette.secondary)
                        }
                    }
                }
            }
            .cellBackground()
        }
        if let boards = state.home?.boards, !boards.isEmpty {
            Section("Boards") {
                ForEach(boards) { b in
                    Button { state.router.openBoard(b.id) } label: {
                        HStack(spacing: 12) {
                            BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 28)
                            Text(b.name).foregroundStyle(Palette.ink)
                            if b.private {
                                Icon("lock", size: 14, relativeTo: .footnote).foregroundStyle(Palette.secondary)
                                    .accessibilityLabel("Private")
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("search.board.\(b.id)")
                }
            }
            .cellBackground()
        }
    }

    // MARK: - Results

    @ViewBuilder private var results: some View {
        if case .done(let q, let tasks) = phase, q == trimmed, !tasks.isEmpty {
            Section {
                ForEach(tasks.uniquedByID()) { t in
                    TaskRow(task: t)
                }
                .cellBackground()
            } header: {
                Text(tasks.count == 1 ? String(localized: "1 Task") : String(localized: "\(tasks.count) Tasks"))
            }
        }
    }

    @ViewBuilder private var overlay: some View {
        if trimmed.count >= 2 {
            switch phase {
            case .searching, .idle:
                ProgressView().accessibilityLabel("Searching")
            case .failed(let message):
                EmptyState(String(localized: "Search didn't work"), icon: "triangle-alert", message: message) {
                    Button("Try Again") { Task { await run(trimmed, debounce: false) } }.buttonStyle(.bordered)
                }
            case .done(let q, let tasks) where tasks.isEmpty && q == trimmed:
                EmptyState(String(localized: "No results for “\(q)”"), icon: "search",
                           message: String(localized: "Check the spelling, or try a task key such as TSK-12."))
            default:
                EmptyView()
            }
        } else if recent.isEmpty, RecentTasks.list.isEmpty, AppState.shared.home?.boards.isEmpty ?? true {
            EmptyState(String(localized: "Search your work"), icon: "search", message: String(localized: "Find tasks by name, key or comment."))
        }
    }

    // MARK: - Work

    private func run(_ q: String, debounce: Bool = true) async {
        guard q.count >= 2 else { phase = .idle; return }
        if debounce {
            try? await Task.sleep(for: .milliseconds(280))
            if Task.isCancelled { return }
        }
        if case .done(let old, _) = phase, old == q { return }
        phase = .searching
        do {
            let tasks = try await SearchEngine.search(q)
            if Task.isCancelled { return }
            phase = .done(q, tasks)
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            phase = .failed(AppState.shared.message(for: error))
        }
    }

    /// Keeps a search (two or more characters) at the top of Recent Searches, eight at most.
    private func remember(_ q: String) {
        guard q.count >= 2 else { return }
        recentRaw = ([q] + recent.filter { $0.caseInsensitiveCompare(q) != .orderedSame }).prefix(8).joined(separator: "\n")
    }
}

enum SearchPhase: Equatable {
    case idle, searching
    case done(String, [TaskSummary])
    case failed(String)
}

/// Runs a search on the server (or, with `--demo-data`, over the sample tasks).
@MainActor
enum SearchEngine {
    static func search(_ q: String) async throws -> [TaskSummary] {
        #if DEBUG
        if AppState.shared.isDemo, let h = AppState.shared.home {
            let words = q.lowercased().split(separator: " ").map(String.init)
            return (h.overdue + h.dueToday + h.upcoming + h.later).filter { t in
                let hay = "\(t.title) \(t.key) \(t.board)".lowercased()
                return words.allSatisfy { hay.contains($0) }
            }
        }
        #endif
        return try await AppState.shared.search(q)
    }
}
