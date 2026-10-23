import SwiftUI
import TaskeniKit

/// Table view: one row per task. The title column stays put; the rest (list, people, due, start,
/// priority, labels, checklist, key) scroll sideways. Sort from the menu at the top left.
struct BoardTableView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var sort: Sort = .list

    enum Sort: String, CaseIterable, Identifiable {
        case list = "List", due = "Due date", priority = "Priority", title = "Title", recent = "Newest"
        var id: String { rawValue }
    }

    private let rowHeight: CGFloat = 50
    private let headerHeight: CGFloat = 40
    private let columns: [(String, CGFloat)] = [("List", 120), ("Assignees", 110), ("Due", 104), ("Start", 96), ("Priority", 96), ("Labels", 150), ("Checklist", 88), ("Key", 84)]

    var body: some View {
        let rows = sorted(store.visibleTasks)
        let titleWidth: CGFloat = hSize == .regular ? 300 : 170
        if rows.isEmpty {
            EmptyState(icon: "tablecells", title: store.filtersActive || !store.search.isEmpty ? "No matching tasks" : "No tasks yet",
                       message: store.filtersActive ? "Try clearing the filters." : "Add a task with the + button.", actionTitle: nil, action: nil)
        } else {
            ScrollView(.vertical) {
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Menu {
                            Picker("Sort by", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue).tag($0) } }
                        } label: {
                            HStack(spacing: 4) {
                                Text("Title").font(.geist(.caption).weight(.semibold))
                                Image(systemName: "arrow.up.arrow.down").font(.geist(.caption2).weight(.semibold))
                                Text(sort == .title ? "" : "· \(sort.rawValue)").font(.geist(.caption2))
                            }
                            .foregroundStyle(Theme.ink2)
                            .frame(height: headerHeight)
                        }
                        .plainMenu()
                        .accessibilityLabel("Sort by \(sort.rawValue)")
                        ForEach(rows) { task in
                            NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                                HStack(spacing: 10) {
                                    CheckCircle(done: task.done, size: 20) { store.setDone(task.id, !task.done) }
                                    Text(task.title)
                                        .font(.geist(.subheadline))
                                        .foregroundStyle(task.done ? Theme.ink3 : Theme.ink)
                                        .strikethrough(task.done, color: Theme.ink3)
                                        .lineLimit(2)
                                    Spacer(minLength: 0)
                                }
                                .frame(width: titleWidth - 16, height: rowHeight, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu { BoardTaskMenu(task: task, store: store) }
                            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5) }
                        }
                    }
                    .padding(.leading, 16)
                    .frame(width: titleWidth, alignment: .leading)
                    .background(Theme.card)
                    .overlay(alignment: .trailing) { Rectangle().fill(Theme.line).frame(width: 1) }
                    .zIndex(1)

                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 0) {
                                ForEach(columns, id: \.0) { c in
                                    Text(c.0).font(.geist(.caption).weight(.semibold)).foregroundStyle(Theme.ink2)
                                        .frame(width: c.1, height: headerHeight, alignment: .leading)
                                        .padding(.leading, 12)
                                }
                            }
                            ForEach(rows) { task in
                                HStack(spacing: 0) { cells(task) }
                                    .frame(height: rowHeight)
                                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5) }
                            }
                        }
                        .padding(.trailing, 16)
                    }
                    .scrollIndicators(.hidden)
                }
                // As on the web: the table on a white panel.
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Web.borderSubtle))
                .padding(.horizontal, hSize == .regular ? 32 : 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
    }

    @ViewBuilder
    private func cells(_ t: BoardTask) -> some View {
        cell(columns[0].1) { Text(store.listName(t.listId)).font(.geist(.footnote)).foregroundStyle(Theme.ink2).lineLimit(1) }
        cell(columns[1].1) {
            let people = store.people(t.assigneeIds)
            if people.isEmpty { dash } else { AvatarStack(names: people.map(\.name), people: people, size: 22) }
        }
        cell(columns[2].1) { if let d = t.dueDate { DueChip(due: d, time: t.dueTime, today: store.today, done: t.done) } else { dash } }
        cell(columns[3].1) { if let s = t.startDate { Text(DueText.label(s, today: store.today)).font(.geist(.footnote)).foregroundStyle(Theme.ink2) } else { dash } }
        cell(columns[4].1) {
            if t.priority == "none" { dash } else {
                HStack(spacing: 4) {
                    PriorityFlag(priority: t.priority)
                    Text(Theme.priorities.first { $0.value == t.priority }?.label ?? t.priority).font(.geist(.footnote)).foregroundStyle(Theme.ink2)
                }
            }
        }
        cell(columns[5].1) {
            let labels = store.labels(t.labelIds)
            if labels.isEmpty { dash } else { HStack(spacing: 4) { ForEach(labels.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) } } }
        }
        cell(columns[6].1) {
            if t.checklistTotal == 0 { dash } else {
                Text("\(t.checklistDone)/\(t.checklistTotal)").font(.geist(.footnote).monospacedDigit())
                    .foregroundStyle(t.checklistDone == t.checklistTotal ? Theme.success : Theme.ink2)
            }
        }
        cell(columns[7].1) { Text(t.key).font(.geist(.footnote).monospacedDigit()).foregroundStyle(Theme.ink3) }
    }

    private var dash: some View { Text("—").font(.geist(.footnote)).foregroundStyle(Theme.ink3.opacity(0.6)).accessibilityLabel("None") }

    private func cell<V: View>(_ width: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        content().frame(width: width, alignment: .leading).padding(.leading, 12)
    }

    private func sorted(_ tasks: [BoardTask]) -> [BoardTask] {
        let listIndex = Dictionary(uniqueKeysWithValues: store.lists.enumerated().map { ($1.id, $0) })
        let rank = ["urgent": 0, "high": 1, "medium": 2, "low": 3, "none": 4]
        switch sort {
        case .list: return tasks.sorted { (listIndex[$0.listId] ?? 0, $0.order) < (listIndex[$1.listId] ?? 0, $1.order) }
        case .due: return tasks.sorted { ($0.dueDate ?? "9999", $0.dueTime ?? "99") < ($1.dueDate ?? "9999", $1.dueTime ?? "99") }
        case .priority: return tasks.sorted { (rank[$0.priority] ?? 4, $0.order) < (rank[$1.priority] ?? 4, $1.order) }
        case .title: return tasks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .recent: return tasks.sorted { $0.createdAt > $1.createdAt }
        }
    }
}
