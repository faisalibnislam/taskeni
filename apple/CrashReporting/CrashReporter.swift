import Foundation
import Sentry

/// Crash and error reporting through Sentry, for the iPhone/iPad shell and the Mac app
/// (apple/README.md → Crash reporting).
///
/// It starts only when the build has a DSN: the `SENTRY_DSN` build setting, set in the git-ignored
/// `Config/Team.xcconfig`, becomes the Info.plist key `SentryDSN`. With no DSN nothing starts and
/// nothing is sent.
///
/// Privacy (owner's decision): no default PII (no IP address, email or names), no session replay,
/// screenshots or view hierarchy, no tracing, and URLs lose their query strings and fragments
/// (they can carry tokens). The only account detail sent is the linked workspace id, as a tag.
enum CrashReporter {
    /// The Info.plist key that carries the DSN.
    static let infoKey = "SentryDSN"

    /// Whether `start()` started the SDK.
    nonisolated(unsafe) private(set) static var isRunning = false

    /// The DSN in `info`, or nil when it's missing, empty or not an http(s) URL with a host.
    /// An unexpanded `$(SENTRY_DSN)` also counts as missing.
    static func dsn(from info: [String: Any]?) -> String? {
        guard let raw = info?[infoKey] as? String else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains("$("),
              let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host?.isEmpty == false, url.user?.isEmpty == false
        else { return nil }
        return value
    }

    /// Starts Sentry if this build has a DSN. Call it first thing at launch.
    @discardableResult
    static func start(bundle: Bundle = .main) -> Bool {
        guard !isRunning, let dsn = dsn(from: bundle.infoDictionary) else { return false }
        let info = bundle.infoDictionary ?? [:]
        let id = bundle.bundleIdentifier ?? "app.taskeni"
        let version = info["CFBundleShortVersionString"] as? String ?? "0"
        let build = info["CFBundleVersion"] as? String ?? "0"

        SentrySDK.start { options in
            options.dsn = dsn
            #if DEBUG
            options.environment = "debug"
            #else
            options.environment = "release"
            #endif
            options.releaseName = "\(id)@\(version)+\(build)"

            // Privacy.
            options.sendDefaultPii = false
            options.enableCaptureFailedRequests = false   // would attach request URLs and headers
            options.tracesSampleRate = 0                    // no performance tracing
            #if os(iOS)
            options.attachScreenshot = false
            options.attachViewHierarchy = false
            options.sessionReplay.sessionSampleRate = 0
            options.sessionReplay.onErrorSampleRate = 0
            #endif

            // Crashes and hangs.
            options.enableCrashHandler = true
            options.enableAppHangTracking = true
            #if os(macOS)
            // AppKit swallows exceptions on the main thread by default; report them (and crash).
            options.enableUncaughtNSExceptionReporting = true
            #endif

            options.beforeBreadcrumb = { scrub($0) }
            options.beforeSend = { scrub($0) }
        }
        isRunning = true
        return true
    }

    /// Tags events with the linked workspace (nil removes the tag). No user is set: the bridge
    /// doesn't pass the internal user id, and names and emails are never sent.
    static func setWorkspace(_ workspaceId: String?) {
        guard isRunning else { return }
        SentrySDK.configureScope { scope in
            if let workspaceId, !workspaceId.isEmpty {
                scope.setTag(value: workspaceId, key: "workspaceId")
            } else {
                scope.removeTag(key: "workspaceId")
            }
        }
    }

    // MARK: - scrubbing

    /// `url` without its query string and fragment (they can carry tokens); other text unchanged.
    static func stripQuery(_ text: String) -> String {
        guard var parts = URLComponents(string: text), parts.scheme != nil,
              parts.query != nil || parts.fragment != nil
        else { return text }
        parts.query = nil
        parts.fragment = nil
        return parts.string ?? text
    }

    /// Strips query strings from every URL a breadcrumb carries.
    static func scrub(_ crumb: Breadcrumb) -> Breadcrumb? {
        if let message = crumb.message { crumb.message = stripURLs(in: message) }
        if let data = crumb.data {
            for (key, value) in data {
                if key == "http.query" || key == "http.fragment" {
                    crumb.setData(value: nil, key: key)   // nil removes the key
                } else if let s = value as? String {
                    let clean = stripURLs(in: s)
                    if clean != s { crumb.setData(value: clean, key: key) }
                }
            }
        }
        return crumb
    }

    /// Drops anything personal Sentry could add on its own, and query strings from URLs.
    static func scrub(_ event: Event) -> Event? {
        event.serverName = nil
        if let user = event.user {
            user.email = nil
            user.username = nil
            user.name = nil
            user.ipAddress = nil
            user.geo = nil
        }
        if var device = event.context?["device"] {
            device.removeValue(forKey: "name")
            event.context?["device"] = device
        }
        if let request = event.request, let url = request.url { request.url = stripQuery(url) }
        event.request?.queryString = nil
        event.request?.cookies = nil
        event.request?.headers = nil
        event.breadcrumbs = event.breadcrumbs?.compactMap { scrub($0) }
        return event
    }

    /// Strips query strings and fragments from any http(s) URLs inside `text`.
    static func stripURLs(in text: String) -> String {
        guard text.contains("?") || text.contains("#") else { return text }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return text }
        var result = text
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let found = String(result[range])
            let clean = stripQuery(found)
            if clean != found { result.replaceSubrange(range, with: clean) }
        }
        return result
    }
}
