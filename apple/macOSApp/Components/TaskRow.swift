import SwiftUI
import TaskeniKit

/// The row a task takes in a list (My Tasks, Search, Home, a board's List view): the completion
/// button, the name in Geist, then one line of details and the assignees.
///
/// In a `List(selection:)` tagged with the task's key, selecting the row shows the task in the
/// window's panel (`Router.inspectedTask`); double-click (or ⌘O) opens it as a page. The row
/// brings the task's context menu.
struct TaskRow: View {
    let task: TaskSummary
    var showsBoard = true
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
            toggle: { state.toggleDone(task) }
        )
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(task.ref) })
        .contextMenu { TaskMenuItems(task: task) }
        .accessibilityIdentifier("task.row.\(task.key)")
        .accessibilityAction(named: "Open") { router.openTaskPage(task.ref) }
        .accessibilityAction(named: task.done ? "Mark as Not Done" : "Mark as Done") { state.toggleDone(task) }
    }
}

extension TaskSummary {
    /// The key a router opens the task by (its key, else its id).
    var ref: String { key.isEmpty ? id : key }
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
                        Text("+\(labels.count - 1)").font(.caption).foregroundStyle(Palette.secondary)
                    }
                }
                if let board, !board.isEmpty {
                    Text(board)
                        .font(.footnote)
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
            Label("Due Date", lucide: "calendar")
        }
        Picker(selection: Binding(get: { task.priority }, set: { state.setPriority(task, $0) })) {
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
