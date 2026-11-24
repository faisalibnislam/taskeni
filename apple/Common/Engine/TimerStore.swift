import Foundation
import Observation
import TaskeniKit

/// Time tracking, as the web app does it: one running timer per person (`task.timer =
/// {userId, startedAt}`), time entries on the task (`task.timeLogs`, `{id, userId, minutes, at}`)
/// and an estimate in minutes (`task.estimate`). Writes go through `sync.apply` like the web app;
/// reads come from the app's REST endpoints (`/home` has `running_timer`, a task's detail has
/// `time_logs`). The Mac menu bar and the iPhone Live Activity follow `running`.
@MainActor
@Observable
final class TimerStore {
    static let shared = TimerStore()

    /// The person's running timer, if any.
    struct Running: Equatable, Sendable {
        let taskId: String
        let key: String
        let title: String
        let board: String
        let startedAt: Date
    }

    /// One time entry on a task.
    struct Entry: Identifiable, Equatable, Sendable {
        let id: String
        let userId: String
        let userName: String
        let minutes: Int
        let at: Date
        let mine: Bool
    }

    private(set) var running: Running?

    private var app: AppState { AppState.shared }
    private var myId: String? { AccountStore.shared.me?.id ?? app.home?.me.id }

    // MARK: reading

    /// Picks up the running timer from Home (started here or anywhere else).
    func refresh() async {
        guard let api = app.session.api(),
              let data = try? await api.sendRaw(.home),
              let home = try? JSONDecoder().decode(JSONValue.self, from: data) else { return }
        let r = home["running_timer"]
        if let id = r["id"].string, let started = r["started_at"].double {
            set(Running(taskId: id, key: r["key"].string ?? "", title: r["title"].string ?? "", board: r["board"].string ?? "", startedAt: Date(ms: started)))
        } else {
            set(nil)
        }
    }

    /// A task's time entries, newest first.
    func entries(_ keyOrId: String) async throws -> [Entry] {
        try await rawLogs(keyOrId).enumerated().map { i, l in
            // An entry with no id gets one from its place, so rows stay distinct.
            Entry(id: l["id"].string ?? "missing-\(i)", userId: l["user_id"].string ?? "", userName: l["user_name"].string ?? "Someone",
                  minutes: l["minutes"].int ?? 0, at: Date(ms: l["at"].double ?? 0), mine: l["mine"].bool ?? false)
        }
    }

    // MARK: the timer

    /// Starts the timer on a task; a timer running on another task stops first and logs its time.
    func start(taskId: String, key: String, title: String, board: String) async throws {
        guard let me = myId else { throw ConvexClient.Failure.signedOut }
        if running == nil { await refresh() }
        var ops: [JSONValue] = []
        if let other = running, other.taskId != taskId {
            ops += try await stopOps(other.taskId, key: other.key, startedAt: other.startedAt, me: me)
        }
        let now = Date()
        ops.append(ConvexClient.op("tasks", taskId, ["timer": ["userId": .string(me), "startedAt": .number(now.timeIntervalSince1970 * 1000)]]))
        try await client().apply(ops)
        set(Running(taskId: taskId, key: key, title: title, board: board, startedAt: now))
    }

    /// Stops the running timer and logs the time (at least a minute). Returns the minutes logged.
    @discardableResult
    func stop() async throws -> Int? {
        if running == nil { await refresh() }
        guard let r = running, let me = myId else { return nil }
        let minutes = Self.minutes(since: r.startedAt)
        try await client().apply(try await stopOps(r.taskId, key: r.key, startedAt: r.startedAt, me: me))
        set(nil)
        return minutes
    }

    // MARK: entries and estimate

    func log(minutes: Int, taskId: String, key: String) async throws {
        guard let me = myId, minutes > 0 else { return }
        var logs = try await rawLogs(key).map(Self.stored)
        logs.append(Self.entry(me: me, minutes: minutes))
        try await client().apply([
            ConvexClient.op("tasks", taskId, ["timeLogs": .array(logs)]),
            activity(taskId, "logged " + Self.format(minutes)),
        ])
    }

    func remove(_ entry: Entry, taskId: String, key: String) async throws {
        let logs = try await rawLogs(key).filter { $0["id"].string != entry.id }.map(Self.stored)
        try await client().apply([
            ConvexClient.op("tasks", taskId, ["timeLogs": .array(logs)]),
            activity(taskId, "removed a time entry"),
        ])
    }

    /// The estimate in minutes; nil clears it.
    func setEstimate(_ minutes: Int?, taskId: String) async throws {
        try await client().apply([
            ConvexClient.op("tasks", taskId, ["estimate": minutes.map { .number(Double($0)) } ?? .null]),
            activity(taskId, minutes.map { "estimated " + Self.format($0) } ?? "cleared the estimate"),
        ])
    }

    // MARK: formatting (the web app's fmtMins and parseDuration)

    /// 0m, 45m, 2h, 1h 30m.
    static func format(_ minutes: Int) -> String {
        guard minutes > 0 else { return "0m" }
        let h = minutes / 60, m = minutes % 60
        return [h > 0 ? "\(h)h" : nil, m > 0 ? "\(m)m" : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// "45", "45m", "1h 30m", "1.5h", "2h" → minutes; 0 when there's nothing to read.
    static func parse(_ text: String) -> Int {
        let s = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !s.isEmpty else { return 0 }
        if let n = Double(s) { return n.rounded().safeInt.map { max(0, min($0, 100_000)) } ?? 0 }
        var total = 0
        if let r = s.range(of: #"(\d+(?:\.\d+)?)\s*h"#, options: .regularExpression),
           let n = Double(s[r].filter { $0.isNumber || $0 == "." }) { total += (n * 60).rounded().safeInt.map { min($0, 100_000) } ?? 0 }
        if let r = s.range(of: #"(\d+)\s*m"#, options: .regularExpression),
           let n = Int(s[r].filter(\.isNumber)) { total += min(n, 100_000) }
        total = min(total, 100_000)
        return total
    }

    static func minutes(since start: Date) -> Int { max(1, Int((Date().timeIntervalSince(start) / 60).rounded())) }

    // MARK: internals

    private func stopOps(_ taskId: String, key: String, startedAt: Date, me: String) async throws -> [JSONValue] {
        let minutes = Self.minutes(since: startedAt)
        var logs = try await rawLogs(key.isEmpty ? taskId : key).map(Self.stored)
        logs.append(Self.entry(me: me, minutes: minutes))
        return [
            ConvexClient.op("tasks", taskId, ["timer": .null, "timeLogs": .array(logs)]),
            activity(taskId, "logged " + Self.format(minutes)),
        ]
    }

    private func rawLogs(_ keyOrId: String) async throws -> [JSONValue] {
        let data = try await app.session.requireAPI().sendRaw(.taskDetail(keyOrId))
        return (try JSONDecoder().decode(JSONValue.self, from: data))["time_logs"].array
    }

    /// A REST entry back in the stored shape.
    private static func stored(_ l: JSONValue) -> JSONValue {
        ["id": l["id"], "userId": l["user_id"], "minutes": l["minutes"], "at": l["at"]]
    }

    private static func entry(me: String, minutes: Int) -> JSONValue {
        ["id": .string(AccountStore.uid("tl")), "userId": .string(me), "minutes": .number(Double(minutes)), "at": .number(Date().timeIntervalSince1970 * 1000)]
    }

    private func activity(_ taskId: String, _ text: String) -> JSONValue {
        ConvexClient.op("activity", AccountStore.uid("a"), ["taskId": .string(taskId), "text": .string(text)])
    }

    private func client() throws -> ConvexClient {
        guard let c = app.session.convex() else { throw ConvexClient.Failure.signedOut }
        return c
    }

    private func set(_ next: Running?) {
        guard next != running else { return }
        running = next
        #if os(iOS)
        Task {
            if let r = next {
                await TimerActivityController.shared.start(TimerInfo(taskKey: r.key, taskTitle: r.title, boardName: r.board, startedAt: r.startedAt))
            } else {
                await TimerActivityController.shared.endAll()
            }
        }
        #endif
    }
}
