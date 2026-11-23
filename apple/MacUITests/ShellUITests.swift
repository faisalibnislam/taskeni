import XCTest

/// The window's shell on sample data: the sidebar's places and boards, the toolbar, the panel.
final class ShellUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES"] + extra
        app.launch()
        return app
    }

    func testSidebarShowsPlacesAndBoards() {
        let app = launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        let sidebar = app.outlines.firstMatch
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10), app.debugDescription)
        for name in ["Home", "My Tasks", "Inbox", "Boards", "Marketing", "Team", "Reports"] {
            let item = sidebar.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", name, name)).firstMatch
            XCTAssertTrue(item.exists, "\(name) in the sidebar")
        }
    }

    func testToolbarButtons() {
        let app = launch()
        XCTAssertTrue(app.buttons["toolbar.newTask"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["toolbar.keni"].exists)
        XCTAssertTrue(app.buttons["toolbar.inspector"].exists)
    }

    /// The View menu carries the page's own commands: My Tasks' sort and filters.
    func testViewMenuHasMyTasksSortAndFilters() {
        let app = launch(["--section", "mytasks"])
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.activate()
        let view = app.menuBars.menuBarItems["View"]
        XCTAssertTrue(view.waitForExistence(timeout: 5))
        view.click()
        XCTAssertTrue(app.menuItems["Sort My Tasks By"].waitForExistence(timeout: 5), "Sort My Tasks By in the View menu")
        XCTAssertTrue(app.menuItems["Sort My Tasks By"].isEnabled)
        XCTAssertTrue(app.menuItems["Clear My Tasks Filters"].exists)
        XCTAssertTrue(app.menuItems["Show My Tasks From Board"].isEnabled)
        app.typeKey(.escape, modifierFlags: [])
    }
}
