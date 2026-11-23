import SwiftUI
import TaskeniKit

/// My Tasks: every open task assigned to you, grouped Overdue, Today, Next 7 Days, Later and No
/// Due Date. The toolbar filters by board and priority and sorts. Selecting a row shows the task
/// in the window's panel; double-click or Return opens its page.
struct MyTasksView: View {
    @AppStorage("myTasksBoard") private var board = ""
    @AppStorage("myTasksPriority") private var priority = ""
    @AppStorage("myTasksSort") private var sort = "due"
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        let state = AppState.shared
        let home = state.home
        let groups = home.map { MyTasksModel.groups($0, board: board, priority: priority, sort: sort) } ?? []
        let filtered = !board.isEmpty || !priority.isEmpty
        List(selection: $router.inspectedTask) {
            if home != nil {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.tasks) { t in
                            TaskRow(task: t)
                                .tag(t.ref)
                                // The row's double-click gesture can hold back the List's own
                                // click selection; select on a single click too.
                                .onTapGesture { router.openTask(t.ref) }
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
        .contextMenu(forSelectionType: String.self) { _ in } primaryAction: { keys in
            if let key = keys.first { router.openTaskPage(key) }
        }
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
        .onChange(of: home?.boards.map(\.id)) { _, ids in
            // A board you left or that was deleted no longer filters the list.
            if let ids, !board.isEmpty, !ids.contains(board) { board = "" }
        }
    }
}

private struct MyTasksGroupHeader: View {
    let group: MyTasksModel.Group

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(group.color).frame(width: 8, height: 8)
            Text(group.title)
            Text("\(group.tasks.count)").monospacedDigit().foregroundStyle(Palette.secondary)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.ink)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("myTasks.group.\(group.id)")
    }
}
