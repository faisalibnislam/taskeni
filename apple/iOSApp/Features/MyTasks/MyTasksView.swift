import SwiftUI
import TaskeniKit

/// My Tasks: every open task assigned to you, grouped Overdue, Today, Next 7 Days, Later and No
/// Due Date, filtered by board and priority and sorted from the toolbar's menu.
struct MyTasksView: View {
    @AppStorage("myTasksBoard") private var board = ""
    @AppStorage("myTasksPriority") private var priority = ""
    @AppStorage("myTasksSort") private var sort = "due"

    var body: some View {
        let state = AppState.shared
        let home = state.home
        let groups = home.map { MyTasksModel.groups($0, board: board, priority: priority, sort: sort) } ?? []
        let filtered = !board.isEmpty || !priority.isEmpty
        List {
            if let home {
                if !groups.isEmpty {
                    Section {
                        EmptyView()
                    } header: {
                        MyTasksSummary(home: home, groups: groups)
                    }
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.tasks) { TaskRow(task: $0) }
                            .cellBackground()
                    } header: {
                        MyTasksGroupHeader(group: group)
                    }
                }
            } else if state.homeError == nil {
                Section {
                    ForEach(0..<6, id: \.self) { _ in
                        TaskRowContent(title: "A task assigned to you", done: false, board: "Board")
                            .redacted(reason: .placeholder)
                    }
                    .cellBackground()
                }
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .overlay {
            if home == nil, let error = state.homeError {
                EmptyState(String(localized: "Couldn't load your work"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await state.refreshHome() } }.buttonStyle(.prominent)
                .foregroundStyle(Palette.onAccent)
                }
            } else if home != nil, groups.isEmpty {
                if filtered {
                    EmptyState(String(localized: "No tasks match"), icon: "list-filter", message: String(localized: "Try another board or priority.")) {
                        Button("Clear Filters") { board = ""; priority = "" }.buttonStyle(.bordered)
                    }
                } else {
                    EmptyState(String(localized: "Nothing assigned to you"), icon: "circle-check", message: String(localized: "Tasks assigned to you show up here, overdue first."))
                }
            }
        }
        .refreshable { await state.refreshHome() }
        .navigationTitle("My Tasks")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                MyTasksFilterMenu(boards: home?.boards ?? [], board: $board, priority: $priority, sort: $sort)
            }
        }
        .rootToolbar(.myTasks)
        .task { if state.home == nil { await state.refreshHome() } }
    }
}

/// "Assigned to you across 3 boards · 11 open · 2 completed".
private struct MyTasksSummary: View {
    let home: HomeData
    let groups: [MyTasksModel.Group]

    var body: some View {
        let tasks = groups.flatMap(\.tasks)
        let boards = Set(tasks.map(\.boardId)).count
        let c = home.counts
        let open = c.overdue + c.today + c.upcoming + c.later
        let done = c.assignedDone ?? c.doneToday
        VStack(alignment: .leading, spacing: 2) {
            Text(boards == 1 ? String(localized: "Assigned to you on 1 board") : String(localized: "Assigned to you across \(boards) boards"))
            Text("\(open) open · \(done) completed")
        }
        .font(.subheadline)
        .foregroundStyle(Palette.secondary)
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }
}

private struct MyTasksGroupHeader: View {
    let group: MyTasksModel.Group

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(group.color).frame(width: 8, height: 8)
            Text(group.title)
            Text("\(group.tasks.count)").monospacedDigit().foregroundStyle(Palette.secondary)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.ink)
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Sort and filter, in one toolbar menu. Its icon fills while a filter is on.
private struct MyTasksFilterMenu: View {
    let boards: [HomeData.BoardGlance]
    @Binding var board: String
    @Binding var priority: String
    @Binding var sort: String

    var body: some View {
        let on = (board.isEmpty ? 0 : 1) + (priority.isEmpty ? 0 : 1)
        Menu {
            Picker(selection: $sort) {
                Text("Due Date").tag("due")
                Text("Priority").tag("priority")
                Text("Board").tag("board")
            } label: {
                Label("Sort By", lucide: "arrow-up-down")
            }
            .pickerStyle(.menu)
            Picker(selection: $board) {
                Text("All Boards").tag("")
                ForEach(boards) { b in Text(b.name).tag(b.id) }
            } label: {
                Label("Board", lucide: "columns-3")
            }
            .pickerStyle(.menu)
            Picker(selection: $priority) {
                Text("Any Priority").tag("")
                ForEach(Palette.priorities.filter { $0 != "none" }, id: \.self) { p in
                    Text(Palette.priority(p).label).tag(p)
                }
            } label: {
                Label("Priority", lucide: "flag")
            }
            .pickerStyle(.menu)
            if on > 0 {
                Divider()
                Button(role: .destructive) { board = ""; priority = "" } label: { Label("Clear Filters", lucide: "x") }
            }
        } label: {
            Label("Sort and Filter", lucide: on > 0 ? "funnel" : "list-filter")
        }
        .accessibilityValue(on > 0 ? Text("\(on) filters on") : Text("No filters"))
        .accessibilityIdentifier("myTasks.filter")
    }
}

/// My Tasks' grouping, filters and sorting (no views).
enum MyTasksModel {
    struct Group: Identifiable {
        let id: String
        let title: String
        let color: Color
        var tasks: [TaskSummary]
    }

    static func rank(_ p: String) -> Int { ["urgent": 0, "high": 1, "medium": 2, "low": 3][p] ?? 9 }

    static func sorted(_ list: [TaskSummary], by sort: String) -> [TaskSummary] {
        switch sort {
        case "priority":
            return list.enumerated().sorted { a, b in
                let (x, y) = (rank(a.element.priority), rank(b.element.priority))
                return x != y ? x < y : a.offset < b.offset
            }.map(\.element)
        case "board":
            return list.enumerated().sorted { a, b in
                let c = a.element.board.localizedCaseInsensitiveCompare(b.element.board)
                return c != .orderedSame ? c == .orderedAscending : a.offset < b.offset
            }.map(\.element)
        default:
            return list
        }
    }

    static func groups(_ h: HomeData, board: String, priority: String, sort: String) -> [Group] {
        func keep(_ t: TaskSummary) -> Bool { (board.isEmpty || t.boardId == board) && (priority.isEmpty || t.priority == priority) }
        let raw: [Group] = [
            Group(id: "overdue", title: String(localized: "Overdue"), color: Palette.danger, tasks: h.overdue),
            Group(id: "today", title: String(localized: "Today"), color: Palette.highlight, tasks: h.dueToday),
            Group(id: "soon", title: String(localized: "Next 7 Days"), color: Palette.info, tasks: h.upcoming),
            Group(id: "later", title: String(localized: "Later"), color: Palette.tertiary, tasks: h.later.filter { $0.dueDate != nil }),
            Group(id: "none", title: String(localized: "No Due Date"), color: Palette.track, tasks: h.later.filter { $0.dueDate == nil }),
        ]
        return raw.compactMap { g in
            var g = g
            g.tasks = sorted(g.tasks.filter(keep), by: sort)
            return g.tasks.isEmpty ? nil : g
        }
    }
}
