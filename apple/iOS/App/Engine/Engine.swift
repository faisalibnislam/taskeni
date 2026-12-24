import Combine
import ConvexMobile
import Foundation
import Observation
import TaskeniKit

extension JSONValue: @retroactive ConvexEncodable {}

/// The native app's data engine: the web app's own live queries (convex/app.ts) in, the web's
/// `sync:apply` ops out, the same store in between (AppRoot.jsx + controller.jsx, ported).
///
/// Screens read `state` and change it with `edit { … }`; each edit is diffed against what the
/// server last confirmed into ops, applied at once on screen, saved in the outbox and sent.
/// Every server snapshot rebuilds the store and replays the unconfirmed ops on top.
@MainActor
@Observable
final class Engine {
    enum Phase: Equatable {
        /// Nothing yet (first launch, or waiting for the server with no saved copy).
        case loading
        /// The store is up: from the server, or from the copy saved on this device.
        case ready
        /// The session asks for the authenticator code.
        case secondStep(email: String)
        /// Signed out (the device was unlinked, or the session ended).
        case signedOut
    }

    private(set) var phase: Phase = .loading
    private(set) var state = AppState()
    /// The store came from this device's saved copy and the server hasn't answered yet.
    private(set) var fromSavedCopy = false
    private(set) var online = false
    private(set) var pendingCount = 0
    private(set) var lastSyncError: String?
    /// The server refused an edit (permissions, validation): the change is undone on screen and this
    /// says why. AppShell shows it once.
    var rejected: String?
    /// The app opened with no saved copy and couldn't reach the server.
    private(set) var startFailed: String?
    @ObservationIgnored private var connecting = false
    @ObservationIgnored private var signedIn = false

    @ObservationIgnored let http: KitClient
    @ObservationIgnored nonisolated(unsafe) private let live: ConvexClientWithAuth<String>
    @ObservationIgnored private let outbox: Outbox
    @ObservationIgnored private let cache: SnapshotCache
    @ObservationIgnored private var parts = ServerParts()
    @ObservationIgnored private var shadow = AppState()
    @ObservationIgnored private var subscriptions: [String: AnyCancellable] = [:]
    @ObservationIgnored private var flushing = false
    @ObservationIgnored private var wsSubscribed: String?
    /// Older finished tasks ("Show older" on a board): how many each board has, and the boards showing theirs.
    struct Cold: Equatable { var counts: [String: Int] = [:]; var boards: [String] = []; var loading = false }
    private(set) var cold = Cold()
    @ObservationIgnored private var coldRows: JSONValue?
    /// Tasks finished or archived more than 60 days ago are "cold" (loaded per board on request).
    @ObservationIgnored let cutoff: Double = {
        let start = Calendar.current.startOfDay(for: Date())
        return start.timeIntervalSince1970 * 1000 - 60 * 86_400_000
    }()

    /// Every live client this launch made. convex-swift 0.9 crashes when one is released (its last
    /// reference goes on one of its own worker threads: `MobileConvexClient.deinit`), which is what
    /// signing out or switching workspace would do. Stopped clients are kept instead: they're idle
    /// and few.
    @ObservationIgnored nonisolated(unsafe) private static var clients: [ConvexClientWithAuth<String>] = []

    /// The web demo's sample workspace, offline and local (DemoData).
    @ObservationIgnored let isDemo: Bool

    init(http: KitClient, deploymentURL: String, storage: URL, demo: Bool = false, seed: ServerParts? = nil) {
        self.http = http
        isDemo = demo
        live = ConvexClientWithAuth(deploymentUrl: deploymentURL, authProvider: DeviceAuthProvider(http: http))
        Self.clients.append(live)
        outbox = Outbox(file: storage.appendingPathComponent("outbox.json"))
        cache = SnapshotCache(directory: storage)
        if let seed {
            parts = seed
            rebuild()
            phase = .ready
        }
        pendingCount = outbox.count
        outbox.onChange = { [weak self] in self?.pendingCount = self?.outbox.count ?? 0 }
    }

    // MARK: start and stop

    /// Opens the saved copy at once (if any), then connects and subscribes.
    func start() async {
        if isDemo, let demo = DemoData.parts() {
            parts = demo
            rebuild()
            phase = .ready
            online = true
            return
        }
        if phase == .loading, let saved = cache.load(), saved.isComplete {
            parts = saved
            rebuild()
            fromSavedCopy = true
            phase = .ready
        }
        watchConnection()
        await connect()
    }

    /// Signs the live connection in and subscribes. Offline, the saved copy stays on screen and this
    /// runs again when the app comes back to the front (`resume`) or from Try again.
    func connect() async {
        guard !isDemo, !connecting, !signedIn else { return }
        connecting = true
        defer { connecting = false }
        startFailed = nil
        switch await live.loginFromCache() {
        case .success:
            signedIn = true
            subscribe("boot", "app:bootstrap", [:]) { $0.boot = $1 }
            subscribe("prefs", "app:myPrefs", [:]) { $0.prefs = $1 }
            subscribe("notes", "app:myNotifications", [:]) { $0.notes = $1 }
            flush()
        case .failure(let error):
            if case KitClient.Failure.signedOut = error { phase = .signedOut; return }
            lastSyncError = error.localizedDescription
            if phase == .loading { startFailed = error.localizedDescription }
        }
    }

    /// The app is in front again: finish connecting, and send what's waiting.
    func resume() {
        if signedIn { flush() } else { Task { await connect() } }
    }

    /// The server's data as last received, once it's all there for the open workspace.
    var settledParts: ServerParts? { parts.isComplete && parts.wsId == state.currentWorkspaceId ? parts : nil }

    /// The saved copy, written now (the app is going to the background).
    func saveNow() {
        guard !isDemo, parts.isComplete else { return }
        cache.save(parts)
    }

    func stop() async {
        signedIn = false
        subscriptions.values.forEach { $0.cancel() }
        subscriptions = [:]
        await live.logout()
    }

    /// Signing out: stop, and the saved copy and any unsent edits leave this device.
    func signOutLocally() async {
        await stop()
        outbox.clear()
        cache.clear()
        await http.signOut()
    }

    /// Unread, unarchived updates (the Inbox dot and the app icon's badge).
    var unreadCount: Int { state.notifications.count { !$0.bool("read") && !$0.bool("archived") } }

    // MARK: edits

    /// Changes the store like the web controller does (`S.x = …; this.touch()`): the change shows
    /// at once and its ops go to the outbox.
    func edit(_ change: (inout AppState) -> Void) {
        var next = state
        change(&next)
        guard next != state else { return }
        let ops = Sync.diff(shadow, next)
        state = next
        shadow = next
        if !ops.isEmpty {
            outbox.enqueue(ops)
            flush()
        }
    }

    /// An edit with its undo (the web's `undoLast`): the returned closure puts back every record the
    /// edit changed, as it was, and leaves anything changed since elsewhere alone.
    @discardableResult
    func editWithUndo(_ change: (inout AppState) -> Void) -> () -> Void {
        let old = state
        edit(change)
        let new = state
        return { [weak self] in
            self?.edit { s in
                func restore<V: Equatable>(_ path: WritableKeyPath<AppState, [String: V]>) {
                    for k in Set(old[keyPath: path].keys).union(new[keyPath: path].keys) where old[keyPath: path][k] != new[keyPath: path][k] {
                        s[keyPath: path][k] = old[keyPath: path][k]
                    }
                }
                restore(\.users); restore(\.workspaces); restore(\.boards); restore(\.categories); restore(\.stars); restore(\.votes)
                restore(\.placements); restore(\.lists); restore(\.series); restore(\.tasks); restore(\.comments); restore(\.activity)
                if old.invitations != new.invitations { s.invitations = old.invitations }
                if old.notifications != new.notifications { s.notifications = old.notifications }
                if old.prefs != new.prefs { s.prefs = old.prefs }
            }
        }
    }

    /// Switches workspace: the subscriptions follow, and the choice is saved for next time.
    func switchWorkspace(_ id: String) {
        guard id != state.currentWorkspaceId else { return }
        edit { $0.currentWorkspaceId = id }
        parts.wsId = id
        parts.core = nil; parts.tasks = nil; parts.comments = nil; parts.activity = nil; parts.votes = nil; parts.placements = nil
        subscribeWorkspace(id)
    }

    // MARK: calls

    func query(_ name: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await http.query(name, args)
    }

    @discardableResult
    func mutation(_ name: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await http.mutation(name, args)
    }

    @discardableResult
    func action(_ name: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        try await http.action(name, args)
    }

    /// A live query of a feature screen (Keni's chats, Reports…), as an async stream.
    func watch(_ name: String, _ args: [String: JSONValue]) -> AsyncStream<JSONValue> {
        AsyncStream { continuation in
            nonisolated(unsafe) let c = live.subscribe(to: name, with: args.mapValues { $0 as ConvexEncodable? }, yielding: JSONValue.self)
                .receive(on: DispatchQueue.main)
                .sink(receiveCompletion: { _ in continuation.finish() }, receiveValue: { continuation.yield($0) })
            continuation.onTermination = { _ in c.cancel() }
        }
    }

    // MARK: internals

    private func subscribe(_ key: String, _ name: String, _ args: [String: JSONValue], _ assign: @escaping (inout ServerParts, JSONValue) -> Void) {
        subscriptions[key]?.cancel()
        subscriptions[key] = live.subscribe(to: name, with: args.mapValues { $0 as ConvexEncodable? }, yielding: JSONValue.self)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { [weak self] completion in
                if case .failure(let e) = completion { self?.lastSyncError = "\(e)" }
            }, receiveValue: { [weak self] value in
                guard let self else { return }
                assign(&self.parts, value)
                self.received(key)
            })
    }

    private func received(_ key: String) {
        if key == "boot" {
            let boot = parts.boot ?? .null
            if boot["signedIn"].bool != true { phase = .signedOut; return }
            if boot["mfaRequired"].bool == true { phase = .secondStep(email: boot["email"].string ?? ""); return }
            let ws = parts.wsId ?? boot["currentWorkspaceId"].string
            if let ws, ws != wsSubscribed { parts.wsId = ws; subscribeWorkspace(ws) }
        }
        if key == "core", parts.core == .null, parts.wsId != nil {
            // The workspace is gone (deleted, or I was removed): fall back to the server's choice.
            parts.wsId = parts.boot?["currentWorkspaceId"].string
        }
        guard parts.isComplete else { return }
        rebuild()
        fromSavedCopy = false
        phase = .ready
        cache.saveSoon(parts)
    }

    /// Brings a board's older finished tasks in, or puts them away again (AppRoot.jsx `onColdBoard`).
    func showOlder(_ board: String, _ on: Bool) {
        cold.boards = cold.boards.filter { $0 != board } + (on ? [board] : [])
        subscriptions["cold"] = nil
        guard let ws = wsSubscribed, !cold.boards.isEmpty else { cold.loading = false; coldRows = nil; rebuild(); return }
        cold.loading = true
        watchCold("cold", "app:coldTasks", ["wsId": .string(ws), "boardIds": .strings(cold.boards), "cutoff": .number(cutoff)]) { [weak self] v in
            self?.cold.loading = false
            self?.coldRows = v
            self?.rebuild()
        }
    }

    private func watchCold(_ key: String, _ name: String, _ args: [String: JSONValue], _ got: @escaping (JSONValue) -> Void) {
        subscriptions[key] = live.subscribe(to: name, with: args.mapValues { $0 as ConvexEncodable? }, yielding: JSONValue.self)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { [weak self] in if case .failure(let e) = $0 { self?.lastSyncError = "\(e)"; self?.cold.loading = false } }, receiveValue: got)
    }

    /// The live rows with the older ones that aren't among them.
    private var partsWithCold: ServerParts {
        guard let coldRows else { return parts }
        var p = parts
        func merge(_ hot: JSONValue?, _ key: String) -> JSONValue {
            let have = Set((hot?.array ?? []).compactMap { $0["id"].string })
            return .array((hot?.array ?? []) + coldRows[key].array.filter { !have.contains($0["id"].string ?? "") })
        }
        p.tasks = merge(parts.tasks, "tasks"); p.comments = merge(parts.comments, "comments"); p.activity = merge(parts.activity, "activity")
        return p
    }

    private func subscribeWorkspace(_ ws: String) {
        wsSubscribed = ws
        let w: JSONValue = .string(ws)
        cold = Cold(); coldRows = nil; subscriptions["cold"] = nil
        watchCold("coldCounts", "app:coldCounts", ["wsId": w, "cutoff": .number(cutoff)]) { [weak self] v in self?.cold.counts = v.object.compactMapValues(\.int) }
        subscribe("core", "app:workspaceCore", ["wsId": w]) { $0.core = $1 }
        subscribe("tasks", "app:workspaceTasks", ["wsId": w, "cutoff": .number(cutoff)]) { $0.tasks = $1 }
        subscribe("comments", "app:workspaceComments", ["wsId": w]) { $0.comments = $1 }
        subscribe("activity", "app:workspaceActivity", ["wsId": w, "since": .number(cutoff)]) { $0.activity = $1 }
        subscribe("votes", "app:workspaceVotes", ["wsId": w]) { $0.votes = $1 }
        subscribe("placements", "app:workspacePlacements", ["wsId": w]) { $0.placements = $1 }
    }

    /// buildState + the unconfirmed ops (the web's ingest).
    private func rebuild() {
        var s = Sync.buildState(partsWithCold)
        Sync.apply(outbox.pendingOps, to: &s)
        shadow = s
        if s != state { state = s }
    }

    private func flush() {
        if isDemo { outbox.clear(); return }
        guard !flushing, let batch = outbox.batches.first else { return }
        flushing = true
        Task {
            do {
                try await http.mutation("sync:apply", ["ops": .array(batch.ops.map(\.json)), "batchId": .string(batch.id)])
                outbox.confirm(batch.id)
                lastSyncError = nil
                flushing = false
                flush()
            } catch KitClient.Failure.function(let message) {
                // The server refused the change (permissions, validation): drop it and say why.
                outbox.discard(batch.id)
                lastSyncError = message
                rejected = message
                rebuild()
                flushing = false
                flush()
            } catch {
                // Offline or the server is down: the batch stays and goes when the connection returns.
                lastSyncError = error.localizedDescription
                flushing = false
            }
        }
    }

    private func watchConnection() {
        subscriptions["ws"] = live.watchWebSocketState()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self else { return }
                let now = state == .connected
                if now && !self.online { self.flush() }
                self.online = now
            }
    }
}
