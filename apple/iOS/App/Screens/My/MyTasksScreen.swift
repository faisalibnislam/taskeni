import SwiftUI

/// My tasks (generated/ScrMy.jsx + controller.jsx `myVM`): filters, sort, and the tasks assigned
/// to me grouped by when they're due, or as an agenda of the days around today.
struct MyTasksScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var view = "list"
    @State private var boardFilter: [String] = []
    @State private var priorityFilter: [String] = []
    @State private var sort = "due"

    var body: some View {
        let s = engine.state
        let today = T.todayISO()
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        var mine = T.visibleTasks(s, s.userId).filter {
            $0.strings("assigneeIds").contains(s.userId) && ($0.str("snoozedUntil") ?? "") <= today
        }
        if !boardFilter.isEmpty { mine = mine.filter { boardFilter.contains($0.string("boardId")) } }
        if !priorityFilter.isEmpty { mine = mine.filter { priorityFilter.contains($0.string("priority", "none")) } }
        let open = mine.filter { !$0.bool("done") }
        let groups: [(String, [Doc])] = [
            ("Overdue", Self.sorted(open.filter { ($0.str("dueDate").map { $0 < today }) ?? false }, sort, order: s.taskOrder)),
            ("Today", Self.sorted(open.filter { $0.str("dueDate") == today }, sort, order: s.taskOrder)),
            ("Upcoming", Self.sorted(open.filter { ($0.str("dueDate").map { $0 > today }) ?? false }, sort, order: s.taskOrder)),
            ("No due date", Self.sorted(open.filter { ($0.str("dueDate") ?? "").isEmpty }, sort, order: s.taskOrder)),
            ("Completed", mine.filter { $0.bool("done") }.sorted { ($0.num("completedAt") ?? 0) > ($1.num("completedAt") ?? 0) }),
        ].filter { !$0.1.isEmpty }
        let filtered = !boardFilter.isEmpty || !priorityFilter.isEmpty

        return Page {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ASSIGNED TO YOU ACROSS \(boards.count) \(boards.count == 1 ? "BOARD" : "BOARDS")")
                        .tkFont(.eyebrow).foregroundStyle(TK.textTertiary).lineLimit(1).fixedSize()
                    Text("My tasks").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary)
                }
                Spacer(minLength: 0)
                TKSegmented(options: [("list", "List", nil), ("calendar", "Calendar", nil)], selection: $view)
            }
            .padding(.bottom, 20)

            FlowRow(spacing: 12) {
                TKMultiSelect(placeholder: "All boards", options: boards.map { ($0.id, $0.string("name")) }, selection: $boardFilter)
                    .frame(width: 220)
                TKMultiSelect(placeholder: "Any priority", options: TKPriority.allCases.map { ($0.rawValue, $0.label) }, selection: $priorityFilter)
                    .frame(width: 200)
                TKSortMenu(options: [("due", "Due date"), ("priority", "Priority"), ("title", "Title"), ("updated", "Recently updated"), ("created", "Newest first")],
                           selection: $sort)
                    .padding(.vertical, 4)
                if filtered {
                    TKButton("Clear filters", icon: "x", variant: .subtle, size: .sm) { boardFilter = []; priorityFilter = [] }
                }
            }
            HStack {
                Spacer()
                Text("\(open.count) open · \(mine.count - open.count) completed").tkFont(.meta).foregroundStyle(TK.textTertiary)
            }
            .padding(.top, 4)
            .padding(.bottom, 16)

            if view == "list" {
                if groups.isEmpty {
                    TKEmptyState(icon: "circle-check", title: filtered ? "No tasks match those filters" : "Nothing is assigned to you",
                                 description: filtered ? "Clear a filter to widen the results." : "When a teammate assigns you a task it shows up here, grouped by when it is due.",
                                 big: true)
                        .padding(.vertical, 40).padding(.horizontal, 20)
                        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(groups, id: \.0) { title, rows in
                        section(title, count: "\(rows.count)", rows: rows, in: s)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(-7..<28, id: \.self) { i in
                        let iso = T.addDays(today, i)
                        let rows = mine.filter { t in
                            guard let due = t.str("dueDate") else { return false }
                            if let start = t.str("startDate") { return iso >= start && iso <= due }
                            return due == iso
                        }
                        if !rows.isEmpty {
                            section(iso == today ? "Today · " + T.fmtLong(iso) : T.fmtWeekdayLong(iso),
                                    count: "\(rows.count) \(rows.count == 1 ? "task" : "tasks")", rows: rows, in: s, dayStyle: true)
                        }
                    }
                }
            }
        }
    }

    private func section(_ title: String, count: String, rows: [Doc], in s: AppState, dayStyle: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: dayStyle ? 8 : 12) {
                Text(title)
                    .font(dayStyle ? .custom("Geist-Medium", size: 13, relativeTo: .subheadline) : TKType.label.font)
                    .foregroundStyle(dayStyle ? TK.textPrimary : TK.textSecondary)
                Text(count).tkFont(dayStyle ? .meta : .labelSm).foregroundStyle(TK.textTertiary)
            }
            .padding(.bottom, dayStyle ? 8 : 12)
            .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, t in
                    TKTaskRow(task: TaskVM(t, in: s)) {
                        engine.toggleDone(t.id, toasts: toasts)
                    } onOpen: {
                        router.open(path: "/b/\(t.string("boardId"))/t/\(t.id)")
                    }
                    if i < rows.count - 1 { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                }
            }
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .clipShape(.rect(cornerRadius: 7))
            .tkShadow(.xs)
        }
    }

    /// `sortTasks` (controller.jsx).
    static func sorted(_ arr: [Doc], _ key: String, order: [String: Int] = [:]) -> [Doc] {
        let arr = arr.sorted { (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max) }
        let rank = { (t: Doc) in ["urgent": 0, "high": 1, "medium": 2, "low": 3][t.string("priority")] ?? 4 }
        let byDue = { (x: Doc, y: Doc) -> Bool in
            let a = x.str("dueDate") ?? "9999", b = y.str("dueDate") ?? "9999"
            return a != b ? a < b : (x.str("dueTime") ?? "") < (y.str("dueTime") ?? "")
        }
        switch key {
        case "priority": return arr.sorted { rank($0) != rank($1) ? rank($0) < rank($1) : byDue($0, $1) }
        case "title": return arr.sorted { $0.string("title").localizedCompare($1.string("title")) == .orderedAscending }
        case "updated": return arr.sorted { ($0.num("updatedAt") ?? 0) > ($1.num("updatedAt") ?? 0) }
        case "created": return arr.sorted { ($0.num("createdAt") ?? 0) > ($1.num("createdAt") ?? 0) }
        default: return arr.sorted(by: byDue)
        }
    }
}

/// The page title (type-title-lg: 18 on phones up to 30 on wide screens, tracking-display).
enum PageTitle {
    static func type(_ width: CGFloat) -> TKType {
        TKType(size: min(30, max(18, width * 0.014 + 12)), weight: .light, lineHeight: 1.1, tracking: -0.055, relativeTo: .title)
    }
}
