import TaskeniKit
import XCTest
@testable import Taskeni

/// The board's logic: filters, sorts, swimlanes, recurrence, calendar grids, the guide's hash and
/// CSV, checked against the web's rules (src/shared/*.ts, controller.jsx boardVM).
@MainActor
final class BoardTests: XCTestCase {
    private let today = "2026-11-23" // a Monday

    private func task(_ id: String, list: String = "l1", order: Double = 0, done: Bool = false, priority: String = "none", due: String? = nil,
                      assignees: [String] = [], labels: [String] = [], created: Double = 0) -> BoardTask {
        BoardTask(id: id, key: "T-\(id)", title: "Task \(id)", listId: list, order: order, done: done, priority: priority, dueDate: due,
                  assigneeIds: assignees, labelIds: labels, createdAt: created)
    }

    // MARK: filters

    func testFilterDueRanges() {
        var f = BoardFilterSpec()
        let overdue = task("a", due: "2026-11-20"), todayT = task("b", due: today), week = task("c", due: "2026-11-30"), later = task("d", due: "2026-12-30"), none = task("e")
        f.due = .overdue
        XCTAssertEqual([overdue, todayT, week, later, none].filter { f.passes($0, q: "", today: today) }.map(\.id), ["a"])
        f.due = .today
        XCTAssertEqual([overdue, todayT, week, later, none].filter { f.passes($0, q: "", today: today) }.map(\.id), ["b"])
        f.due = .week
        XCTAssertEqual([overdue, todayT, week, later, none].filter { f.passes($0, q: "", today: today) }.map(\.id), ["b", "c"])
        f.due = .none
        XCTAssertEqual([overdue, todayT, week, later, none].filter { f.passes($0, q: "", today: today) }.map(\.id), ["e"])
    }

    func testOverdueSkipsDoneTasks() {
        var f = BoardFilterSpec()
        f.due = .overdue
        XCTAssertFalse(f.passes(task("a", done: true, due: "2026-11-01"), q: "", today: today))
    }

    func testFilterPeopleLabelsPriorityDoneAndSearch() {
        var f = BoardFilterSpec()
        f.assignees = ["u1"]
        XCTAssertTrue(f.passes(task("a", assignees: ["u2", "u1"]), q: "", today: today))
        XCTAssertFalse(f.passes(task("b", assignees: ["u2"]), q: "", today: today))
        f = BoardFilterSpec()
        f.labels = ["x", "y"]
        XCTAssertTrue(f.passes(task("a", labels: ["y"]), q: "", today: today))
        f = BoardFilterSpec()
        f.priority = ["high"]
        XCTAssertFalse(f.passes(task("a", priority: "low"), q: "", today: today))
        f = BoardFilterSpec()
        f.done = .done
        XCTAssertFalse(f.passes(task("a"), q: "", today: today))
        f.done = .open
        XCTAssertFalse(f.passes(task("a", done: true), q: "", today: today))
        XCTAssertTrue(BoardFilterSpec().passes(task("7"), q: "t-7", today: today), "search matches the key")
        XCTAssertTrue(BoardFilterSpec().passes(task("7"), q: "brief", today: today, description: "Write the brief"), "and the description")
        XCTAssertFalse(BoardFilterSpec().passes(task("7"), q: "zzz", today: today))
    }

    func testSavedFilterDecodesWebShape() throws {
        let json = #"{"id":"sf1","name":"Bugs","filters":{"labels":["lb1"],"due":"week","done":"weird"},"q":"crash","ownerId":"u1"}"#
        let f = try JSONDecoder().decode(SavedBoardFilter.self, from: Data(json.utf8))
        XCTAssertEqual(f.filters.labels, ["lb1"])
        XCTAssertEqual(f.filters.due, .week)
        XCTAssertEqual(f.filters.done, .any, "unknown values fall back")
        XCTAssertEqual(f.filters.assignees, [])
        XCTAssertEqual(f.q, "crash")
    }

    // MARK: sort

    func testSorts() {
        let tasks = [task("a", list: "l2", order: 0, priority: "low", due: "2026-12-01", created: 1),
                     task("b", list: "l1", order: 1, priority: "urgent", created: 3),
                     task("c", list: "l1", order: 0, priority: "high", due: "2026-11-25", created: 2)]
        let lists = ["l1": 0, "l2": 1]
        func ids(_ o: BoardOrder, votes: [String: Int] = [:]) -> [String] {
            o.sorted(tasks, listIndex: lists, updated: { $0.createdAt }, votes: { votes[$0] ?? 0 }).map(\.id)
        }
        XCTAssertEqual(ids(.list), ["c", "b", "a"])
        XCTAssertEqual(ids(.due), ["c", "a", "b"], "undated last")
        XCTAssertEqual(ids(.priority), ["b", "c", "a"])
        XCTAssertEqual(ids(.updated), ["b", "c", "a"])
        XCTAssertEqual(ids(.votes, votes: ["a": 2, "b": 2]), ["b", "a", "c"], "most votes first, ties in list order")
    }

    // MARK: lanes

    private var board: LaneBoard {
        LaneBoard(memberIds: ["u1", "u2"], labels: [LabelTag(id: "lb1", name: "Bug", tone: "red"), LabelTag(id: "lb2", name: "Docs", tone: "blue")],
                  fields: [BoardViewField(id: "f1", name: "Stage", type: "select", options: ["Draft", "Final"]), BoardViewField(id: "f2", name: "Pts", type: "number")])
    }

    func testLaneKeys() {
        XCTAssertEqual(Lanes.key(of: task("a", assignees: ["u2", "u1"]), custom: nil, by: .assignee, board: board), "u2", "the first assignee")
        XCTAssertEqual(Lanes.key(of: task("a"), custom: nil, by: .assignee, board: board), laneNone)
        XCTAssertEqual(Lanes.key(of: task("a", labels: ["gone", "lb2"]), custom: nil, by: .label, board: board), "lb2", "the first label the board still has")
        XCTAssertEqual(Lanes.key(of: task("a", priority: "none"), custom: nil, by: .priority, board: board), "none")
        XCTAssertEqual(Lanes.key(of: task("a"), custom: ["f1": .string("Final")], by: .field("f1"), board: board), "Final")
    }

    func testLanesListEveryValueThenUsedThenNone() {
        let people = [Person(id: "u1", name: "Ana"), Person(id: "u2", name: "Ben"), Person(id: "u3", name: "Cy")]
        let lanes = Lanes.lanes(.assignee, board: board, keys: ["u3", laneNone], people: people)
        XCTAssertEqual(lanes.map(\.key), ["u1", "u2", "u3", laneNone])
        XCTAssertEqual(Lanes.lanes(.field("f1"), board: board, keys: ["Other"], people: []).map(\.key), ["Draft", "Final", "Other", laneNone])
        XCTAssertEqual(Lanes.lanes(.priority, board: board, keys: [], people: []).count, 5)
    }

    func testLaneChoicesAndCleaning() {
        XCTAssertEqual(Lanes.choices(board).map(\.0), [.none, .assignee, .priority, .label, .field("f1")], "number fields aren't lanes")
        XCTAssertEqual(Lanes.clean(.field("deleted"), board: board), .none)
        XCTAssertEqual(LaneBy(rawValue: "field:f1"), .field("f1"))
        XCTAssertEqual(LaneBy.field("f1").rawValue, "field:f1")
    }

    func testLaneChanges() {
        XCTAssertEqual(Lanes.change(task("a", assignees: ["u1", "u2"]), custom: nil, by: .assignee, to: "u3", board: board), .assignees(["u3", "u2"]))
        XCTAssertEqual(Lanes.change(task("a", assignees: ["u1"]), custom: nil, by: .assignee, to: laneNone, board: board), .assignees([]))
        XCTAssertEqual(Lanes.change(task("a", labels: ["lb1", "x"]), custom: nil, by: .label, to: "lb2", board: board), .labels(["lb2", "x"]))
        XCTAssertEqual(Lanes.change(task("a"), custom: ["f1": .string("Draft")], by: .field("f1"), to: laneNone, board: board), .custom("f1", nil))
        XCTAssertNil(Lanes.change(task("a", priority: "high"), custom: nil, by: .priority, to: "high", board: board))
    }

    // MARK: recurrence and calendar

    func testWeeklyOccurrences() {
        let rule = BoardRecurrenceRule(freq: "weekly", weekdays: [1, 3], startDate: "2026-11-23")
        XCTAssertEqual(Array(Recurrence.occurrences(rule, max: 4)), ["2026-11-23", "2026-11-25", "2026-11-30", "2026-12-02"])
    }

    func testMonthlyClampsToMonthEnd() {
        let rule = BoardRecurrenceRule(freq: "monthly", monthDay: 31, startDate: "2027-01-31")
        XCTAssertEqual(Recurrence.occurrences(rule, max: 3), ["2027-01-31", "2027-02-28", "2027-03-31"])
    }

    func testWeekdaysAndEnds() {
        let rule = BoardRecurrenceRule(freq: "weekdays", startDate: "2026-11-27", end: .init(type: "after", count: 3))
        XCTAssertEqual(Recurrence.occurrences(rule), ["2026-11-27", "2026-11-30", "2026-12-01"])
        let until = BoardRecurrenceRule(freq: "daily", startDate: "2026-11-23", end: .init(type: "on", date: "2026-11-25"))
        XCTAssertEqual(Recurrence.occurrences(until), ["2026-11-23", "2026-11-24", "2026-11-25"])
    }

    func testProjectedSkipsLookaheadSkippedAndGenerated() {
        let s = BoardSeries(id: "s", boardId: "b", listId: nil, rule: BoardRecurrenceRule(freq: "weekly", weekdays: [1], startDate: "2026-11-02"), title: "News",
                            paused: false, ended: false, skipped: ["2026-12-07"], generated: ["2026-11-30"])
        // Within the 7-day lookahead the server makes the real task; after it, projected.
        XCTAssertEqual(Recurrence.projected(s, from: "2026-11-23", to: "2026-12-21", today: today), ["2026-12-14", "2026-12-21"])
    }

    func testCalendarGrids() {
        let month = BoardCalendarMath.monthGrid("2026-11-23", firstWeekday: 0)
        XCTAssertEqual(month.count, 42)
        XCTAssertEqual(month.first, "2026-11-01", "November 2026 starts on a Sunday")
        XCTAssertEqual(BoardCalendarMath.monthGrid("2026-11-23", firstWeekday: 1).first, "2026-10-26", "Monday-first weeks")
        XCTAssertEqual(BoardCalendarMath.weekGrid("2026-11-25", firstWeekday: 1), (23...29).map { "2026-11-\($0)" })
        XCTAssertEqual(BoardCalendarMath.shiftMonth("2026-01-31", by: 1), "2026-02-01")
        XCTAssertEqual(BoardCalendarMath.shiftMonth("2026-01-15", by: -1), "2025-12-01")
    }

    // MARK: guide, numbers, CSV

    func testGuideHashMatchesTheWeb() {
        // guideHash("hello") in src/shared/guide.ts: FNV-1a 0x4f9f2cab in base 36, then the length.
        XCTAssertEqual(BoardGuideText.hash("hello"), String(0x4f9f2cab as UInt32, radix: 36) + ".5")
        XCTAssertEqual(BoardGuideText.hash("  hello \n"), BoardGuideText.hash("hello"), "trimmed")
        XCTAssertEqual(BoardGuideText.hash(""), "")
        XCTAssertTrue(BoardGuideText.shouldShow("Read me", seen: nil))
        XCTAssertFalse(BoardGuideText.shouldShow("Read me", seen: BoardGuideText.hash("Read me")))
        XCTAssertFalse(BoardGuideText.shouldShow("", seen: nil))
    }

    func testNumbers() {
        XCTAssertEqual(BoardNumbers.duration(minutes: 45), "45m")
        XCTAssertEqual(BoardNumbers.duration(minutes: 150), "2h 30m")
        XCTAssertEqual(BoardNumbers.duration(minutes: 120), "2h")
        XCTAssertEqual(BoardNumbers.format(3), "3")
    }

    func testCSVRoundTrip() {
        let line = BoardViewCSV.line(["Plain", "with, comma", "with \"quote\"", "two\nlines"])
        XCTAssertEqual(line, #"Plain,"with, comma","with ""quote""","two"# + "\nlines\"")
        XCTAssertEqual(BoardViewCSV.parse(line + "\r\nnext,row\r\n"), [["Plain", "with, comma", "with \"quote\"", "two\nlines"], ["next", "row"]])
    }

    func testCSVImportReadsHeadersLoosely() {
        let csv = "\u{FEFF}Name,Status,Due date,Priority,Owner,Tags,Done\nShip it,Doing,2026-12-01,High,Ana; Ben,bug|ui,yes\n,skipped,,,,,\nNo date,,soon,whatever,,,\n"
        let rows = BoardViewCSV.importRows(csv)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0], BoardViewCSV.ImportRow(title: "Ship it", list: "Doing", dueDate: "2026-12-01", priority: "high", assignees: ["Ana", "Ben"], labels: ["bug", "ui"], done: true))
        XCTAssertNil(rows[1].dueDate)
        XCTAssertNil(rows[1].priority)
        XCTAssertTrue(BoardViewCSV.importRows("Foo,Bar\n1,2\n").isEmpty, "no title column, nothing to import")
    }

    func testSnoozePicks() {
        let picks = BoardSnooze.picks(today)
        XCTAssertEqual(picks.map(\.date), ["2026-11-24", "2026-11-30", "2026-12-23"])
        XCTAssertEqual(BoardSnooze.picks("2026-11-22").map(\.date)[1], "2026-11-23", "Sunday → the next day")
    }
}
