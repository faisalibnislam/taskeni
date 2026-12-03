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

    /// Signed in, past onboarding, with the workspace loaded: the native screens can show.
    private(set) var isReady = false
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
            // A new page (first load, a reload, another workspace): every list again.
            for (name, args) in watches { send(["type": "watch", "name": name, "args": args]) }
        case "update":
            guard let name = obj["name"] as? String else { return }
            let value = obj["data"]
            switch name {
            case "home": home = decode(value, as: HomeFeed.self)
            case "my": myTasks = decode(value, as: MyTasksFeed.self)
            case "inbox": inbox = decode(value, as: InboxFeed.self)
            case "boards": boards = decode(value, as: BoardsFeed.self)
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
        for c in pending.values { c.resume(throwing: EngineError.notReady) }
        pending = [:]
    }

    /// The page signed out: back to the web page (sign-in) until the engine is ready again.
    func signedOut() {
        isReady = false
        onboarding = false
        home = nil; myTasks = nil; inbox = nil; boards = nil; search = nil; keni = nil
        for c in pending.values { c.resume(throwing: EngineError.notReady) }
        pending = [:]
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
