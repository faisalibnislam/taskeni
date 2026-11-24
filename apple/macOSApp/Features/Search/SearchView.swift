import SwiftUI
import TaskeniKit

/// Search: results for the window's toolbar field (`router.searchText`), grouped Tasks, Boards,
/// People, In Descriptions and Comments (with the matching snippet) and Keni AI Search (by meaning,
/// while Keni AI is on). Before typing: recent searches, recent tasks and the boards.
///
/// Selecting a task shows it in the window's panel; double-click or Return opens its page. Boards
/// and people open when selected.
struct SearchView: View {
    @State private var engine = SearchEngine()
    @State private var selection: Set<String> = []
    @State private var picked = TaskListSelection()
    @AppStorage(RecentSearches.key) private var recentRaw = ""
    @Environment(Router.self) private var router

    private var query: String { router.searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List(selection: $selection) {
            if query.count < SearchEngine.minChars {
                start
            } else {
                results
            }
        }
        .listStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: String.self) { tags in
            let found = tasks(tags)
            if found.count == 1, tags.count == 1 {
                TaskMenuItems(task: found[0])
            } else if found.count > 1 {
                TaskBulkMenu(tasks: found)
            }
        } primaryAction: { tags in
            if tags.count == 1, let tag = tags.first { open(tag, page: true) } else if let t = tasks(tags).first { open("t:" + t.ref, page: true) }
        }
        .onCopyCommand(perform: tasks(selection).isEmpty ? nil : {
            TaskCopy.providers(tasks(selection).map(TaskDragItem.init))
        })
        .onChange(of: selection) { old, new in
            picked.refs = tasks(new).map(\.ref)
            // One row: open it (tasks in the panel). Several: show the task just added.
            if new.count == 1, let tag = new.first {
                open(tag, page: false)
            } else if let tag = new.subtracting(old).first, let t = tasks([tag]).first {
                router.openTask(t.ref)
            }
        }
        .onAppear { picked.source = { [engine] in engine.results.allTasks } }
        .focusedSceneValue(\.taskListSelection, picked)
        .overlay { overlay }
        .navigationTitle("Search")
        .navigationSubtitle(subtitle)
        .task(id: query) { await engine.run(query) }
        .task {
            #if DEBUG
            // Screenshots and tests: `--search-query <text>` (with `--demo-data`) starts typed.
            let args = ProcessInfo.processInfo.arguments
            if AppState.shared.isDemo, router.searchText.isEmpty, let i = args.firstIndex(of: "--search-query"), i + 1 < args.count {
                router.searchText = args[i + 1]
            }
            #endif
        }
    }

    private var subtitle: String {
        guard query.count >= SearchEngine.minChars else { return "" }
        let n = engine.results.count
        return n == 1 ? String(localized: "1 result for “\(query)”") : String(localized: "\(n) results for “\(query)”")
    }

    // MARK: - Before typing

    private var recent: [String] { RecentSearches.list(recentRaw) }

    @ViewBuilder private var start: some View {
        let state = AppState.shared
        if !recent.isEmpty {
            Section {
                ForEach(recent, id: \.self) { q in
                    Label { Text(q).foregroundStyle(Palette.ink) } icon: { Icon("history", size: 14).foregroundStyle(Palette.secondary) }
                        .tag("r:" + q)
                        .contextMenu {
                            Button("Remove from Recent Searches") {
                                recentRaw = recent.filter { $0 != q }.joined(separator: "\n")
                            }
                        }
                        .accessibilityHint("Searches again")
                }
            } header: {
                HStack {
                    Text("Recent Searches")
                    Spacer()
                    Button("Clear") { recentRaw = "" }
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                        .accessibilityLabel("Clear Recent Searches")
                }
            }
        }
        let tasks = RecentTasks.list
        if !tasks.isEmpty {
            Section("Recent Tasks") {
                ForEach(tasks, id: \.key) { t in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.taskName).foregroundStyle(Palette.ink)
                        Text(t.detail).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    .padding(.vertical, 2)
                    .tag("t:" + t.key)
                }
            }
        }
        let boards = BoardSection.glances(state)
        if !boards.isEmpty {
            Section("Boards") {
                ForEach(boards) { b in boardRow(b) }
            }
        }
    }

    // MARK: - Results

    @ViewBuilder private var results: some View {
        let r = engine.results
        if !r.tasks.isEmpty {
            Section {
                ForEach(r.tasks) { t in
                    TaskRow(task: t).tag("t:" + t.ref)
                        .draggable(TaskDragItem(t))
                }
            } header: {
                SearchSectionHeader(title: String(localized: "Tasks"), count: r.tasks.count)
            }
        }
        if !r.boards.isEmpty {
            Section {
                ForEach(r.boards) { b in boardRow(b) }
            } header: {
                SearchSectionHeader(title: String(localized: "Boards"), count: r.boards.count)
            }
        }
        if !r.people.isEmpty {
            Section {
                ForEach(r.people) { p in
                    HStack(spacing: 10) {
                        Avatar(name: p.name, color: p.color, image: p.avatar, size: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(p.name).foregroundStyle(Palette.ink)
                            if let detail = p.title ?? p.email {
                                Text(detail).font(.subheadline).foregroundStyle(Palette.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .tag("p:" + p.id)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                SearchSectionHeader(title: String(localized: "People"), count: r.people.count)
            }
        }
        if !r.deep.isEmpty {
            Section {
                ForEach(r.deep) { h in SearchHitRow(hit: h).tag(tag(h)).draggable(TaskDragItem(h.task)) }
            } header: {
                SearchSectionHeader(title: String(localized: "In Descriptions and Comments"), count: r.deep.count)
            }
        }
        if !r.smart.isEmpty || engine.smartLoading {
            Section {
                if engine.smartLoading {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Searching by meaning…").font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    ForEach(r.smart) { h in SearchHitRow(hit: h).tag(tag(h)).draggable(TaskDragItem(h.task)) }
                }
            } header: {
                SearchSectionHeader(title: String(localized: "Keni AI Search"), count: engine.smartLoading ? nil : r.smart.count, keni: true)
            }
        }
    }

    private func boardRow(_ b: HomeData.BoardGlance) -> some View {
        HStack(spacing: 10) {
            BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 22)
            Text(b.name).foregroundStyle(Palette.ink)
            if b.private {
                Icon("lock", size: 12, relativeTo: .subheadline).foregroundStyle(Palette.secondary)
                    .accessibilityLabel("Private")
            }
            Spacer()
        }
        .padding(.vertical, 1)
        .tag("b:" + b.id)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("search.board.\(b.id)")
    }

    private func tag(_ h: SearchHit) -> String {
        "h:\(h.task.ref)|\(h.commentId ?? "")|\(h.match.rawValue)"
    }

    @ViewBuilder private var overlay: some View {
        if query.count >= SearchEngine.minChars {
            switch engine.phase {
            case .searching where engine.results.isEmpty:
                ProgressView().accessibilityLabel("Searching")
            case .failed(let message):
                EmptyState(String(localized: "Search Didn't Work"), icon: "triangle-alert",
                           message: String(localized: "\(message)\nCheck your connection, then click Try Again.")) {
                    Button("Try Again") { Task { await engine.run(query, debounce: .zero) } }
                }
            case .done where engine.results.isEmpty && !engine.smartLoading:
                EmptyState(String(localized: "No Results for “\(query)”"), icon: "search",
                           message: String(localized: "Check the spelling, or try a task key such as TSK-12."))
            default:
                EmptyView()
            }
        } else if recent.isEmpty, RecentTasks.list.isEmpty, BoardSection.glances(AppState.shared).isEmpty {
            EmptyState(String(localized: "Search Your Work"), icon: "search", message: String(localized: "Find tasks by name, key, description or comment."))
        }
    }

    // MARK: - Opening

    private func open(_ tag: String, page: Bool) {
        let (kind, value) = (tag.prefix(2), String(tag.dropFirst(2)))
        switch kind {
        case "r:":
            router.searchText = value
            selection = []
        case "t:":
            remember()
            page ? router.openTaskPage(value) : router.openTask(value)
        case "h:":
            let parts = value.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            let focus = parts.count > 1 && !parts[1].isEmpty ? "c-\(parts[1])" : nil
            remember()
            page ? router.openTaskPage(parts[0], focus: focus) : router.openTask(parts[0], focus: focus)
        case "b:":
            remember()
            RecentBoards.add(value)
            router.openBoard(value)
        case "p:":
            remember()
            router.openPerson(value)
        default:
            break
        }
    }

    private func remember() {
        recentRaw = RecentSearches.adding(query, to: recentRaw)
    }

    /// The found tasks among the selected rows (task results and hits in descriptions, comments
    /// or by meaning), in list order, each once.
    private func tasks(_ tags: Set<String>) -> [TaskSummary] {
        let refs = Set(tags.compactMap { tag -> String? in
            switch tag.prefix(2) {
            case "t:": return String(tag.dropFirst(2))
            case "h:": return tag.dropFirst(2).split(separator: "|", omittingEmptySubsequences: false).first.map(String.init)
            default: return nil
            }
        })
        guard !refs.isEmpty else { return [] }
        return engine.results.allTasks.filter { refs.contains($0.ref) }
    }
}

extension SearchResults {
    /// Every task found, in list order, each once.
    var allTasks: [TaskSummary] {
        var seen = Set<String>()
        return (tasks + deep.map(\.task) + smart.map(\.task)).filter { seen.insert($0.ref).inserted }
    }
}

/// A result group's title and count ("Tasks 4").
private struct SearchSectionHeader: View {
    let title: String
    var count: Int?
    var keni = false

    var body: some View {
        HStack(spacing: 6) {
            if keni { KeniMark(size: 13) }
            Text(title)
            if let count { Text("\(count)").monospacedDigit().foregroundStyle(Palette.tertiary) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A task found by its description, a comment or its meaning: the title, where it is, and the
/// matching snippet.
struct SearchHitRow: View {
    let hit: SearchHit

    var body: some View {
        let t = hit.task
        HStack(alignment: .top, spacing: 10) {
            Icon(icon, size: 14).foregroundStyle(Palette.tertiary).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.taskName).foregroundStyle(Palette.ink).lineLimit(1)
                Text(detail).font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(1)
                if !hit.snippet.isEmpty {
                    Text(hit.snippet).font(.callout).foregroundStyle(Palette.secondary).lineLimit(2)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("search.hit.\(t.key)")
    }

    private var icon: String {
        switch hit.match {
        case .comment: "message-square"
        case .description: "file-text"
        case .smart: hit.commentId == nil ? "sparkles" : "message-square"
        case .title: "circle"
        }
    }

    private var detail: String {
        let t = hit.task
        let key = t.parent.map { String(localized: "in \($0.title)") } ?? t.key
        let kind: String? = switch hit.match {
        case .comment: String(localized: "comment")
        case .description: String(localized: "description")
        case .smart: hit.commentId == nil ? nil : String(localized: "comment")
        case .title: nil
        }
        return [key, t.board, kind].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
