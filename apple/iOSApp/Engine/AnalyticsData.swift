import Foundation
import Observation
import TaskeniKit

/// What team analytics reads: the same public queries as the web's Home (app.workspaceCore,
/// app.workspaceTasks, app.workspaceActivity, app.workspaceComments), flattened into small value
/// types. Calculations live in `TeamAnalytics` (AnalyticsMath.swift).
enum AData {
    struct Board: Identifiable, Hashable {
        let id: String
        let name: String
        let icon: String?
        let color: String?
        let archived: Bool
        let listOrder: [String]
        let labels: [String]
    }

    struct List: Identifiable, Hashable {
        let id: String
        let boardId: String
        let name: String
        let order: Double
        let archived: Bool
    }

    struct Task: Identifiable, Hashable {
        let id: String
        let key: String
        let title: String
        let boardId: String
        let listId: String
        let assigneeIds: [String]
        let priority: String
        let dueDate: String?
        let done: Bool
        let completedAt: Double?
        let createdAt: Double
        let updatedAt: Double?
        let archived: Bool
    }

    /// A history row, or a comment counted as "commented on".
    struct Activity: Hashable {
        let taskId: String
        let userId: String
        let text: String
        let at: Double
    }

    struct Comment: Hashable {
        let taskId: String
        let authorId: String
        let body: String
        let createdAt: Double
    }

    static func board(_ v: JSONValue) -> Board? {
        guard let id = v["id"].string else { return nil }
        return Board(id: id, name: v["name"].string ?? "Board", icon: v["icon"].string, color: v["color"].string,
                     archived: v["archived"].bool == true, listOrder: v["listOrder"].array.compactMap(\.string),
                     labels: v["labels"].array.compactMap { $0["name"].string })
    }

    static func list(_ v: JSONValue) -> List? {
        guard let id = v["id"].string, let b = v["boardId"].string else { return nil }
        return List(id: id, boardId: b, name: v["name"].string ?? "", order: v["order"].double ?? 0, archived: v["archived"].bool == true)
    }

    static func task(_ v: JSONValue) -> Task? {
        guard let id = v["id"].string, let b = v["boardId"].string else { return nil }
        return Task(id: id, key: v["key"].string ?? id, title: v["title"].string ?? "Untitled", boardId: b,
                    listId: v["listId"].string ?? "", assigneeIds: v["assigneeIds"].array.compactMap(\.string),
                    priority: v["priority"].string ?? "none", dueDate: v["dueDate"].string.flatMap { $0.isEmpty ? nil : $0 },
                    done: v["done"].bool == true, completedAt: v["completedAt"].double, createdAt: v["createdAt"].double ?? 0,
                    updatedAt: v["updatedAt"].double, archived: v["archived"].bool == true)
    }
}

/// Day arithmetic on the workspace's "YYYY-MM-DD" dates, in the workspace's time zone, like the
/// web's `new Date(day + "T00:00:00")`.
struct AClock {
    static let day: Double = 86_400_000
    let today: String
    let zone: TimeZone

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        c.firstWeekday = 2
        return c
    }

    /// Midnight at the start of `day`, in ms.
    func start(_ day: String) -> Double {
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return 0 }
        return d.timeIntervalSince1970 * 1000
    }

    /// 23:59:59.999 at the end of `day`, in ms.
    func end(_ day: String) -> Double { start(DueText.add(1, to: day)) - 1 }

    /// The workspace date a timestamp falls on.
    func dayOf(_ ms: Double) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: ms / 1000))
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// 0 = Monday … 6 = Sunday.
    func weekdayIndex(_ ms: Double) -> Int {
        (calendar.component(.weekday, from: Date(timeIntervalSince1970: ms / 1000)) + 5) % 7
    }

    /// The Monday of today's week.
    var monday: String {
        guard let d = DueText.date(today) else { return today }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let back = (utc.component(.weekday, from: d) + 5) % 7
        return DueText.add(-back, to: today)
    }

    static func short(_ day: String) -> String {
        guard let d = DueText.date(day) else { return day }
        var style = Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).month(.abbreviated).day()
        style.locale = Locale(identifier: "en_US")
        return d.formatted(style)
    }
}

/// Loads (and reloads) what team analytics needs.
@MainActor
@Observable
final class AnalyticsStore {
    private(set) var boards: [AData.Board] = []
    private(set) var lists: [AData.List] = []
    private(set) var tasks: [AData.Task] = []
    private(set) var activity: [AData.Activity] = []
    private(set) var comments: [AData.Comment] = []
    private(set) var loaded = false
    private(set) var loading = false
    var error: String?

    func load() async {
        guard !loading else { return }
        guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { return }
        loading = true
        defer { loading = false }
        let args: [String: JSONValue] = ["wsId": .string(wsId)]
        do {
            async let coreQ = client.query("app:workspaceCore", args)
            async let tasksQ = client.query("app:workspaceTasks", args)
            async let actQ = client.query("app:workspaceActivity", args)
            async let comQ = client.query("app:workspaceComments", args)
            let core = try await coreQ
            let all = try await tasksQ
            let acts = (try? await actQ) ?? .null
            let coms = (try? await comQ) ?? .null
            boards = core["boards"].array.compactMap(AData.board)
            lists = core["lists"].array.compactMap(AData.list)
            tasks = all.array.compactMap(AData.task)
            activity = acts.array.compactMap { a in
                guard let t = a["taskId"].string, let at = a["at"].double else { return nil }
                return AData.Activity(taskId: t, userId: a["userId"].string ?? "", text: a["text"].string ?? "", at: at)
            }
            comments = coms.array.compactMap { c in
                guard let t = c["taskId"].string, let at = c["createdAt"].double else { return nil }
                return AData.Comment(taskId: t, authorId: c["authorId"].string ?? "", body: c["body"].string ?? "", createdAt: at)
            }
            error = nil
            loaded = true
        } catch {
            self.error = errorText(error)
        }
    }

    /// Boards that count: not archived, sorted by name.
    var visibleBoards: [AData.Board] {
        boards.filter { !$0.archived }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func snapshot(scope: Set<String>, today: String) -> TeamAnalytics {
        let zone = AccountStore.shared.workspace?.timezone.flatMap(TimeZone.init(identifier:)) ?? .current
        return TeamAnalytics(store: self, scope: scope, clock: AClock(today: today, zone: zone))
    }
}

#if DEBUG
// MARK: - Demo mode (`--demo-data`)

/// Lets the Analytics screen's sample workspace (Features/Analytics/AnalyticsDemo.swift) fill the
/// store without a server. Debug builds only, used only when `AppState.shared.isDemo`.
extension AnalyticsStore {
    func demoLoad(boards: [AData.Board], lists: [AData.List], tasks: [AData.Task], activity: [AData.Activity], comments: [AData.Comment]) {
        self.boards = boards
        self.lists = lists
        self.tasks = tasks
        self.activity = activity
        self.comments = comments
        error = nil
        loaded = true
    }
}
#endif
