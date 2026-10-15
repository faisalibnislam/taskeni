import SwiftUI
import TaskeniKit

/// Native list of my tasks due today and overdue (GET /tasks?mine=1&due=today). Swipe to complete.
struct TodayView: View {
    @Bindable var state: AppState

    private var open: [TaskSummary] { state.dueToday.filter { !$0.done } }
    private var overdue: [TaskSummary] { open.filter { ($0.dueDate ?? state.todayDate) < state.todayDate } }
    private var today: [TaskSummary] { open.filter { ($0.dueDate ?? state.todayDate) >= state.todayDate } }
    private var done: [TaskSummary] { state.dueToday.filter(\.done) }

    var body: some View {
        NavigationStack {
            Group {
                if !state.isLinked {
                    ContentUnavailableView {
                        Label("Link your account", systemImage: "link")
                    } description: {
                        Text("Sign in on the Boards tab and choose Allow when Taskeni asks to link this device.")
                    } actions: {
                        Button("Go to Boards") { state.tab = .boards }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.yellow)
                            .foregroundStyle(Theme.inkFixed)
                    }
                } else if state.dueToday.isEmpty && !state.isLoadingDue && state.dueError == nil {
                    ContentUnavailableView("Nothing due today", systemImage: "checkmark.circle",
                                           description: Text("Enjoy the quiet — or add something with Quick Add."))
                } else {
                    list
                }
            }
            .background(Theme.background)
            .scrollContentBackground(.hidden)
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        state.showQuickAddSheet = true
                    } label: {
                        Label("Quick add", systemImage: "plus")
                    }
                }
            }
            .refreshable { await state.refreshDueToday() }
            .task { if state.isLinked && state.dueToday.isEmpty { await state.refreshDueToday() } }
        }
    }

    private var list: some View {
        List {
            if let error = state.dueError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }
            if !overdue.isEmpty {
                Section("Overdue") { ForEach(overdue) { row($0) } }
            }
            if !today.isEmpty {
                Section("Due today") { ForEach(today) { row($0) } }
            }
            if !done.isEmpty {
                Section("Done") { ForEach(done) { row($0) } }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func row(_ task: TaskSummary) -> some View {
        Button {
            state.openWeb(state.webURL(for: task))
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.done ? .green : .secondary)
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.body)
                        .foregroundStyle(task.done ? .secondary : .primary)
                        .strikethrough(task.done)
                    HStack(spacing: 6) {
                        Text(task.key)
                        Text("·")
                        Text(task.board)
                        if let time = task.dueTime { Text("· \(time)") }
                        if task.priority != "none" { Text("· \(task.priority.capitalized)") }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(.primary)
        .accessibilityLabel("\(task.title), \(task.key), \(task.board)\(task.done ? ", done" : "")")
        .accessibilityHint("Opens the task")
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                Task { await state.setDone(task, !task.done) }
            } label: {
                Label(task.done ? "Reopen" : "Done", systemImage: task.done ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(task.done ? .orange : .green)
        }
        .swipeActions(edge: .trailing) {
            Button {
                Task { await state.setDone(task, !task.done) }
            } label: {
                Label(task.done ? "Reopen" : "Done", systemImage: task.done ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(task.done ? .orange : .green)
        }
        .accessibilityAction(named: task.done ? "Reopen" : "Mark done") {
            Task { await state.setDone(task, !task.done) }
        }
    }
}
