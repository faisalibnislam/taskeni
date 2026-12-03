import Foundation

/// The contract between the native shells and the web app running in WKWebView.
///
/// Native → web (at document start): `window.TaskeniNative = { platform, version, deviceId,
/// deviceName, linkedWorkspaceId }`; the user agent gets ` TaskeniApp/1.0 (iOS|macOS)` appended.
/// Web → native: `window.webkit.messageHandlers.taskeni.postMessage({ type: … })` (see `BridgeMessage`).
/// Native → web events: `window.dispatchEvent(new CustomEvent("taskeni-native", { detail }))` (see `Event`);
/// a listener that acts on one sets `detail.handled = true` (`handledEventScript`).
/// The web side lives in `src/app-view/features/NativeBridge.jsx` and `src/app-view/features/MacShell.jsx`.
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
    /// On the Mac the page is marked `data-shell="mac"` before it paints, so the web app leaves room
    /// for the window buttons (they sit inside its sidebar; see `src/styles/mac-shell.css`).
    /// `shellVersion`: the app's own MAJOR.UPDATE.PATCH (docs/CROSS_PLATFORM.md; the page shows it in
    /// Settings when it differs from the web's). `features` replaces the platform's default list.
    /// `frame`: the iPhone/iPad app's native frame (docs/IOS_HYBRID_PLAN.md). The app draws the
    /// navigation itself and its native screens read their lists from the page's engine
    /// (src/app-view/features/nativeEngine.js), so the page shows only its content.
    public static func bootstrapScript(platform: Platform, deviceId: String, deviceName: String, linkedWorkspaceId: String?, embed: Bool = false,
                                       shellVersion: String? = nil, features: [String]? = nil, frame: Bool = false) -> String {
        var payload: [String: Any] = [
            "platform": platform.rawValue,
            "version": shellVersion ?? version,
            "deviceId": deviceId,
            "deviceName": deviceName,
            "linkedWorkspaceId": linkedWorkspaceId ?? NSNull(),
            // What this shell can do for the web app. "oauth": the app runs Google and Apple sign-in
            // outside the web view (Google refuses sign-in there); see `OAuthHandoff`.
            // "appleNative" (iPhone/iPad): Sign in with Apple in the app's own sheet (`appleSignIn`).
            "features": features ?? (platform == .ios ? ["oauth", "appleNative"] : ["oauth"]),
        ]
        if frame { payload["frame"] = true }
        let json = (try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]))
            .map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        var mark = embed || frame ? "document.documentElement.setAttribute(\"data-native-embed\", \"\");" : ""
        if frame { mark += "document.documentElement.setAttribute(\"data-native-frame\", \"\");" }
        if platform == .macos { mark += "document.documentElement.setAttribute(\"data-shell\", \"mac\");" }
        return "window.TaskeniNative = Object.freeze(\(json));" + mark
    }

    /// Native → web events.
    public enum Event: Equatable, Sendable {
        case requestLink
        case stopTimer(taskKey: String)
        /// In-app navigation: the web app calls its router (`go(path)`).
        case navigate(path: String)
        /// File › New Task: the web app opens its own new-task dialog.
        case newTask
        /// View › Toggle Sidebar.
        case toggleSidebar
        /// The window entered or left full screen (the window buttons are hidden in full screen).
        case fullscreen(Bool)
        /// Whether the window buttons sit over the page (`inset`) or in a title bar above it
        /// (a window with a visible tab bar, or before the web app supports the inset layout), and
        /// where the buttons end, in CSS px from the left (they don't scale with page zoom).
        case titlebar(inset: Bool, buttonsRight: Double? = nil)
        /// iPhone/iPad: Apple's sheet finished; the page signs in with the identity token.
        case appleCredential(identityToken: String, name: String)
        /// iPhone/iPad: the person closed Apple's sheet (or it failed).
        case appleCancelled
    }

    /// In-app navigation without a page load: the web app routes on popstate (controller `go`).
    public static func navigateScript(path: String) -> String {
        let json = (try? JSONSerialization.data(withJSONObject: [path], options: []))
            .map { String(decoding: $0, as: UTF8.self) } ?? "[\"/\"]"
        return "(function(p){if(location.pathname+location.search!==p){history.pushState(null,'',p);}window.dispatchEvent(new PopStateEvent('popstate'));})(\(json)[0]);"
    }

    public static func eventScript(_ event: Event) -> String {
        "window.dispatchEvent(new CustomEvent(\"\(eventName)\", { detail: \(detailJSON(event)) }));"
    }

    /// Like `eventScript`, but evaluates to `true` when a listener handled the event (it sets
    /// `event.detail.handled = true`). Pages that don't know the event evaluate to `false`, so the
    /// app can fall back (e.g. load the URL instead of routing in-app).
    public static func handledEventScript(_ event: Event) -> String {
        "(function(){var d=\(detailJSON(event));window.dispatchEvent(new CustomEvent(\"\(eventName)\",{detail:d}));return d.handled===true;})()"
    }

    static func detailJSON(_ event: Event) -> String {
        var detail: [String: Any]
        switch event {
        case .requestLink: detail = ["type": "requestLink"]
        case .stopTimer(let key): detail = ["type": "stopTimer", "taskKey": key]
        case .navigate(let path): detail = ["type": "navigate", "path": path]
        case .newTask: detail = ["type": "newTask"]
        case .toggleSidebar: detail = ["type": "toggleSidebar"]
        case .fullscreen(let on): detail = ["type": "fullscreen", "on": on]
        case .titlebar(let inset, let right):
            detail = ["type": "titlebar", "inset": inset]
            if let right, right.isFinite { detail["buttonsRight"] = (right * 10).rounded() / 10 }
        case .appleCredential(let token, let name): detail = ["type": "appleCredential", "identityToken": token, "name": name]
        case .appleCancelled: detail = ["type": "appleCancelled"]
        }
        return (try? JSONSerialization.data(withJSONObject: detail, options: [.sortedKeys]))
            .map { String(decoding: $0, as: UTF8.self) } ?? "{}"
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

/// A board the web app lists for the Mac's Go menu and Dock menu.
public struct BoardRef: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// The board's tile colour as "#RRGGBB" (src/shared/boardColors.ts), when the page sent one.
    public var colorHex: String?
    /// The sidebar section the board is listed under ("Starred", a category's name, "Boards"),
    /// when the page sent one. A starred board is listed twice: under Starred and its own section.
    public var section: String?
    public init(id: String, name: String, colorHex: String? = nil, section: String? = nil) {
        self.id = id
        self.name = name
        self.colorHex = BoardRef.validHex(colorHex)
        let s = section?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.section = (s?.isEmpty ?? true) ? nil : String(s!.prefix(100))
    }

    /// The boards in runs of the same section, in order: [(section title or nil, boards)].
    /// One untitled run when no board names a section, or every board is in the same one.
    public static func grouped(_ boards: [BoardRef]) -> [(title: String?, boards: [BoardRef])] {
        var runs: [(title: String?, boards: [BoardRef])] = []
        for b in boards {
            if let last = runs.last, last.title == b.section { runs[runs.count - 1].boards.append(b) } else { runs.append((b.section, [b])) }
        }
        if runs.count <= 1 { return boards.isEmpty ? [] : [(nil, boards)] }
        return runs
    }

    /// "#RRGGBB" (uppercased) or nil.
    public static func validHex(_ s: String?) -> String? {
        guard let s, s.count == 7, s.first == "#", s.dropFirst().allSatisfy(\.isHexDigit) else { return nil }
        return s.uppercased()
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
    /// The boards in the open workspace, in sidebar order (Mac Go menu, Dock menu).
    case boards(workspaceId: String?, [BoardRef])
    /// The page lays itself out around the Mac window buttons and handles `navigate`, `newTask`,
    /// `toggleSidebar`, `fullscreen` and `titlebar` (sent once per page load in the Mac app).
    case shell(version: Int)
    /// Mouse down on an empty top area (the window drag zones): move the window.
    case windowDrag
    /// Double click on a drag zone: do what System Settings says (zoom, minimise or nothing).
    case titlebarDoubleClick
    /// iPhone/iPad: "Continue with Apple". `nonce` is the SHA-256 (hex) of the page's one-time nonce,
    /// for Apple to put in the identity token.
    case appleSignIn(nonce: String)
    /// iPhone/iPad: the sign-in page couldn't sign in (shown natively; the page may be hidden).
    case authError(String)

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
        case "boards":
            guard let list = d["boards"] as? [Any] else { return nil }
            let boards: [BoardRef] = list.prefix(500).compactMap { item in
                guard let b = item as? [String: Any], let id = b["id"] as? String, !id.isEmpty,
                      let name = (b["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty
                else { return nil }
                return BoardRef(id: id, name: String(name.prefix(200)), colorHex: b["color"] as? String, section: b["section"] as? String)
            }
            self = .boards(workspaceId: str("workspaceId"), boards)
        case "shell":
            self = .shell(version: num("version").flatMap { $0.isFinite ? Int($0) : nil } ?? 1)
        case "windowDrag":
            self = .windowDrag
        case "titlebarDoubleClick":
            self = .titlebarDoubleClick
        case "authError":
            self = .authError(String((str("message") ?? "Couldn't sign in. Try again.").prefix(300)))
        case "appleSignIn":
            guard let nonce = str("nonce"), nonce.count == 64, nonce.allSatisfy(\.isHexDigit) else { return nil }
            self = .appleSignIn(nonce: nonce)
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
