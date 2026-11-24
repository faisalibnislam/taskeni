import XCTest

/// The workspace pages on sample data: Team (its tabs and a 1:1 page), Reports, Activity,
/// Analytics, Timesheet and Workload.
@MainActor
final class WorkspaceUITests: XCTestCase {
    private func launch(_ section: String, _ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--section", section] + extra
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Any element whose label, title or value contains the text (combined rows read as one).
    private func text(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR title CONTAINS %@ OR value CONTAINS %@", text, text, text)).firstMatch
    }

    func testTeamPeopleAndTabs() {
        let app = launch("team")
        XCTAssertTrue(element(app, "team.people").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "team.band.support").exists)
        // Filtering by a band leaves only its people.
        element(app, "team.band.support").click()
        XCTAssertTrue(app.buttons["Show Everyone"].waitForExistence(timeout: 5))
        // The tabs are a segmented control in the toolbar.
        let tabs = element(app, "team.tabs")
        XCTAssertTrue(tabs.exists)
        tabs.descendants(matching: .any).matching(NSPredicate(format: "label == 'Today' OR title == 'Today'")).firstMatch.click()
        XCTAssertTrue(element(app, "team.deadlines").waitForExistence(timeout: 5), app.debugDescription)
        tabs.descendants(matching: .any).matching(NSPredicate(format: "label == 'Boards' OR title == 'Boards'")).firstMatch.click()
        XCTAssertTrue(element(app, "team.boards").waitForExistence(timeout: 5), app.debugDescription)
    }

    func testPersonPageAddsANote() {
        let app = launch("person")
        let field = element(app, "person.noteField")
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        field.click()
        field.typeText("Check in about the launch")
        element(app, "person.addNote").click()
        XCTAssertTrue(text(app, "Check in about the launch").waitForExistence(timeout: 5), app.debugDescription)
    }

    func testReportsShowsEveryChart() {
        let app = launch("reports")
        XCTAssertTrue(element(app, "reports.columns").waitForExistence(timeout: 10), app.debugDescription)
        for chart in ["cycle", "throughput", "columns", "overdue"] {
            XCTAssertTrue(element(app, "reports.csv.\(chart)").exists, "CSV button for \(chart)")
        }
        XCTAssertTrue(element(app, "reports.period").exists)
    }

    func testActivityListsAndFilters() {
        let app = launch("activity")
        XCTAssertTrue(element(app, "activity.list").waitForExistence(timeout: 10), app.debugDescription)
        let search = element(app, "activity.search")
        XCTAssertTrue(search.exists)
        search.click()
        search.typeText("zzzz-no-match")
        XCTAssertTrue(text(app, "No Updates Match").waitForExistence(timeout: 5), app.debugDescription)
    }

    func testAnalyticsOpensEveryone() {
        let app = launch("analytics")
        let all = element(app, "analytics.allPeople")
        XCTAssertTrue(all.waitForExistence(timeout: 10), app.debugDescription)
        app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -700)
        all.click()
        XCTAssertTrue(text(app, "Everyone's Load").waitForExistence(timeout: 5), app.debugDescription)
    }

    func testTimesheetTablesAndWeeks() {
        let app = launch("timesheet")
        XCTAssertTrue(element(app, "timesheet.hours").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "timesheet.estimates").exists)
        let thisWeek = element(app, "timesheet.thisWeek")
        XCTAssertTrue(thisWeek.exists)
        XCTAssertFalse(thisWeek.isEnabled, "already on this week")
        element(app, "timesheet.previous").click()
        XCTAssertTrue(thisWeek.isEnabled)
    }

    func testWorkloadOpensACell() {
        let app = launch("workload")
        XCTAssertTrue(element(app, "workload.row.u_dana").waitForExistence(timeout: 10), app.debugDescription)
        // Dana's overdue column (index 0) has tasks.
        let cell = element(app, "workload.cell.u_dana.0")
        XCTAssertTrue(cell.exists)
        cell.click()
        XCTAssertTrue(element(app, "workload.tray").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(element(app, "workload.chip.TSK-34").exists)
    }
}
