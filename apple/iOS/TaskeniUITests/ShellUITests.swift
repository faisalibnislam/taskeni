import XCTest

/// The shell: the tabs (iPhone tab bar, iPad top tab bar or sidebar) and the root toolbar.
@MainActor
final class ShellUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    /// A tab, whichever way the system draws it (tab bar button or sidebar row).
    private func tab(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND (elementType == %d OR elementType == %d OR elementType == %d)",
                                                             title, XCUIElement.ElementType.button.rawValue,
                                                             XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.staticText.rawValue)).firstMatch
    }

    func testTabsAndToolbarArePresent() {
        let app = UITest.launch("home")
        UITest.wait(app.buttons["toolbar.addTask"])
        XCTAssertTrue(app.buttons["toolbar.keni"].exists)
        // iPhone: the account button is in the toolbar (iPad: the sidebar's foot, see below).
        if !UITest.isPad { XCTAssertTrue(app.buttons["toolbar.account"].exists) }
        for title in ["Home", "My Tasks", "Inbox", "Boards"] {
            XCTAssertTrue(tab(title, in: app).waitForExistence(timeout: 3), "Missing tab \(title)")
        }
    }

    func testTabsSwitchPages() {
        let app = UITest.launch("home")
        UITest.wait(app.buttons["toolbar.addTask"])
        tab("Inbox", in: app).tap()
        UITest.wait(app.navigationBars["Inbox"])
        tab("My Tasks", in: app).tap()
        UITest.wait(app.navigationBars["My Tasks"])
    }

    /// iPad in landscape opens with the sidebar beside the page: boards and workspace pages are tabs.
    func testPadSidebarListsBoardsAndWorkspace() throws {
        try XCTSkipUnless(UITest.isPad, "iPad only")
        let app = UITest.launch("home", landscape: true)
        UITest.wait(app.buttons["toolbar.addTask"])
        for title in ["Marketing", "Team", "Reports", "Activity", "Analytics"] {
            XCTAssertTrue(tab(title, in: app).waitForExistence(timeout: 3), "Missing sidebar tab \(title)")
        }
        tab("Marketing", in: app).tap()
        UITest.wait(app.navigationBars["Marketing"])
    }

    /// iPhone: the workspace pages open from Home's Workspace section.
    func testPhoneWorkspaceRowsOpenPages() throws {
        try XCTSkipIf(UITest.isPad, "iPhone only")
        let app = UITest.launch("home")
        UITest.wait(app.buttons["toolbar.addTask"])
        let team = app.buttons["Team"].firstMatch
        for _ in 0..<8 where !team.isHittable { app.swipeUp() }
        team.tap()
        UITest.wait(app.navigationBars["Team"])
    }

    func testAccountButtonOpensSettings() {
        // On iPad, landscape shows the sidebar, whose foot holds the account button.
        let app = UITest.launch("home", landscape: UITest.isPad)
        UITest.wait(app.buttons["toolbar.account"]).tap()
        UITest.wait(app.navigationBars["Settings"])
    }

    func testNewTaskButtonOpensQuickAdd() {
        let app = UITest.launch("home")
        UITest.wait(app.buttons["toolbar.addTask"]).tap()
        UITest.wait(app.navigationBars["New Task"])
    }
}
