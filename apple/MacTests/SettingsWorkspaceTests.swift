import TaskeniKit
import XCTest
@testable import Taskeni

/// Workspace Settings' logic: CSV out and in (as the web's src/shared/csv.ts), the audit log's
/// sentences and CSV, billing status lines, and the export-format conversion used by Import and
/// Restore a Board.
@MainActor
final class SettingsWorkspaceTests: XCTestCase {
    // MARK: CSV

    func testFieldGuardsFormulasAndQuotes() {
        XCTAssertEqual(WorkspaceCSV.field("=SUM(A1)"), "'=SUM(A1)")
        XCTAssertEqual(WorkspaceCSV.field("-12"), "-12")
        XCTAssertEqual(WorkspaceCSV.field("-x"), "'-x")
        XCTAssertEqual(WorkspaceCSV.field("a,b"), "\"a,b\"")
        XCTAssertEqual(WorkspaceCSV.field("say \"hi\""), "\"say \"\"hi\"\"\"")
        XCTAssertEqual(WorkspaceCSV.field(" pad"), "\" pad\"")
    }

    func testToCsvHasBOMAndCRLF() {
        let csv = WorkspaceCSV.toCsv([["a", "b"], ["1", "2"]])
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}"))
        XCTAssertEqual(csv.dropFirst(), "a,b\r\n1,2\r\n")
    }

    func testParseRoundTripsQuotedFields() {
        let rows = WorkspaceCSV.parse("\u{FEFF}Title,Notes\r\n\"Write, copy\",\"line 1\nline \"\"2\"\"\"\nPlain,\n")
        XCTAssertEqual(rows, [["Title", "Notes"], ["Write, copy", "line 1\nline \"2\""], ["Plain", ""]])
    }

    func testTasksToCsvColumnsAndValues() {
        let boards: [JSONValue] = [["id": "b1", "name": "Launch", "labels": [["id": "lb1", "name": "Bug"]],
                                    "fields": [["id": "f1", "name": "Size", "type": "select"], ["id": "f2", "name": "Approved", "type": "checkbox"]]]]
        let lists: [JSONValue] = [["id": "l1", "name": "Doing", "boardId": "b1"]]
        let tasks: [JSONValue] = [[
            "key": "LCH-1", "title": "Write copy", "boardId": "b1", "listId": "l1", "done": true, "assigneeIds": ["u1"],
            "labelIds": ["lb1"], "priority": "high", "dueDate": "2026-11-30", "dueTime": "14:00", "estimate": 90,
            "timeLogs": [["minutes": 30], ["minutes": 15]], "custom": ["f1": "M"], "description": "=risky",
        ]]
        let csv = WorkspaceCSV.tasksToCsv(tasks: tasks, boards: boards, lists: lists, people: [.init(id: "u1", name: "Ada", email: "ada@example.com")])
        let rows = WorkspaceCSV.parse(csv)
        XCTAssertEqual(rows[0], WorkspaceCSV.taskColumns + ["Size", "Approved"])
        XCTAssertEqual(rows[1], ["LCH-1", "Write copy", "Launch", "Doing", "Done", "Ada", "ada@example.com", "Bug", "High",
                                 "", "2026-11-30", "14:00", "1:30", "0:45", "'=risky", "M", "No"])
    }

    func testDraftsMatchHeadersListsPeopleAndDates() {
        let text = """
        Task,Column,Due,Assignee emails,Labels,Priority,Start,Mystery
        Ship it,Doing,Nov 30 2026 2pm,ada@example.com,Bug,High,2026-11-20,x
        No list,Nowhere,31/02/2026,nobody@example.com,Nope,meh,,
        ,Doing,,,,,,
        """
        let lists = [WorkspaceCSV.List(id: "l1", name: "To do"), WorkspaceCSV.List(id: "l2", name: "Doing")]
        let r = WorkspaceCSV.drafts(from: text, lists: lists, labels: [.init(id: "lb1", name: "Bug")],
                                    people: [.init(id: "u1", name: "Ada", email: "ada@example.com")])
        XCTAssertEqual(r.drafts.count, 2)
        XCTAssertEqual(r.drafts[0], WorkspaceCSV.Draft(title: "Ship it", listId: "l2", assigneeIds: ["u1"], labelIds: ["lb1"], priority: "high",
                                                       startDate: "2026-11-20", dueDate: "2026-11-30", dueTime: "14:00", description: ""))
        XCTAssertEqual(r.drafts[1].listId, "l1")
        XCTAssertNil(r.drafts[1].dueDate)
        XCTAssertEqual(r.drafts[1].priority, "none")
        XCTAssertTrue(r.warnings.contains("Ignored column: Mystery."))
        XCTAssertTrue(r.warnings.contains { $0.contains("list \"Nowhere\" not found") })
        XCTAssertTrue(r.warnings.contains { $0.contains("isn't a date we understand") })
        XCTAssertTrue(r.warnings.contains { $0.contains("assignee \"nobody@example.com\" not found") })
        XCTAssertTrue(r.warnings.contains { $0.contains("Row 4: no title") })
    }

    func testDraftsNeedATitleColumn() {
        let r = WorkspaceCSV.drafts(from: "Name only\n", lists: [.init(id: "l", name: "L")], labels: [], people: [])
        XCTAssertTrue(r.drafts.isEmpty)
        XCTAssertEqual(WorkspaceCSV.drafts(from: "Due\n2026-01-01\n", lists: [.init(id: "l", name: "L")], labels: [], people: []).warnings.first?.hasPrefix("No title column"), true)
    }

    func testDateAndTimeCells() {
        XCTAssertEqual(WorkspaceCSV.parseDate("2026-2-3")?.date, "2026-02-03")
        XCTAssertEqual(WorkspaceCSV.parseDate("12/25/2026")?.date, "2026-12-25")
        XCTAssertEqual(WorkspaceCSV.parseDate("3rd Sept 2026")?.date, "2026-09-03")
        XCTAssertNil(WorkspaceCSV.parseDate("2026-02-30"))
        XCTAssertEqual(WorkspaceCSV.parseDate("2026-10-14T09:00")?.time, "09:00")
        XCTAssertEqual(WorkspaceCSV.parseTime("12am"), "00:00")
        XCTAssertEqual(WorkspaceCSV.parseTime("2:30 pm"), "14:30")
        XCTAssertNil(WorkspaceCSV.parseTime("25:00"))
    }

    func testImportOpsOrderAfterTheListsLastTask() {
        let d = WorkspaceCSV.Draft(title: "A", listId: "l1", assigneeIds: [], labelIds: [], priority: "none", startDate: nil, dueDate: nil, dueTime: nil, description: "")
        var n = 0
        let batches = WorkspaceCSV.ops([d, d], boardId: "b1", meId: "u1", startOrder: ["l1": 7]) { p in n += 1; return "\(p)\(n)" }
        XCTAssertEqual(batches.count, 1)
        XCTAssertEqual(batches[0].map { $0["f"]["order"].double }, [8, 9])
        XCTAssertEqual(batches[0].map { $0["c"].string }, ["tasks", "tasks"])
        XCTAssertEqual(batches[0][0]["f"]["followers"], ["u1"])
    }

    // MARK: audit

    private func entry(_ action: String, meta: JSONValue = .null, actor: String? = "u1", target: String? = nil, name: String? = nil, source: String = "app") -> AuditEntry {
        AuditEntry(["id": "a", "at": 0, "action": .string(action), "area": "members", "source": .string(source),
                    "actorId": actor.map { .string($0) } ?? .null, "targetId": target.map { .string($0) } ?? .null,
                    "targetName": name.map { .string($0) } ?? .null, "meta": meta, "names": ["u1": "Priya", "u2": "Marco"]])!
    }

    func testAuditSentences() {
        XCTAssertEqual(entry("member.role_changed", meta: ["from": "member", "to": "admin"], target: "u2").sentence, "changed Marco’s role from Member to Admin")
        XCTAssertEqual(entry("board.access_changed", meta: ["added": ["u1", "u2"]], name: "Ops").sentence, "gave Priya and Marco access to the private board “Ops”")
        XCTAssertEqual(entry("workspace.settings_changed", meta: ["changes": [["field": "name", "from": "A", "to": "B"], ["field": "icon"]]]).sentence,
                       "renamed the workspace from “A” to “B” and changed the workspace icon")
        XCTAssertEqual(entry("task.trashed", meta: ["key": "TSK-1", "board": "Web"], name: "Hero").sentence, "moved TSK-1 “Hero” to Trash (Web)")
        XCTAssertEqual(entry("plan.changed", meta: ["from": "pro", "to": "business"], actor: nil, source: "billing").actor, "Billing")
        XCTAssertEqual(entry("unknown.thing").sentence, "unknown.thing")
    }

    func testAuditCSVAndFileName() {
        let csv = WorkspaceAudit.csv([entry("member.left")])
        let rows = WorkspaceCSV.parse(csv)
        XCTAssertEqual(rows[0], ["When (UTC)", "Who", "What happened", "Action", "Area", "Via"])
        XCTAssertEqual(rows[1], ["1970-01-01 00:00:00", "Priya", "left the workspace", "member.left", "People and invitations", "Taskeni app"])
        XCTAssertEqual(WorkspaceAudit.fileName(workspace: "Taskeni Team", today: "2026-11-23"), "audit-log-Taskeni-Team-2026-11-23.csv")
    }

    // MARK: billing

    func testBillingStatusLines() {
        var json: JSONValue = ["plan": "pro", "planName": "Pro", "members": 3,
                               "subscription": ["plan": "pro", "interval": "year", "status": "active", "seats": 3, "currentPeriodEnd": 1_800_000_000_000, "cancelAtPeriodEnd": false]]
        var b = WorkspaceBilling(json)
        XCTAssertEqual(b.statusLine?.tag, "Active")
        XCTAssertEqual(b.membersLine, "3 members · $6 per member a month, billed yearly for 3")
        XCTAssertEqual(b.yearlySaving, 20)
        XCTAssertEqual(b.total("business", "month"), 45)
        XCTAssertTrue(b.isUpgrade(to: "business", interval: "year"))
        XCTAssertFalse(b.isUpgrade(to: "pro", interval: "month"))

        json = ["plan": "free", "members": 1, "subscription": .null]
        b = WorkspaceBilling(json)
        XCTAssertNil(b.statusLine)
        XCTAssertEqual(b.membersLine, "1 member · up to 10 members on Free")
        XCTAssertEqual(b.planName, "Free")

        json = ["plan": "pro", "subscription": ["status": "past_due"]]
        XCTAssertEqual(WorkspaceBilling(json).statusLine?.tag, "Payment Failed")
        XCTAssertEqual(WorkspaceBilling.money(7.5), "$7.50")
        XCTAssertEqual(WorkspaceBilling.money(12), "$12")
    }

    // MARK: transfer

    func testExportFormatBecomesCoreAndOneBoardIsKept() {
        let export: JSONValue = [
            "format": "taskeni-export",
            "boards": [["id": "b1", "name": "One", "archived": true], ["id": "b2", "name": "Two"]],
            "lists": [["id": "l1", "boardId": "b1"], ["id": "l2", "boardId": "b2"]],
            "tasks": [["id": "t1", "boardId": "b1"], ["id": "t2", "boardId": "b2"]],
        ]
        XCTAssertTrue(WorkspaceTransfer.isTaskeniFile(export))
        let all = WorkspaceTransfer.normalized(export)
        XCTAssertEqual(all["core"]["boards"].array.count, 2)
        let one = WorkspaceTransfer.normalized(export, board: "b1")
        XCTAssertEqual(one["core"]["boards"].array.map { $0["id"].string }, ["b1"])
        XCTAssertEqual(one["core"]["boards"][0]["archived"].bool, false)
        XCTAssertEqual(one["tasks"].array.count, 1)
        XCTAssertFalse(WorkspaceTransfer.isTaskeniFile(["lists": [], "cards": []]))
    }

    func testPageMapping() {
        XCTAssertEqual(WorkspacePage(.members), .members)
        XCTAssertEqual(WorkspacePage(.importData), .importData)
        XCTAssertEqual(WorkspacePage(.profile), .workspace)
        XCTAssertEqual(Set(WorkspacePage.groups.flatMap(\.pages)), Set(WorkspacePage.allCases))
    }
}
