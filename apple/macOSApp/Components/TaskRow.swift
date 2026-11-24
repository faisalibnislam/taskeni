import SwiftUI
import TaskeniKit

/// The row a task takes in a list (My Tasks, Search, Home, a board's List view): the completion
/// button, the name in Geist, then one line of details and the assignees.
///
/// In a `List(selection:)` tagged with the task's key, the List handles the row as a table row:
/// selection (⌘/⇧-click, ⇧-arrows), double-click and Return through its
/// `contextMenu(forSelectionType:menu:primaryAction:)`, and one context menu for the selection.
/// Outside a List (a Home card), pass `standalone: true`: the row then opens its page on a
/// double-click and brings its own context menu.
struct TaskRow: View {
    let task: TaskSummary
    var showsBoard = true
    /// Not in a `List(selection:)`: double-click opens the page and the row has its own context
    /// menu. In a List both would fight the List's selection and menu.
    var standalone = false
    @Environment(Router.self) private var router

    var body: some View {
        let state = AppState.shared
        TaskRowContent(
            title: task.title,
            done: task.done,
            due: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: state.today),
            priority: task.priority,
            board: showsBoard ? task.board : nil,
            key: task.key,
            assignees: task.assignees,
            labels: task.labelTags?.map { ($0.name, $0.tone) } ?? task.labels.map { ($0, nil) },
            toggle: { TaskBulk.setDone([task], !task.done) }
        )
        .contentShape(Rectangle())
        .modifier(StandaloneTaskRow(task: task, on: standalone))
        .accessibilityIdentifier("task.row.\(task.key)")
        .accessibilityAction(named: "Open") { router.openTaskPage(task.ref) }
        .accessibilityAction(named: task.done ? "Mark as Not Done" : "Mark as Done") { TaskBulk.setDone([task], !task.done) }
    }
}

/// A task row outside a List: double-click opens the page; the row has the task's context menu.
private struct StandaloneTaskRow: ViewModifier {
    let task: TaskSummary
    let on: Bool
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        if on {
            content
                .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(task.ref) })
                .contextMenu { TaskMenuItems(task: task) }
        } else {
            content
        }
    }
}

extension TaskSummary {
    /// The key a router opens the task by (its key, else its id).
    var ref: String { key.isEmpty ? id : key }
}

extension TaskDragItem {
    /// A task from Home, My Tasks or Search, with its link on the current server.
    @MainActor
    init(_ task: TaskSummary) {
        self.init(id: task.id, key: task.key, title: task.title, boardId: task.boardId.isEmpty ? nil : task.boardId,
                  url: AppState.shared.taskURL(task.boardId, task.id))
    }

    /// The task of an Inbox card.
    @MainActor
    init(_ task: NotificationItem.TaskRef) {
        self.init(id: task.id, key: task.key, title: task.title, boardId: task.boardId.isEmpty ? nil : task.boardId,
                  url: AppState.shared.taskURL(task.boardId, task.id))
    }
}

/// A task row's layout from plain values, for any task model (board tasks, Keni previews).
struct TaskRowContent: View {
    @Environment(\.compactRows) private var compact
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

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let toggle {
                CompletionButton(done: done, title: title, action: toggle)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 4 }
                    .accessibilityIdentifier("task.check.\(key ?? title)")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.taskName)
                    .foregroundStyle(done ? Palette.tertiary : Palette.ink)
                    .strikethrough(done, color: Palette.tertiary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                details
            }
            .padding(.vertical, compact ? 1 : 4)
            if !assignees.isEmpty {
                AvatarStack(names: assignees, size: 20)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 4 }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var details: some View {
        if due?.kind != Optional.some(.none) || priority != "none" || board != nil || checklist != nil || !labels.isEmpty {
            HStack(spacing: 10) {
                if let due { DueBadge(status: due) }
                PriorityFlag(priority: priority)
                if let checklist { ProgressTag(done: checklist.done, total: checklist.total) }
                if let first = labels.first {
                    LabelChip(name: first.name, tone: first.tone)
                    if labels.count > 1 {
                        Text("+\(labels.count - 1)").font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                }
                if let board, !board.isEmpty {
                    Text(board)
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(-1)
                }
            }
            .lineLimit(1)
        }
    }
}

// MARK: - The task's menu

/// A task's context menu (and "More" menus): open it, complete it, reschedule, priority, assign
/// to me, the board, copy and share; then the rest of the web's task menu (`TaskMenuExtras`:
/// move or copy to another board, also show on, snooze, duplicate, template, brief, archive,
/// delete).
struct TaskMenuItems: View {
    let task: TaskSummary
    @Environment(Router.self) private var router
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let state = AppState.shared
        Button("Open") { router.openTaskPage(task.ref) }
        Button("Open in New Window") { openWindow(id: "place", value: WindowPlace(task: task.ref)) }
        Button("Open in New Tab") {
            WindowTabs.host = NSApp.keyWindow
            openWindow(id: "place", value: WindowPlace(task: task.ref, asTab: true))
        }
        Divider()
        Button { TaskBulk.setDone([task], !task.done) } label: {
            Label(task.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"), lucide: task.done ? "rotate-ccw" : "circle-check")
        }
        Menu {
            Button("Today") { TaskBulk.reschedule([task], to: state.today) }
            Button("Tomorrow") { TaskBulk.reschedule([task], to: DueText.add(1, to: state.today)) }
            Button("Next Week") { TaskBulk.reschedule([task], to: DueText.nextWeek(from: state.today)) }
            if task.dueDate != nil {
                Divider()
                Button("Remove Due Date", role: .destructive) { TaskBulk.reschedule([task], to: nil) }
            }
        } label: {
            Label("Due Date", lucide: "calendar")
        }
        Picker(selection: Binding(get: { task.priority }, set: { TaskBulk.setPriority([task], $0) })) {
            ForEach(Palette.priorities, id: \.self) { p in
                Text(Palette.priority(p).label).tag(p)
            }
        } label: {
            Label("Priority", lucide: "flag")
        }
        Button {
            Task {
                await TaskEngine.shared.ensureLoaded(maxAge: 60)
                if let t = TaskEngine.shared.task(task.id) ?? TaskEngine.shared.task(task.key) { TaskEngine.shared.assignToMe(t) }
            }
        } label: { Label("Assign to Me", lucide: "user") }
        Divider()
        if !task.boardId.isEmpty {
            Button { router.openBoard(task.boardId) } label: { Label(String(localized: "Go to \(task.board)"), lucide: "columns-3") }
        }
        let url = state.taskURL(task.boardId, task.id)
        Button { Clipboard.copy(url) } label: { Label("Copy Link", lucide: "link") }
        Button { Clipboard.copy(task.key) } label: { Label("Copy Key", lucide: "copy") }
        ShareLink(item: url, subject: Text(task.title)) { Label("Share…", lucide: "share-2") }
        Divider()
        TaskMenuExtras(summary: task)
    }
}

extension EnvironmentValues {
    /// List Density is Compact (Settings › General): task rows drop most of their vertical padding.
    @Entry var compactRows = false
}
