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

/// The sheet for a `HomeTaskSet`: a summary, All / By Board when there's more than one board, a
/// filter field for long lists, and task rows. Click shows a task in the window's panel (closing
/// the sheet); double-click or Return opens its page.
struct HomeTaskSetSheet: View {
    let set: HomeTaskSet
    @State private var query = ""
    @State private var byBoard = false
    @State private var doneOverride: [String: Bool] = [:]
    @State private var selection: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router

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
        default: return MyTasksModel.rank(a.priority) < MyTasksModel.rank(b.priority)
        }
    }

    static func matches(_ t: TaskSummary, _ words: [String]) -> Bool {
        let hay = "\(t.title) \(t.key) \(t.board) \(t.list)".lowercased()
        return words.allSatisfy { hay.contains($0) }
    }

    var body: some View {
        let all = tasks
        let words = InboxModel.words(query)
        let shown = words.isEmpty ? all : all.filter { Self.matches($0, words) }
        let boards = Set(all.map(\.boardId)).count
        let today = AppState.shared.today
        let overdue = all.count { !$0.done && ($0.dueDate.flatMap { DueText.days(from: today, to: $0) } ?? 0) < 0 }
        let done = all.count(where: \.done)
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(set.title).font(.dialogTitle).accessibilityAddTraits(.isHeader)
                    Text(summary(count: all.count, boards: boards, overdue: overdue, done: done))
                        .font(.callout).foregroundStyle(Palette.secondary)
                }
                Spacer()
                if boards > 1 {
                    Picker("Group", selection: $byBoard) {
                        Text("All").tag(false)
                        Text("By Board").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 12)
            if all.count > 6 {
                TextField("Filter These Tasks", text: $query, prompt: Text("Filter these tasks"))
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
            }
            List(selection: $selection) {
                if shown.isEmpty {
                    Text(query.isEmpty ? String(localized: "No tasks here.") : String(localized: "No task matches “\(query)”."))
                        .foregroundStyle(Palette.secondary)
                } else if byBoard && boards > 1 {
                    ForEach(Dictionary(grouping: shown, by: \.board).sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }, id: \.key) { board, list in
                        Section(board) { ForEach(list) { row($0) } }
                    }
                } else {
                    ForEach(shown) { row($0) }
                }
            }
            .listStyle(.inset)
            .alternatingRowBackgrounds(.disabled)
            .contextMenu(forSelectionType: String.self) { _ in } primaryAction: { keys in
                guard let key = keys.first else { return }
                dismiss()
                router.openTaskPage(key)
            }
            .onChange(of: selection) { _, key in
                guard let key else { return }
                router.openTask(key)
            }
            Divider()
            HStack {
                Text("Click a task to show it beside the list; double-click to open it.")
                    .font(.subheadline).foregroundStyle(Palette.secondary)
                Spacer()
                DialogDefaultButton(title: String(localized: "Done")) { dismiss() }
            }
            .padding(.horizontal, DialogMetrics.margin)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 520, idealWidth: 600, minHeight: 360, idealHeight: 520)
        .homeCardID("home.taskSet")
    }

    private func summary(count: Int, boards: Int, overdue: Int, done: Int) -> String {
        var parts = [count == 1 ? String(localized: "1 task") : String(localized: "\(count) tasks"),
                     boards == 1 ? String(localized: "1 board") : String(localized: "\(boards) boards")]
        if overdue > 0 { parts.append(String(localized: "\(overdue) overdue")) }
        if done > 0 { parts.append(String(localized: "\(done) done")) }
        return parts.joined(separator: " · ")
    }

    private func row(_ t: TaskSummary) -> some View {
        TaskRowContent(
            title: t.title,
            done: t.done,
            due: DueStatus(due: t.dueDate, time: t.dueTime, done: t.done, today: AppState.shared.today),
            priority: t.priority,
            board: t.board,
            key: t.key,
            assignees: t.assignees,
            labels: t.labelTags?.map { ($0.name, $0.tone) } ?? t.labels.map { ($0, nil) },
            toggle: {
                AppState.shared.toggleDone(t)
                if case .fixed = set.source { Motion.perform(Motion.snappy) { doneOverride[t.id] = !t.done } }
            }
        )
        .tag(t.ref)
        .contextMenu { TaskMenuItems(task: t) }
        .accessibilityIdentifier("task.row.\(t.key)")
    }
}
