import Foundation
import TaskeniKit

/// The sample workspace's export, built from the store (src/shared/exportFormat.ts `buildExport`,
/// importers/taskeni.js `exportFromStore`). Real workspaces are exported by the server.
enum WorkspaceExport {
    static func fromStore(_ s: AppState, scope: String = "workspace", now: Date = Date()) -> JSONValue {
        let ws = s.workspace ?? [:]
        let pick = { (d: Doc, keys: [String]) in d.filter { keys.contains($0.key) } }
        let drop = { (d: Doc, keys: Set<String>) in d.filter { !keys.contains($0.key) } }
        let boards = s.boards.values.filter { $0.str("wsId") == ws.id && !$0.bool("stub") }.sorted { $0.string("name") < $1.string("name") }
        let ids = Set(boards.map(\.id))
        let tasks = s.tasks.values.filter { ids.contains($0.string("boardId")) }.sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }
        let hidden: Set<String> = ["settledAt", "idleFiredFor", "overdueFiredFor", "remindedFor", "deletedAt", "deletedBy", "timer", "comments", "activity"]
        let outTasks: [Doc] = tasks.map { t in
            var o = drop(t, hidden)
            o["attachments"] = .docs(t.docs("attachments").map { pick($0, ["id", "name", "mime", "size", "uploaderId", "uploadedAt", "url"]) })
            return o
        }
        let comments: [Doc] = tasks.flatMap { t in
            (s.comments[t.id] ?? []).map { c in var c = c; c["taskId"] = .string(t.id); c["boardId"] = t["boardId"]; return c }
        }
        let lists = s.lists.values.filter { ids.contains($0.string("boardId")) }.sorted { $0.id < $1.id }
        let counts: Doc = ["boards": .num(boards.count), "lists": .num(lists.count), "tasks": .num(outTasks.count), "comments": .num(comments.count),
                           "attachments": .num(outTasks.reduce(0) { $0 + $1.docs("attachments").count })]
        return [
            "format": "taskeni-export", "version": 1, "exportedAt": .string(now.ISO8601Format()), "scope": .string(scope),
            "workspace": .object(pick(ws, ["id", "name", "icon", "timezone", "defaultVisibility", "plan"])),
            "people": .docs(ws.strings("memberIds").compactMap { id in
                guard let u = s.users[id] else { return nil }
                var p = pick(u, ["id", "name", "email"])
                p["role"] = ws.doc("roles")[id]
                return p
            }),
            "boards": .docs(boards.map { drop($0, ["inboundToken", "starred"]) }), "lists": .docs(lists), "tasks": .docs(outTasks), "comments": .docs(comments),
            "series": .docs(s.series.values.filter { ids.contains($0.string("boardId")) }), "automations": .array([]), "forms": .array([]),
            "placements": .docs(s.placements.values.filter { ids.contains($0.string("boardId")) }), "counts": .object(counts),
        ]
    }
}
