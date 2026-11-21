import XCTest

/// The shell: the tabs (iPhone tab bar, iPad sidebar) and the root toolbar.
@MainActor
final class ShellUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    func testTabsAndToolbarArePresent() {
        let app = UITest.launch("home")
        UITest.wait(app.buttons["toolbar.addTask"])
        XCTAssertTrue(app.buttons["toolbar.keni"].exists)
        XCTAssertTrue(app.buttons["toolbar.account"].exists)
        for tab in ["Home", "My Tasks", "Inbox", "Boards"] {
            XCTAssertTrue(app.buttons[tab].firstMatch.exists, "Missing tab \(tab)")
        }
    }

    func testAccountButtonOpensSettings() {
        let app = UITest.launch("home")
        UITest.wait(app.buttons["toolbar.account"]).tap()
        UITest.wait(app.navigationBars["Settings"])
    }

    func testNewTaskButtonOpensQuickAdd() {
        let app = UITest.launch("home")
        UITest.wait(app.buttons["toolbar.addTask"]).tap()
        UITest.wait(app.navigationBars["New Task"])
    }
}
