import SwiftUI
import TaskeniKit

/// Members › Workload (src/app-view/features/people/Workload.jsx): people as rows, weeks as
/// columns. Each cell counts the person's open tasks due that week, with estimated hours; open a
/// cell to see the tasks and move one to someone else.
struct WorkloadView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var tasks: [WTask]?
    @State private var open: Opened?
    @State private var error: String?

    struct WTask: Codable, Identifiable, Hashable {
        var id: String
        var key: String
        var title: String
        var boardId: String
        var assigneeIds: [String]
        var dueDate: String?
        var done: Bool?
        var archived: Bool?
        var estimate: Double?
    }

    struct Cell { var tasks: [WTask] = []; var minutes: Double = 0 }

    struct Row: Identifiable {
        let person: AccountStore.Profile
        var overdue = Cell()
        var weeks: [Cell]
        var later = Cell()
        var noDate = Cell()
        var open = 0
        var id: String { person.id }
    }

    struct Opened: Identifiable {
        let person: AccountStore.Profile
        let label: String
        let tasks: [WTask]
        var id: String { person.id + label }
    }

    private static let weekCount = 6

    var body: some View {
        Group {
            if let tasks {
                let (weeks, rows) = Self.workload(tasks, people: account.members.filter { $0.deleted != true }, today: AppState.shared.today)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Open tasks by due week, with estimated hours. Open a cell to see its tasks or move one to someone else.")
                            .font(.geist(.subheadline))
                            .foregroundStyle(Theme.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                        ScrollView(.horizontal) {
                            grid(weeks: weeks, rows: rows)
                                .padding(.bottom, 4)
                        }
                        .scrollIndicators(.visible)
                    }
                    .padding(16)
                }
            } else {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .settingsPage("Workload")
        .refreshable { await load() }
        .task { await load() }
        .tkPageCover(item: $open) { o in
            NavigationStack { OpenedCell(opened: o, onMove: move) }
                .sheetDetents([.medium, .large])
        }
        .errorAlert($error)
    }

    private func grid(weeks: [String], rows: [Row]) -> some View {
        let columns = ["Overdue"] + weeks.enumerated().map { i, w in i == 0 ? "This week" : "Wk of " + Self.short(w) } + ["Later", "No date", "Open"]
        return Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Text("Person").gridColumnAlignment(.leading).frame(width: 160, alignment: .leading)
                ForEach(columns, id: \.self) { Text($0).frame(width: 88, alignment: .leading) }
            }
            .font(.geist(.caption).weight(.semibold))
            .foregroundStyle(Theme.ink3)
            ForEach(rows) { r in
                GridRow {
                    HStack(spacing: 8) {
                        Avatar(name: r.person.name, color: r.person.color ?? "gray", image: r.person.avatar, size: 26)
                        Text(r.person.name + (r.person.id == account.me?.id ? " (you)" : ""))
                            .font(.geist(.subheadline).weight(.medium))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                    }
                    .frame(width: 160, alignment: .leading)
                    cell(r.overdue, person: r.person, label: "overdue")
                    ForEach(Array(r.weeks.enumerated()), id: \.offset) { i, c in
                        cell(c, person: r.person, label: i == 0 ? "this week" : "week of " + Self.short(weeks[i]))
                    }
                    cell(r.later, person: r.person, label: "later")
                    cell(r.noDate, person: r.person, label: "no due date")
                    Text("\(r.open)")
                        .font(.geist(.subheadline).weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .frame(width: 88, alignment: .leading)
                        .accessibilityLabel("\(r.open) open")
                }
            }
        }
    }

    private func cell(_ c: Cell, person: AccountStore.Profile, label: String) -> some View {
        let heavy = c.minutes >= 40 * 60 || c.tasks.count >= 12
        return Button {
            open = Opened(person: person, label: label, tasks: c.tasks)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                if c.tasks.isEmpty {
                    Text("—").foregroundStyle(Theme.ink3)
                } else {
                    Text("\(c.tasks.count)").font(.geist(.subheadline).weight(.semibold).monospacedDigit()).foregroundStyle(Theme.ink)
                }
                if c.minutes > 0 { Text(Self.hours(c.minutes)).font(.geist(.caption)).foregroundStyle(Theme.ink3) }
            }
            .padding(.horizontal, 8)
            .frame(width: 88, height: 48, alignment: .leading)
            .background(c.tasks.isEmpty ? Color.clear : (heavy ? Theme.yellowSoft : Theme.card), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(heavy ? Theme.warning.opacity(0.6) : Theme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(c.tasks.isEmpty)
        .accessibilityLabel("\(person.name), \(c.tasks.count) \(c.tasks.count == 1 ? "task" : "tasks"), \(label)" + (c.minutes > 0 ? ", \(Self.hours(c.minutes))" : "") + (heavy ? ", heavy" : ""))
    }

    /// Reassigns: drops `from`, adds `to` (the web app's drag onto another person).
    private func move(_ task: WTask, from: String, to: String) {
        guard let client = AppState.shared.session.convex(), from != to else { return }
        var next = task.assigneeIds.filter { $0 != from }
        if !next.contains(to) { next.append(to) }
        open = nil
        Task {
            do {
                try await client.apply([ConvexClient.op("tasks", task.id, ["assigneeIds": .array(next.map { .string($0) })])])
                let name = account.users[to]?.name ?? "them"
                AppState.shared.toast = ToastMessage(text: "\(task.key) moved to \(name)", icon: "person.crop.circle.badge.checkmark")
                await load()
                await AppState.shared.refreshHome()
            } catch { self.error = errorText(error) }
        }
    }

    private func load() async {
        guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { return }
        if account.members.isEmpty { await account.load() }
        do {
            let rows = try await client.query("app:workspaceTasks", ["wsId": .string(wsId)])
            tasks = rows.array.compactMap { try? $0.decode(WTask.self) }
        } catch {
            if tasks == nil { tasks = [] }
            self.error = errorText(error)
        }
    }

    // MARK: the grouping (src/shared/weekly.ts `workload`)

    static func workload(_ tasks: [WTask], people: [AccountStore.Profile], today: String) -> ([String], [Row]) {
        let first = weekStart(today)
        let weeks = (0..<weekCount).map { DueText.add($0 * 7, to: first) }
        let end = DueText.add(weekCount * 7, to: first)
        var rows = people.map { Row(person: $0, weeks: Array(repeating: Cell(), count: weekCount)) }
        let index = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.person.id, $0) })
        for t in tasks where t.done != true && t.archived != true {
            for u in t.assigneeIds {
                guard let i = index[u] else { continue }
                rows[i].open += 1
                let minutes = t.estimate ?? 0
                func put(_ c: inout Cell) { c.tasks.append(t); c.minutes += minutes }
                guard let due = t.dueDate else { put(&rows[i].noDate); continue }
                if due < today { put(&rows[i].overdue) }
                else if due >= end { put(&rows[i].later) }
                else {
                    let w = (DueText.days(from: first, to: due) ?? 0) / 7
                    if rows[i].weeks.indices.contains(w) { put(&rows[i].weeks[w]) } else { put(&rows[i].later) }
                }
            }
        }
        return (weeks, rows)
    }

    /// The Monday of the week `iso` falls in.
    static func weekStart(_ iso: String) -> String {
        guard let d = DueText.date(iso) else { return iso }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let dow = cal.component(.weekday, from: d) // 1 Sun … 7 Sat
        return DueText.add(dow == 1 ? -6 : 2 - dow, to: iso)
    }

    static func hours(_ m: Double) -> String {
        m >= 60 ? "\((m / 60 * 10).rounded() / 10) h".replacingOccurrences(of: ".0 h", with: " h") : "\(Int(m)) min"
    }

    /// "Oct 26" (the date strings are UTC midnights, so they're shown in UTC).
    static func short(_ iso: String) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.timeZone = TimeZone(identifier: "UTC")!
        return DueText.date(iso).map { $0.formatted(style) } ?? iso
    }
}

/// One cell's tasks: open one, or move it to someone else.
private struct OpenedCell: View {
    let opened: WorkloadView.Opened
    let onMove: (WorkloadView.WTask, String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var moving: WorkloadView.WTask?
    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        Form {
            Section {
                ForEach(opened.tasks) { t in
                    HStack(spacing: 10) {
                        NavigationLink(value: Route.task(t.key)) {
                            HStack(spacing: 8) {
                                Text(t.key).font(TK.Font.meta).monospacedDigit().foregroundStyle(TK.ink3)
                                Text(t.title).foregroundStyle(TK.ink).lineLimit(2)
                                Spacer(minLength: 4)
                                if let e = t.estimate, e > 0 { Text(WorkloadView.hours(e)).font(TK.Font.meta).foregroundStyle(TK.ink3) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        TKIconButton(icon: "users", label: "Move \(t.key) to someone else", variant: .subtle, size: .md) { moving = t }
                            .frame(minWidth: 36, minHeight: 36)
                    }
                }
            } footer: {
                Text("Moving a task takes \(opened.person.name.split(separator: " ").first.map(String.init) ?? opened.person.name) off it and assigns the person you pick.")
            }
        }
        .settingsPage("\(opened.person.name) · \(opened.label)")
        .tkSheet(item: $moving, title: { "Move \($0.key) to" }) { t in
            TKPersonPicker(people: account.members.filter { $0.id != opened.person.id && $0.deleted != true }.map {
                TKPickPerson(id: $0.id, name: $0.name, color: $0.color ?? "gray", avatar: $0.avatar, detail: $0.title)
            }) { p in onMove(t, opened.person.id, p.id) }
        }
        .navigationDestination(for: Route.self) { route in
            if case .task(let key) = route { TaskDetailView(key: key, state: .shared) }
        }
        .settingsActions { SettingsAction(.confirmationAction) { Button("Done") { dismiss() } } }
    }
}
