import Foundation

public extension NewTask {
    /// The POST /tasks body for a parsed quick-add line. Repeat rules aren't part of the REST API;
    /// the first occurrence becomes the due date (set the repeat in the app).
    init(parsed p: QuickAddResult, board: String, list: String? = nil, description: String? = nil) {
        self.init(
            board: board,
            list: list,
            title: p.title,
            description: description,
            assignees: p.assigneeIds.isEmpty ? nil : p.assigneeIds,
            dueDate: p.dueDate,
            dueTime: p.dueTime,
            priority: p.priority == .none ? nil : p.priority.rawValue,
            labels: p.labelIds.isEmpty ? nil : p.labelIds
        )
    }
}

/// Turns what another app shared (page title, text, URL) into a task title and description.
public enum SharedContent {
    public static func draft(title: String?, text: String?, url: URL?) -> (title: String, description: String) {
        let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lines = (text ?? "").components(separatedBy: .newlines)
        let firstLineIndex = lines.firstIndex { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let firstLine = firstLineIndex.map { lines[$0].trimmingCharacters(in: .whitespaces) } ?? ""

        var taskTitle = cleanTitle
        var rest: [String] = []
        if taskTitle.isEmpty {
            taskTitle = firstLine
            if let i = firstLineIndex { rest = Array(lines[(i + 1)...]) }
        } else if !(text ?? "").isEmpty && text?.trimmingCharacters(in: .whitespacesAndNewlines) != cleanTitle {
            rest = lines
        }
        if taskTitle.isEmpty, let url { taskTitle = url.host.map { "Read \($0)" } ?? url.absoluteString }
        if taskTitle.isEmpty { taskTitle = "Shared item" }
        if (taskTitle as NSString).length > 500 { taskTitle = String(taskTitle.prefix(497)) + "…" }

        var description: [String] = []
        if let url { description.append(url.absoluteString) }
        let restText = rest.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if !restText.isEmpty && restText != url?.absoluteString { description.append(restText) }
        return (taskTitle, description.joined(separator: "\n\n"))
    }
}

/// `taskeni://` links the app understands (share extension hand-off, notifications, Shortcuts).
public enum DeepLink: Equatable, Sendable {
    /// Create a task on the default board (from the share extension).
    case addTask(title: String, description: String?)
    /// Open a task by key (TSK-42) or id.
    case openTask(String)
    /// Open a path of the web app (/b/…/t/…).
    case openPath(String)
    case quickAdd

    public static let scheme = "taskeni"

    public var url: URL {
        var c = URLComponents()
        c.scheme = Self.scheme
        switch self {
        case .addTask(let title, let description):
            c.host = "add"
            c.queryItems = [URLQueryItem(name: "title", value: title)] + (description.map { [URLQueryItem(name: "description", value: $0)] } ?? [])
        case .openTask(let key):
            c.host = "task"
            c.queryItems = [URLQueryItem(name: "key", value: key)]
        case .openPath(let path):
            c.host = "open"
            c.queryItems = [URLQueryItem(name: "path", value: path)]
        case .quickAdd:
            c.host = "quick-add"
        }
        return c.url!
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let q = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        switch c.host?.lowercased() {
        case "add":
            guard let title = q["title"]?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
            let d = q["description"].flatMap { $0.isEmpty ? nil : $0 }
            self = .addTask(title: title, description: d)
        case "task":
            let key = q["key"] ?? c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !key.isEmpty else { return nil }
            self = .openTask(key)
        case "open":
            guard let path = q["path"], path.hasPrefix("/"), !path.hasPrefix("//") else { return nil }
            self = .openPath(path)
        case "quick-add":
            self = .quickAdd
        default:
            return nil
        }
    }
}
