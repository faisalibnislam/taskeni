import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// Reports against answers the web's own functions computed (TeamFixtures).
@MainActor
struct ReportTests {
    @Test func readsAReport() throws {
        let d = try #require(ReportData(TeamFixtures.raw["reports"]["12"]))
        #expect(d.weeks.count == 12 && d.cycle.count == 12 && !d.truncated)
        #expect(d.completed == 136 && d.weeklyAverage == "11.3")
        #expect(d.lastCycle == ReportData.Cycle(median: 6.4, p85: 12.6, count: 29))
        #expect(d.longestWait == "Offer")
        #expect(d.overdue.last == 2 && d.overdue.first == 0)
        #expect(ReportData(TeamFixtures.raw["reports"]["26"])?.truncated == true)
        #expect(ReportData(.null) == nil)
        #expect(ReportData(["tasks": 0, "weeks": .array([])]) == nil)
    }

    @Test func theAxisAndItsLabels() {
        #expect([0, 3, 4.1, 12.6, 29, 101].map(ReportChart.niceMax) == [4, 4, 5, 20, 50, 200])
        #expect(ReportChart.labelled(4) == [0, 1, 2, 3])
        #expect(ReportChart.labelled(12) == [0, 2, 4, 6, 8, 11])
        #expect(ReportChart.labelled(26) == [0, 4, 8, 12, 16, 20, 25])
    }

    @Test func readsATimesheet() throws {
        let d = try #require(TimesheetData(TeamFixtures.raw["timesheet"]))
        #expect(d.days.first == "2026-10-19" && d.people.count == 8 && d.tasks.count == 14)
        #expect(d.people.reduce(0) { $0 + $1.total } == d.total)
        #expect(d.entries.reduce(0) { $0 + $1.minutes } == d.total)
        #expect(TimesheetData.duration(d.total) == "82h 16m" && TimesheetData.duration(d.billable) == "26h 7m")
        let p = d.people[0]
        #expect(p.billable == d.days.reduce(0) { $0 + d.billable(p.userId, $1) })
        #expect(TimesheetData(.null) == nil)
    }

    @Test func weeksStartOnMondayInTheWorkspacesZone() {
        #expect(TimesheetData.monday("2026-12-24") == "2026-12-21")
        #expect(TimesheetData.monday("2026-12-21") == "2026-12-21")
        #expect(TimesheetData.monday("2026-12-27") == "2026-12-21")
        let late = Date(timeIntervalSince1970: 1_792_452_600) // Oct 19, 23:30 UTC
        #expect(TimesheetData.today(in: nil, at: late) == "2026-10-19")
        #expect(TimesheetData.today(in: "Asia/Dhaka", at: late) == "2026-10-20")
        #expect(TimesheetData.today(in: "America/Los_Angeles", at: late) == "2026-10-19")
    }

    @Test func theCSVMatchesTheWebs() throws {
        #expect(CSV.text([["a", "b"], [.int(1), .number(nil)]]) == "\u{FEFF}a,b\r\n1,\r\n")
        #expect([.text("=1+1"), .text("-5.5"), .text("-x"), .text("a,\"b\""), .text(" pad"), .number(4), .number(4.5)].map(CSV.field)
            == ["'=1+1", "-5.5", "'-x", "\"a,\"\"b\"\"\"", "\" pad\"", "4", "4.5"])
        #expect(CSV.fileName("Time entries Q&A board week of 2026-12-21") == "Time-entries-Q-A-board-week-of-2026-12-21.csv")
        let d = try #require(ReportData(TeamFixtures.raw["reports"]["12"]))
        #expect(CSV.text([d.cycleRows[0]]) == "\u{FEFF}Week start,Week end,Tasks completed,Median days,85th percentile days\r\n")
        #expect(d.throughputRows.count == 13)
        let t = try #require(TimesheetData(TeamFixtures.raw["timesheet"]))
        let rows = t.rows { $0 }
        #expect(rows.count == 1 + t.people.count(where: { $0.total > 0 }) + 1)
        #expect(rows.last?.last == .number(26.1))
        #expect(t.entryRows { $0 }.count == t.entries.count + 1)
        let url = try CSV.write("Cycle time All boards 12 weeks", d.cycleRows)
        #expect(url.lastPathComponent == "Cycle-time-All-boards-12-weeks.csv")
        #expect(try String(contentsOf: url, encoding: .utf8).contains("\r\n"))
    }
}
