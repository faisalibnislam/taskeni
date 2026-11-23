import TaskeniKit
import XCTest
@testable import Taskeni

/// Board settings' logic: the board record, automation rules (idle_in_list, recipes), custom
/// fields, templates, durations and CSV import and export.
@MainActor
final class BoardSettingsTests: XCTestCase {
    private func board(fields: JSONValue = [], labels: JSONValue = [["id": "lb1", "name": "Bug", "tone": "danger"]]) -> BoardRecord {
        BoardRecord([
            "id": "b1", "wsId": "ws", "name": "Web", "visibility": "workspace", "memberIds": ["u1"], "labels": labels,
            "listOrder": ["l1", "l2"], "fields": fields, "listTotals": ["source": "estimate", "op": "avg"], "votes": true, "guide": "Hi",
            "templates": [["id": "tt1", "name": "Bug", "title": "Bug: ", "priority": "high", "labelIds": ["lb1"], "estimate": 90,
                           "checklists": [["title": "Check", "items": ["a", "b"]]], "subtasks": ["x"]]],
        ])!
    }

    private func lists() -> [ListRecord] {
        [ListRecord(["id": "l1", "boardId": "b1", "name": "To do", "order": 0])!, ListRecord(["id": "l2", "boardId": "b1", "name": "In review", "order": 1, "wipLimit": 3])!]
    }

    func testBoardRecordReadsTheWebFields() {
        let b = board()
        XCTAssertEqual(b.totalsSource, "estimate")
        XCTAssertEqual(b.totalsOp, "avg")
        XCTAssertTrue(b.votes)
        XCTAssertFalse(b.publicVotes)
        XCTAssertEqual(b.guide, "Hi")
        XCTAssertEqual(b.templates.first?.checklists.first?.items, ["a", "b"])
        XCTAssertEqual(b.templates.first?.summary, "1 checklist · 1 subtask · 1h 30m estimate")
        XCTAssertEqual(lists()[1].wipLimit, 3)
    }

    func testTemplateRoundTrips() {
        let t = board().templates[0]
        XCTAssertEqual(BoardTemplate(t.json), t)
    }

    func testIdleTriggerKeepsListAndDays() {
        var r = BoardAutomationRule()
        r.trigger = .init(type: "idle_in_list", listId: "l2", days: 4)
        XCTAssertEqual(r.triggerJSON, ["type": "idle_in_list", "listId": "l2", "days": 4])
        r.trigger.days = 900
        XCTAssertEqual(r.triggerJSON["days"].int, 365)
        r.trigger.type = "completed"
        XCTAssertEqual(r.triggerJSON, ["type": "completed"])
        let back = BoardAutomationRule(["trigger": ["type": "idle_in_list", "listId": "l2", "days": 7], "actions": [["type": "mark_done"]]])
        XCTAssertEqual(back.trigger.days, 7)
    }

    func testRecipesIncludeNudgeStalledReviews() {
        var facts = BoardFacts()
        facts.lists = [.init(id: "l1", name: "To do"), .init(id: "l2", name: "In review")]
        facts.labels = [.init(id: "lb1", name: "Bug")]
        let recipes = BoardAutomationRule.recipes(facts, me: "u1")
        XCTAssertEqual(recipes.count, 6)
        let nudge = recipes.first { $0.name == "Nudge stalled reviews" }
        XCTAssertEqual(nudge?.trigger.type, "idle_in_list")
        XCTAssertEqual(nudge?.trigger.listId, "l2")
        XCTAssertEqual(nudge?.trigger.days, 3)
        XCTAssertEqual(nudge?.describe(facts), "When a task sits in In review for 3 days: notify assignees.")
    }

    func testFormulaDependencies() {
        let hours = BoardField(id: "f1", name: "Hours", type: "number")
        let cost = BoardField(id: "f2", name: "Cost", type: "formula", expr: "{ Hours } * 85")
        XCTAssertEqual(hours.usedBy([hours, cost]).map(\.id), ["f2"])
        XCTAssertTrue(cost.usedBy([hours, cost]).isEmpty)
        XCTAssertEqual(cost.json["expr"].string, "{ Hours } * 85")
        XCTAssertTrue(hours.json["expr"].isNull)
    }

    func testDurations() {
        XCTAssertEqual(BoardSettingsModel.minutes(90), "1h 30m")
        XCTAssertEqual(BoardSettingsModel.minutes(120), "2h")
        XCTAssertEqual(BoardSettingsModel.minutes(45), "45m")
        XCTAssertEqual(BoardSettingsModel.parseMinutes("1h 30m"), 90)
        XCTAssertEqual(BoardSettingsModel.parseMinutes("1.5h"), 90)
        XCTAssertEqual(BoardSettingsModel.parseMinutes("45"), 45)
        XCTAssertNil(BoardSettingsModel.parseMinutes("soon"))
    }

    func testCSVImportMatchesColumnsAndWarns() {
        let people = [AccountStore.Profile(id: "u1", name: "Priya Shah", email: "priya@example.com")]
        let csv = "Title,List,Assignees,Labels,Priority,Due date,Colour\n" +
            "\"Fix, the bug\",in review,priya@example.com,Bug,High,Oct 14 2026 2pm,red\n" +
            ",To do,,,,,\n" +
            "Write docs,Nowhere,Sam,Docs,,11/30/2026,\n"
        let r = BoardCSV.parse(csv, board: board(), lists: lists(), people: people)
        XCTAssertEqual(r.drafts.count, 2)
        XCTAssertEqual(r.drafts[0], BoardCSV.Draft(title: "Fix, the bug", listId: "l2", assigneeIds: ["u1"], labelIds: ["lb1"], priority: "high",
                                                   dueDate: "2026-10-14", dueTime: "14:00"))
        XCTAssertEqual(r.drafts[1].listId, "l1")
        XCTAssertEqual(r.drafts[1].dueDate, "2026-11-30")
        XCTAssertTrue(r.warnings.contains("Ignored columns: Colour."))
        XCTAssertTrue(r.warnings.contains("Row 3: no title, skipped."))
        XCTAssertTrue(r.warnings.contains { $0.contains("list \"Nowhere\" not found") })
        XCTAssertTrue(r.warnings.contains { $0.contains("assignee \"Sam\" not found") })
    }

    func testCSVImportNeedsATitleColumn() {
        let r = BoardCSV.parse("Name of thing\nA\n", board: board(), lists: lists(), people: [])
        XCTAssertTrue(r.drafts.isEmpty)
        XCTAssertTrue(r.warnings.first?.contains("No title column") == true)
    }

    func testCSVExportRoundTrips() {
        let b = board(fields: [["id": "f1", "name": "Points", "type": "number"], ["id": "f2", "name": "Signed off", "type": "checkbox"]])
        let people = [AccountStore.Profile(id: "u1", name: "Priya Shah", email: "priya@example.com")]
        let tasks: [JSONValue] = [["key": "TSK-1", "title": "=SUM(A1)", "listId": "l2", "done": false, "assigneeIds": ["u1"], "labelIds": ["lb1"],
                                   "priority": "urgent", "dueDate": "2026-10-14", "dueTime": "09:30", "estimate": 75, "description": "Line 1\nLine \"2\"",
                                   "custom": ["f1": 5]]]
        let csv = BoardCSV.export(tasks, board: b, lists: lists(), people: people)
        let rows = BoardCSV.rows(csv)
        XCTAssertEqual(rows[0], BoardCSV.columns + ["Points", "Signed off"])
        XCTAssertEqual(rows[1][1], "'=SUM(A1)")
        XCTAssertEqual(rows[1][3], "In review")
        XCTAssertEqual(rows[1][8], "Urgent")
        XCTAssertEqual(rows[1][12], "1:15")
        XCTAssertEqual(rows[1][14], "Line 1\nLine \"2\"")
        XCTAssertEqual(Array(rows[1].suffix(2)), ["5", "No"])
        let back = BoardCSV.parse(csv, board: b, lists: lists(), people: people)
        XCTAssertEqual(back.drafts.first?.title, "=SUM(A1)")
        XCTAssertEqual(back.drafts.first?.dueTime, "09:30")
    }

    func testDateCells() {
        XCTAssertEqual(BoardCSV.parseDate("2026-02-30")?.date, nil)
        XCTAssertEqual(BoardCSV.parseDate("14 Sept 2026")?.date, "2026-09-14")
        XCTAssertEqual(BoardCSV.parseDate("2026-10-14T09:00")?.time, "09:00")
        XCTAssertEqual(BoardCSV.parseTime("12am"), "00:00")
        XCTAssertNil(BoardCSV.parseTime("25:00"))
    }
}
