import SwiftUI
import TaskeniKit

/// Table view (DS.DataTable on `tableVM`): sortable columns, scrolling sideways on phones.
struct BoardTableView: View {
    let board: Doc
    let tasks: [Doc]
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @State private var sortKey = "list"
    @State private var asc = true

    private let cols: [(String, String, CGFloat)] = [("title", "Task", 280), ("list", "List", 140), ("assignee", "Assignee", 160),
                                                    ("priority", "Priority", 110), ("due", "Due", 120), ("labels", "Labels", 180)]

    var body: some View {
        let s = engine.state
        let rows = sorted(tasks, s)
        ScrollView(.horizontal) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(cols, id: \.0) { key, label, w in
                        Button { if sortKey == key { asc.toggle() } else { sortKey = key; asc = true } } label: {
                            HStack(spacing: 4) {
                                Text(label)
                                TKIcon(sortKey == key && !asc ? "chevron-up" : "chevron-down", size: 12).opacity(sortKey == key ? 1 : 0.35)
                            }
                            .tkFont(.labelSm).foregroundStyle(sortKey == key ? TK.textPrimary : TK.textTertiary)
                            .frame(width: w, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(TK.surfaceSubtle)
                Rectangle().fill(TK.borderSubtle).frame(height: 1)
                if rows.isEmpty {
                    Text("No tasks match.").tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(rows, id: \.id) { t in
                    let vm = TaskVM(t, in: s)
                    Button { router.go(.task(t.id)) } label: {
                        HStack(spacing: 0) {
                            cell(280) {
                                Text(vm.title).tkFont(.bodySm).foregroundStyle(vm.done ? TK.textTertiary : TK.textPrimary).strikethrough(vm.done).lineLimit(1)
                            }
                            cell(140) { Text(vm.listName).tkFont(.bodySm).foregroundStyle(TK.textSecondary).lineLimit(1) }
                            cell(160) {
                                if let a = vm.assignees.first {
                                    HStack(spacing: 8) { TKAvatar(name: a.name, src: a.avatar, color: a.color, size: .xs); Text(a.name).tkFont(.bodySm).lineLimit(1) }
                                } else { Text("—").tkFont(.bodySm).foregroundStyle(TK.textTertiary) }
                            }
                            cell(110) { if let p = vm.priority { TKPriorityBadge(level: p, size: .sm) } else { Text("—").foregroundStyle(TK.textTertiary).tkFont(.bodySm) } }
                            cell(120) { if let d = vm.due { TKDueBadge(date: d, status: vm.dueStatus, size: .sm) } else { Text("—").foregroundStyle(TK.textTertiary).tkFont(.bodySm) } }
                            cell(180) { HStack(spacing: 4) { ForEach(vm.labels.prefix(2), id: \.id) { TKTag(text: $0.name, tone: $0.tone, size: .sm) } } }
                        }
                        .foregroundStyle(TK.textPrimary)
                    }
                    .buttonStyle(.plain)
                    Rectangle().fill(TK.borderSubtle).frame(height: 1)
                }
            }
        }
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .clipShape(.rect(cornerRadius: 7))
        .tkShadow(.xs)
    }

    private func cell<C: View>(_ w: CGFloat, @ViewBuilder _ c: () -> C) -> some View {
        c().frame(width: w, alignment: .leading).padding(.horizontal, 12).frame(minHeight: 44)
    }

    private func sorted(_ arr: [Doc], _ s: AppState) -> [Doc] {
        let order = board.strings("listOrder")
        let key: (Doc) -> String = { t in
            switch sortKey {
            case "title": t.string("title").lowercased()
            case "assignee": t.strings("assigneeIds").first.flatMap { s.users[$0]?.str("name") } ?? "~"
            case "priority": "\(["urgent": 0, "high": 1, "medium": 2, "low": 3][t.string("priority")] ?? 4)"
            case "due": t.str("dueDate") ?? "9999"
            case "labels": t.strings("labelIds").first ?? "~"
            default: String(format: "%04d-%06d", order.firstIndex(of: t.string("listId")) ?? 999, Int(t.num("order") ?? 0))
            }
        }
        return arr.sorted { asc ? key($0) < key($1) : key($0) > key($1) }
    }
}

/// Calendar view (BoardCalendar.jsx): a month of days with the tasks due on each.
struct BoardCalendarView: View {
    let board: Doc
    let tasks: [Doc]
    @Environment(Router.self) private var router
    @State private var month = Calendar.current.dateComponents([.year, .month], from: Date())
    @State private var quickAddDate: String?

    var body: some View {
        let y = month.year!, m = month.month! - 1
        let days = T.monthGrid(year: y, month: m)
        let today = T.todayISO()
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TKIconButton("chevron-left", label: "Previous month", variant: .secondary, size: .sm) { shift(-1) }
                TKButton("Today", size: .sm) { month = Calendar.current.dateComponents([.year, .month], from: Date()) }
                TKIconButton("chevron-right", label: "Next month", variant: .secondary, size: .sm) { shift(1) }
                Text("\(T.monLong[m]) \(String(y))").tkFont(.label).foregroundStyle(TK.textPrimary).padding(.leading, 8)
            }
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(T.dow, id: \.self) { Text($0).tkFont(.labelSm).foregroundStyle(TK.textTertiary).frame(maxWidth: .infinity).padding(.vertical, 8) }
                }
                .background(TK.surfaceSubtle)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                    ForEach(days, id: \.self) { iso in
                        let inMonth = Calendar.current.component(.month, from: T.fromISO(iso)) == m + 1
                        let due = tasks.filter { $0.str("dueDate") == iso }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(Calendar.current.component(.day, from: T.fromISO(iso)))")
                                .font(.custom(iso == today ? "Geist-SemiBold" : "Geist-Regular", size: 12, relativeTo: .caption))
                                .foregroundStyle(iso == today ? TK.textInverse : inMonth ? TK.textPrimary : TK.textTertiary)
                                .frame(width: 22, height: 22)
                                .background(iso == today ? TK.accent : .clear, in: .circle)
                            ForEach(due.prefix(3), id: \.id) { t in
                                Button { router.go(.task(t.id)) } label: {
                                    Text(t.string("title")).font(.custom("Geist-Medium", size: 10, relativeTo: .caption2))
                                        .lineLimit(1)
                                        .padding(.horizontal, 4).padding(.vertical, 2)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(t.bool("done") ? TK.leaf50 : TKTint.blue.bg, in: .rect(cornerRadius: 3))
                                        .foregroundStyle(t.bool("done") ? TK.leaf700 : TKTint.blue.fg)
                                }
                                .buttonStyle(.plain)
                            }
                            if due.count > 3 { Text("+\(due.count - 3) more").tkFont(.meta).foregroundStyle(TK.textTertiary) }
                            Spacer(minLength: 0)
                        }
                        .padding(4)
                        .frame(minHeight: 84, alignment: .topLeading)
                        .background(inMonth ? TK.surfaceDefault : TK.surfaceSubtle)
                        .overlay(Rectangle().stroke(TK.borderSubtle, lineWidth: 0.5))
                        .contentShape(.rect)
                        .onTapGesture(count: 2) { quickAddDate = iso }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(Text("\(T.fmtWeekdayLong(iso)), \(due.count) due"))
                    }
                }
            }
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
            .clipShape(.rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .tkShadow(.xs)
        }
        .sheet(item: Binding(get: { quickAddDate.map(Ident.init) }, set: { quickAddDate = $0?.id })) { d in
            QuickAddSheet(boardId: board.id, listId: board.strings("listOrder").first, dueDate: d.id)
        }
    }

    private func shift(_ n: Int) {
        var c = month
        let total = c.year! * 12 + (c.month! - 1) + n
        c.year = total / 12; c.month = total % 12 + 1
        month = c
    }
}

/// Timeline view (`timelineVM`): 28 days, a bar per task from its start to its due date.
struct BoardTimelineView: View {
    let board: Doc
    let tasks: [Doc]
    @Environment(Router.self) private var router
    @State private var start = T.addDays(T.todayISO(), -3)

    var body: some View {
        let days = (0..<28).map { T.addDays(start, $0) }
        let end = days.last!
        let today = T.todayISO()
        let rows = tasks.filter { t in
            guard let due = t.str("dueDate") else { return false }
            let s = t.str("startDate") ?? due
            return s <= end && due >= start
        }.sorted { ($0.str("startDate") ?? $0.string("dueDate")) < ($1.str("startDate") ?? $1.string("dueDate")) }
        let undated = tasks.filter { $0.str("dueDate") == nil }.count
        let dayW: CGFloat = 26
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TKIconButton("chevron-left", label: "Earlier", variant: .secondary, size: .sm) { start = T.addDays(start, -7) }
                TKButton("Today", size: .sm) { start = T.addDays(today, -3) }
                TKIconButton("chevron-right", label: "Later", variant: .secondary, size: .sm) { start = T.addDays(start, 7) }
                Text("\(T.fmtShort(start)) – \(T.fmtShort(end))").tkFont(.label).foregroundStyle(TK.textPrimary).padding(.leading, 8)
                Spacer()
                if undated > 0 { Text("\(undated) without dates").tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text("Task").tkFont(.labelSm).foregroundStyle(TK.textTertiary).frame(width: 160, alignment: .leading).padding(.horizontal, 12)
                        ForEach(days, id: \.self) { d in
                            VStack(spacing: 0) {
                                Text(String(T.dow[T.weekday(d)].prefix(1))).tkFont(.meta).foregroundStyle(TK.textTertiary)
                                Text("\(Calendar.current.component(.day, from: T.fromISO(d)))")
                                    .font(.custom("Geist-Medium", size: 12, relativeTo: .caption)).foregroundStyle(d == today ? TK.textDanger : TK.textPrimary)
                            }
                            .frame(width: dayW).padding(.vertical, 8)
                            .background(d == today ? TK.surfaceDangerSubtle : .clear)
                        }
                    }
                    .background(TK.surfaceSubtle)
                    if rows.isEmpty {
                        Text("No tasks with dates in this range. Add a start or due date to a task to see it here.")
                            .tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(28)
                    }
                    ForEach(rows, id: \.id) { t in
                        let s0 = max(t.str("startDate") ?? t.string("dueDate"), start), e0 = min(t.string("dueDate"), end)
                        let a = days.firstIndex(of: s0) ?? 0, b = days.firstIndex(of: e0) ?? 27
                        HStack(spacing: 0) {
                            Button { router.go(.task(t.id)) } label: {
                                Text(t.string("title")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                                    .frame(width: 160, alignment: .leading).padding(.horizontal, 12)
                            }
                            .buttonStyle(.plain)
                            ZStack(alignment: .leading) {
                                Color.clear.frame(width: dayW * 28, height: 40)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(t.bool("done") ? TK.stateSuccess : TK.stateInfo)
                                    .frame(width: max(10, dayW * CGFloat(b - a + 1) - 4), height: 24)
                                    .offset(x: dayW * CGFloat(a) + 2)
                                    .onTapGesture { router.go(.task(t.id)) }
                            }
                        }
                        Rectangle().fill(TK.borderSubtle).frame(height: 1)
                    }
                }
            }
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .clipShape(.rect(cornerRadius: 7))
            .tkShadow(.xs)
        }
    }
}

/// Guide view (BoardGuide.jsx): the board's Markdown guide, editable.
struct BoardGuideView: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @State private var editing = false
    @State private var draft = ""

    var body: some View {
        let text = board.string("guide")
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("BOARD GUIDE").tkFont(.section).foregroundStyle(TK.textPrimary)
                Spacer()
                if editing {
                    TKButton("Cancel", variant: .subtle, size: .sm) { editing = false }
                    TKButton("Save", variant: .primary, size: .sm) { engine.patchBoard(board.id, ["guide": .string(draft)]); editing = false }
                } else {
                    TKButton(text.isEmpty ? "Write a guide" : "Edit", icon: "pencil", size: .sm) { draft = text; editing = true }
                }
            }
            if editing {
                TextEditor(text: $draft).font(.custom("Geist-Regular", size: 14, relativeTo: .body))
                    .frame(minHeight: 320).padding(8)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
            } else if text.isEmpty {
                TKEmptyState(icon: "book-open", title: "No guide yet", description: "One page on how this board works: what each list means, who does what, and when a task is done.")
            } else {
                Text((try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text))
                    .tkFont(.body).foregroundStyle(TK.textPrimary).tint(TK.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .tkCard(shadow: .xs)
    }
}
