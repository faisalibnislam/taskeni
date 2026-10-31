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
        List {
            if let error = state.homeError, h == nil {
                TKEmptyState(icon: "cloud-off", title: "Couldn't load your work", message: error, actionTitle: "Try again") {
                    Task { await state.refreshHome() }
                }
                .listRowBackground(Color.clear)
            } else if h == nil {
                Section {
                    ForEach(0..<6, id: \.self) { _ in
                        HStack(spacing: 12) { TKSkeleton(width: 22, height: 22, radius: 11); TKSkeleton(height: 12); TKSkeleton(width: 48, height: 10) }
                            .padding(.vertical, 8)
                    }
                }
                .listRowBackground(TK.surface)
            } else if groups.isEmpty {
                TKEmptyState(icon: "circle-check", title: filtered ? "No tasks match" : "Nothing assigned to you",
                             message: filtered ? "Try another board or priority." : "Tasks assigned to you show up here, overdue first.",
                             actionTitle: filtered ? "Clear filters" : nil) { clearFilters() }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(groups, id: \.title) { g in
                    Section {
                        ForEach(g.tasks) { t in
                            MyTaskRow(task: t, today: state.today) { state.toggleDone(t) }
                                .taskActions(t, state: state, swipes: false)
                                .listRowBackground(TK.surface)
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowSeparatorTint(TK.borderSubtle)
                                .alignmentGuide(.listRowSeparatorLeading) { _ in 34 }
                        }
                    } header: {
                        GroupHeader(title: g.title, count: g.tasks.count, tone: g.dot)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .refreshable { await state.refreshHome() }
        .tkSubtitle(subtitle)
        .tkRootPage("My Tasks")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { filterMenu }
        }
        .task { if state.home == nil { await state.refreshHome() } }
    }

    private var filtered: Bool { !boardFilter.isEmpty || !priorityFilter.isEmpty }

    private func clearFilters() { boardFilter = ""; priorityFilter = "" }

    /// "11 open · 2 completed", or what the list is narrowed to.
    private var subtitle: String {
        var parts: [String] = []
        if let b = h?.boards.first(where: { $0.id == boardFilter }) { parts.append(b.name) }
        if let p = Theme.priorities.first(where: { $0.value == priorityFilter && !priorityFilter.isEmpty }) { parts.append(p.label) }
        if !parts.isEmpty { return parts.joined(separator: " · ") + " · \(all.count) open" }
        guard let c = h?.counts else { return "" }
        return "\(c.overdue + c.today + c.upcoming + c.later) open · \(c.assignedDone ?? c.doneToday) completed"
    }

    /// Board, priority and sort in one native menu; the icon fills while a filter is on.
    private var filterMenu: some View {
        Menu {
            Picker("Board", selection: $boardFilter) {
                Text("All Boards").tag("")
                ForEach(h?.boards ?? []) { b in Text(b.name).tag(b.id) }
            }
            .pickerStyle(.menu)
            Picker("Priority", selection: $priorityFilter) {
                Text("Any Priority").tag("")
                ForEach(Theme.priorities.filter { $0.value != "none" }, id: \.value) { p in Text(p.label).tag(p.value) }
            }
            .pickerStyle(.menu)
            Picker("Sort By", selection: $sort) {
                ForEach(Self.sorts, id: \.0) { o in Text(o.1).tag(o.0) }
            }
            .pickerStyle(.menu)
            if filtered {
                Divider()
                Button("Clear Filters", systemImage: "xmark.circle", action: clearFilters)
            }
        } label: {
            Label("Filter and Sort", systemImage: filtered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityIdentifier("myTasks.filter")
    }
}

/// A group's heading in a task list: a small status dot, the name and the count.
struct GroupHeader: View {
    let title: String
    let count: Int
    var tone: Color = TK.stateNeutral
    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(tone).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(title).font(TK.Font.footnoteMedium).foregroundStyle(TK.ink)
            Text("\(count)").font(TK.Font.footnote.monospacedDigit()).foregroundStyle(TK.ink3)
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One task in a list (My tasks, Home's Up next, Search): the completion circle, the title, then a
/// quiet line with the due date (in words, coloured only when it needs attention), the board and a
/// label; the priority as a small flag. The circle and the rest are separate buttons, side by side.
struct MyTaskRow: View {
    let task: TaskSummary
    let today: String
    /// Kept for callers; rows read the same on iPhone and iPad.
    var dense = false
    var showsBoard = true
    var onToggle: () -> Void
    @Environment(Router.self) private var router

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Button(action: onToggle) {
                CompletionCircle(done: task.done)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -10)
            .padding(.top, -10)
            .accessibilityLabel(task.done ? "Mark not done" : "Mark done")
            .accessibilityIdentifier("task.complete.\(task.key)")
            Button { router.openTask(task.key) } label: {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(task.title)
                            .font(TK.Font.body)
                            .foregroundStyle(task.done ? TK.ink3 : TK.ink)
                            .strikethrough(task.done, color: TK.ink3)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        meta
                    }
                    Spacer(minLength: 4)
                    if let flag = PriorityGlyph(task.priority) { flag.padding(.top, 3) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("task.open.\(task.key)")
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }

    private var meta: some View {
        let due = task.dueDate.map { DueWords($0, time: task.dueTime, today: today, done: task.done) }
        let label = (task.labelTags?.first?.name) ?? task.labels.first
        let dueText = due.map { Text($0.text).foregroundStyle($0.tint) } ?? Text("")
        let gap = Text(due != nil && (showsBoard || label != nil) ? "  ·  " : "").foregroundStyle(TK.ink3)
        let board = Text(showsBoard ? task.board : "").foregroundStyle(TK.ink2)
        let tag = Text(label.map { (showsBoard ? "  ·  " : "") + $0 } ?? "").foregroundStyle(TK.ink3)
        return Text("\(dueText)\(gap)\(board)\(tag)")
        .font(TK.Font.subheadline)
        .lineLimit(2)
    }
}

/// The round completion control (22pt drawn, 44pt to touch where it's used).
struct CompletionCircle: View {
    let done: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(done ? Color.clear : TK.borderStrong, lineWidth: 1.5)
            if done {
                Circle().fill(TK.accent)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(TK.onAccent)
            }
        }
        .frame(width: 22, height: 22)
        .tkAnimation(TK.Motion.fast, value: done)
        .accessibilityHidden(true)
    }
}

/// A due date in words for lists: "2 days late", "Today, 3 PM", "Tomorrow", "Fri", "Nov 14".
/// Colour only where it needs attention (late, today); the words carry the meaning on their own.
struct DueWords {
    let text: String
    let tint: Color

    init(_ due: String, time: String? = nil, today: String, done: Bool = false) {
        let d = DueText.days(from: today, to: due) ?? 0
        let t = DueText.time(time).map { ", " + $0 } ?? ""
        if done { text = DueLook.short(due); tint = TK.ink3; return }
        switch d {
        case ..<(-1): text = "\(-d) days late"; tint = TK.danger
        case -1: text = "1 day late"; tint = TK.danger
        case 0: text = "Today" + t; tint = TK.warning
        case 1: text = "Tomorrow" + t; tint = TK.ink2
        case 2...6:
            text = (DueText.date(due)?.formatted(.dateTime.weekday(.wide)) ?? DueLook.short(due)) + t; tint = TK.ink2
        default: text = DueLook.short(due); tint = TK.ink2
        }
    }
}

/// A small flag in the priority's colour, named for VoiceOver; nothing for "No priority".
struct PriorityGlyph: View {
    let priority: String
    init?(_ p: String) {
        guard ["urgent", "high", "medium", "low"].contains(p) else { return nil }
        priority = p
    }
    var body: some View {
        Image(systemName: priority == "urgent" ? "exclamationmark.2" : "flag.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(TK.priority(priority).dot)
            .accessibilityLabel("\(priority.capitalized) priority")
    }
}
