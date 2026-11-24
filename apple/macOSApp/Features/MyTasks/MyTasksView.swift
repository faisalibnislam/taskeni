import SwiftUI
import TaskeniKit

/// My Tasks: every open task assigned to you, grouped Overdue, Today, Next 7 Days, Later and No
/// Due Date. The toolbar filters by board and priority and sorts. Selecting a row shows the task
/// in the window's panel; double-click or Return opens its page. ⌘/⇧-click and ⇧-arrows select
/// several tasks for the context menu's batch actions (Mark as Done, Due Date, Priority, Move to
/// Trash) and ⌘↩; ⌘C copies the selected tasks and rows drag out as tasks.
struct MyTasksView: View {
    @AppStorage("myTasksBoard") private var board = ""
    @AppStorage("myTasksPriority") private var priority = ""
    @AppStorage("myTasksSort") private var sort = "due"
    @State private var selection: Set<String> = []
    @State private var cache = MyTasksModel.Cache()
    @State private var picked = TaskListSelection()
    @Environment(Router.self) private var router

    var body: some View {
        let state = AppState.shared
        let home = state.home
        let groups = home.map { cache.groups($0, board: board, priority: priority, sort: sort) } ?? []
        let filtered = !board.isEmpty || !priority.isEmpty
        List(selection: $selection) {
            if home != nil {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.tasks) { t in
                            TaskRow(task: t)
                                .tag(t.ref)
                                .draggable(TaskDragItem(t))
                        }
                    } header: {
                        MyTasksGroupHeader(group: group)
                    }
                }
            } else if state.homeError == nil {
                ForEach(0..<6, id: \.self) { _ in
                    TaskRowContent(title: "A task assigned to you", done: false, board: "Board")
                        .redacted(reason: .placeholder)
                }
            }
        }
        .listStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: String.self) { refs in
            let tasks = Self.tasks(refs, in: groups)
            if tasks.count == 1 {
                TaskMenuItems(task: tasks[0])
            } else if tasks.count > 1 {
                TaskBulkMenu(tasks: tasks)
            }
        } primaryAction: { refs in
            if let t = Self.tasks(refs, in: groups).first { router.openTaskPage(t.ref) }
        }
        .onCopyCommand(perform: selection.isEmpty ? nil : {
            TaskCopy.providers(Self.tasks(selection, in: groups).map(TaskDragItem.init))
        })
        .onChange(of: selection) { old, new in
            picked.refs = Self.tasks(new, in: groups).map(\.ref)
            // One task: show it in the panel. Several: show the one just added.
            if let shown = new.count == 1 ? new.first : new.subtracting(old).first, shown != router.inspectedTask {
                router.openTask(shown)
            }
        }
        .onChange(of: router.inspectedTask) { _, key in
            // The panel moved to another task (⌘K, a link): select it here when it's listed.
            if let key, !selection.contains(key) { selection = [key] }
        }
        .onAppear {
            picked.source = { MyTasksModel.all(AppState.shared.home) }
            if let key = router.inspectedTask { selection = [key] }
        }
        .focusedSceneValue(\.taskListSelection, picked)
        .overlay {
            if home == nil, let error = state.homeError {
                EmptyState(String(localized: "Couldn't Load Your Work"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await state.refreshHome() } }.buttonStyle(.prominent)
                }
            } else if home != nil, groups.isEmpty {
                if filtered {
                    EmptyState(String(localized: "No Tasks Match"), icon: "list-filter", message: String(localized: "Try another board or priority.")) {
                        Button("Clear Filters") { board = ""; priority = "" }
                            .accessibilityIdentifier("myTasks.clearFilters")
                    }
                } else {
                    EmptyState(String(localized: "Nothing Assigned to You"), icon: "circle-check", message: String(localized: "Tasks assigned to you show up here, overdue first."))
                }
            }
        }
        .motion(Motion.standard, value: groups.map(\.id))
        .navigationTitle("My Tasks")
        .navigationSubtitle(home.map { MyTasksModel.summary($0, groups: groups) } ?? "")
        .toolbar {
            ToolbarItemGroup {
                Picker(selection: $board) {
                    Text("All Boards").tag("")
                    if let boards = home?.boards, !boards.isEmpty {
                        Divider()
                        ForEach(boards) { b in Text(b.name).tag(b.id) }
                    }
                } label: {
                    Label("Board", lucide: "columns-3")
                }
                .pickerStyle(.menu)
                .help("Show tasks on one board")
                .accessibilityIdentifier("myTasks.board")

                Picker(selection: $priority) {
                    Text("Any Priority").tag("")
                    Divider()
                    ForEach(Palette.priorities.filter { $0 != "none" }, id: \.self) { p in
                        Text(Palette.priority(p).label).tag(p)
                    }
                } label: {
                    Label("Priority", lucide: "flag")
                }
                .pickerStyle(.menu)
                .help("Show tasks of one priority")
                .accessibilityIdentifier("myTasks.priority")

                Menu {
                    Picker("Sort By", selection: $sort) {
                        ForEach(MyTasksModel.Sort.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.inline)
                    if filtered {
                        Divider()
                        Button("Clear Filters") { board = ""; priority = "" }
                    }
                } label: {
                    Label("Sort", lucide: "arrow-up-down")
                }
                .help("Sort by due date, priority or board")
                .accessibilityIdentifier("myTasks.sort")
            }
        }
        .task { if state.home == nil { await state.refreshHome() } }
        .debugModal(delay: 1.5) { if $0 == "mytasks.trash", let h = AppState.shared.home { TaskBulk.trash(Array((h.dueToday + h.upcoming).prefix(5)), router: router) } }
        .onChange(of: home?.boards.map(\.id)) { _, ids in
            // A board you left or that was deleted no longer filters the list.
            if let ids, !board.isEmpty, !ids.contains(board) { board = "" }
        }
    }

    /// The listed tasks for a set of row tags, in list order.
    static func tasks(_ refs: Set<String>, in groups: [MyTasksModel.Group]) -> [TaskSummary] {
        guard !refs.isEmpty else { return [] }
        return groups.flatMap(\.tasks).filter { refs.contains($0.ref) }
    }
}

private struct MyTasksGroupHeader: View {
    let group: MyTasksModel.Group

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(group.color).frame(width: 8, height: 8)
            Text(group.title)
            Text("\(group.tasks.count)").monospacedDigit().foregroundStyle(Palette.secondary)
                .contentTransition(.numericText(value: Double(group.tasks.count)))
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.ink)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("myTasks.group.\(group.id)")
    }
}
