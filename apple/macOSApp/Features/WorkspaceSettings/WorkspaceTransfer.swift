import Foundation
import TaskeniKit

/// Moving workspace data in and out: the server's JSON exports and backups, Taskeni files in
/// either format, and writing an import's ops.
@MainActor
enum WorkspaceTransfer {
    /// The server's export format (`src/shared/exportFormat.ts`: top-level `boards`, `lists`,
    /// `tasks` arrays) rewritten as this app's (`core.boards`, `core.lists`, `tasks`), which the
    /// shared importer reads. Other files pass through unchanged. With `board`, keeps that board
    /// only (restoring one board from a backup).
    nonisolated static func normalized(_ json: JSONValue, board: String? = nil) -> JSONValue {
        let isExport = json["format"].string == "taskeni-export"
        guard isExport || board != nil else { return json }
        var boards = isExport ? json["boards"].array : json["core"]["boards"].array
        var lists = isExport ? json["lists"].array : json["core"]["lists"].array
        var tasks = json["tasks"].array
        if let board {
            boards = boards.filter { $0["id"].string == board }
            lists = lists.filter { $0["boardId"].string == board }
            tasks = tasks.filter { $0["boardId"].string == board }
        }
        // A backup keeps archived boards; a board picked to restore comes back even if it was.
        if board != nil {
            boards = boards.map { b in
                guard case .object(var o) = b else { return b }
                o["archived"] = false
                return .object(o)
            }
        }
        return ["core": ["boards": .array(boards), "lists": .array(lists)], "tasks": .array(tasks)]
    }

    /// Whether a file is one of Taskeni's exports (either format).
    nonisolated static func isTaskeniFile(_ json: JSONValue) -> Bool {
        if json["format"].string == "taskeni-export" { return true }
        if case .array = json["core"]["boards"] { return true }
        if case .object = json["boards"], case .object = json["tasks"] { return true }
        return false
    }

    /// Writes an import plan's batches, reporting progress from 0 to 1.
    static func write(_ plan: ImportPlan, progress: @escaping (Double) -> Void) async throws {
        guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId, let me = AccountStore.shared.me else {
            throw ConvexClient.Failure.signedOut
        }
        let batches = plan.batches(wsId: wsId, meId: me.id, uid: AccountStore.uid)
        progress(0)
        for (i, ops) in batches.enumerated() {
            try await client.apply(ops)
            progress(Double(i + 1) / Double(max(batches.count, 1)))
        }
        await BoardAdmin.shared.load()
        await AppState.shared.refreshAll()
    }

    /// Downloads `url` into a temporary file named `name` (exports and backups that came as links).
    nonisolated static func download(_ url: URL, name: String) async throws -> URL {
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ConvexClient.Failure.function("HTTP \(http.statusCode)")
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: file)
        return file
    }

    /// A server export (`dataExport:exportWorkspace` and friends): `{ name, json }` or `{ name, url }`.
    static func exportFile(_ r: JSONValue) async throws -> URL {
        let name = r["name"].string ?? "Taskeni export.json"
        if let json = r["json"].string {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try Data(json.utf8).write(to: file)
            return file
        }
        guard let s = r["url"].string, let url = URL(string: s) else { throw ConvexClient.Failure.server("") }
        return try await download(url, name: name)
    }
}
