import Foundation
import Observation
import TaskeniKit

/// The Activities page's data: the history and comments in a date range from app.activityRange
/// (Convex, the web app's own query), parsed into readable updates as the web does, plus Keni AI's
/// recap (ai.activityRecap).
@MainActor
@Observable
final class ActivityStore {
    static let shared = ActivityStore()

    struct TaskStub: Hashable {
        let id: String
        let key: String
        let title: String
        let boardId: String
        let assigneeIds: [String]
        let followers: [String]
    }

    /// One update: what changed in words (the web's parse()).
    struct Entry: Identifiable, Hashable {
        let id: String
        let at: Double
        let userId: String
        let task: TaskStub
        let kind: String          // done, moved, comment, assigned, due, created, other
        var label: String? = nil
        var from: String? = nil
        var to: String? = nil
        var due: String? = nil
        var body: String? = nil
        var date: Date { Date(timeIntervalSince1970: at / 1000) }

        var changeText: String {
            switch kind {
            case "comment": return "commented: " + (body ?? "")
            case "moved": return (label.map { $0 + " " } ?? "Moved ") + (from.map { $0 + " → " } ?? "") + (to.map { (label != nil ? "to " : "") + $0 } ?? "")
            case "done": return "Finished" + (to.map { " (moved to \($0))" } ?? "")
            case "due": return label ?? "Due " + (due ?? "")
            default: return label ?? ""
            }
        }
    }

    /// A row: one update, or a burst by one person on one task within an hour.
    struct Row: Identifiable, Hashable {
        let id: String
        var items: [Entry]
    }

    struct Day: Identifiable {
        let iso: String
        var rows: [Row]
        var counts: [String: Int]
        var id: String { iso }
    }

    struct Recap: Equatable {
        struct Point: Equatable { let text: String; let refs: [String] }
        let points: [Point]
        let scope: String
    }

    private(set) var entries: [Entry] = []
    private(set) var loading = false
    private(set) var truncated = false
    private(set) var keniOn = false
    var recap: Recap?
    private(set) var recapBusy = false
    private var tasks: [String: TaskStub] = [:]
    private var loadedKey = ""

    func task(_ id: String) -> TaskStub? { tasks[id] }

    static func name(_ userId: String) -> String { AccountStore.shared.users[userId]?.name ?? "Someone" }

    private func client() -> ConvexClient? { AppState.shared.session.convex() }

    func load(from: Double, to: Double, force: Bool = false) async {
        // Opened straight from a link at launch, the workspace may still be loading: wait for it.
        await AccountStore.shared.waitForWorkspace()
        guard let wsId = AccountStore.shared.wsId, let c = client() else { return }
        let key = "\(wsId)|\(from)|\(to)"
        if !force, key == loadedKey { return }
        loading = true
        defer { loading = false }
        do {
            let r = try await c.query("app:activityRange", ["wsId": .string(wsId), "from": .number(from), "to": .number(to)])
            var stubs: [String: TaskStub] = [:]
            // Within the 60 days the web app holds, it only has tasks open or finished since then
            // (AppRoot's cutoff), so updates on older finished tasks stay out here too.
            let held = Calendar.current.startOfDay(for: .now).timeIntervalSince1970 * 1000 - 60 * 86400e3
            for t in r["tasks"].array where t["archived"].bool != true {
                if from >= held, let settled = t["settledAt"].double, settled < held { continue }
                guard let id = t["id"].string else { continue }
                stubs[id] = TaskStub(id: id, key: t["key"].string ?? "", title: t["title"].string ?? "", boardId: t["boardId"].string ?? "",
                                     assigneeIds: t["assigneeIds"].array.compactMap(\.string), followers: t["followers"].array.compactMap(\.string))
            }
            var out: [Entry] = []
            for a in r["activity"].array {
                guard let id = a["id"].string, let tid = a["taskId"].string, let t = stubs[tid] else { continue }
                let text = a["text"].string ?? ""
                if text.hasPrefix("commented on") { continue }
                out.append(Self.parse(id: id, at: a["at"].double ?? 0, userId: a["userId"].string ?? "", task: t, text: text))
            }
            for cm in r["comments"].array {
                guard let id = cm["id"].string, let tid = cm["taskId"].string, let t = stubs[tid] else { continue }
                out.append(Entry(id: id, at: cm["createdAt"].double ?? 0, userId: cm["authorId"].string ?? "", task: t, kind: "comment", body: cm["body"].string ?? ""))
            }
            entries = out.sorted { $0.at > $1.at }
            tasks = stubs
            truncated = r["truncated"].bool ?? false
            loadedKey = key
        } catch is CancellationError {
        } catch {
            AppState.shared.toast = ToastMessage(text: "Couldn't load the updates. \(AppState.shared.message(for: error))", isError: true)
        }
    }

    func loadStatus() async {
        await AccountStore.shared.waitForWorkspace()
        guard let wsId = AccountStore.shared.wsId, let c = client() else { return }
        let hour = (Date().timeIntervalSince1970 * 1000 / 3600e3).rounded(.down) * 3600e3
        if let s = try? await c.query("ai:status", ["wsId": .string(wsId), "now": .number(hour)]) {
            keniOn = s["configured"].bool == true && s["enabled"].bool == true
        }
    }

    /// Keni AI's recap of the 200 most recent updates in view.
    func summarise(_ list: [Entry], scope: String) async {
        guard let wsId = AccountStore.shared.wsId, let c = client(), !recapBusy else { return }
        recapBusy = true
        defer { recapBusy = false }
        let recent = Array(list.prefix(200))
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let lines: [JSONValue] = recent.map { e in
            let board = AppState.shared.home?.boards.first { $0.id == e.task.boardId }?.name ?? ""
            return .string("[\(e.task.id)] \(iso.string(from: e.date)) \(Self.name(e.userId)): \(String(e.changeText.prefix(240))) — \(e.task.key) \(e.task.title) (\(board))")
        }
        let ids = Array(Set(recent.map(\.task.id))).map { JSONValue.string($0) }
        do {
            let r = try await c.action("ai:activityRecap", ["wsId": .string(wsId), "scope": .string(scope), "lines": .array(lines), "ids": .array(ids)])
            recap = Recap(points: r["points"].array.map { Recap.Point(text: $0["text"].string ?? "", refs: $0["refs"].array.compactMap(\.string)) }, scope: scope)
            Haptics.success()
        } catch {
            AppState.shared.toast = ToastMessage(text: "Couldn't write the recap. \(AppState.shared.message(for: error))", isError: true)
        }
    }

    func reset() {
        entries = []
        tasks = [:]
        recap = nil
        loadedKey = ""
    }

    // MARK: parsing (ActivityPage.jsx → parse)

    /// The parser's patterns, compiled once (a year of activity is thousands of rows).
    private static var compiled: [String: NSRegularExpression] = [:]
    private static func regex(_ pattern: String) -> NSRegularExpression? {
        if let re = compiled[pattern] { return re }
        let re = try? NSRegularExpression(pattern: pattern)
        compiled[pattern] = re
        return re
    }

    static func parse(id: String, at: Double, userId: String, task: TaskStub, text s: String) -> Entry {
        func m(_ pattern: String) -> [String]? {
            guard let re = regex(pattern),
                  let r = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
            return (0..<r.numberOfRanges).map { i in Range(r.range(at: i), in: s).map { String(s[$0]) } ?? "" }
        }
        var e = Entry(id: id, at: at, userId: userId, task: task, kind: "other")
        if let g = m("^moved this from (.+) to (.+)$") { e = Entry(id: id, at: at, userId: userId, task: task, kind: "moved", from: g[1], to: g[2]); return e }
        if let g = m("^completed this task by moving it to (.+)$") { return Entry(id: id, at: at, userId: userId, task: task, kind: "done", to: g[1]) }
        if s.hasPrefix("marked this complete") { return Entry(id: id, at: at, userId: userId, task: task, kind: "done") }
        if let g = m("^reopened this task(?: by moving it to (.+))?$") { return Entry(id: id, at: at, userId: userId, task: task, kind: "moved", label: "Reopened", to: g[1].isEmpty ? nil : g[1]) }
        if let g = m("^moved this to (.+)$") { return Entry(id: id, at: at, userId: userId, task: task, kind: "moved", to: g[1]) }
        if let g = m("^moved the due date to (.+)$") {
            let d = g[1].range(of: #"^\d{4}-\d\d-\d\d$"#, options: .regularExpression) != nil ? DueText.short(g[1]) : g[1]
            return Entry(id: id, at: at, userId: userId, task: task, kind: "due", due: d)
        }
        if s.hasPrefix("cleared the due date") { return Entry(id: id, at: at, userId: userId, task: task, kind: "due", label: "Cleared the due date") }
        if s.range(of: "assignee|assigned", options: .regularExpression) != nil { return Entry(id: id, at: at, userId: userId, task: task, kind: "assigned", label: "Changed who has it") }
        if s.hasPrefix("created this task") { return Entry(id: id, at: at, userId: userId, task: task, kind: "created", label: "Created") }
        var label = s.prefix(1).uppercased() + s.dropFirst()
        if let r = label.range(of: #" this task\b"#, options: .regularExpression) { label.replaceSubrange(r, with: " the task") }
        if let r = label.range(of: #" this\b"#, options: .regularExpression) { label.replaceSubrange(r, with: "") }
        e.label = label
        return e
    }

    /// Days of rows; a burst is one person on one task within an hour (not comments).
    static func days(_ list: [Entry]) -> [Day] {
        var days: [Day] = []
        var open: [String: Int] = [:] // key → row index in the current day
        for e in list {
            let iso = DueText.local(e.date)
            if days.last?.iso != iso { days.append(Day(iso: iso, rows: [], counts: [:])); open = [:] }
            let di = days.count - 1
            days[di].counts[e.kind, default: 0] += 1
            let key = e.userId + "|" + e.task.id
            if e.kind != "comment", let ri = open[key], let first = days[di].rows[ri].items.first, first.at - e.at <= 3600e3 {
                days[di].rows[ri].items.append(e)
                continue
            }
            days[di].rows.append(Row(id: e.id, items: [e]))
            if e.kind != "comment" { open[key] = days[di].rows.count - 1 }
        }
        return days
    }
}

extension AccountStore {
    /// Waits, up to 10 seconds, for the workspace to be known (a page opened from a link at
    /// launch). Watches the value rather than checking it on a timer.
    func waitForWorkspace() async {
        guard wsId == nil else { return }
        let found = Task { @MainActor [weak self] in
            guard let self else { return }
            for await id in Observations({ @MainActor in self.wsId }) where id != nil { break }
        }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(10))
            found.cancel()
        }
        // Cancelling the caller ends both (unstructured tasks don't inherit it), so neither holds
        // the store until the timeout.
        await withTaskCancellationHandler {
            await found.value
        } onCancel: {
            found.cancel()
            timeout.cancel()
        }
        timeout.cancel()
    }
}

#if DEBUG
// MARK: - Demo mode (`--demo-data`)

/// Lets the Activity screen's sample updates (Features/Activity/ActivityDemo.swift) fill the
/// store without a server. Debug builds only, used only when `AppState.shared.isDemo`.
extension ActivityStore {
    func demoLoad(_ entries: [Entry], keniOn: Bool) {
        self.entries = entries.sorted { $0.at > $1.at }
        tasks = Dictionary(entries.map { ($0.task.id, $0.task) }, uniquingKeysWith: { a, _ in a })
        self.keniOn = keniOn
        truncated = false
        loadedKey = "demo"
    }

    func demoRecapBusy(_ busy: Bool) { recapBusy = busy }
}
#endif
