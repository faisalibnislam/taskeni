import Foundation
import TaskeniKit

/// One change for `sync:apply` (convex/sync.ts): `{c, id, op: "put" | "del", f}`.
struct SyncOp: Codable, Equatable, Sendable {
    var c: String
    var id: String
    var op: String
    var f: Doc?

    static func put(_ c: String, _ id: String, _ f: Doc) -> SyncOp { SyncOp(c: c, id: id, op: "put", f: f) }
    static func del(_ c: String, _ id: String) -> SyncOp { SyncOp(c: c, id: id, op: "del", f: nil) }

    var json: JSONValue {
        var o: Doc = ["c": .string(c), "id": .string(id), "op": .string(op)]
        if let f { o["f"] = .object(f) }
        return .object(o)
    }
}

extension Sync {
    // MARK: 2. store diff → ops (diffState in src/app-view/sync.js)

    static func diff(_ prev: AppState, _ next: AppState) -> [SyncOp] {
        var putsWs: [SyncOp] = [], putsMembers: [SyncOp] = [], putsUsers: [SyncOp] = []
        var puts: [String: [SyncOp]] = [:], dels: [String: [SyncOp]] = [:]
        var delsWs: [SyncOp] = [], delsMembers: [SyncOp] = []
        let me = next.userId

        // Workspaces and their membership.
        let member = { (s: AppState) in s.workspaces.filter { !$0.value.bool("invitedOnly") } }
        let prevWs = member(prev)
        for (id, w) in member(next) {
            guard let p = prevWs[id] else {
                putsWs.append(.put("workspaces", id, pick(w, workspaceFields)))
                continue
            }
            let f = diffDoc(pick(p, workspaceFields), pick(w, workspaceFields))
            if !f.isEmpty { putsWs.append(.put("workspaces", id, f)) }
            let pr = p.doc("roles"), nr = w.doc("roles")
            let nIds = Set(w.strings("memberIds"))
            for uid in p.strings("memberIds") {
                if !nIds.contains(uid) { delsMembers.append(.del("members", id + ":" + uid)) }
                else if let role = nr.str(uid), role != pr.str(uid), role != "owner" {
                    putsMembers.append(.put("members", id + ":" + uid, ["role": .string(role)]))
                }
            }
        }
        for id in prevWs.keys where next.workspaces[id] == nil { delsWs.append(.del("workspaces", id)) }

        // People: profile fields, plus my own settings.
        for (id, u) in next.users {
            guard let p = prev.users[id] else { continue }
            var f = diffDoc(pick(p, profileFields), pick(u, profileFields))
            if id == me {
                if !JSONValue.same(.object(prev.prefs), .object(next.prefs)) { f["prefs"] = .object(next.prefs) }
                if prev.currentWorkspaceId != next.currentWorkspaceId { f["currentWorkspaceId"] = JSONValue.from(next.currentWorkspaceId) }
                if !JSONValue.same(prev.onboarding, next.onboarding) {
                    f["onboarding"] = next.onboarding == .null ? .null : ["step": next.onboarding["step"].double.map(JSONValue.number) ?? 1]
                }
            }
            if !f.isEmpty { putsUsers.append(.put("users", id, f)) }
        }

        // Boards, lists, series, tasks, categories.
        for coll in collections {
            let pm = table(prev, coll), nm = table(next, coll)
            for (id, doc) in nm {
                if doc.bool("stub") || (pm[id]?.bool("stub") ?? false) { continue }
                let n = syncFields(coll, doc)
                guard let p = pm[id] else {
                    var f = n
                    if coll == "boards" || coll == "categories" { f["wsId"] = doc["wsId"] }
                    puts[coll, default: []].append(.put(coll, id, f))
                    continue
                }
                let f = diffDoc(syncFields(coll, p), n)
                if !f.isEmpty { puts[coll, default: []].append(.put(coll, id, f)) }
            }
            for (id, p) in pm where nm[id] == nil && !p.bool("stub") { dels[coll, default: []].append(.del(coll, id)) }
        }

        // My starred boards.
        for (id, order) in next.stars where prev.stars[id] != order { puts["stars", default: []].append(.put("stars", id, ["order": .number(order)])) }
        for id in prev.stars.keys where next.stars[id] == nil { dels["stars", default: []].append(.del("stars", id)) }

        // My votes.
        let voted = { (m: [String: Doc], id: String) in m[id]?.strings("ids").contains(me) ?? false }
        for id in Set(prev.votes.keys).union(next.votes.keys) {
            let was = voted(prev.votes, id), now = voted(next.votes, id)
            if now && !was { puts["votes", default: []].append(SyncOp(c: "votes", id: id, op: "put", f: nil)) }
            else if was && !now { dels["votes", default: []].append(.del("votes", id)) }
        }

        // Where tasks also show.
        for (id, p) in next.placements {
            guard let was = prev.placements[id] else {
                puts["placements", default: []].append(.put("placements", id, [
                    "taskId": p["taskId"] ?? .null, "boardId": p["boardId"] ?? .null, "listId": p["listId"] ?? .null,
                    "order": .number(p.num("order") ?? 0),
                ]))
                continue
            }
            var f: Doc = [:]
            if was.str("listId") != p.str("listId") { f["listId"] = p["listId"] }
            if (was.num("order") ?? 0) != (p.num("order") ?? 0) { f["order"] = .number(p.num("order") ?? 0) }
            if !f.isEmpty { puts["placements", default: []].append(.put("placements", id, f)) }
        }
        for id in prev.placements.keys where next.placements[id] == nil { dels["placements", default: []].append(.del("placements", id)) }

        // Comments and history.
        for (taskId, list) in next.comments {
            let pc = byId(prev.comments[taskId] ?? [])
            for c in list {
                guard let p = pc[c.id] else {
                    var f: Doc = ["taskId": .string(taskId), "body": .string(c.string("body")), "reactions": c["reactions"] ?? .object([:])]
                    if let pin = c["pin"], pin != .null { f["pin"] = pin }
                    puts["comments", default: []].append(.put("comments", c.id, f))
                    continue
                }
                var f: Doc = [:]
                if p.string("body") != c.string("body") { f["body"] = .string(c.string("body")) }
                if !JSONValue.same(p["reactions"] ?? .object([:]), c["reactions"] ?? .object([:])) { f["reactions"] = c["reactions"] ?? .object([:]) }
                if let pin = c["pin"], pin != .null, !JSONValue.same(p["pin"], pin) { f["pin"] = pin }
                if !f.isEmpty { puts["comments", default: []].append(.put("comments", c.id, f)) }
            }
        }
        for (taskId, list) in prev.comments where next.tasks[taskId] != nil {
            let nc = Set((next.comments[taskId] ?? []).map(\.id))
            for c in list where !nc.contains(c.id) { dels["comments", default: []].append(.del("comments", c.id)) }
        }
        for (taskId, list) in next.activity {
            let pa = Set((prev.activity[taskId] ?? []).map(\.id))
            for a in list where !pa.contains(a.id) {
                puts["activity", default: []].append(.put("activity", a.id, ["taskId": .string(taskId), "text": .string(a.string("text"))]))
            }
        }

        // Inbox rows.
        let pn = byId(prev.notifications), nn = byId(next.notifications)
        for n in next.notifications {
            guard let p = pn[n.id] else {
                puts["notifications", default: []].append(.put("notifications", n.id, [
                    "userId": n["userId"] ?? .null, "kind": n["kind"] ?? .null, "taskId": n["taskId"] ?? .null,
                    "text": n["text"] ?? "", "read": .bool(n.bool("read")),
                ]))
                continue
            }
            var f: Doc = [:]
            for k in ["read", "archived", "bookmarked"] where p.bool(k) != n.bool(k) { f[k] = .bool(n.bool(k)) }
            if !f.isEmpty { puts["notifications", default: []].append(.put("notifications", n.id, f)) }
        }
        for n in prev.notifications where nn[n.id] == nil && n.str("userId") == me { dels["notifications", default: []].append(.del("notifications", n.id)) }

        // Invitations the workspace sends.
        let inviteFields = ["role", "status", "boardId", "sentAt", "expiresAt"]
        let pi = byId(prev.invitations.filter { !$0.bool("mine") }), ni = byId(next.invitations.filter { !$0.bool("mine") })
        for (id, i) in ni {
            guard let p = pi[id] else {
                puts["invitations", default: []].append(.put("invitations", id, [
                    "wsId": i["wsId"] ?? .null, "email": i["email"] ?? .null, "role": i["role"] ?? .null, "boardId": i["boardId"] ?? .null,
                ]))
                continue
            }
            let f = diffDoc(pick(p, inviteFields), pick(i, inviteFields))
            if !f.isEmpty { puts["invitations", default: []].append(.put("invitations", id, f)) }
        }
        for id in pi.keys where ni[id] == nil { dels["invitations", default: []].append(.del("invitations", id)) }

        // Order: parents before children; deletes children first (as the web does).
        var out = putsWs + putsUsers
        for c in ["categories", "boards", "lists", "series", "tasks", "placements", "comments", "activity", "notifications", "invitations"] { out += puts[c] ?? [] }
        out += putsMembers + (puts["stars"] ?? []) + (puts["votes"] ?? [])
        for c in ["placements", "votes", "stars", "notifications", "comments", "tasks", "series", "lists", "boards", "categories", "invitations"] { out += dels[c] ?? [] }
        out += delsMembers + delsWs
        return out
    }

    static func table(_ s: AppState, _ coll: String) -> [String: Doc] {
        switch coll {
        case "categories": s.categories
        case "boards": s.boards
        case "lists": s.lists
        case "series": s.series
        case "tasks": s.tasks
        default: [:]
        }
    }

    static func pick(_ d: Doc, _ keys: [String]) -> Doc {
        var out: Doc = [:]
        for k in keys { if let v = d[k], v != .null { out[k] = v } }
        return out
    }

    static func syncFields(_ coll: String, _ doc: Doc) -> Doc {
        let skip = serverOwned[coll] ?? []
        var out: Doc = [:]
        for (k, v) in doc where !skip.contains(k) {
            out[k] = k == "attachments" ? .docs(syncableAttachments(v.array.map(\.object))) : v
        }
        return out
    }

    /// Uploads still in flight have no storage id; they join the synced state once they finish.
    static func syncableAttachments(_ list: [Doc]) -> [Doc] {
        list.filter { $0.str("storageId") != nil || $0.str("from") != nil }.map { a in
            var o: Doc = ["id": a["id"] ?? .null, "name": a["name"] ?? .null, "mime": a["mime"] ?? .null, "size": a["size"] ?? .null,
                          "uploaderId": a["uploaderId"] ?? .null, "uploadedAt": a["uploadedAt"] ?? .null]
            if let s = a["storageId"], s != .null { o["storageId"] = s } else { o["from"] = a["from"] ?? .null }
            return o
        }
    }

    static func diffDoc(_ prev: Doc, _ next: Doc) -> Doc {
        var f: Doc = [:]
        for k in Set(prev.keys).union(next.keys) where !JSONValue.same(prev[k], next[k]) { f[k] = next[k] ?? .null }
        return f
    }

    // MARK: 3. replay unconfirmed ops on a fresh snapshot (applyOps in src/app-view/sync.js)

    static func apply(_ ops: [SyncOp], to s: inout AppState) {
        for o in ops {
            let f = o.f ?? [:]
            switch o.c {
            case "stars":
                if o.op == "del" { s.stars[o.id] = nil } else { s.stars[o.id] = f.num("order") ?? 0 }
            case "placements":
                if o.op == "del" { s.placements[o.id] = nil; break }
                var p = s.placements[o.id] ?? ["id": .string(o.id), "createdBy": .string(s.userId), "createdAt": .nowMs, "listEnteredAt": .nowMs]
                for (k, v) in f { p[k] = v }
                s.placements[o.id] = p
            case "votes":
                var e = s.votes[o.id] ?? ["id": .string(o.id), "ids": .array([]), "pub": 0]
                var ids = e.strings("ids").filter { $0 != s.userId }
                if o.op != "del" { ids.append(s.userId) }
                e["ids"] = .strings(ids)
                s.votes[o.id] = e
            case "categories":
                if o.op == "del" {
                    s.categories[o.id] = nil
                    for (bid, b) in s.boards where b.str("categoryId") == o.id { s.boards[bid]?["categoryId"] = .null }
                    break
                }
                var c = s.categories[o.id] ?? ["id": .string(o.id)]
                for (k, v) in f { c[k] = v }
                s.categories[o.id] = c
            case "boards", "lists", "series", "tasks":
                var m = table(s, o.c)
                if o.op == "del" { m[o.id] = nil } else {
                    var d = m[o.id] ?? (o.c == "tasks" ? ["id": .string(o.id), "key": "", "attachments": .array([])] : ["id": .string(o.id)])
                    for (k, v) in f { d[k] = v }
                    m[o.id] = d
                }
                switch o.c {
                case "boards": s.boards = m
                case "lists": s.lists = m
                case "series": s.series = m
                default: s.tasks = m
                }
            case "comments":
                if o.op == "del" {
                    for k in s.comments.keys { s.comments[k]?.removeAll { $0.id == o.id } }
                    break
                }
                let owner = f.str("taskId") ?? s.comments.first { $0.value.contains { $0.id == o.id } }?.key
                guard let owner, s.tasks[owner] != nil else { break }
                var list = s.comments[owner] ?? []
                if let i = list.firstIndex(where: { $0.id == o.id }) {
                    for (k, v) in f where k != "taskId" { list[i][k] = v }
                } else {
                    list.append(["id": .string(o.id), "authorId": .string(s.userId), "body": f["body"] ?? "", "createdAt": .nowMs,
                                 "editedAt": .null, "reactions": f["reactions"] ?? .object([:]), "pin": f["pin"] ?? .null])
                }
                s.comments[owner] = list
            case "activity":
                let tid = f.string("taskId")
                guard s.tasks[tid] != nil, !(s.activity[tid] ?? []).contains(where: { $0.id == o.id }) else { break }
                s.activity[tid, default: []].append(["id": .string(o.id), "userId": .string(s.userId), "text": f["text"] ?? "", "at": .nowMs])
            case "notifications":
                if o.op == "del" { s.notifications.removeAll { $0.id == o.id }; break }
                if let i = s.notifications.firstIndex(where: { $0.id == o.id }) {
                    for (k, v) in f { s.notifications[i][k] = v }
                } else if f.str("userId") == s.userId {
                    var n: Doc = ["id": .string(o.id), "at": .nowMs]
                    for (k, v) in f { n[k] = v }
                    s.notifications.insert(n, at: 0)
                }
            case "invitations":
                if o.op == "del" { s.invitations.removeAll { $0.id == o.id }; break }
                if let i = s.invitations.firstIndex(where: { $0.id == o.id }) {
                    for (k, v) in f { s.invitations[i][k] = v }
                } else {
                    var n: Doc = ["id": .string(o.id), "status": "pending", "sentAt": .nowMs, "expiresAt": .number(Clock.nowMs + 7 * 86_400_000)]
                    for (k, v) in f { n[k] = v }
                    s.invitations.append(n)
                }
            case "workspaces":
                if o.op == "del" { s.workspaces[o.id] = nil; break }
                var w = s.workspaces[o.id] ?? ["id": .string(o.id), "taskSeq": 0, "ownerId": .string(s.userId),
                                               "roles": [s.userId: "owner"], "memberIds": .strings([s.userId])]
                for (k, v) in f { w[k] = v }
                s.workspaces[o.id] = w
            case "members":
                let parts = o.id.split(separator: ":", maxSplits: 1).map(String.init)
                guard parts.count == 2, var w = s.workspaces[parts[0]] else { break }
                var roles = w.doc("roles")
                if o.op == "del" {
                    w["memberIds"] = .strings(w.strings("memberIds").filter { $0 != parts[1] })
                    roles[parts[1]] = nil
                } else { roles[parts[1]] = f["role"] }
                w["roles"] = .object(roles)
                s.workspaces[parts[0]] = w
            case "users":
                guard var u = s.users[o.id] else { break }
                for k in profileFields where f[k] != nil { u[k] = f[k] }
                s.users[o.id] = u
                if o.id == s.userId {
                    if let p = f["prefs"] { s.prefs = p.object }
                    if let w = f["currentWorkspaceId"] { s.currentWorkspaceId = w.string }
                    if let ob = f["onboarding"] { s.onboarding = ob }
                }
            default: break
            }
        }
    }
}
