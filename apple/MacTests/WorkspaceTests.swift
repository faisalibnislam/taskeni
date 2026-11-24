import TaskeniKit
import XCTest
@testable import Taskeni

/// The workspace pages' math: the timesheet, the workload grid, drag payloads, formats and CSV.
@MainActor
final class WorkspaceTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    private func ms(_ day: String, hour: Double = 10) -> Double {
        AClock(today: day, zone: utc).start(day) + hour * 3_600_000
    }

    // MARK: timesheet

    func testTimesheetAddsUpPeopleDaysAndBillable() {
        let start = "2026-11-23" // a Monday
        let tasks = [
            Timesheet.SheetTask(id: "a", key: "TSK-1", title: "Alpha", boardId: "b", estimate: 120, logs: [
                (id: "1", userId: "u1", minutes: 60, at: ms("2026-11-23"), billable: true),
                (id: "2", userId: "u2", minutes: 30, at: ms("2026-11-25"), billable: false),
                (id: "3", userId: "u1", minutes: 45, at: ms("2026-11-16"), billable: false), // the week before
            ]),
            Timesheet.SheetTask(id: "b", key: "TSK-2", title: "Beta", boardId: "b", logs: [
                (id: "4", userId: "u1", minutes: 90, at: ms("2026-11-29", hour: 23), billable: false), // Sunday night
            ]),
        ]
        let s = Timesheet.compute(tasks, start: start, zone: utc, people: ["u1", "u2", "u3"])
        XCTAssertEqual(s.days.first, "2026-11-23")
        XCTAssertEqual(s.days.last, "2026-11-29")
        XCTAssertEqual(s.total, 180)
        XCTAssertEqual(s.billable, 60)
        XCTAssertEqual(s.billableShare, 33)
        XCTAssertEqual(s.dayTotals, [60, 0, 30, 0, 0, 0, 90])
        XCTAssertEqual(s.people.map(\.userId), ["u1", "u2", "u3"], "most time first; members with none still get a row")
        XCTAssertEqual(s.people[0].total, 150)
        XCTAssertEqual(s.people[0].billable, 60)
        XCTAssertEqual(s.tasks.map(\.key), ["TSK-1", "TSK-2"])
        XCTAssertEqual(s.tasks[0].logged, 135, "logged in all counts earlier weeks")
        XCTAssertEqual(s.tasks[0].week, 90)
        XCTAssertEqual(s.entries(userId: "u1", day: nil).count, 2)
        XCTAssertEqual(s.entries(userId: nil, day: "2026-11-25").map(\.id), ["2"])
    }

    func testTimesheetCSV() {
        let tasks = [Timesheet.SheetTask(id: "a", key: "TSK-1", title: "=SUM(A1)", boardId: "b", logs: [
            (id: "1", userId: "u1", minutes: 90, at: ms("2026-11-24"), billable: true),
        ])]
        let s = Timesheet.compute(tasks, start: "2026-11-23", zone: utc)
        let grid = s.csvRows { $0 == "u1" ? "Ana" : "?" }
        XCTAssertEqual(grid.first?.first, "Person")
        XCTAssertEqual(grid[1], ["Ana", "0", "1.5", "0", "0", "0", "0", "0", "1.5", "1.5"])
        XCTAssertEqual(grid.last?.first, "Total")
        let entries = s.entryCsvRows { _ in "Ana" }
        XCTAssertEqual(entries[1], ["2026-11-24", "Ana", "TSK-1", "=SUM(A1)", "1.5", "Yes"])
        XCTAssertTrue(ReportsCSV.make(entries).contains("'=SUM(A1)"), "formula-like cells are escaped")
    }

    func testTimesheetParsesServerShape() throws {
        let json = #"{"start":"2026-11-23","days":["2026-11-23"],"people":[{"userId":"u1","minutes":[60,0,0,0,0,0,0],"total":60,"billable":0}],"dayTotals":[60,0,0,0,0,0,0],"total":60,"billable":0,"entries":[{"id":"e1","taskId":"t","userId":"u1","day":"2026-11-23","minutes":60,"billable":false,"at":1}],"tasks":[{"id":"t","key":"TSK-9","title":"T","boardId":"b","estimate":null,"logged":60,"week":60,"billable":0}],"truncated":true}"#
        let v = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
        let s = try XCTUnwrap(Timesheet.parse(v))
        XCTAssertEqual(s.total, 60)
        XCTAssertEqual(s.tasks.first?.estimate, nil)
        XCTAssertEqual(s.entries.first?.taskId, "t")
        XCTAssertTrue(s.truncated)
    }

    // MARK: workload

    func testWorkloadBucketsByDueWeek() {
        let today = "2026-11-25" // a Wednesday; the week starts Monday the 23rd
        func t(_ id: String, _ due: String?, _ who: [String], est: Double? = nil, done: Bool = false) -> Workload.Task {
            Workload.Task(id: id, key: id, title: id, boardId: "b", assigneeIds: who, dueDate: due, done: done, estimate: est)
        }
        let tasks = [
            t("late", "2026-11-24", ["u1"]),
            t("now", "2026-11-29", ["u1"], est: 90),
            t("next", "2026-11-30", ["u1", "u2"], est: 60),
            t("far", "2027-02-01", ["u1"]),
            t("none", nil, ["u2"]),
            t("done", "2026-11-26", ["u1"], done: true),
            t("stranger", "2026-11-26", ["x"]),
        ]
        let w = Workload.compute(tasks, people: ["u1", "u2"], today: today)
        XCTAssertEqual(w.weeks.first, "2026-11-23")
        XCTAssertEqual(w.weeks.count, 6)
        let u1 = w.rows[0], u2 = w.rows[1]
        XCTAssertEqual(u1.overdue.tasks.map(\.id), ["late"])
        XCTAssertEqual(u1.weeks[0].tasks.map(\.id), ["now"])
        XCTAssertEqual(u1.weeks[0].minutes, 90)
        XCTAssertEqual(u1.weeks[1].tasks.map(\.id), ["next"])
        XCTAssertEqual(u1.later.tasks.map(\.id), ["far"])
        XCTAssertEqual(u1.open, 4)
        XCTAssertEqual(u2.noDate.tasks.map(\.id), ["none"])
        XCTAssertEqual(u2.weeks[1].tasks.map(\.id), ["next"])
        XCTAssertEqual(u1.cells.count, 9)
    }

    func testWorkloadHeavyCellsAndHours() {
        var c = Workload.Cell()
        XCTAssertFalse(c.heavy)
        c.minutes = 40 * 60
        XCTAssertTrue(c.heavy)
        XCTAssertEqual(Workload.hours(30), "30 min")
        XCTAssertEqual(Workload.hours(90), "1.5 h")
        XCTAssertEqual(Workload.hours(120), "2 h")
        XCTAssertEqual(Workload.hours(0), "")
    }

    func testWorkloadMoveAndDragPayload() {
        XCTAssertEqual(Workload.moved(["a", "b"], from: "a", to: "c"), ["b", "c"])
        XCTAssertEqual(Workload.moved(["a", "c"], from: "a", to: "c"), ["c"], "no duplicate when already assigned")
        let d = WorkloadDrag(taskId: "t1", from: "u1")
        let back = WorkloadDrag(d.raw)
        XCTAssertEqual(back?.taskId, "t1")
        XCTAssertEqual(back?.from, "u1")
        XCTAssertNil(WorkloadDrag("plain text dropped from elsewhere"))
    }

    // MARK: formats

    func testFormats() {
        XCTAssertEqual(TeamFormat.minutes(45), "45m")
        XCTAssertEqual(TeamFormat.minutes(90), "1.5h")
        XCTAssertEqual(TeamFormat.duration(90), "1h 30m")
        XCTAssertEqual(TeamFormat.duration(0), "0m")
        XCTAssertEqual(TeamFormat.hours(45), "0.8")
        XCTAssertEqual(TeamFormat.percent(0.926), "93%")
        XCTAssertEqual(TeamFormat.percent(nil), "—")
        XCTAssertTrue(TeamFormat.matches("pri sha", "Priya Shah"))
        XCTAssertFalse(TeamFormat.matches("marco", "Priya Shah"))
        XCTAssertEqual(BoardScopeButton.label([], names: ["a": "Ads"]), "All Boards")
        XCTAssertEqual(BoardScopeButton.label(["a"], names: ["a": "Ads"]), "Ads")
        XCTAssertEqual(BoardScopeButton.label(["a", "b", "gone"], names: ["a": "Ads", "b": "Web"]), "2 Boards")
        XCTAssertEqual(TeamBand.rank("support"), 0)
        XCTAssertEqual(TeamBand.rank("new"), 3)
        XCTAssertEqual(ReportsFormat.days(1), "1 day")
        XCTAssertEqual(ReportsFormat.days(2.5), "2.5 days")
        XCTAssertEqual(ReportsFormat.days(nil), "—")
    }

    func testReportsColumnCSV() async {
        let store = ReportsStore()
        let rows = store.csvRows(.columns)
        XCTAssertEqual(rows.first, ["Column", "Average days", "Tasks"])
    }
}
