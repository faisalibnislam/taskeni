import XCTest

/// The window's shell on sample data: the sidebar's places and boards, the toolbar, the panel.
@MainActor
final class ShellUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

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

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// A link that arrives before any window (a cold launch from a link, notification or Shortcut)
    /// waits for the first window instead of getting lost.
    func testColdLaunchLinkOpensInTheFirstWindow() {
        let app = launch(["--open-url", "taskeni://task?key=TSK-12"])
        XCTAssertTrue(element(app, "task.title").waitForExistence(timeout: 15), app.debugDescription)
    }

    /// Edit › Find… (⌘F) puts the cursor in the window's search field; typing shows results.
    func testFindFocusesTheSearchField() {
        let app = launch(["--section", "inbox"])
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.activate()
        let edit = app.menuBars.menuBarItems["Edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.click()
        XCTAssertTrue(edit.menuItems["Find…"].waitForExistence(timeout: 5), "Edit › Find…")
        print("EDIT MENU:", edit.menuItems.allElementsBoundByIndex.map { $0.title })
        app.typeKey(.escape, modifierFlags: [])
        let go = app.menuBars.menuBarItems["Go"]
        go.click()
        XCTAssertTrue(go.menuItems["Search Taskeni"].waitForExistence(timeout: 5), "Go › Search Taskeni")
        app.typeKey(.escape, modifierFlags: [])

        app.typeKey("f", modifierFlags: .command)
        // ⌘F is Find on This Page: in the Inbox that's its own "Search Inbox" field.
        let field = app.textFields.matching(NSPredicate(format: "placeholderValue == %@ OR label == %@",
                                                        "Search Inbox", "Search Inbox")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        // The field takes the cursor on the next frame.
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: focused, evaluatedWith: field)], timeout: 3), .completed,
                       "⌘F puts the cursor in the search field")
        app.typeText("launch")
        let value = field.value as? String ?? ""
        XCTAssertTrue(value.contains("launch"), "⌘F then typing fills the search field (got \"\(value)\")")
    }

    /// Taskeni › Check for Updates… sits after About (disabled in Debug: no feed is contacted).
    func testCheckForUpdatesInTheAppMenu() {
        let app = launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.activate()
        let appMenu = app.menuBars.menuBarItems.element(boundBy: 1)
        appMenu.click()
        XCTAssertTrue(appMenu.menuItems["Check for Updates…"].waitForExistence(timeout: 5), "Taskeni › Check for Updates…")
        XCTAssertFalse(appMenu.menuItems["Check for Updates…"].isEnabled, "Debug builds never contact the feed")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// ⌘N with the Settings window in front brings the main window forward with Quick Add, rather
    /// than acting on a window hidden behind Settings.
    func testNewTaskFromSettingsComesToTheMainWindow() {
        let app = launch(["--section", "settings.root", "--settings-tab", "general"])
        app.activate()
        XCTAssertTrue(element(app, "settings.general.dock").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertFalse(element(app, "quickAdd.field").exists)
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(element(app, "quickAdd.field").waitForExistence(timeout: 5), app.debugDescription)
    }
}
