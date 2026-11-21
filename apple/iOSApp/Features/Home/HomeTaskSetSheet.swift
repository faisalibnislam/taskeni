import SwiftUI
import TaskeniKit

/// A list of tasks opened from a Home card (a glance well, a day of the week, Done lately).
struct HomeTaskSet: Identifiable {
    enum Source {
        /// Read live from Home, so edits show at once.
        case overdue, soon
        /// A fixed list (from GET /home/mine); done toggles are kept locally.
        case fixed([TaskSummary])
    }
    let id = UUID()
    let title: String
    let source: Source
}

/// The sheet for a `HomeTaskSet`: a summary, a board grouping when there's more than one board, a
/// search field for long lists, and task rows that open the task (closing the sheet).
struct HomeTaskSetSheet: View {
    let set: HomeTaskSet
    @State private var query = ""
    @State private var byBoard = false
    @State private var doneOverride: [String: Bool] = [:]
    @Environment(\.dismiss) private var dismiss

    private var tasks: [TaskSummary] {
        let state = AppState.shared
        let base: [TaskSummary]
        switch set.source {
        case .overdue: base = state.home?.overdue ?? []
        case .soon: base = (state.home?.dueToday ?? []) + (state.home?.upcoming ?? [])
        case .fixed(let list): base = list.map { t in var t = t; if let d = doneOverride[t.id] { t.done = d }; return t }
        }
        return base.sorted(by: Self.order)
    }

    /// Undone first, then by due date (none last), then priority.
    static func order(_ a: TaskSummary, _ b: TaskSummary) -> Bool {
        if a.done != b.done { return !a.done }
        switch (a.dueDate, b.dueDate) {
        case let (x?, y?) where x != y: return x < y
        case (nil, _?): return false
        case (_?, nil): return true
        default: return rank(a.priority) < rank(b.priority)
        }
    }

    static func rank(_ p: String) -> Int { ["urgent": 0, "high": 1, "medium": 2, "low": 3][p] ?? 9 }

    private func matches(_ t: TaskSummary, _ words: [String]) -> Bool {
        let hay = "\(t.title) \(t.key) \(t.board) \(t.list)".lowercased()
        return words.allSatisfy { hay.contains($0) }
    }

    var body: some View {
        let all = tasks
        let words = InboxModel.words(query)
        let shown = words.isEmpty ? all : all.filter { matches($0, words) }
        let boards = Set(all.map(\.boardId)).count
        let today = AppState.shared.today
        let overdue = all.count { !$0.done && ($0.dueDate.flatMap { DueText.days(from: today, to: $0) } ?? 0) < 0 }
        let done = all.count(where: \.done)
        NavigationStack {
            List {
                if shown.isEmpty {
                    Section {
                        Text(query.isEmpty ? String(localized: "No tasks here.") : String(localized: "No task matches “\(query)”."))
                            .foregroundStyle(Palette.secondary)
                    }
                    .cellBackground()
                } else if byBoard && boards > 1 {
                    ForEach(Dictionary(grouping: shown, by: \.board).sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }, id: \.key) { board, list in
                        Section(board) { ForEach(list) { row($0) } }
                            .cellBackground()
                    }
                } else {
                    Section { ForEach(shown) { row($0) } }
                        .cellBackground()
                }
            }
            .groupedPage()
            .modifier(HomeSearchable(enabled: all.count > 6, query: $query))
            .navigationTitle(set.title)
            .navigationSubtitle(summary(count: all.count, boards: boards, overdue: overdue, done: done))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                if boards > 1 {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Picker("Group", selection: $byBoard) {
                                Text("All Tasks").tag(false)
                                Text("By Board").tag(true)
                            }
                        } label: {
                            Label("Group", lucide: "list-filter")
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationSizing(.page)
    }

    private func summary(count: Int, boards: Int, overdue: Int, done: Int) -> String {
        var parts = [count == 1 ? String(localized: "1 task") : String(localized: "\(count) tasks"),
                     boards == 1 ? String(localized: "1 board") : String(localized: "\(boards) boards")]
        if overdue > 0 { parts.append(String(localized: "\(overdue) overdue")) }
        if done > 0 { parts.append(String(localized: "\(done) done")) }
        return parts.joined(separator: " · ")
    }

    private func row(_ t: TaskSummary) -> some View {
        Button {
            dismiss()
            AppState.shared.router.openTask(t.key.isEmpty ? t.id : t.key)
        } label: {
            HomeTaskRowLabel(task: t) {
                AppState.shared.toggleDone(t)
                if case .fixed = set.source { Motion.perform(Motion.snappy) { doneOverride[t.id] = !t.done } }
            }
        }
        .buttonStyle(.plain)
        .taskActions(t)
        .accessibilityIdentifier("task.row.\(t.key)")
    }
}

/// A task row's content from a `TaskSummary`, with its completion button.
struct HomeTaskRowLabel: View {
    let task: TaskSummary
    let toggle: () -> Void

    var body: some View {
        TaskRowContent(
            title: task.title,
            done: task.done,
            due: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: AppState.shared.today),
            priority: task.priority,
            board: task.board,
            key: task.key,
            assignees: task.assignees,
            labels: task.labelTags?.map { ($0.name, $0.tone) } ?? task.labels.map { ($0, nil) },
            toggle: toggle
        )
        .contentShape(Rectangle())
    }
}

/// `.searchable` only when the list is long enough to need it.
private struct HomeSearchable: ViewModifier {
    let enabled: Bool
    @Binding var query: String
    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search these tasks"))
        } else {
            content
        }
    }
}
