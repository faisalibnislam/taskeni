import Foundation
import Observation
import OSLog
import WebKit

/// The native screens' side of the page's engine (src/app-view/features/nativeEngine.js,
/// docs/IOS_HYBRID_PLAN.md). The web view runs the web app's data layer (Convex live queries, the
/// offline store and outbox); native screens watch lists and send commands through it, so there is
/// one implementation of every rule.
///
///   native → page   `window.__taskeniEngine.handle({ type: "watch" | "unwatch" | "command", … })`
///   page → native   `webkit.messageHandlers.taskeniEngine.postMessage(json)`:
///                   ready, update, reply, page, navigate, gone
@MainActor
@Observable
final class Engine: NSObject, WKScriptMessageHandler {
    static let handlerName = "taskeniEngine"

    /// Signed in, past onboarding, with the workspace loaded: the native screens can show. True from
    /// launch when the last session's lists were saved (`restoreSnapshot`), before the page is up.
    private(set) var isReady = false
    /// The page's engine is attached and answering (commands wait for this).
    private(set) var isLive = false
    /// Signed in but still choosing a first board: the web page shows onboarding.
    private(set) var onboarding = false
    private(set) var me: EnginePerson?
    private(set) var workspace: EngineWorkspace?

    private(set) var home: HomeFeed?
    private(set) var myTasks: MyTasksFeed?
    private(set) var inbox: InboxFeed?
    private(set) var boards: BoardsFeed?
    private(set) var search: SearchFeed?
    private(set) var keni: KeniFeed?
    /// The page the web view shows (its path and title).
    private(set) var page: PageInfo?

    /// A link inside a web page to a screen that's native here (Home, Inbox…).
    @ObservationIgnored var onNavigate: ((String) -> Void)?
    /// New Home data (the widgets' snapshot comes from it).
    @ObservationIgnored var onHome: ((HomeFeed) -> Void)?
    /// Where the last lists are kept for the next launch (nil: not kept).
    @ObservationIgnored var snapshotDirectory: URL?
    @ObservationIgnored private var liveWaiters: [CheckedContinuation<Void, Error>] = []
    /// Whether a message came from the app's own page (main frame, the page origin).
    @ObservationIgnored var isTrusted: (URL) -> Bool = { _ in false }
    @ObservationIgnored weak var webView: WKWebView?

    @ObservationIgnored private var watches: [String: [String: Any]] = [:]
    @ObservationIgnored private var pending: [Int: CheckedContinuation<EngineResult, Error>] = [:]
    @ObservationIgnored private var nextId = 1

    // MARK: - native → page

    /// Starts (or changes the arguments of) a live list; its data arrives in the matching property.
    func watch(_ name: String, _ args: [String: Any] = [:]) {
        if let old = watches[name], NSDictionary(dictionary: old).isEqual(to: args) { return }
        watches[name] = args
        send(["type": "watch", "name": name, "args": args])
    }

    func unwatch(_ name: String) {
        guard watches.removeValue(forKey: name) != nil else { return }
        send(["type": "unwatch", "name": name])
    }

    /// Runs a command in the page (complete a task, mark read, ask Keni AI…). Throws with the
    /// page's message when it fails.
    @discardableResult
    func command(_ name: String, _ args: [String: Any] = [:]) async throws -> EngineResult {
        guard webView != nil else { throw EngineError.notReady }
        // Shown from the launch snapshot, the page may still be starting: wait for it.
        if !isLive { try await waitUntilLive() }
        let id = nextId
        nextId += 1
        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<EngineResult, Error>) in
            pending[id] = c
            send(["type": "command", "id": id, "name": name, "args": args])
            // A page that never answers (reloaded mid-command) shouldn't leave the caller waiting.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(90))
                self?.pending.removeValue(forKey: id)?.resume(throwing: EngineError.timedOut)
            }
        }
    }

    private func waitUntilLive() async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            liveWaiters.append(c)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(25))
                guard let self, !self.liveWaiters.isEmpty else { return }
                let waiting = self.liveWaiters
                self.liveWaiters = []
                waiting.forEach { $0.resume(throwing: EngineError.notReady) }
            }
        }
    }

    /// Fire and forget, for taps that update the list through the next `update` anyway.
    func run(_ name: String, _ args: [String: Any] = [:]) {
        Task {
            do { try await command(name, args) } catch {
                Logger.engine.error("\(name, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func send(_ msg: [String: Any]) {
        guard let webView, let data = try? JSONSerialization.data(withJSONObject: msg),
              let json = String(data: data, encoding: .utf8) else { return }
        // The engine exists only while the app is signed in; until then the message is dropped and
        // the watches are sent again on `ready`.
        webView.evaluateJavaScript("window.__taskeniEngine ? window.__taskeniEngine.handle(\(json)) : false", completionHandler: nil)
    }

    // MARK: - page → native

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == Self.handlerName, message.frameInfo.isMainFrame else { return }
        let origin = message.frameInfo.securityOrigin
        var comps = URLComponents()
        comps.scheme = origin.protocol
        comps.host = origin.host
        if origin.port != 0 { comps.port = origin.port }
        guard let url = comps.url, isTrusted(url), let body = message.body as? String else { return }
        receive(Data(body.utf8))
    }

    func receive(_ data: Data) {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let type = obj["type"] as? String else { return }
        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ value: Any?, as: T.Type) -> T? {
            guard let value, JSONSerialization.isValidJSONObject(value) || value is [Any],
                  let d = try? JSONSerialization.data(withJSONObject: value) else { return nil }
            do { return try decoder.decode(T.self, from: d) } catch {
                Logger.engine.error("Couldn't read \(String(describing: T.self), privacy: .public): \(String(describing: error), privacy: .public)")
                return nil
            }
        }
        switch type {
        case "ready":
            me = decode(obj["me"], as: EnginePerson.self)
            workspace = decode(obj["workspace"], as: EngineWorkspace.self)
            onboarding = obj["onboarding"] as? Bool ?? false
            isReady = !onboarding
            isLive = true
            save("session", ["me": obj["me"] ?? NSNull(), "workspace": obj["workspace"] ?? NSNull()])
            // A new page (first load, a reload, another workspace): every list again.
            for (name, args) in watches { send(["type": "watch", "name": name, "args": args]) }
            let waiting = liveWaiters
            liveWaiters = []
            waiting.forEach { $0.resume() }
        case "update":
            guard let name = obj["name"] as? String else { return }
            let value = obj["data"]
            switch name {
            case "home":
                home = decode(value, as: HomeFeed.self)
                if let home { onHome?(home); save(name, value) }
            case "my":
                myTasks = decode(value, as: MyTasksFeed.self)
                if myTasks != nil { save(name, value) }
            case "inbox":
                inbox = decode(value, as: InboxFeed.self)
                if inbox?.tab == "activity" { save(name, value) }
            case "boards":
                boards = decode(value, as: BoardsFeed.self)
                if boards != nil { save(name, value) }
            case "search": search = decode(value, as: SearchFeed.self)
            case "keni": keni = decode(value, as: KeniFeed.self)
            default: break
            }
        case "reply":
            guard let id = (obj["id"] as? NSNumber)?.intValue, let c = pending.removeValue(forKey: id) else { return }
            if obj["ok"] as? Bool == true {
                c.resume(returning: EngineResult(raw: obj["result"] as? [String: Any] ?? [:]))
            } else {
                c.resume(throwing: EngineError.failed(obj["error"] as? String ?? String(localized: "Something went wrong.")))
            }
        case "page":
            page = decode(obj, as: PageInfo.self)
        case "navigate":
            if let path = obj["path"] as? String { onNavigate?(path) }
        case "gone":
            signedOut()
        default:
            break
        }
    }

    /// The page is loading again (WebKit ended its process): the lists stay on screen until the
    /// engine says `ready` and sends them again; commands in flight fail.
    func pageReloading() {
        isLive = false
        for c in pending.values { c.resume(throwing: EngineError.notReady) }
        pending = [:]
    }

    /// The page signed out: back to the web page (sign-in) until the engine is ready again, and the
    /// saved lists are gone from this device.
    func signedOut() {
        isReady = false
        isLive = false
        onboarding = false
        clearSnapshot()
        home = nil; myTasks = nil; inbox = nil; boards = nil; search = nil; keni = nil
        for c in pending.values { c.resume(throwing: EngineError.notReady) }
        pending = [:]
        let waiting = liveWaiters
        liveWaiters = []
        waiting.forEach { $0.resume(throwing: EngineError.notReady) }
    }

    // MARK: - launch snapshot

    /// The last lists, kept so the next launch draws them at once while the page starts (they're
    /// replaced as soon as the engine sends fresh ones). Removed on sign-out.
    private func save(_ name: String, _ value: Any?) {
        guard let dir = snapshotDirectory, let value, JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent(name + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Shows the last session's lists right away. Returns false when there's nothing to show (first
    /// launch, signed out), so the page decides as before.
    @discardableResult
    func restoreSnapshot() -> Bool {
        guard let dir = snapshotDirectory else { return false }
        func load<T: Decodable>(_ name: String, as: T.Type) -> T? {
            guard let data = try? Data(contentsOf: dir.appendingPathComponent(name + ".json")) else { return nil }
            return try? JSONDecoder().decode(T.self, from: data)
        }
        struct Session: Decodable { var me: EnginePerson?; var workspace: EngineWorkspace? }
        guard let session = load("session", as: Session.self), session.me != nil, let home = load("home", as: HomeFeed.self) else { return false }
        me = session.me
        workspace = session.workspace
        self.home = home
        myTasks = load("my", as: MyTasksFeed.self)
        inbox = load("inbox", as: InboxFeed.self)
        boards = load("boards", as: BoardsFeed.self)
        isReady = true
        return true
    }

    func clearSnapshot() {
        guard let dir = snapshotDirectory else { return }
        try? FileManager.default.removeItem(at: dir)
    }

    /// The page turned out signed out (its sign-in page loaded while the saved lists showed).
    func pageIsSignedOut() {
        guard isReady && !isLive else { return }
        signedOut()
    }
}

enum EngineError: LocalizedError {
    case notReady, timedOut, failed(String)
    var errorDescription: String? {
        switch self {
        case .notReady: String(localized: "Taskeni is still starting. Try again in a moment.")
        case .timedOut: String(localized: "That took too long. Check your connection and try again.")
        case .failed(let message): message
        }
    }
}

/// A command's result (only Keni AI's commands return one).
struct EngineResult: @unchecked Sendable {
    let raw: [String: Any]
    func string(_ key: String) -> String? { raw[key] as? String }
    func int(_ key: String) -> Int { (raw[key] as? NSNumber)?.intValue ?? 0 }
    func bool(_ key: String) -> Bool { raw[key] as? Bool ?? false }
}

extension Logger {
    static let engine = Logger(subsystem: "app.taskeni.ios", category: "engine")
}

// MARK: - what the engine sends (src/app-view/features/nativeEngine.js)

struct EnginePerson: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var initials: String
    var avatar: String?
}

struct EngineWorkspace: Codable, Hashable, Sendable {
    var id: String
    var name: String
}

struct EngineBoard: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var color: String
    var icon: String
    var open: Int?
    var starred: Bool?
    var isPrivate: Bool?

    enum CodingKeys: String, CodingKey { case id, name, color, icon, open, starred, isPrivate = "private" }
}

struct TaskRowData: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var key: String?
    var title: String
    var boardId: String
    var boardName: String
    var boardColor: String
    var listName: String?
    var due: String?
    var dueLabel: String?
    /// "overdue", "today", "soon", "later" or "done".
    var dueStatus: String?
    var done: Bool
    var priority: String?
    var assignees: [EnginePerson]
    var path: String
}

struct HomeFeed: Codable, Hashable, Sendable {
    struct Counts: Codable, Hashable, Sendable { var open: Int; var overdue: Int; var today: Int; var unread: Int }
    var greeting: String
    var date: String
    var counts: Counts
    var overdue: [TaskRowData]
    var dueToday: [TaskRowData]
    var upcoming: [TaskRowData]
    var boards: [EngineBoard]
}

struct MyTasksFeed: Codable, Hashable, Sendable {
    struct Section: Codable, Hashable, Sendable, Identifiable { var id: String; var title: String; var rows: [TaskRowData] }
    var count: Int
    var sections: [Section]
}

struct InboxFeed: Codable, Hashable, Sendable {
    struct Card: Codable, Hashable, Sendable, Identifiable {
        var key: String
        var taskId: String?
        var title: String
        var board: EngineBoard?
        var kind: String
        var verb: String
        var text: String?
        var actor: EnginePerson?
        var at: Double
        var count: Int
        var unread: Bool
        var archived: Bool
        var done: Bool
        var path: String?
        var ids: [String]
        var id: String { key }
        var date: Date { Date(timeIntervalSince1970: at / 1000) }
    }
    var tab: String
    var unread: Int
    var cards: [Card]
}

struct BoardsFeed: Codable, Hashable, Sendable {
    struct Section: Codable, Hashable, Sendable, Identifiable { var id: String; var title: String; var boards: [EngineBoard] }
    var workspace: String
    var sections: [Section]
}

struct SearchFeed: Codable, Hashable, Sendable {
    var q: String
    var boards: [EngineBoard]
    var tasks: [TaskRowData]
}

struct KeniFeed: Codable, Hashable, Sendable {
    struct Change: Codable, Hashable, Sendable, Identifiable {
        var index: Int
        var line: String
        /// "proposed", "applied", "failed", "dismissed", "undone", "skipped".
        var state: String?
        var note: String?
        var warn: String?
        var id: Int { index }
    }
    struct Message: Codable, Hashable, Sendable, Identifiable {
        var id: String
        /// "user" or "assistant".
        var role: String
        var text: String
        var at: Double
        var changes: [Change]
        var date: Date { Date(timeIntervalSince1970: at / 1000) }
        var proposed: [Change] { changes.filter { $0.state == "proposed" } }
    }
    var available: Bool
    var enabled: Bool
    var exhausted: Bool
    var canManage: Bool
    var threadId: String?
    var loading: Bool
    var messages: [Message]
}

struct PageInfo: Codable, Hashable, Sendable {
    var path: String
    var title: String
    var route: String
}
