import SwiftUI

/// What a number on Home opens.
struct HomeTaskSet: Identifiable { let id = UUID(); let title: String; let ids: [String] }

/// The task list behind a number (HomeExtras.jsx `TaskListDialog`): what needs attention first,
/// search for longer lists, and grouping by board.
struct HomeTaskListDialog: View {
    let set: HomeTaskSet
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    @State private var group = "none"
    @State private var menus = WorkMenuState()

    static func sorted(_ tasks: [Doc]) -> [Doc] {
        let rank = { (t: Doc) in ["urgent": 0, "high": 1, "medium": 2, "low": 3][t.string("priority")] ?? 4 }
        let key = { (t: Doc) in (t.bool("done") ? 1 : 0, t.str("dueDate").flatMap { $0.isEmpty ? nil : $0 } ?? "9999", rank(t)) }
        return tasks.stableSorted { key($0) < key($1) }
    }

    var body: some View {
        let s = engine.state
        let tasks = set.ids.compactMap { s.tasks[$0] }
        let name = { (t: Doc) in s.boards[t.string("boardId")]?.string("name") ?? "" }
        let words = q.lowercased().split(whereSeparator: \.isWhitespace)
        let list = Self.sorted(tasks.filter { t in
            let hay = (t.string("title") + " " + t.string("key") + " " + name(t)).lowercased()
            return words.allSatisfy { hay.contains($0) }
        })
        let boards = Set(tasks.map { $0.string("boardId") }).count
        let overdue = tasks.count { !$0.bool("done") && dueInfo($0)?.status == "overdue" }
        let done = tasks.count { $0.bool("done") }
        TKDialog(set.title, large: true) {
            FlexWrap(spacing: 8) {
                stat(tasks.count, tasks.count == 1 ? "task" : "tasks")
                stat(boards, boards == 1 ? "board" : "boards")
                if overdue > 0 { stat(overdue, "overdue", danger: true) }
                if done > 0 { stat(done, "done") }
                FlexSpace()
                if boards > 1 { TKSegmented(options: [("none", "All", nil), ("board", "By board", nil)], selection: $group, size: .sm) }
            }
            .padding(.top, -4).padding(.bottom, 16)
            if tasks.count > 6 { TKSearchField(placeholder: "Search \(tasks.count) tasks", text: $q).padding(.bottom, 12) }
            if list.isEmpty {
                VStack(spacing: 8) {
                    TKIcon("circle-check", size: 22).foregroundStyle(TK.textTertiary)
                    Text(tasks.isEmpty ? "No tasks here." : "No task matches “\(q.trimmingCharacters(in: .whitespaces))”.").workFont(.bodySm).foregroundStyle(TK.textSecondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 28)
            } else if group == "board", boards > 1 {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(order(list), id: \.self) { id in
                        let items = list.filter { $0.string("boardId") == id }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                if let b = s.boards[id] { TKBoardIcon(board: b, size: .xs); Text(b.string("name")).workFont(.label).foregroundStyle(TK.textPrimary) }
                                Text("\(items.count)").workFont(.meta).foregroundStyle(TK.textTertiary)
                            }
                            .padding(.vertical, 4).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                            ForEach(items, id: \.id) { row($0) }
                        }
                    }
                }
            } else {
                LazyVStack(spacing: 8) { ForEach(list, id: \.id) { row($0) } }
            }
        }
        .workMenus(menus)
    }

    private func order(_ list: [Doc]) -> [String] {
        list.reduce(into: [String]()) { out, t in if !out.contains(t.string("boardId")) { out.append(t.string("boardId")) } }
    }

    private func row(_ t: Doc) -> some View { HomeTaskLine(task: t) { dismiss(); router.openTask(t.id, engine) } }

    private func stat(_ n: Int, _ label: String, danger: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(n)").monospacedDigit().foregroundStyle(danger ? TK.textDanger : TK.textPrimary)
            Text(label).foregroundStyle(danger ? TK.textDanger : TK.textSecondary)
        }
        .workControl(.labelSm)
        .padding(.vertical, 4).padding(.horizontal, 12)
        .background(danger ? TK.surfaceDangerSubtle : TK.surfaceMuted, in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}

/// A task in a line (`TaskLine`): a round check, title, board and list, then priority, due and people.
struct HomeTaskLine: View {
    let task: Doc
    let open: () -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state
        let done = task.bool("done"), title = task.string("title")
        let board = s.boards[task.string("boardId")]
        let people = task.strings("assigneeIds").compactMap { s.users[$0] }
        let priority = TKPriority(task.str("priority"))
        HStack(spacing: 12) {
            Button { engine.toggleDone(task.id, toasts: toasts) } label: {
                Circle().fill(done ? TK.textSuccess : TK.surfaceDefault)
                    .overlay(Circle().strokeBorder(done ? TK.textSuccess : TK.borderStrong, lineWidth: 1.5))
                    .overlay { if done { TKIcon("check", size: 12, strokeWidth: 2).foregroundStyle(TK.surfaceDefault) } }
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityLabel(Text(done ? "Mark \(title) not done" : "Mark \(title) done"))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).workFont(.control(13), line: 1.3).foregroundStyle(done ? TK.textTertiary : TK.textPrimary)
                    .opensForVoiceOver(open)
                HStack(spacing: 8) {
                    if let board { TKBoardIcon(board: board, size: .xs) }
                    Text(WorkText.join([board?.string("name"), s.lists[task.string("listId")]?.string("name"), WorkText.keyOrParent(s, task)]))
                        .workFont(.meta).foregroundStyle(TK.textTertiary)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if priority != .none { Circle().fill(priority.color).frame(width: 7, height: 7).accessibilityLabel(Text(priority.label + " priority")) }
            if let due = dueInfo(task) { TKDueBadge(date: due.label, status: due.status, size: .sm).fixedSize() }
            else { Text("No date").workFont(.meta).foregroundStyle(TK.textTertiary).fixedSize() }
            if people.isEmpty {
                TKIcon("user", size: 11).foregroundStyle(TK.textTertiary).frame(width: 22, height: 22)
                    .overlay(Circle().strokeBorder(TK.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [2, 2])))
                    .accessibilityElement().accessibilityLabel(Text("No one assigned"))
            } else {
                TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 3, size: .xs)
            }
        }
        .padding(12)
        .background(TK.row, in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open"), open)
        .workTaskMenu(task.id)
    }
}
