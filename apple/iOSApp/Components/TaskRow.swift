import SwiftUI
import TaskeniKit

/// The row a task takes in a list (My tasks, Search, Home's lists, a board's List view): the
/// completion button, the name in Geist, then one line of details. Tapping the row opens the task.
///
/// Use inside a `List` (it brings its swipe actions and context menu through `.taskActions`) or
/// on its own with `TaskRowContent`.
struct TaskRow: View {
    let task: TaskSummary
    var showsBoard = true
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        let state = AppState.shared
        NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
            TaskRowContent(
                title: task.title,
                done: task.done,
                due: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: state.today),
                priority: task.priority,
                board: showsBoard ? task.board : nil,
                key: task.key,
                assignees: task.assignees,
                labels: task.labelTags?.map { ($0.name, $0.tone) } ?? task.labels.map { ($0, nil) },
                toggle: { state.toggleDone(task) }
            )
        }
        .taskActions(task)
        .accessibilityIdentifier("task.row.\(task.key)")
    }
}

/// A task row's layout from plain values, for any task model (board tasks, Keni previews).
struct TaskRowContent: View {
    let title: String
    let done: Bool
    var due: DueStatus? = nil
    var priority: String = "none"
    var board: String? = nil
    var key: String? = nil
    var assignees: [String] = []
    var labels: [(name: String, tone: String?)] = []
    var checklist: (done: Int, total: Int)? = nil
    var toggle: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if let toggle {
                CompletionButton(done: done, title: title, action: toggle)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 6 }
                    .accessibilityIdentifier("task.check.\(key ?? title)")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.taskName)
                    .foregroundStyle(done ? Palette.tertiary : Palette.ink)
                    .strikethrough(done, color: Palette.tertiary)
                    .lineLimit(typeSize.isAccessibilitySize ? 5 : 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                details
            }
            .padding(.vertical, 6)
            if !assignees.isEmpty, !typeSize.isAccessibilitySize {
                // 12pt from the text (the stack's 4pt plus this), so a long name never touches them.
                AvatarStack(names: assignees, size: 24)
                    .padding(.leading, 8)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 6 }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var details: some View {
        if due?.kind != Optional.some(.none) || priority != "none" || board != nil || checklist != nil || !labels.isEmpty || (typeSize.isAccessibilitySize && !assignees.isEmpty) {
            if typeSize.isAccessibilitySize {
                // Stacked at accessibility sizes, so nothing truncates.
                VStack(alignment: .leading, spacing: 3) { detailItems }
            } else {
                // One line. The board name shows whole or not at all: when everything doesn't
                // fit, the line drops the board rather than cut it to a letter or two.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { detailItems(board: board) }
                    HStack(spacing: 10) { detailItems(board: nil) }
                }
                .lineLimit(1)
            }
        }
    }

    private var detailItems: some View { detailItems(board: board) }

    @ViewBuilder private func detailItems(board: String?) -> some View {
        if let due { DueBadge(status: due) }
        PriorityFlag(priority: priority)
        if let checklist { ProgressTag(done: checklist.done, total: checklist.total) }
        if let first = labels.first {
            LabelChip(name: first.name, tone: first.tone)
            if labels.count > 1 {
                Text("+\(labels.count - 1)").font(.caption).foregroundStyle(Palette.secondary)
            }
        }
        if let board, !board.isEmpty {
            Text(board)
                .font(.footnote)
                .foregroundStyle(Palette.secondary)
                .lineLimit(1)
                .fixedSize()
        }
        if typeSize.isAccessibilitySize, !assignees.isEmpty {
            Text(assignees.formatted(.list(type: .and))).font(.footnote).foregroundStyle(Palette.secondary)
        }
    }
}

// MARK: - Actions

extension View {
    /// A task's swipe actions and context menu, wired to `AppState`:
    /// - leading full swipe: Done / Reopen;
    /// - trailing: Tomorrow and Next Week;
    /// - context menu: done, reschedule, priority, open the board, copy and share the link.
    func taskActions(_ task: TaskSummary) -> some View {
        modifier(TaskActionsModifier(task: task))
    }
}

private struct TaskActionsModifier: ViewModifier {
    let task: TaskSummary

    func body(content: Content) -> some View {
        let state = AppState.shared
        content
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button { state.toggleDone(task) } label: {
                    Label(task.done ? String(localized: "Reopen") : String(localized: "Done"), lucide: task.done ? "rotate-ccw" : "check")
                }
                .tint(Palette.swipeDone)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button { state.reschedule(task, to: DueText.nextWeek(from: state.today)) } label: {
                    Label("Next Week", lucide: "calendar-days")
                }
                .tint(Palette.swipeInfo)
                Button { state.reschedule(task, to: DueText.add(1, to: state.today)) } label: {
                    Label("Tomorrow", lucide: "calendar")
                }
                .tint(Palette.swipeLater)
            }
            .contextMenu {
                TaskMenuItems(task: task)
            } preview: {
                TaskPreviewCard(task: task)
            }
    }
}

/// The task menu's items (context menus and "More" menus).
struct TaskMenuItems: View {
    let task: TaskSummary

    var body: some View {
        let state = AppState.shared
        Button { state.toggleDone(task) } label: {
            Label(task.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"), lucide: task.done ? "rotate-ccw" : "circle-check")
        }
        Menu {
            Button("Today") { state.reschedule(task, to: state.today) }
            Button("Tomorrow") { state.reschedule(task, to: DueText.add(1, to: state.today)) }
            Button("Next Week") { state.reschedule(task, to: DueText.nextWeek(from: state.today)) }
            if task.dueDate != nil {
                Divider()
                Button("Remove Due Date", role: .destructive) { state.reschedule(task, to: nil) }
            }
        } label: {
            Label("Reschedule", lucide: "calendar")
        }
        Menu {
            Picker("Priority", selection: Binding(get: { task.priority }, set: { state.setPriority(task, $0) })) {
                ForEach(Palette.priorities, id: \.self) { p in
                    Label(Palette.priority(p).label, lucide: Palette.priority(p).icon).tag(p)
                }
            }
        } label: {
            Label("Priority", lucide: "flag")
        }
        Divider()
        if !task.boardId.isEmpty {
            Button { state.openBoard(task.boardId) } label: { Label(String(localized: "Open \(task.board)"), lucide: "columns-3") }
        }
        let url = state.taskURL(task.boardId, task.id)
        Button { Clipboard.copy(url) } label: { Label("Copy Link", lucide: "link") }
        ShareLink(item: url, subject: Text(task.title)) { Label("Share", lucide: "share-2") }
    }
}

/// The lifted preview in a task's context menu.
private struct TaskPreviewCard: View {
    let task: TaskSummary
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(task.key).font(.caption.monospaced()).foregroundStyle(Palette.secondary)
            Text(task.title).font(.taskNameEmphasized).foregroundStyle(Palette.ink)
            HStack(spacing: 10) {
                DueBadge(status: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: AppState.shared.today))
                PriorityFlag(priority: task.priority, showsLabel: true)
                Text(task.board).font(.footnote).foregroundStyle(Palette.secondary)
            }
            if let d = task.description, !d.isEmpty {
                Text(MarkdownText.render(d)).font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(4)
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .background(Palette.surface)
    }
}
