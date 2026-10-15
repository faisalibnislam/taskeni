import Foundation

/// The contract between the native shells and the web app running in WKWebView.
///
/// Native → web (at document start): `window.TaskeniNative = { platform, version, deviceId,
/// deviceName, linkedWorkspaceId }`; the user agent gets ` TaskeniApp/1.0 (iOS|macOS)` appended.
/// Web → native: `window.webkit.messageHandlers.taskeni.postMessage({ type: … })` (see `BridgeMessage`).
/// Native → web events: `window.dispatchEvent(new CustomEvent("taskeni-native", { detail }))`.
public enum NativeBridge {
    public static let handlerName = "taskeni"
    public static let eventName = "taskeni-native"
    public static let version = "1.0"

    public enum Platform: String, Sendable {
        case ios, macos
        var userAgentName: String { self == .ios ? "iOS" : "macOS" }
    }

    /// Appended to the WebKit default user agent (`customUserAgent = default + suffix`).
    public static func userAgentSuffix(_ platform: Platform) -> String {
        " TaskeniApp/\(version) (\(platform.userAgentName))"
    }

    /// The document-start script defining `window.TaskeniNative`.
    /// With `embed`, the page is marked `data-native-embed` so the web app hides its own navigation
    /// (top bar, phone dock, sidebar): the native app provides those.
    public static func bootstrapScript(platform: Platform, deviceId: String, deviceName: String, linkedWorkspaceId: String?, embed: Bool = false) -> String {
        let payload: [String: Any] = [
            "platform": platform.rawValue,
            "version": version,
            "deviceId": deviceId,
            "deviceName": deviceName,
            "linkedWorkspaceId": linkedWorkspaceId ?? NSNull(),
        ]
        let json = (try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]))
            .map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        let mark = embed ? "document.documentElement.setAttribute(\"data-native-embed\", \"\");" : ""
        return "window.TaskeniNative = Object.freeze(\(json));" + mark
    }

    /// Native → web events.
    public enum Event: Equatable, Sendable {
        case requestLink
        case stopTimer(taskKey: String)
    }

    /// In-app navigation without a page load: the web app routes on popstate (controller `go`).
    public static func navigateScript(path: String) -> String {
        let json = (try? JSONSerialization.data(withJSONObject: [path], options: []))
            .map { String(decoding: $0, as: UTF8.self) } ?? "[\"/\"]"
        return "(function(p){if(location.pathname+location.search!==p){history.pushState(null,'',p);}window.dispatchEvent(new PopStateEvent('popstate'));})(\(json)[0]);"
    }

    public static func eventScript(_ event: Event) -> String {
        var detail: [String: Any]
        switch event {
        case .requestLink: detail = ["type": "requestLink"]
        case .stopTimer(let key): detail = ["type": "stopTimer", "taskKey": key]
        }
        let json = (try? JSONSerialization.data(withJSONObject: detail, options: [.sortedKeys]))
            .map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        return "window.dispatchEvent(new CustomEvent(\"\(eventName)\", { detail: \(json) }));"
    }
}

/// A running time-tracking timer reported by the web app.
public struct TimerInfo: Codable, Sendable, Equatable {
    public var taskKey: String
    public var taskTitle: String
    public var boardName: String?
    public var startedAt: Date

    public init(taskKey: String, taskTitle: String, boardName: String?, startedAt: Date) {
        self.taskKey = taskKey
        self.taskTitle = taskTitle
        self.boardName = boardName
        self.startedAt = startedAt
    }
}

/// Messages the web app posts to `window.webkit.messageHandlers.taskeni`.
public enum BridgeMessage: Equatable, Sendable {
    public struct Link: Equatable, Sendable {
        public var token: String
        public var apiBase: URL
        public var workspaceId: String
        public var workspaceName: String?
        public var userName: String?
    }

    case link(Link)
    case unlinked
    case timerStarted(TimerInfo)
    case timerStopped(taskKey: String?)
    case badge(Int)

    /// Parses `WKScriptMessage.body` (an NSDictionary for a posted object, or a JSON string).
    public init?(body: Any) {
        var dict = body as? [String: Any]
        if dict == nil, let s = body as? String, let data = s.data(using: .utf8) {
            dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }
        guard let d = dict, let type = d["type"] as? String else { return nil }
        func str(_ k: String) -> String? {
            guard let v = d[k] as? String else { return nil }
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        func num(_ k: String) -> Double? {
            if let n = d[k] as? NSNumber, !(d[k] is Bool) { return n.doubleValue }
            if let s = d[k] as? String { return Double(s) }
            return nil
        }
        switch type {
        case "link":
            guard let token = str("token").map(TokenFormat.normalize), TokenFormat.isValid(token),
                  let base = str("apiBase").flatMap(ServerConfig.parseBaseURL), ServerConfig.isAcceptableAPIBase(base),
                  let ws = str("workspaceId")
            else { return nil }
            self = .link(Link(token: token, apiBase: base, workspaceId: ws, workspaceName: str("workspaceName"), userName: str("userName")))
        case "unlinked":
            self = .unlinked
        case "timer":
            switch str("state") {
            case "started":
                guard let key = str("taskKey") else { return nil }
                let started = num("startedAt").map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()
                self = .timerStarted(TimerInfo(taskKey: key, taskTitle: str("taskTitle") ?? key, boardName: str("boardName"), startedAt: started))
            case "stopped":
                self = .timerStopped(taskKey: str("taskKey"))
            default:
                return nil
            }
        case "badge":
            guard let n = num("count"), n.isFinite else { return nil }
            self = .badge(max(0, Int(n)))
        default:
            return nil
        }
    }
}

public extension Notification.Name {
    /// object: URL — open this web app URL in the main UI (posted by intents, notifications).
    static let taskeniOpenURL = Notification.Name("app.taskeni.openURL")
    /// Show the native quick-add UI.
    static let taskeniShowQuickAdd = Notification.Name("app.taskeni.showQuickAdd")
    /// object: String task key — ask the web app to stop its timer.
    static let taskeniStopTimer = Notification.Name("app.taskeni.stopTimer")
    /// The linked account or token changed.
    static let taskeniLinkChanged = Notification.Name("app.taskeni.linkChanged")
}
