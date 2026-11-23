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
}
