import SwiftUI
import TaskeniKit

/// The tasks behind a number.
struct TeamTaskList: Identifiable {
    let id = UUID()
    let title: String
    let ids: [String]

    init(_ title: String, _ tasks: [TeamTask]) { self.title = title; ids = tasks.map(\.id) }
}

extension EnvironmentValues {
    /// Rows inside a `TeamPagedSheet` close it before they open a page.
    @Entry var inTeamSheet = false
}

extension View {
    /// Shows the tasks behind a number (`TaskListDialog`). `closing`: a dialog under it that closes
    /// too when one of its tasks opens.
    func teamTasks(_ item: Binding<TeamTaskList?>, closing: DismissAction? = nil) -> some View {
        sheet(item: item) { TeamTasksSheet(list: $0, under: closing) }
    }
}

/// `TaskListDialog` (HomeExtras.jsx): counts, All or By board, search for longer lists, and one line
/// per task, most urgent first.
struct TeamTasksSheet: View {
    let list: TeamTaskList
    var under: DismissAction?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var grouped = false

    var body: some View {
        let s = engine.state, today = T.todayISO()
        // Read live, so ticking one off shows here too.
        let tasks = list.ids.compactMap { s.tasks[$0].map(TeamTask.init) }
        let words = query.teamWords
        let name = { (id: String) in s.boards[id]?.string("name") ?? "" }
        let shown = tasks.filter { t in
            let hay = (t.title + " " + t.key + " " + name(t.boardId)).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }.teamSorted(TeamTask.attention)
        let boards = Set(tasks.map(\.boardId)).count
        let overdue = tasks.count { !$0.done && ($0.due.map { $0 < today } ?? false) }
        let done = tasks.count(where: \.done)
        TKDialog(list.title, large: true) {
            TeamFlex(spacing: 8) {
                stat(tasks.count, tasks.count == 1 ? "task" : "tasks")
                stat(boards, boards == 1 ? "board" : "boards")
                if overdue > 0 { stat(overdue, "overdue", danger: true) }
                if done > 0 { stat(done, "done") }
                if boards > 1 {
                    TKSegmented(options: [(false, "All", nil), (true, "By board", nil)], selection: $grouped, size: .sm).teamFlex(trailing: true)
                }
            }
            .padding(.bottom, 16)
            if tasks.count > 6 { TKSearchField(placeholder: "Search \(tasks.count) tasks", text: $query).padding(.bottom, 12) }
            if shown.isEmpty {
                VStack(spacing: 8) {
                    TKIcon("circle-check", size: 22).foregroundStyle(TK.textTertiary)
                    Text(tasks.isEmpty ? "No tasks here." : "No task matches “\(query.trimmingCharacters(in: .whitespaces))”.").tkLine(.bodySm).foregroundStyle(TK.textSecondary)
                }
                .padding(.vertical, 28).frame(maxWidth: .infinity)
            } else if grouped && boards > 1 {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(order(shown), id: \.self) { id in
                        let items = shown.filter { $0.boardId == id }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                TKBoardIcon(board: s.boards[id] ?? ["id": .string(id)], size: .xs)
                                Text(name(id)).tkLine(.label).foregroundStyle(TK.textPrimary)
                                TeamMeta("\(items.count)")
                            }
                            .padding(.vertical, 4).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                            ForEach(items) { line($0) }
                        }
                    }
                }
            } else {
                LazyVStack(spacing: 8) { ForEach(shown) { line($0) } }
            }
        }
    }

    private func order(_ ts: [TeamTask]) -> [String] {
        var seen = Set<String>()
        return ts.map(\.boardId).filter { seen.insert($0).inserted }
    }

    private func line(_ t: TeamTask) -> some View {
        TeamTaskLine(task: t) { if let under { under() } else { dismiss() }; router.go(.task(t.id)) }
    }

    private func stat(_ n: Int, _ label: String, danger: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(n)").monospacedDigit().foregroundStyle(danger ? TK.textDanger : TK.textPrimary)
            Text(label).foregroundStyle(danger ? TK.textDanger : TK.textSecondary)
        }
        .tkLine(.labelSm).padding(.horizontal, 12).padding(.vertical, 4)
        .background(danger ? TK.surfaceDangerSubtle : TK.surfaceMuted, in: .rect(cornerRadius: 8))
        .fixedSize().accessibilityElement(children: .combine)
    }
}

/// `TaskLine`: a round tick, the title over its board, list and key, then priority, date and people.
struct TeamTaskLine: View {
    let task: TeamTask
    let open: () -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state, t = task
        let due = s.tasks[t.id].flatMap { dueInfo($0) }
        let people = t.assigneeIds.compactMap { id in s.users[id].map { (name: $0.string("name"), avatar: $0.str("avatar"), color: $0.str("color")) } }
        let board = s.boards[t.boardId]
        let parent = t.parentId.flatMap { s.tasks[$0] }.map { "in " + $0.string("title", "Untitled task") }
        let place = [board?.string("name"), s.lists[t.listId]?.string("name"), parent ?? t.key].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 12) {
            Button { engine.toggleDone(t.id, toasts: toasts) } label: {
                ZStack {
                    Circle().fill(t.done ? TK.textSuccess : TK.surfaceDefault)
                    Circle().strokeBorder(t.done ? TK.textSuccess : TK.borderStrong, lineWidth: 1.5)
                    if t.done { TKIcon("check", size: 12).foregroundStyle(.white) }
                }
                .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityLabel(Text(t.done ? "Mark \(t.title) not done" : "Mark \(t.title) done"))
            Button(action: open) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).tkLine(TKType.label.with(size: 13)).foregroundStyle(t.done ? TK.textTertiary : TK.textPrimary)
                        HStack(spacing: 8) {
                            if let board { TKBoardIcon(board: board, size: .xs) }
                            TeamMeta(place)
                        }
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    let p = TKPriority(t.priority)
                    if p != .none { Circle().fill(p.color).frame(width: 7, height: 7).accessibilityLabel(Text("\(p.label) priority")) }
                    if let due { TKDueBadge(date: due.label, status: due.status, size: .sm).fixedSize() } else { TeamMeta("No date").fixedSize() }
                    if people.isEmpty {
                        TKIcon("user", size: 11).foregroundStyle(TK.textTertiary).frame(width: 22, height: 22)
                            .overlay(Circle().strokeBorder(TK.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [2.5, 2])))
                            .accessibilityElement().accessibilityLabel(Text("No one assigned"))
                    } else {
                        TKAvatarGroup(people: people, max: 3, size: .xs)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(12).teamRow(6)
        .teamTaskMenu(t.id, open: open)
    }
}

/// `PagedListDialog`: a long list with search, a sort, and 25 rows at a time. A row can open the
/// tasks behind it.
struct TeamPagedSheet<Item: Identifiable, Row: View>: View {
    let title: String
    var description: String?
    let items: [Item]
    let noun: String
    let text: (Item) -> String
    let sorts: [TeamSort<Item>]
    @ViewBuilder let row: (Item, @escaping (String, [TeamTask]) -> Void) -> Row
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var sort = ""
    @State private var limit = 25
    @State private var tasks: TeamTaskList?

    var body: some View {
        let words = query.teamWords
        let found = items.filter { it in let hay = text(it).lowercased(); return words.allSatisfy { hay.contains($0) } }
        let by = sorts.first { $0.value == sort } ?? sorts.first
        let list = by.map { found.teamSorted($0.cmp) } ?? found
        TKDialog(title, description: description, large: true) {
            HStack(spacing: 8) {
                TKSearchField(placeholder: "Search \(items.count) \(noun)", text: $query)
                if sorts.count > 1 {
                    TeamSelect(options: sorts.map { .init(id: $0.value, label: $0.label) }, value: by?.value, label: "Sort by", size: .md) { sort = $0; limit = 25 }
                        .frame(width: 170)
                }
            }
            .padding(.bottom, 12)
            TeamMeta(list.isEmpty ? "Nothing matches “\(query.trimmingCharacters(in: .whitespaces))”."
                     : "Showing \(TeamMath.grouped(min(limit, list.count))) of \(TeamMath.grouped(list.count))" + (words.isEmpty ? "" : " matching"))
                .padding(.bottom, 8)
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(list.prefix(limit)) { it in row(it) { title, ts in tasks = TeamTaskList(title, ts) } }
            }
            if list.count > limit {
                TKButton("Show \(min(25, list.count - limit)) more", variant: .secondary, size: .sm) { limit += 25 }
                    .padding(.vertical, 8).frame(maxWidth: .infinity)
            }
        }
        .onChange(of: query) { limit = 25 }
        .environment(\.inTeamSheet, true)
        .teamTasks($tasks, closing: dismiss)
    }
}

/// "View all 8 people →" under a card's top rows.
struct TeamViewAll: View {
    let count: Int
    let noun: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { Text("View all \(TeamMath.grouped(count)) \(noun)"); TKIcon("arrow-right", size: 14) }
                .tkLine(.control(13)).foregroundStyle(TK.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
    }
}
