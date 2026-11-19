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
    @State private var picking: Picking?

    private enum Picking: String, Identifiable { case board, priority, sort; var id: String { rawValue } }
    private static let sorts = [("due", "Due date"), ("priority", "Priority"), ("board", "Board")]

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
            ("Overdue", TK.stateDanger, pick(h.overdue)),
            ("Today", TK.highlight, pick(h.dueToday)),
            ("Next 7 days", TK.stateInfo, pick(h.upcoming)),
            ("Later", TK.stateNeutral, pick(h.later.filter { $0.dueDate != nil })),
            ("No due date", TK.border, pick(h.later.filter { $0.dueDate == nil })),
        ].filter { !$0.2.isEmpty }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                header
                if let error = state.homeError, h == nil {
                    TKEmptyState(icon: "cloud-off", title: "Couldn't load your work", message: error, actionTitle: "Try again") {
                        Task { await state.refreshHome() }
                    }
                } else if h == nil {
                    VStack(spacing: 16) {
                        ForEach(0..<6, id: \.self) { _ in
                            HStack(spacing: 12) { TKSkeleton(width: 16, height: 16, radius: 4); TKSkeleton(height: 10); TKSkeleton(width: 48, height: 10) }
                        }
                    }
                    .tkCard()
                } else if groups.isEmpty {
                    TKEmptyState(icon: "circle-check", title: boardFilter.isEmpty && priorityFilter.isEmpty ? "Nothing assigned to you" : "No tasks match",
                               message: boardFilter.isEmpty && priorityFilter.isEmpty ? "Tasks assigned to you show up here, overdue first." : "Try another board or priority.")
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(groups, id: \.title) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Circle().fill(g.dot).frame(width: 7, height: 7).accessibilityHidden(true)
                                Text(g.title).font(TK.Font.label).foregroundStyle(TK.ink)
                                Text("\(g.tasks.count)").font(TK.Font.meta.monospacedDigit()).foregroundStyle(TK.ink3)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 8)
                            VStack(spacing: 0) {
                                ForEach(g.tasks) { t in
                                    MyTaskRow(task: t, today: state.today, dense: hSize == .regular) { tkWithAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { state.toggleDone(t) } }
                                        .taskActions(t, state: state)
                                        .transition(.opacity.combined(with: .move(edge: .top)))
                                    if t.id != g.tasks.last?.id { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                                }
                            }
                            .tkCard(padding: 0)
                        }
                    }
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .tkBarScroll()
        .refreshable { await state.refreshHome() }
        .tkPage()
        .tkTopBar(if: !router.usesSidebar)
        .tkSheet(item: $picking, title: { p in p == .board ? "Board" : p == .priority ? "Priority" : "Sort by" }) { p in pickerList(p) }
        .task { if state.home == nil { await state.refreshHome() } }
    }

    /// The page title, "ASSIGNED TO YOU ACROSS 11 BOARDS", the filters, and the counts.
    private var header: some View {
        let boards = Set(all.map(\.boardId)).count
        return VStack(alignment: .leading, spacing: 12) {
            if !router.usesSidebar {
                Text("My tasks").tkPageTitle().foregroundStyle(TK.ink).accessibilityAddTraits(.isHeader)
            }
            WebChip(text: "Assigned to you across \(boards) \(boards == 1 ? "board" : "boards")", color: TK.ink2)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    filterButton(h?.boards.first { $0.id == boardFilter }?.name ?? "All boards", icon: "columns-3") { picking = .board }
                    filterButton(Theme.priorities.first { $0.value == priorityFilter }?.label ?? "Any priority", icon: "flag") { picking = .priority }
                    filterButton("Sort: " + (Self.sorts.first { $0.0 == sort }?.1 ?? "Due date"), icon: "sliders-horizontal") { picking = .sort }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .tkEdgeFade()
            if let c = h?.counts {
                Text("\(c.overdue + c.today + c.upcoming + c.later) open · \(c.assignedDone ?? c.doneToday) completed")
                    .font(TK.Font.meta)
                    .foregroundStyle(TK.ink3)
            }
        }
    }

    private func filterButton(_ text: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                TKIcon(icon, size: 13).foregroundStyle(TK.ink2)
                Text(text).lineLimit(1).frame(maxWidth: 160, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                TKIcon("chevron-down", size: 12).foregroundStyle(TK.ink3)
            }
            .font(TK.Font.secondaryMedium)
            .padding(.horizontal, 12)
            .tkControlHeight(32)
        }
        .buttonStyle(TKButtonStyle(variant: .secondary, radius: TK.R.lg))
    }

    @ViewBuilder private func pickerList(_ p: Picking) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                switch p {
                case .board:
                    PickRow(title: "All boards", checked: boardFilter.isEmpty) { boardFilter = "" }
                    ForEach(h?.boards ?? []) { b in PickRow(title: b.name, checked: boardFilter == b.id) { boardFilter = b.id } }
                case .priority:
                    PickRow(title: "Any priority", checked: priorityFilter.isEmpty) { priorityFilter = "" }
                    ForEach(Theme.priorities.filter { $0.value != "none" }, id: \.value) { pr in
                        PickRow(title: pr.label, dot: TK.priority(pr.value).dot, checked: priorityFilter == pr.value) { priorityFilter = pr.value }
                    }
                case .sort:
                    ForEach(Self.sorts, id: \.0) { o in PickRow(title: o.1, checked: sort == o.0) { sort = o.0 } }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 20)
        }
        .frame(maxHeight: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A choice in a picker sheet; picking it closes the sheet.
private struct PickRow: View {
    let title: String
    var dot: Color? = nil
    let checked: Bool
    let pick: () -> Void
    @Environment(\.tkDismiss) private var dismiss

    var body: some View {
        Button {
            Haptics.select()
            pick()
            dismiss()
        } label: {
            HStack(spacing: 12) {
                if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Text(title).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(2)
                Spacer(minLength: 8)
                if checked { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle())
        .accessibilityAddTraits(checked ? .isSelected : [])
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
        HStack(spacing: 12) {
            Button(action: onToggle) {
                TKCheckbox(on: task.done)
                    .frame(width: 32, height: 32)
                    .tkHitArea(6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.done ? "Mark not done" : "Mark done")
            .accessibilityIdentifier("task.check.\(task.key)")
            Button { router.openTask(task.key) } label: {
                Group {
                    if dense {
                        HStack(spacing: 8) {
                            title
                            Spacer(minLength: 8)
                            ForEach(tags.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) }
                            trailing
                        }
                    } else {
                        // Details start under the title, on the left (labels, then date, key and person).
                        VStack(alignment: .leading, spacing: 8) {
                            title
                            // Wraps onto a second line rather than cutting a label short.
                            FlowLayout(spacing: 8, lineSpacing: 6) {
                                ForEach(tags.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone).fixedSize() }
                                trailing.fixedSize()
                            }
                            .padding(.leading, task.priority != "none" ? 15 : 0)
                        }
                    }
                }
                // The whole row beside the checkbox opens the task, padding and gaps included. The
                // block sits in the middle of the card: equal space above and below, checkbox centred on it.
                .padding(.vertical, dense ? 8 : 14)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .tkZoomSource(task.key)
            .accessibilityIdentifier("task.row.\(task.key)")
        }
        .padding(.leading, 12)
        .contentShape(Rectangle())
    }

    private var title: some View {
        HStack(spacing: 8) {
            if task.priority != "none" {
                Circle().fill(TK.priority(task.priority).dot).frame(width: 7, height: 7)
                    .accessibilityLabel("\(task.priority.capitalized) priority")
            }
            Text(task.title)
                .font(TK.Font.secondary)
                .foregroundStyle(task.done ? TK.ink3 : TK.ink)
                .strikethrough(task.done, color: TK.ink3)
                .lineLimit(dense ? 1 : 2)
                .multilineTextAlignment(.leading)
        }
    }

    private var trailing: some View {
        HStack(spacing: 8) {
            if let due = task.dueDate { TKDueBadge(due: due, today: today, done: task.done) }
            // A subtask shows its parent instead of a number of its own.
            if let parent = task.parent {
                Text("in \(parent.title)").font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
            } else {
                Text(task.key).font(TK.Font.meta.monospacedDigit()).foregroundStyle(TK.ink3).fixedSize()
            }
            if let first = task.assignees.first { Avatar(name: first, size: 22) }
        }
    }
}
