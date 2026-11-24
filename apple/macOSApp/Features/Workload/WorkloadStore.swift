import Foundation
import Observation
import TaskeniKit

/// Workload (src/shared/weekly.ts `workload`): each member's open tasks by due week, with their
/// estimated minutes. Built from the synced store (`app:workspaceTasks`), so reassigning is one
/// store write.
enum Workload {
    struct Task: Identifiable, Hashable {
        let id: String
        let key: String
        let title: String
        let boardId: String
        var assigneeIds: [String]
        var dueDate: String?
        var done = false
        var archived = false
        /// Minutes.
        var estimate: Double?
    }

    struct Cell: Hashable {
        var tasks: [Task] = []
        var minutes: Double = 0
        /// 40 hours or 12 tasks in one cell is a heavy week.
        var heavy: Bool { minutes >= 40 * 60 || tasks.count >= 12 }
    }

    struct Row: Identifiable, Hashable {
        let userId: String
        var overdue = Cell()
        var weeks: [Cell]
        var later = Cell()
        var noDate = Cell()
        var open = 0
        var id: String { userId }

        /// Every column's cell in order: overdue, the weeks, later, no date.
        var cells: [Cell] { [overdue] + weeks + [later, noDate] }
    }

    /// The Monday on or before a day.
    static func weekStart(_ day: String) -> String { AClock(today: day, zone: .current).monday }

    /// Open tasks per person per week (from this week), plus overdue, later and no due date.
    static func compute(_ tasks: [Task], people: [String], today: String, weeks n: Int = 6) -> (weeks: [String], rows: [Row]) {
        let first = weekStart(today)
        let weeks = (0..<n).map { DueText.add($0 * 7, to: first) }
        let end = DueText.add(n * 7, to: first)
        var rows = people.map { Row(userId: $0, weeks: Array(repeating: Cell(), count: n)) }
        let index = Dictionary(people.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        for t in tasks where !t.done && !t.archived {
            for u in t.assigneeIds {
                guard let i = index[u] else { continue }
                rows[i].open += 1
                func add(_ c: inout Cell) {
                    c.tasks.append(t)
                    c.minutes += t.estimate ?? 0
                }
                guard let due = t.dueDate else { add(&rows[i].noDate); continue }
                if due < today { add(&rows[i].overdue) }
                else if due >= end { add(&rows[i].later) }
                else {
                    let w = (DueText.days(from: first, to: due) ?? 0) / 7
                    if w >= 0 && w < n { add(&rows[i].weeks[w]) } else { add(&rows[i].later) }
                }
            }
        }
        return (weeks, rows)
    }

    /// "30 min" or "1.5 h".
    static func hours(_ m: Double) -> String {
        guard m > 0 else { return "" }
        if m >= 60 {
            let h = (m / 60 * 10).rounded() / 10
            return (h == h.rounded() ? String(Int(h)) : String(h)) + " h"
        }
        return "\(Int(m.rounded())) min"
    }

    /// The assignees after moving a task from one person to another.
    static func moved(_ ids: [String], from: String, to: String) -> [String] {
        ids.filter { $0 != from } + (ids.contains(to) ? [] : [to])
    }
}

@MainActor
@Observable
final class WorkloadStore {
    private(set) var tasks: [Workload.Task] = []
    private(set) var loaded = false
    private(set) var loading = false
    var error: String?

    private var isDemo: Bool {
        #if DEBUG
        AppState.shared.isDemo
        #else
        false
        #endif
    }

    /// The workspace's members (not removed), you first.
    var people: [AccountStore.Profile] {
        let me = AccountStore.shared.me?.id
        let all = AccountStore.shared.members.filter { $0.deleted != true }
        return all.filter { $0.id == me } + all.filter { $0.id != me }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func load() async {
        #if DEBUG
        if isDemo {
            TeamDemo.seedPeople()
            if !loaded { tasks = WorkloadDemo.tasks(); loaded = true }
            return
        }
        #endif
        guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { return }
        if AccountStore.shared.members.isEmpty { await AccountStore.shared.load() }
        loading = true
        defer { loading = false }
        do {
            let all = try await client.query("app:workspaceTasks", ["wsId": .string(wsId)])
            tasks = all.array.compactMap { v in
                guard let id = v["id"].string, let b = v["boardId"].string else { return nil }
                return Workload.Task(id: id, key: v["key"].string ?? id, title: v["title"].string ?? "Untitled", boardId: b,
                                     assigneeIds: v["assigneeIds"].array.compactMap(\.string), dueDate: v["dueDate"].string.flatMap { $0.isEmpty ? nil : $0 },
                                     done: v["done"].bool == true, archived: v["archived"].bool == true, estimate: v["estimate"].double)
            }
            error = nil
            loaded = true
        } catch {
            self.error = errorText(error)
        }
    }

    /// Takes `from` off the task and assigns `to` (a store write), with Undo.
    func move(_ task: Workload.Task, from: String, to: String) {
        guard from != to, let i = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        let before = tasks[i].assigneeIds
        let after = Workload.moved(before, from: from, to: to)
        let name = AccountStore.shared.users[to]?.name ?? String(localized: "someone")
        Motion.perform { tasks[i].assigneeIds = after }
        // Edit › Undo Reassign and the toast's Undo are the same entry.
        let token = MacUndo.register(String(localized: "Reassign"), undo: { [weak self] in
            self?.set(task.id, before)
        }, redo: { [weak self] in
            self?.set(task.id, after)
        })
        AppState.shared.toast = ToastMessage(text: String(localized: "\(task.key) moved to \(name)"), icon: "user", undoTitle: String(localized: "Undo"),
                                             undo: { MacUndo.undo(token) })
        write(task.id, after, rollback: before)
    }

    private func set(_ id: String, _ ids: [String]) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        Motion.perform { tasks[i].assigneeIds = ids }
        write(id, ids, rollback: nil)
    }

    private func write(_ id: String, _ ids: [String], rollback: [String]?) {
        if isDemo { return }
        guard let client = AppState.shared.session.convex() else { return }
        Task {
            do {
                try await client.apply([ConvexClient.op("tasks", id, ["assigneeIds": .array(ids.map(JSONValue.string))])])
                await AppState.shared.refreshHome()
            } catch {
                if let rollback, let i = tasks.firstIndex(where: { $0.id == id }) { tasks[i].assigneeIds = rollback }
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't reassign the task. \(AppState.shared.message(for: error))"), isError: true)
            }
        }
    }
}

#if DEBUG
/// The sample workspace's open work (`--demo-data`, Debug only), spread over the next weeks with
/// estimates, a heavy week for Dana and nothing for Lee.
@MainActor
enum WorkloadDemo {
    static func tasks() -> [Workload.Task] {
        let today = AppState.shared.today
        func t(_ id: String, _ key: String, _ title: String, _ board: String, _ due: Int?, _ who: [String], _ est: Double?) -> Workload.Task {
            Workload.Task(id: id, key: key, title: title, boardId: board, assigneeIds: who, dueDate: due.map { DueText.add($0, to: today) }, estimate: est)
        }
        var out = [
            t("t1", "TSK-9", "Send October invoices", "b_operations", -2, ["u_priya"], 60),
            t("t3", "TSK-12", "Write the launch brief", "b_marketing", 0, ["u_priya", "u_marco"], 240),
            t("t4", "TSK-15", "Review pricing page copy", "b_website", 0, ["u_amara"], 90),
            t("t6", "TSK-20", "Record the product tour", "b_marketing", 1, ["u_dana"], 300),
            t("t7", "TSK-21", "Draft September product notes", "b_marketing", 3, ["u_amara"], 120),
            t("t9", "TSK-26", "Press kit screenshots", "b_website", 6, ["u_marco"], 90),
            t("t12", "TSK-34", "Webinar deck for partners", "b_marketing", -4, ["u_dana"], 180),
            t("t13", "TSK-35", "Partner brief", "b_marketing", -1, ["u_dana"], nil),
            t("t14", "TSK-36", "Social calendar for October", "b_marketing", -3, ["u_dana"], 120),
            t("t15", "TSK-40", "Fix signup form validation", "b_website", 2, ["u_jun"], 180),
            t("t16", "TSK-41", "Migrate the blog to the new CMS", "b_website", 8, ["u_jun", "u_lee"], 600),
            t("t17", "TSK-42", "Refund policy page", "b_website", nil, ["u_sofia"], 60),
            t("t18", "TSK-43", "Support macros for launch week", "b_operations", nil, ["u_sofia"], 120),
            t("t20", "TSK-45", "Customer story: Northlight", "b_marketing", nil, ["u_amara"], nil),
            t("t30", "TSK-50", "Plan the November newsletter", "b_marketing", 15, ["u_dana"], 180),
            t("t31", "TSK-51", "Accessibility audit", "b_website", 22, ["u_jun"], 480),
            t("t32", "TSK-52", "Quarterly budget review", "b_operations", 50, ["u_priya"], 240),
        ]
        // Dana's launch week is heavy.
        for i in 0..<10 {
            out.append(t("td\(i)", "TSK-\(60 + i)", ["Launch tweet", "Launch email", "Press follow-up", "Partner post", "Ad copy"][i % 5] + " \(i / 5 + 1)",
                         "b_marketing", 9 + i % 4, ["u_dana"], 240))
        }
        return out
    }
}
#endif
