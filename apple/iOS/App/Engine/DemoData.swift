import Foundation
import TaskeniKit

/// The web demo's sample workspace (src/app-view/demo/snapshot.json), moved forward to today like
/// DemoApp.jsx `rebase`. Launch with `-demo` (Debug builds) to run the app on it with no account:
/// edits stay on this device.
enum DemoData {
    static var isRequested: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        false
        #endif
    }

    /// `-open /b/<board>?view=list` (Debug builds): the screen to start on, for screenshots and UI tests.
    static var openPath: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-open"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
        #else
        nil
        #endif
    }

    static func parts() -> ServerParts? {
        guard let url = Bundle.main.url(forResource: "snapshot", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        let snap = rebase(raw)
        let threads = snap["threads"]
        var prefs = snap["boot"]["prefs"].object
        #if DEBUG
        // `-dark`: the sample workspace in the dark theme, for screenshots.
        if ProcessInfo.processInfo.arguments.contains("-dark") { prefs["theme"] = "dark" }
        #endif
        return ServerParts(boot: snap["boot"], prefs: .object(prefs),
                           core: snap["core"], tasks: snap["tasks"], comments: threads["comments"], activity: threads["activity"],
                           notes: snap["notes"], votes: .array([]), placements: .array([]), wsId: snap["wsId"].string)
    }

    private static let day: Double = 86_400_000

    static func rebase(_ snap: JSONValue) -> JSONValue {
        let cal = Calendar.current
        let start = { (ms: Double) in cal.startOfDay(for: Date(timeIntervalSince1970: ms / 1000)).timeIntervalSince1970 * 1000 }
        let days = ((start(Clock.nowMs) - start(snap["capturedAt"].double ?? Clock.nowMs)) / day).rounded()
        guard days != 0 else { return snap }
        let iso = /^\d{4}-\d{2}-\d{2}$/
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let fmt = DateFormatter()
        fmt.calendar = utc
        fmt.timeZone = utc.timeZone
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        func walk(_ v: JSONValue) -> JSONValue {
            switch v {
            case .string(let s):
                guard s.wholeMatch(of: iso) != nil, let d = fmt.date(from: s),
                      let moved = utc.date(byAdding: .day, value: Int(days), to: d) else { return v }
                return .string(fmt.string(from: moved))
            case .number(let n): return n > 1.5e12 && n < 2.2e12 ? .number(n + days * day) : v
            case .array(let a): return .array(a.map(walk))
            case .object(let o): return .object(o.mapValues(walk))
            default: return v
            }
        }
        return walk(snap)
    }
}
