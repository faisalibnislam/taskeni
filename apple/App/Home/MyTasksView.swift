import SwiftUI
import TaskeniKit

/// My tasks, as on the web (src/app-view/generated/ScrMy.jsx): everything assigned to me, filtered
/// by board and priority, sorted by due date, priority or board, in groups (Overdue, Today, Next
/// 7 days, Later, No due date) of dense rows on white panels.
struct MyTasksView: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @AppStorage("myTasksBoard") private var boardFilter = ""
    @AppStorage("myTasksPriority") private var priorityFilter = ""
    @AppStorage("myTasksSort") private var sort = "due"

    private var h: HomeData? { state.home }

    private var all: [TaskSummary] {
        guard let h else { return [] }
        return (h.overdue + h.dueToday + h.upcoming + h.later)
            .filter { boardFilter.isEmpty || $0.boardId == boardFilter }
            .filter { priorityFilter.isEmpty || $0.priority == priorityFilter }
    }

    private static let priorityRank = ["urgent": 0, "high": 1, "medium": 2, "low": 3]

    private func sorted(_ tasks: [TaskSummary]) -> [TaskSummary] {
        switch sort {
        case "priority": return tasks.sorted { (Self.priorityRank[$0.priority] ?? 9) < (Self.priorityRank[$1.priority] ?? 9) }
        case "board": return tasks.sorted { $0.board.localizedCaseInsensitiveCompare($1.board) == .orderedAscending }
        default: return tasks
        }
    }

    private var groups: [(title: String, dot: Color, tasks: [TaskSummary])] {
        guard let h else { return [] }
        let keep = Set(all.map(\.id))
        let pick: ([TaskSummary]) -> [TaskSummary] = { sorted($0.filter { keep.contains($0.id) }) }
        return [
            ("Overdue", Theme.danger, pick(h.overdue)),
            ("Today", Theme.warning, pick(h.dueToday)),
            ("Next 7 days", Theme.info, pick(h.upcoming)),
            ("Later", Theme.ink3, pick(h.later.filter { $0.dueDate != nil })),
            ("No due date", Theme.ink3, pick(h.later.filter { $0.dueDate == nil })),
        ].filter { !$0.2.isEmpty }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                if let error = state.homeError, h == nil {
                    EmptyState(icon: "wifi.exclamationmark", title: "Couldn't load your work", message: error, actionTitle: "Try again") {
                        Task { await state.refreshHome() }
                    }
                } else if h == nil {
                    VStack(spacing: 0) { ForEach(0..<6, id: \.self) { _ in SkeletonRow().padding(.horizontal, 14) } }.webPanel()
                } else if groups.isEmpty {
                    EmptyState(icon: "checkmark.circle", title: boardFilter.isEmpty && priorityFilter.isEmpty ? "Nothing assigned to you" : "No tasks match",
                               message: boardFilter.isEmpty && priorityFilter.isEmpty ? "Tasks assigned to you show up here, overdue first." : "Try another board or priority.")
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(groups, id: \.title) { g in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(g.title).font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink)
                                Text("\(g.tasks.count)").font(.geist(size: 12, relativeTo: .caption).monospacedDigit()).foregroundStyle(Theme.ink3)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 8)
                            VStack(spacing: 0) {
                                ForEach(g.tasks) { t in
                                    MyTaskRow(task: t, today: state.today, dense: hSize == .regular) { state.toggleDone(t) }
                                        .taskActions(t, state: state)
                                    if t.id != g.tasks.last?.id { Rectangle().fill(Web.borderSubtle).frame(height: 1) }
                                }
                            }
                            .webPanel()
                        }
                    }
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .refreshable { await state.refreshHome() }
        .navigationTitle("My tasks")
        .inlineTitle()
        .task { if state.home == nil { await state.refreshHome() } }
    }

    /// "ASSIGNED TO YOU ACROSS 11 BOARDS", the filters, and the counts.
    private var header: some View {
        let boards = Set(all.map(\.boardId)).count
        return VStack(alignment: .leading, spacing: 10) {
            WebChip(text: "Assigned to you across \(boards) \(boards == 1 ? "board" : "boards")", color: Theme.ink2)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Menu {
                        Button { boardFilter = "" } label: { if boardFilter.isEmpty { Label("All boards", systemImage: "checkmark") } else { Text("All boards") } }
                        ForEach(h?.boards ?? []) { b in
                            Button { boardFilter = b.id } label: { if boardFilter == b.id { Label(b.name, systemImage: "checkmark") } else { Text(b.name) } }
                        }
                    } label: { filterLabel(h?.boards.first { $0.id == boardFilter }?.name ?? "All boards", width: 180) }
                    .menuIndicator(.hidden)
                    Menu {
                        Button { priorityFilter = "" } label: { if priorityFilter.isEmpty { Label("Any priority", systemImage: "checkmark") } else { Text("Any priority") } }
                        ForEach(Theme.priorities.filter { $0.value != "none" }, id: \.value) { p in
                            Button { priorityFilter = p.value } label: { if priorityFilter == p.value { Label(p.label, systemImage: "checkmark") } else { Text(p.label) } }
                        }
                    } label: { filterLabel(Theme.priorities.first { $0.value == priorityFilter }?.label ?? "Any priority", width: 150) }
                    .menuIndicator(.hidden)
                    Menu {
                        ForEach([("due", "Due date"), ("priority", "Priority"), ("board", "Board")], id: \.0) { o in
                            Button { sort = o.0 } label: { if sort == o.0 { Label(o.1, systemImage: "checkmark") } else { Text(o.1) } }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.arrow.down").font(.system(size: 11))
                            Text("Sort: " + (["due": "Due date", "priority": "Priority", "board": "Board"][sort] ?? "Due date"))
                        }
                        .font(.geist(size: 13, weight: .medium, relativeTo: .footnote))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border))
                    }
                    .menuIndicator(.hidden)
                }
            }
            .scrollIndicators(.hidden)
            if let c = h?.counts {
                Text("\(c.overdue + c.today + c.upcoming + c.later) open · \(c.assignedDone ?? c.doneToday) completed")
                    .font(.geist(size: 12, relativeTo: .caption))
                    .foregroundStyle(Theme.ink3)
            }
        }
    }

    private func filterLabel(_ text: String, width: CGFloat) -> some View {
        HStack {
            Text(text).lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.ink3)
        }
        .font(.geist(size: 13, relativeTo: .footnote))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 10)
        .frame(width: width, height: 30)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border))
    }
}

/// One task in My tasks: a checkbox, the priority dot and title, then labels, due date, key and
/// the assignee. One line on iPad (as on the web), two on iPhone.
struct MyTaskRow: View {
    let task: TaskSummary
    let today: String
    var dense = true
    var onToggle: () -> Void
    @Environment(Router.self) private var router

    var body: some View {
        let tags = task.labelTags ?? task.labels.map { LabelTag(id: $0, name: $0, tone: "gray") }
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: task.done ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15))
                    .foregroundStyle(task.done ? Theme.success : Theme.ink3)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.done ? "Mark not done" : "Mark done")
            Button { router.openTask(task.key) } label: {
                if dense {
                    HStack(spacing: 8) {
                        title
                        Spacer(minLength: 8)
                        ForEach(tags.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) }
                        trailing
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        title
                        HStack(spacing: 6) {
                            ForEach(tags.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) }
                            Spacer(minLength: 0)
                            trailing
                        }
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, dense ? 8 : 10)
        .contentShape(Rectangle())
    }

    private var title: some View {
        HStack(spacing: 8) {
            if task.priority != "none" {
                Circle().fill(Theme.priority(task.priority)).frame(width: 7, height: 7)
                    .accessibilityLabel("\(task.priority.capitalized) priority")
            }
            Text(task.title)
                .font(.geist(size: 13.5, relativeTo: .subheadline))
                .foregroundStyle(task.done ? Theme.ink3 : Theme.ink)
                .strikethrough(task.done, color: Theme.ink3)
                .lineLimit(dense ? 1 : 2)
                .multilineTextAlignment(.leading)
        }
    }

    private var trailing: some View {
        HStack(spacing: 8) {
            if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: today, done: task.done) }
            Text(task.key).font(.geist(size: 12, relativeTo: .caption).monospacedDigit()).foregroundStyle(Theme.ink3).fixedSize()
            if let first = task.assignees.first { Avatar(name: first, size: 22) }
        }
    }
}
