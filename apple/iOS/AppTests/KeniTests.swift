import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// Keni AI's proposed changes (features/assistant/apply.js), one check for every kind the server can
/// propose (CHANGE_TYPES in convex/lib/assistant.ts).
@MainActor
struct KeniApplyTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let type: String
        let change: Doc
        let check: @MainActor @Sendable (AppState) -> Bool
        var testDescription: String { type }
        init(_ type: String, _ change: Doc, _ check: @escaping @MainActor @Sendable (AppState) -> Bool) { self.type = type; self.change = change; self.check = check }
    }

    static let kinds = ["create", "move", "rename", "describe", "due", "start", "reminder", "snooze", "repeat", "assign", "unassign", "follow", "unfollow",
                        "label", "unlabel", "priority", "complete", "reopen", "comment", "checklist", "check", "uncheck", "block", "unblock",
                        "estimate", "log_time", "field", "archive_task",
                        "create_board", "rename_board", "describe_board", "board_icon", "board_visibility", "archive_board",
                        "create_list", "rename_list", "reorder_list", "wip_limit", "archive_list", "create_label", "rename_label",
                        "invite", "set_role", "workspace_settings", "notification_setting", "automation", "share_link"]

    /// t1 to change; t2 is done, assigned to Priya, labelled, followed, and blocked by t1.
    static var start: AppState {
        var s = TaskFixture.state
        for (k, v) in ["done": true, "listId": "l_done", "assigneeIds": ["priya"], "labelIds": ["lb"], "followers": ["priya"], "blockedBy": ["t1"],
                       "checklists": [["id": "cl2", "title": "More", "items": [["id": "ci2", "text": "Send", "done": true]]]]] as Doc { s.tasks["t2"]?[k] = v }
        s.tasks["t1"]?["dueDate"] = "2026-12-30"
        return s
    }

    nonisolated static let cases: [Case] = [
        Case("create", ["boardId": "b", "listId": "l_todo", "title": "Follow-up", "userIds": ["priya"], "labelIds": ["lb"], "priority": "high", "date": "2026-12-30", "time": "14:00", "parentId": "t1"]) { s in
            let t = s.tasks.values.first { $0.string("title") == "Follow-up" }
            return t?.str("dueTime") == "14:00" && t?.str("parentId") == "t1" && t?.strings("followers") == ["me", "priya"] && t?.strings("labelIds") == ["lb"]
                && s.notifications.first?.str("userId") == "priya" && s.activity["t1"]?.last?.string("text") == "added subtask \"Follow-up\""
        },
        Case("move", ["taskId": "t1", "listId": "l_done"]) { $0.tasks["t1"]?.str("listId") == "l_done" && $0.tasks["t1"]?.bool("done") == true },
        Case("rename", ["taskId": "t1", "title": "Write the brief"]) { $0.tasks["t1"]?.string("title") == "Write the brief" },
        Case("describe", ["taskId": "t1", "mode": "append", "description": "More"]) { $0.tasks["t1"]?.string("description") == "Old text\n\nMore" },
        Case("due", ["taskId": "t1", "date": .null]) { $0.tasks["t1"]?.str("dueDate") == nil && $0.activity["t1"]?.last?.string("text") == "removed the due date" },
        Case("start", ["taskId": "t1", "date": "2026-12-22"]) { $0.tasks["t1"]?.str("startDate") == "2026-12-22" },
        Case("reminder", ["taskId": "t1", "reminder": "1"]) { $0.tasks["t1"]?.str("reminder") == "1" },
        Case("snooze", ["taskId": "t1", "date": "2027-01-04"]) { $0.tasks["t1"]?.str("snoozedUntil") == "2027-01-04" },
        Case("repeat", ["taskId": "t1", "rule": ["freq": "weekly", "weekdays": [1], "startDate": "2026-12-28"]]) { $0.series.count == 1 && $0.tasks["t1"]?.str("seriesId") != nil },
        Case("assign", ["taskId": "t1", "userId": "priya"]) { $0.tasks["t1"]?.strings("assigneeIds") == ["priya"] && $0.tasks["t1"]?.strings("followers") == ["priya"] && $0.notifications.count == 1 },
        Case("unassign", ["taskId": "t2", "userId": "priya"]) { $0.tasks["t2"]?.strings("assigneeIds") == [] },
        Case("follow", ["taskId": "t1", "userId": "me"]) { $0.tasks["t1"]?.strings("followers") == ["me"] },
        Case("unfollow", ["taskId": "t2", "userId": "priya"]) { $0.tasks["t2"]?.strings("followers") == [] },
        Case("label", ["taskId": "t1", "labelId": "lb"]) { $0.tasks["t1"]?.strings("labelIds") == ["lb"] },
        Case("unlabel", ["taskId": "t2", "labelId": "lb"]) { $0.tasks["t2"]?.strings("labelIds") == [] },
        Case("priority", ["taskId": "t1", "priority": "urgent"]) { $0.tasks["t1"]?.str("priority") == "urgent" },
        Case("complete", ["taskId": "t1"]) { $0.tasks["t1"]?.bool("done") == true && $0.tasks["t1"]?.str("listId") == "l_done" },
        Case("reopen", ["taskId": "t2"]) { $0.tasks["t2"]?.bool("done") == false && $0.tasks["t2"]?.str("listId") == "l_done" },
        Case("comment", ["taskId": "t2", "body": "Shipped"]) { $0.comments["t2"]?.last?.string("body") == "Shipped" && $0.notifications.first?.str("kind") == "comment" && $0.tasks["t2"]?.strings("followers") == ["priya", "me"] },
        Case("checklist", ["taskId": "t1", "newChecklist": true, "items": ["One", "Two"]]) { $0.tasks["t1"]?.docs("checklists").last?.string("title") == "Checklist 2" && $0.tasks["t1"]?.docs("checklists").last?.docs("items").count == 2 },
        Case("check", ["taskId": "t1", "checklistId": "cl", "itemId": "ci", "done": true]) { $0.tasks["t1"]?.docs("checklists").first?.docs("items").first?.bool("done") == true },
        Case("uncheck", ["taskId": "t2", "checklistId": "cl2", "itemId": "ci2", "done": false]) { $0.tasks["t2"]?.docs("checklists").first?.docs("items").first?.bool("done") == false },
        Case("block", ["taskId": "t1", "blockerId": "t2"]) { $0.tasks["t1"]?.strings("blockedBy") == ["t2"] && $0.activity["t1"]?.last?.string("text") == "marked this blocked by TSK-2" },
        Case("unblock", ["taskId": "t2", "blockerId": "t1"]) { $0.tasks["t2"]?.strings("blockedBy") == [] },
        Case("estimate", ["taskId": "t1", "minutes": 90]) { $0.tasks["t1"]?.num("estimate") == 90 && $0.activity["t1"]?.last?.string("text") == "estimated 1h 30m" },
        Case("log_time", ["taskId": "t1", "minutes": 30]) { $0.tasks["t1"].map(TaskNumbers.logged) == 30 },
        Case("field", ["taskId": "t1", "fieldId": "cf", "value": 5]) { $0.tasks["t1"]?.doc("custom").num("cf") == 5 },
        Case("archive_task", ["taskId": "t1"]) { $0.tasks["t1"]?.bool("archived") == true },
        Case("create_board", ["name": "Launch", "template": "sprint", "icon": "rocket", "visibility": "private", "newId": "new:b"]) { s in
            let b = s.boards.values.first { $0.string("name") == "Launch" }
            return b?.str("icon") == "rocket" && b?.str("visibility") == "private" && b?.strings("listOrder").count == 5 && s.tasks.values.count { $0.str("boardId") == b?.id } == 3
        },
        Case("rename_board", ["boardId": "b", "name": "Q1"]) { $0.boards["b"]?.string("name") == "Q1" },
        Case("describe_board", ["boardId": "b", "description": "What we ship"]) { $0.boards["b"]?.string("description") == "What we ship" },
        Case("board_icon", ["boardId": "b", "icon": "star"]) { $0.boards["b"]?.string("icon") == "star" },
        Case("board_visibility", ["boardId": "b", "visibility": "private", "addMe": true]) { $0.boards["b"]?.string("visibility") == "private" && $0.boards["b"]?.strings("memberIds") == ["me"] },
        Case("archive_board", ["boardId": "b"]) { $0.boards["b"]?.bool("archived") == true },
        Case("create_list", ["boardId": "b", "name": "Ideas", "position": 1]) { s in s.boards["b"]?.strings("listOrder").first.flatMap { s.lists[$0]?.string("name") } == "Ideas" },
        Case("rename_list", ["boardId": "b", "listId": "l_doing", "name": "In progress"]) { $0.lists["l_doing"]?.string("name") == "In progress" },
        Case("reorder_list", ["boardId": "b", "listId": "l_done", "position": 1]) { $0.boards["b"]?.strings("listOrder") == ["l_done", "l_todo", "l_doing"] },
        Case("wip_limit", ["boardId": "b", "listId": "l_doing", "limit": 3]) { $0.lists["l_doing"]?.num("wipLimit") == 3 },
        Case("archive_list", ["boardId": "b", "listId": "l_todo"]) { $0.lists["l_todo"]?.bool("archived") == true && $0.tasks["t1"]?.str("archivedWithList") == "l_todo" && $0.boards["b"]?.strings("listOrder") == ["l_doing", "l_done"] },
        Case("create_label", ["boardId": "b", "name": "Press"]) { $0.boards["b"]?.docs("labels").last?.string("name") == "Press" && $0.boards["b"]?.docs("labels").last?.string("tone") == "teal" },
        Case("rename_label", ["boardId": "b", "labelId": "lb", "name": "Release"]) { $0.boards["b"]?.docs("labels").first?.string("name") == "Release" },
        Case("invite", ["email": "sam@example.com", "role": "member"]) { $0.invitations.last?.string("email") == "sam@example.com" && $0.invitations.last?.string("status") == "pending" },
        Case("set_role", ["userId": "priya", "role": "admin"]) { $0.workspaces["ws"]?.doc("roles").str("priya") == "admin" },
        Case("workspace_settings", ["settings": ["timezone": "Asia/Dhaka"]]) { $0.workspaces["ws"]?.string("timezone") == "Asia/Dhaka" && $0.workspaces["ws"]?.string("name") == "Team" },
        Case("notification_setting", ["setting": "comments", "on": false]) { $0.prefs.doc("notify")["comments"] == false },
    ]

    @Test(arguments: cases) func applies(_ c: Case) {
        var s = Self.start, ids = KeniApply.Ids()
        var change = c.change
        change["type"] = .string(c.type)
        let why = KeniApply.settings.contains(c.type) ? KeniApply.setting(change, ids, &s) : KeniApply.store(change, &ids, &s)
        #expect(why == nil)
        #expect(c.check(s))
    }

    @Test func everyKindIsCovered() {
        #expect(Set(Self.cases.map(\.type)).union(KeniApply.server) == Set(Self.kinds))
    }

    @Test(arguments: [
        (["type": "move", "taskId": "gone", "listId": "l_done"], "That task no longer exists."), (["type": "move", "taskId": "t1", "listId": "l_todo"], "It’s already there."),
        (["type": "assign", "taskId": "t2", "userId": "priya"], "They’re already on it."), (["type": "unassign", "taskId": "t1", "userId": "priya"], "They aren’t on it any more."),
        (["type": "complete", "taskId": "t2"], "It’s already done."), (["type": "reopen", "taskId": "t1"], "It’s already open."),
        (["type": "reminder", "taskId": "t2", "reminder": "1"], "It needs a due date first."), (["type": "repeat", "taskId": "t1", "stop": true], "It doesn’t repeat."),
        (["type": "field", "taskId": "t1", "fieldId": "cost", "value": 1], "Cost is a formula: it works itself out from other fields."),
        (["type": "create_label", "boardId": "b", "name": "LAUNCH"], "This board has that label."), (["type": "rename_list", "boardId": "b", "listId": "l_ideas", "name": "x"], "That list no longer exists."),
        (["type": "rename_board", "boardId": "gone", "name": "x"], "That board no longer exists."), (["type": "set_role", "userId": "me", "role": "guest"], "The owner’s role can’t change."),
        (["type": "teleport", "taskId": "t1"], "It no longer fits."),
    ] as [(Doc, String)]) func saysWhyNot(_ change: Doc, _ why: String) {
        var s = Self.start, ids = KeniApply.Ids()
        #expect((KeniApply.settings.contains(change.string("type")) ? KeniApply.setting(change, ids, &s) : KeniApply.store(change, &ids, &s)) == why)
    }

    // The batches of apply.test.js.

    @Test func aBatchBuildsOnItselfAndRulesAndLinksUseTheRealIds() throws {
        let batch: [Doc] = [
            ["type": "create_board", "newId": "new:b1", "name": "Launch", "template": "blank", "listIds": ["new:l2", "new:l3", "new:l4"], "labelIds": ["new:lb5"], "line": "Board"],
            ["type": "create_list", "boardId": "new:b1", "newId": "new:l7", "name": "Ideas", "position": 1, "deps": [0], "line": "List"],
            ["type": "create_label", "boardId": "new:b1", "newId": "new:lb8", "name": "Press", "deps": [0], "line": "Label"],
            ["type": "create", "newId": "new:t9", "boardId": "new:b1", "listId": "new:l7", "title": "Draft the post", "labelIds": ["new:lb8"], "deps": [0, 1, 2], "line": "Task"],
            ["type": "create", "newId": "new:t10", "boardId": "new:b1", "listId": "new:l7", "title": "Proofread", "parentId": "new:t9", "deps": [0, 1, 3], "line": "Subtask"],
        ]
        var s = Self.start, ids = KeniApply.Ids(), results = [KeniApply.Outcome?](repeating: nil, count: batch.count)
        KeniApply.run(batch, Set(batch.indices), &results, &ids, &s, which: KeniApply.coversUndo)
        #expect(results.allSatisfy { $0 == .applied })
        let b = try #require(s.boards.values.first { $0.string("name") == "Launch" })
        #expect(b.strings("listOrder").compactMap { s.lists[$0]?.string("name") } == ["Ideas", "To do", "In progress", "Done"])
        let post = try #require(s.tasks.values.first { $0.string("title") == "Draft the post" })
        #expect(s.tasks.values.first { $0.string("title") == "Proofread" }?.str("parentId") == post.id)

        let rule: Doc = ["type": "automation", "boardId": "new:b1", "name": "Ideas → Priya", "trigger": ["type": "moved_to_list", "listId": "new:l7"], "actions": [["type": "assign", "userId": "priya"]]]
        let call = try KeniApply.serverCall(rule, ids, s).get()
        #expect(call.name == "automations:save")
        #expect(call.args["trigger"] == ["type": "moved_to_list", "listId": .string(b.strings("listOrder")[0])])
        #expect(call.args["enabled"] == true && call.args["id"] == nil)
        let link = try KeniApply.serverCall(["type": "share_link", "boardId": "new:b1", "expiresInDays": 30], ids, s).get()
        #expect(link.name == "share:create" && link.args == ["boardId": .string(b.id), "expiresInDays": 30, "showPeople": false])
        let toggle = try KeniApply.serverCall(["type": "automation", "boardId": "b", "toggleOnly": true, "ruleId": "r1", "enabled": false], ids, s).get()
        #expect(toggle.name == "automations:setEnabled" && toggle.args == ["id": "r1", "enabled": false])
        guard case .failure(let e) = KeniApply.serverCall(["type": "automation", "boardId": "b", "trigger": ["listId": "new:nope"]], ids, s) else { Issue.record("should fail"); return }
        #expect(e.why == "A list or label it uses wasn’t applied.")
    }

    @Test func undoCoversTheBatchButNotInvitationsOrRoles() async throws {
        let engine = TaskFixture.engine()
        let r = await engine.applyKeni([
            ["type": "create_list", "boardId": "b", "newId": "new:l1", "name": "Later", "line": "Add the list ‘Later’ to Sprint"],
            ["type": "create", "boardId": "b", "listId": "new:l1", "title": "Someday", "deps": [0], "line": "Someday"],
            ["type": "archive_task", "taskId": "t2", "line": "Archive"],
            ["type": "invite", "undoable": false, "email": "sam@example.com", "role": "member", "line": "Invite"],
            ["type": "set_role", "undoable": false, "userId": "priya", "role": "admin", "line": "Role"],
            ["type": "share_link", "undoable": false, "boardId": "b", "line": "Link"],
        ], picked: [1, 2, 3, 4, 5])
        #expect(r.results[0] == .dismissed)
        #expect(r.results[1] == .skipped("Needs “Add the list ‘Later’ to Sprint”, which wasn’t applied."))
        #expect(r.results[2...4].allSatisfy { $0 == .applied })
        #expect(r.results[5] == .failed(TaskDemoNote().errorDescription ?? ""), "the sample workspace has no server")
        #expect(r.applied == 3 && r.skipped == 2 && r.covered == [2])
        let undo = try #require(r.undo)
        #expect(undo.label == "Keni AI change" && undo.isLatest(in: engine.state))
        engine.undo(undo, toasts: Toasts())
        #expect(engine.state.tasks["t2"]?.bool("archived") == false)
        #expect(engine.state.invitations.count == 1)
        #expect(engine.state.workspaces["ws"]?.doc("roles").str("priya") == "admin")
    }

    @Test func tickingFollowsWhatChangesNeed() {
        let c: [Doc] = [[:], ["deps": [0]], ["deps": [1]], [:]], all: Set = [0, 1, 2, 3]
        #expect(KeniSession.toggled(0, all, c, proposed: all) == [3])
        #expect(KeniSession.toggled(2, [3], c, proposed: all) == all)
        #expect(KeniSession.toggled(2, [], c, proposed: [1, 2]) == [1, 2])
    }

    @Test func timesReadLikeTheWeb() throws {
        let cal = Calendar.current
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 15))).timeIntervalSince1970 * 1000
        let ago = { (d: Double) in now - d * 86_400_000 }
        #expect([0, 1, 3, 20].map { KeniTime.divider(ago($0), now: now) } == ["Today", "Yesterday", "Monday", "Fri 4 Dec"])
        #expect([0, 1, 3, 400].map { KeniTime.stamp(ago($0), now: now) } == ["3:00 PM", "Yesterday", "Mon", "19 Nov 2025"])
    }
}
