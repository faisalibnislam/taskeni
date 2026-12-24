import Foundation
import Testing
import TaskeniKit
@testable import TaskeniApp

/// The ported store rules (src/app-view/sync.js): snapshot → store, store diff → ops, ops replayed.
struct SyncTests {
    private func parts() -> ServerParts {
        ServerParts(
            boot: [
                "signedIn": true, "mfaRequired": false, "userId": "u1", "currentWorkspaceId": "ws1",
                "users": ["u1": ["id": "u1", "name": "Dana"], "u2": ["id": "u2", "name": "Priya"]],
                "workspaces": ["ws1": ["id": "ws1", "name": "Airly", "ownerId": "u1", "roles": ["u1": "owner", "u2": "member"], "memberIds": ["u1", "u2"]]],
                "myInvitations": [], "account": ["email": "d@x.com", "sessionStartedAt": 1],
            ],
            prefs: ["theme": "light"],
            core: [
                "boards": [["id": "b1", "wsId": "ws1", "name": "Launch", "memberIds": ["u1"], "listOrder": ["l1"], "labels": []]],
                "lists": [["id": "l1", "wsId": "ws1", "boardId": "b1", "name": "To do"]],
                "series": [], "invitations": [], "categories": [], "stars": [["id": "b1", "order": 0]],
            ],
            tasks: [["id": "t1", "wsId": "ws1", "boardId": "b1", "listId": "l1", "key": "TSK-1", "title": "Ship", "done": false,
                     "assigneeIds": [], "labelIds": [], "checklists": [], "attachments": [], "followers": [], "order": 1,
                     "createdAt": 5, "updatedAt": 5]],
            comments: [["id": "c1", "taskId": "t1", "authorId": "u2", "body": "Hi", "createdAt": 10]],
            activity: [["id": "a1", "taskId": "t1", "userId": "u1", "text": "created", "at": 6]],
            notes: [["id": "n1", "userId": "u1", "kind": "mention", "text": "x", "at": 9, "read": false]],
            votes: [], placements: [], wsId: "ws1")
    }

    @Test func buildsTheStoreLikeTheWeb() {
        let s = Sync.buildState(parts())
        #expect(s.userId == "u1")
        #expect(s.tasks["t1"]?.string("title") == "Ship")
        #expect(s.comments["t1"]?.first?.string("body") == "Hi")
        #expect(s.activity["t1"]?.count == 1)
        #expect(s.stars["b1"] == 0)
        #expect(s.prefs.str("theme") == "light")
        #expect(s.prefs.doc("notify").bool("mentions"))
    }

    @Test func anEditSendsOnlyWhatChanged() {
        let prev = Sync.buildState(parts())
        var next = prev
        next.tasks["t1"]?["title"] = "Ship it"
        next.tasks["t1"]?["updatedAt"] = 99 // server-owned: never sent
        let ops = Sync.diff(prev, next)
        #expect(ops == [.put("tasks", "t1", ["title": "Ship it"])])
    }

    @Test func aNewTaskLeavesServerFieldsOut() {
        let prev = Sync.buildState(parts())
        var next = prev
        next.tasks["t2"] = ["id": "t2", "key": "", "boardId": "b1", "listId": "l1", "title": "New", "createdAt": 1]
        let ops = Sync.diff(prev, next)
        #expect(ops.count == 1)
        #expect(ops[0].f?["key"] == nil)
        #expect(ops[0].f?["createdAt"] == nil)
        #expect(ops[0].f?["title"] == "New")
    }

    @Test func commentsStarsVotesAndInboxBecomeTheirOwnOps() {
        let prev = Sync.buildState(parts())
        var next = prev
        next.comments["t1"]?.append(["id": "c2", "body": "Done?", "reactions": [:]])
        next.stars["b1"] = nil
        next.votes["t1"] = ["id": "t1", "ids": ["u1"], "pub": 0]
        next.notifications[0]["read"] = true
        let ops = Sync.diff(prev, next)
        #expect(ops.contains(.put("comments", "c2", ["taskId": "t1", "body": "Done?", "reactions": [:]])))
        #expect(ops.contains(.del("stars", "b1")))
        #expect(ops.contains(SyncOp(c: "votes", id: "t1", op: "put", f: nil)))
        #expect(ops.contains(.put("notifications", "n1", ["read": true])))
    }

    @Test func roleChangesAndRemovalsBecomeMemberOps() {
        let prev = Sync.buildState(parts())
        var next = prev
        next.workspaces["ws1"]?["roles"] = ["u1": "owner", "u2": "admin"]
        var ops = Sync.diff(prev, next)
        #expect(ops == [.put("members", "ws1:u2", ["role": "admin"])])
        next = prev
        next.workspaces["ws1"]?["memberIds"] = ["u1"]
        ops = Sync.diff(prev, next)
        #expect(ops == [.del("members", "ws1:u2")])
    }

    @Test func myPrefsAndWorkspaceGoOnMyUser() {
        let prev = Sync.buildState(parts())
        var next = prev
        next.prefs["theme"] = "dark"
        let ops = Sync.diff(prev, next)
        #expect(ops.count == 1)
        #expect(ops[0].c == "users" && ops[0].id == "u1")
        #expect(ops[0].f?["prefs"]?["theme"] == "dark")
    }

    @Test func unconfirmedOpsReplayOnAFreshSnapshot() {
        var s = Sync.buildState(parts())
        Sync.apply([
            .put("tasks", "t1", ["done": true]),
            .put("tasks", "t9", ["title": "Offline", "boardId": "b1", "listId": "l1"]),
            .put("comments", "c5", ["taskId": "t1", "body": "Later"]),
            .del("stars", "b1"),
            .put("members", "ws1:u2", ["role": "admin"]),
        ], to: &s)
        #expect(s.tasks["t1"]?.bool("done") == true)
        #expect(s.tasks["t9"]?.string("title") == "Offline")
        #expect(s.comments["t1"]?.last?.string("body") == "Later")
        #expect(s.stars["b1"] == nil)
        #expect(s.workspaces["ws1"]?.doc("roles").str("u2") == "admin")
        // Replaying what is already there sends nothing new.
        #expect(Sync.diff(s, s).isEmpty)
    }

    @Test func idsLookLikeTheWebs() {
        let id = UID.make("t")
        let parts = id.split(separator: "_")
        #expect(parts.count == 3 && parts[0] == "t")
        #expect(UID.make("t") != id)
    }
}

struct UndoTests {
    @Test func undoPutsBackOnlyWhatTheEditChanged() {
        var old = AppState()
        old.tasks = ["t": ["id": "t", "title": "A", "priority": "low"], "gone": ["id": "gone", "title": "G"]]
        old.notifications = [["id": "n1", "read": false], ["id": "n2", "read": false]]
        var new = old
        new.tasks["t"]?["priority"] = "high"
        new.tasks["gone"] = nil
        new.tasks["added"] = ["id": "added"]
        new.notifications = [["id": "n1", "read": true]]
        // Since then a teammate renamed the task and a new notification came in.
        var now = new
        now.tasks["t"]?["title"] = "B"
        now.notifications.insert(["id": "n3", "read": false], at: 0)
        Engine.revert(&now, from: new, to: old)
        #expect(now.tasks["t"] == ["id": "t", "title": "B", "priority": "low"])
        #expect(now.tasks["gone"] != nil)
        #expect(now.tasks["added"] == nil)
        #expect(Set(now.notifications.map(\.id)) == ["n1", "n2", "n3"])
        #expect(now.notifications.first { $0.id == "n1" }?.bool("read") == false)
    }
}

struct RouteTests {
    @Test func webPathsOpenTheRightPlaces() {
        #expect(Route.parse("/b/b1/t/t1#c-c9") == [.board("b1", view: nil), .task("t1")])
        #expect(Route.parse("/b/b1?view=list") == [.board("b1", view: "list")])
        #expect(Route.parse("/settings/security") == [.settings("menu"), .settings("security")])
        #expect(Route.parse("/settings") == [.settings("menu")])
        #expect(Route.parse("/team/insights") == [.team("insights")])
        #expect(Route.parse("/team/u42") == [.person("u42")])
        #expect(Route.parse("/nonsense") == [.home])
    }

    @Test @MainActor func aCommentLinkKeepsWhereToLand() throws {
        let path = AppModel.pathAndQuery(of: try #require(URL(string: "https://app.taskeni.app/b/b1/t/t1?x=1#c-c9")))
        #expect(path == "/b/b1/t/t1?x=1#c-c9")
        let router = Router()
        router.open(path: path)
        #expect(router.root == .boards)
        #expect(router.stack == [.board("b1", view: nil), .task("t1")])
        #expect(WorkUI.shared.takeFocus("t1") == "c-c9")
    }
}

struct FloatingTests {
    let window = CGRect(x: 0, y: 62, width: 402, height: 778)

    @Test func aPanelOpensUnderItsControlAndStaysInTheWindow() {
        // The Filter button at the right edge: its panel lines up with the button's right edge.
        let filter = CGRect(x: 312, y: 365, width: 74, height: 28)
        #expect(TKFloatingSpec(width: 300, align: .trailing).place(anchor: filter, natural: .init(width: 300, height: 400), in: window) == CGRect(x: 86, y: 399, width: 300, height: 400))
        // Lined up on the left it would leave the window: it's pushed back in, 8 from the edge.
        #expect(TKFloatingSpec(width: 300).place(anchor: filter, natural: .init(width: 300, height: 400), in: window).maxX == 394)
    }

    @Test func aPanelOpensUpwardsOrScrollsWhenItDoesNotFit() {
        let low = CGRect(x: 20, y: 700, width: 100, height: 30)
        #expect(TKFloatingSpec(width: 200).place(anchor: low, natural: .init(width: 200, height: 300), in: window).maxY == 694)
        // Taller than either side: the bigger side's height, and it scrolls.
        let tall = TKFloatingSpec(width: 200).place(anchor: low, natural: .init(width: 200, height: 2000), in: window)
        #expect(tall.minY == 70 && tall.maxY == 694)
    }
}
