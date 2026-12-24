import Foundation
import TaskeniKit
import Testing
import UIKit
@testable import TaskeniApp

/// Settings, Members and onboarding: the ported rules, and the server's answers in their real shapes
/// (convex/billing.ts, account.ts, dataExport.ts, audit.ts).
struct SettingsTests {
    private func state() -> AppState {
        Sync.buildState(ServerParts(
            boot: [
                "signedIn": true, "mfaRequired": false, "userId": "u1", "currentWorkspaceId": "ws1",
                "users": ["u1": ["id": "u1", "name": "Dana Fisk", "email": "dana@x.com"], "u2": ["id": "u2", "name": "Priya Nair", "email": "priya@x.com"], "u3": ["id": "u3", "name": "Omar", "email": "omar@x.com"]],
                "workspaces": ["ws1": ["id": "ws1", "name": "Airly", "ownerId": "u1", "plan": "pro", "roles": ["u1": "owner", "u2": "member", "u3": "guest"], "memberIds": ["u1", "u2", "u3"]],
                               "ws2": ["id": "ws2", "name": "Side", "ownerId": "u2", "roles": ["u1": "admin", "u2": "owner"], "memberIds": ["u1", "u2"]],
                               "ws3": ["id": "ws3", "name": "Invited", "ownerId": "u3", "invitedOnly": true, "roles": [:], "memberIds": ["u3"]]],
                "myInvitations": [["id": "i9", "wsId": "ws3", "email": "Dana@x.com", "role": "member", "status": "pending", "expiresAt": 1]],
                "account": ["email": "dana@x.com", "sessionStartedAt": 1, "tfa": .null],
            ],
            prefs: [:],
            core: ["boards": [["id": "b1", "wsId": "ws1", "name": "Launch", "visibility": "workspace", "memberIds": ["u1", "u2"], "listOrder": ["l1", "l2"], "labels": [["id": "lb1", "name": "Bug", "tone": "red"]],
                               "fields": [["id": "f1", "name": "Points", "type": "number"], ["id": "f2", "name": "Sum", "type": "formula"]], "completionListId": "l2", "color": "mint", "icon": "star"]],
                   "lists": [["id": "l1", "wsId": "ws1", "boardId": "b1", "name": "To do"], ["id": "l2", "wsId": "ws1", "boardId": "b1", "name": "Done"]],
                   "series": [], "categories": [], "stars": [],
                   "invitations": [["id": "i1", "wsId": "ws1", "email": "sam@x.com", "role": "member", "status": "revoked", "sentAt": 5, "expiresAt": 6, "token": "abcdefgh"]]],
            tasks: [["id": "t1", "wsId": "ws1", "boardId": "b1", "listId": "l1", "key": "TSK-1", "title": "Ship, \"now\"", "assigneeIds": ["u1", "u2"], "labelIds": ["lb1"], "dueDate": "2026-12-24", "dueTime": "09:30", "estimate": 90,
                     "custom": ["f1": 3], "priority": "high", "order": 0],
                    ["id": "t2", "wsId": "ws1", "boardId": "b1", "listId": "l2", "key": "TSK-2", "title": "=SUM(A1)", "assigneeIds": ["u2"], "parentId": "t1", "blockedBy": ["t1"], "done": true, "order": 0]],
            comments: [["id": "c1", "taskId": "t1", "authorId": "u2", "body": "Hi", "createdAt": 1_700_000_000_000]],
            activity: [], notes: [], votes: [], placements: [], wsId: "ws1"))
    }

    private var options: BoardImport.Options {
        var n = 0
        return BoardImport.Options(workspace: "ws9", me: "u1", members: [["id": "u1", "name": "Dana Fisk", "email": "dana@x.com"], ["id": "u7", "name": "Priya", "email": "PRIYA@x.com"]],
                                   today: "2026-12-24", now: 1000, uid: { n += 1; return "\($0)\(n)" })
    }

    // MARK: people

    @Test func rolesAndOwnershipMakeTheOpsTheServerTakes() {
        let prev = state()
        var next = prev
        next.workspaces["ws1"]?["ownerId"] = "u2"
        next.workspaces["ws1"]?["roles"] = ["u1": "admin", "u2": "owner", "u3": "guest"]
        let ops = Sync.diff(prev, next)
        #expect(ops.contains(.put("workspaces", "ws1", ["ownerId": "u2"])))
        #expect(ops.contains(.put("members", "ws1:u1", ["role": "admin"])))
        #expect(!ops.contains { $0.id == "ws1:u2" })
    }

    @Test func leavingAWorkspaceSendsOnlyMyMembership() {
        let prev = state()
        var next = prev
        Engine.dropMember(&next, workspace: "ws2", person: "u1")
        #expect(Sync.diff(prev, next) == [.del("members", "ws2:u1")])
    }

    @Test func invitationsAreParsedAndDescribed() {
        #expect(Engine.parseEmails("a@b.co\n c@d.io ; bad").bad == ["bad"])
        #expect(Engine.parseEmails("a@b.co c@d.io", spaces: true).emails.count == 2)
        #expect(Engine.parseEmails("a@b.co c@d.io").bad.count == 1)
        #expect(Engine.myInvitations(state()).map(\.id) == ["i9"])
        #expect(Engine.workspaceInvitations(state()).map(\.id) == ["i1"])
        let late: Doc = ["status": "pending", "expiresAt": 1_798_000_000_000, "emailStatus": "failed", "emailError": "bounced"]
        #expect(Engine.invitationExpiry(late).hasSuffix(" · email not delivered (bounced)"))
        #expect(InviteLink.token(in: "/invite/abcdefgh12") == "abcdefgh12")
        #expect(InviteLink.token(in: "/invite/") == nil)
        #expect(InviteLink.token(in: "/b/abcdefgh12") == nil)
    }

    @Test func ownersOfSharedWorkspacesHandThemOverFirst() {
        #expect(Engine.workspacesBlockingDeletion(state()).map(\.id) == ["ws1"])
        #expect(Engine.membersSubtitle(state()) == "3 people · you are the owner. You can change roles and invite people.")
    }

    @Test func workloadPutsTasksInTheirWeek() {
        // 2026-12-24 is a Thursday; its week starts on Monday the 21st.
        #expect(WorkloadTable.weekStart("2026-12-24") == "2026-12-21")
        #expect(WorkloadTable.weekStart("2026-12-27") == "2026-12-21")
        let tasks: [Doc] = [["id": "a", "assigneeIds": ["u1"], "dueDate": "2026-12-23", "estimate": 30], ["id": "b", "assigneeIds": ["u1"], "dueDate": "2026-12-28"],
                            ["id": "c", "assigneeIds": ["u1"], "dueDate": "2027-03-01"], ["id": "d", "assigneeIds": ["u1"]], ["id": "e", "assigneeIds": ["u1"], "done": true]]
        let r = WorkloadTable(tasks: tasks, people: ["u1"], today: "2026-12-24").rows[0]
        #expect(r.open == 4)
        #expect(r.overdue.minutes == 30 && r.weeks[1].tasks.count == 1 && r.later.tasks.count == 1 && r.noDate.tasks.count == 1)
        #expect(WorkloadTable.hours(90) == "1.5 h" && WorkloadTable.hours(45) == "45 min" && WorkloadTable.hours(120) == "2 h")
    }

    // MARK: account

    @Test func passwordsFollowTheServersRule() {
        #expect(Engine.passwordProblem("short1", "short1") != nil)
        #expect(Engine.passwordProblem("onlyletters", "onlyletters") != nil)
        #expect(Engine.passwordProblem("letters123", "letters124") == "The new passwords don't match")
        #expect(Engine.passwordProblem("letters123", "letters123") == nil)
    }

    @Test func myDataHoldsMyWork() {
        let d = Engine.myData(state())
        #expect(d["workspaces"].array.count == 2)
        #expect(d["assignedTasks"].array.map { $0["key"].string } == ["TSK-1"])
        #expect(d["comments"].array.isEmpty)
    }

    @Test @MainActor func aPictureIsCroppedToA192PointJPEG() throws {
        let c = PictureCrop(size: CGSize(width: 400, height: 200), zoom: 1, x: 999, y: 50)
        #expect(c.height == 260 && c.width == 520 && c.x == 130 && c.y == 0)
        let img = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 200)).image { $0.fill(CGRect(x: 0, y: 0, width: 400, height: 200)) }
        let url = try #require(c.render(img))
        let data = try #require(Data(base64Encoded: String(url.dropFirst("data:image/jpeg;base64,".count))))
        #expect(UIImage(data: data)?.size == CGSize(width: 192, height: 192))
    }

    @Test func theSetupKeyIsGroupedAndDrawn() throws {
        let s = try #require(TwoStepSetup(["secret": "ABCDEFGHIJ", "otpauthUrl": "otpauth://totp/x?secret=ABCDEFGHIJ"]))
        #expect(s.grouped == "ABCD EFGH IJ")
        #expect(s.qr(side: 100)?.size.width == 300)
    }

    @Test func zonesAreSortedWestToEast() {
        let z = TimeZones.options(including: "Mars/Base")
        #expect(z.contains { $0.id == "UTC" } && z.contains { $0.id == "Mars/Base" })
        #expect(zip(z, z.dropFirst()).allSatisfy { $0.offset <= $1.offset })
        #expect(TimeZones.offsetText(330) == "GMT+5:30" && TimeZones.offsetText(-480) == "GMT-8")
    }

    @Test func settingsSearchFindsPagesByOtherWords() {
        #expect(SettingsSearchEntry.find("2fa").first?.page == "security")
        #expect(SettingsSearchEntry.find("  ").isEmpty)
        #expect(SettingsPageInfo.page("developers").id == "api" && SettingsPageInfo.page("nonsense").id == "profile")
        #expect(SettingsSearchEntry.all.allSatisfy { e in SettingsPageInfo.all.contains { $0.id == e.page } })
    }

    // MARK: plan and audit

    @Test func billingReadsWithoutPrices() {
        let b = BillingSummary(["planName": "Pro", "plan": "pro", "members": 5, "complimentary": false, "topupCredits": 0, "prices": ["pro": ["priceMonthly": 7.5]],
                                "subscription": ["plan": "pro", "interval": "month", "status": "active", "seats": 5, "currentPeriodEnd": 1_798_000_000_000, "cancelAtPeriodEnd": true, "trialEnd": .null, "pendingPlan": "business", "pendingInterval": "year"]])
        #expect(b.members == "5 members, billed monthly for 5" && b.line?.tag == "Cancelled")
        #expect((b.pending ?? "").hasPrefix("Switches to Business (yearly) on"))
        let free = BillingSummary(["planName": "Free", "plan": "free", "members": 1, "subscription": .null])
        #expect(free.line == nil && free.members == "1 member · up to 10 members on Free")
        let line = b.line?.text ?? "", said = b.members + line + (b.pending ?? "") + free.members
        #expect(!said.contains("$"))
    }

    @Test func auditEntriesReadLikeTheWeb() {
        let names: JSONValue = ["u1": "Dana", "u2": "Ava"]
        let say = { (action: String, meta: JSONValue, target: String?) in
            AuditWords.sentence(["action": .string(action), "targetId": "u2", "targetName": target.map(JSONValue.string) ?? .null, "meta": meta, "names": names])
        }
        #expect(say("member.role_changed", ["from": "member", "to": "admin"], nil) == "changed Ava’s role from Member to Admin")
        #expect(say("workspace.settings_changed", ["changes": [["field": "name", "from": "A", "to": "B"], ["field": "avatar"]]], nil) == "renamed the workspace from “A” to “B” and changed the workspace picture")
        #expect(say("board.access_changed", ["added": ["u1", "u2"], "removed": []], "Launch") == "gave Dana and Ava access to the private board “Launch”")
        #expect(say("webhook.updated", ["active": false], "https://x.co") == "paused the webhook to https://x.co")
        #expect(say("webhook.updated", ["events": []], "https://x.co") == "changed the events sent to https://x.co")
        #expect(AuditWords.actor(["actorId": .null, "source": "billing"]) == "Billing")
    }

    // MARK: files

    @Test func anExportComesBackAsNewBoards() throws {
        let s = state()
        let json = WorkspaceExport.fromStore(s)
        #expect(json["counts"]["tasks"].int == 2 && BoardImport.isTaskeni(json))
        let x = try BoardImport.taskeni(json, options)
        #expect(x.boards.count == 1 && x.lists.count == 2 && x.tasks.count == 2)
        let ship = try #require(x.tasks.first { $0.string("title").hasPrefix("Ship") }), sum = try #require(x.tasks.first { $0.id != ship.id })
        #expect(sum.str("parentId") == ship.id && sum.strings("blockedBy") == [ship.id])
        #expect(ship.strings("assigneeIds") == ["u1", "u7"])
        #expect(ship.strings("labelIds") == x.boards[0].docs("labels").map(\.id))
        // The formula field is a paid feature: left out, and said so.
        #expect(x.boards[0].docs("fields").count == 1 && x.summary.contains("1 formula field (Pro)"))
        #expect(ship.doc("custom").keys.first == x.boards[0].docs("fields")[0].id)
        let comment = try #require(x.comments[ship.id]?.first)
        #expect(comment.string("body").hasPrefix("**Priya Nair** · 2023-11-14\n\nHi"))
        #expect(x.boards[0].str("completionListId") == x.lists[1].id)
        #expect(throws: BoardImport.Problem.self) { try BoardImport.taskeni(["format": "taskeni-export", "version": 2], options) }
        #expect(throws: BoardImport.Problem.self) { try BoardImport.taskeni(["hello": 1], options) }
    }

    @Test func aTrelloBoardIsMapped() throws {
        let trello: JSONValue = [
            "name": "Site", "desc": "", "labels": [["id": "L1", "name": "", "color": "green_dark"]], "members": [["id": "M1", "fullName": "dana fisk"]],
            "lists": [["id": "A", "name": "Doing", "pos": 2], ["id": "B", "name": "Shipped", "pos": 3], ["id": "C", "name": "Old", "closed": true, "pos": 1]],
            "cards": [["id": "c1", "idList": "A", "name": "One", "pos": 1, "idMembers": ["M1", "M2"], "idLabels": ["L1"], "due": "2026-12-20T10:00:00.000Z",
                       "attachments": [["isUpload": false, "url": "https://x.co", "name": "Spec"], ["isUpload": true]]], ["id": "c2", "idList": "B", "name": "Two", "pos": 1], ["id": "c3", "idList": "C", "name": "Three"]],
            "checklists": [["id": "k", "idCard": "c1", "name": "Steps", "checkItems": [["name": "a", "state": "complete", "pos": 1]]]],
        ]
        let x = try BoardImport.trello(trello, options)
        #expect(x.lists.map { $0.string("name") } == ["Doing", "Shipped"] && x.tasks.count == 2)
        #expect(x.boards[0].docs("labels")[0].string("name") == "Green dark" && x.boards[0].docs("labels")[0].string("tone") == "teal")
        #expect(x.tasks[0].strings("assigneeIds") == ["u1"] && x.tasks[0].string("description") == "**Links**\n\n- [Spec](https://x.co)")
        #expect(x.tasks[0].str("dueDate") != nil && x.tasks[1].bool("done"))
        #expect(x.summary == "Imported \"Site\": 2 lists and 2 tasks (1 done, 1 overdue). Not imported: 1 file attachment, 1 archived list, 1 card in archived lists, 1 assignee with no matching workspace member.")
        #expect(throws: BoardImport.Problem.self) { try BoardImport.trello(["lists": []], options) }
    }

    @Test func spreadsheetsRoundTrip() {
        let s = state()
        let csv = TaskSheet.export([s.tasks["t1"]!, s.tasks["t2"]!], s)
        #expect(csv.hasPrefix("\u{FEFF}Key,Title,Board"))
        #expect(csv.contains("\"Ship, \"\"now\"\"\"") && csv.contains("'=SUM(A1)") && csv.contains(",1:30,"))
        let (drafts, warnings) = TaskSheet.drafts(csv, board: s.boards["b1"]!, lists: ["l1", "l2"].compactMap { s.lists[$0] }, users: Array(s.users.values))
        #expect(drafts.map(\.title) == ["Ship, \"now\"", "=SUM(A1)"])
        #expect(drafts[0].extra.strings("assigneeIds") == ["u1", "u2"] && drafts[0].extra.str("dueTime") == "09:30" && drafts[0].extra.str("priority") == "high")
        #expect(drafts[1].listId == "l2")
        #expect(warnings.allSatisfy { $0.hasPrefix("Ignored columns") })
        #expect(TaskSheet.parse("a,\"b\r\nc\"\r\n1,2").count == 2)
        #expect(TaskSheet.date("Oct 14, 2026 2:30 pm")?.time == "14:30" && TaskSheet.date("2/30/2026") == nil && TaskSheet.date("14 October 2026")?.date == "2026-10-14")
        #expect(TaskSheet.time("2pm") == "14:00" && TaskSheet.time("25:00") == nil && TaskSheet.time("7") == nil)
    }

    // MARK: onboarding

    @Test func onboardingPicksUpWhereTheAccountIs() {
        var s = state()
        #expect(OnboardingFlow.currentStep(s) == nil)
        s.onboarding = ["step": 1]
        #expect(OnboardingFlow.currentStep(s) == nil)
        s.onboarding = ["step": 3]
        #expect(OnboardingFlow.currentStep(s) == 3)
        let ops = OnboardingFlow.newWorkspaceOps(me: "u1", name: "Dana", title: "", workspace: "ws9", called: "team", zone: "UTC")
        #expect(ops.map(\.c) == ["workspaces", "users"] && ops[0].f?.str("icon") == "T" && ops[1].f?["onboarding"] == ["step": 3])
        #expect(InvitePreview(["workspaceName": "Airly", "inviterName": .null, "role": "member", "status": "pending", "email": "a@b.co"])?.status == "pending")
        #expect(InvitePreview(.null) == nil)
    }
}
