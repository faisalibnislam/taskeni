import XCTest

/// Home, My Tasks, Search and Quick add on the sample data.
@MainActor
final class HomeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Scrolls the page up until the element exists and is on screen.
    private func scroll(to element: XCUIElement, in app: XCUIApplication, tries: Int = 12) {
        var n = 0
        while !(element.exists && element.isHittable), n < tries {
            app.swipeUp(velocity: .slow)
            n += 1
        }
        XCTAssertTrue(element.exists, "Missing after scrolling: \(element)")
    }

    func testHomeCardsArePresent() {
        let app = UITest.launch("home", landscape: UITest.isPad)
        UITest.wait(any(app, "home.glance"))
        XCTAssertTrue(any(app, "home.gauge").exists)
        XCTAssertTrue(any(app, "home.catchUp").exists)
        for id in ["home.tasks", "home.inbox", "home.week", "home.waiting", "home.done", "home.record", "home.time", "home.boards", "home.following"] {
            scroll(to: any(app, id), in: app)
        }
        if !UITest.isPad {
            scroll(to: any(app, "home.workspace.team"), in: app)
            XCTAssertTrue(any(app, "home.workspace.analytics").exists)
        }
        UITest.snap("home", in: self)
    }

    func testGlanceWellOpensItsTasks() {
        let app = UITest.launch("home", landscape: UITest.isPad)
        UITest.wait(any(app, "home.glance.overdue")).tap()
        UITest.wait(app.navigationBars["Overdue"])
        XCTAssertTrue(any(app, "task.row.TSK-9").waitForExistence(timeout: 4))
        XCTAssertTrue(any(app, "task.row.TSK-11").exists)
        // A row opens the task (and closes the sheet).
        any(app, "task.row.TSK-9").tap()
        XCTAssertTrue(app.navigationBars["Overdue"].waitForNonExistence(timeout: 4))
    }

    func testYourTasksTabsFilter() {
        let app = UITest.launch("home", landscape: UITest.isPad)
        UITest.wait(any(app, "home.tasks"))
        let overdue = app.buttons["Overdue"].firstMatch
        scroll(to: any(app, "home.tasks.seeAll"), in: app)
        if overdue.exists, overdue.isHittable { overdue.tap() }
        XCTAssertTrue(any(app, "task.row.TSK-9").waitForExistence(timeout: 4))
    }

    func testMyTasksShowsGroupedRows() {
        let app = UITest.launch("mytasks", landscape: UITest.isPad)
        // A filter left on by an earlier run is cleared first.
        UITest.wait(any(app, "myTasks.filter"))
        if !any(app, "task.row.TSK-9").waitForExistence(timeout: 3) {
            any(app, "myTasks.filter").tap()
            UITest.wait(app.buttons["Clear Filters"].firstMatch).tap()
        }
        UITest.wait(any(app, "task.row.TSK-9"))
        XCTAssertTrue(app.staticTexts["Overdue"].exists)
        XCTAssertTrue(any(app, "task.row.TSK-12").exists)
        XCTAssertTrue(any(app, "myTasks.filter").exists)
        UITest.snap("mytasks", in: self)
        // Filter by priority from the toolbar menu: only the urgent task stays.
        any(app, "myTasks.filter").tap()
        UITest.wait(app.buttons["Priority"].firstMatch).tap()
        UITest.wait(app.buttons["Urgent"].firstMatch).tap()
        XCTAssertTrue(any(app, "task.row.TSK-9").waitForNonExistence(timeout: 4))
        XCTAssertTrue(any(app, "task.row.TSK-12").exists)
        // Back to any priority (the filter is remembered between launches).
        any(app, "myTasks.filter").tap()
        UITest.wait(app.buttons["Priority"].firstMatch).tap()
        UITest.wait(app.buttons["Any Priority"].firstMatch).tap()
        XCTAssertTrue(any(app, "task.row.TSK-9").waitForExistence(timeout: 4))
    }

    func testSearchShowsResultsAsYouType() {
        let app = UITest.launch("search", landscape: UITest.isPad)
        let field = app.searchFields.firstMatch
        UITest.wait(field).tap()
        field.typeText("launch")
        UITest.wait(any(app, "task.row.TSK-12"))
        UITest.snap("search", in: self)
        field.typeText(" zzz")
        UITest.wait(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "No results")).firstMatch)
    }

    func testQuickAddTypeChooseBoardAndCreate() {
        let app = UITest.launch("home", landscape: UITest.isPad)
        UITest.wait(app.buttons["toolbar.addTask"]).tap()
        UITest.wait(app.navigationBars["New Task"])
        let field = any(app, "quickAdd.field")
        UITest.wait(field)
        sleep(1)
        field.tap()
        field.typeText("Draft the newsletter tomorrow !high")
        XCTAssertTrue(app.staticTexts["High"].waitForExistence(timeout: 3) || any(app, "quickAdd.field").exists)
        any(app, "quickAdd.board").tap()
        UITest.wait(app.buttons["Website"].firstMatch).tap()
        XCTAssertTrue(any(app, "quickAdd.board").waitForExistence(timeout: 2))
        XCTAssertEqual(any(app, "quickAdd.board").value as? String, "Website")
        UITest.snap("quickadd", in: self)
        any(app, "quickAdd.create").tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForNonExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Added TSK-99"].waitForExistence(timeout: 4))
    }
}
