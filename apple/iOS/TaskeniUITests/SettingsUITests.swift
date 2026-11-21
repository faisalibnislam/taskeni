import XCTest

/// Settings (every root row and its page), Appearance, Sign Out, Trash, and the signed-out
/// Welcome screen.
@MainActor
final class SettingsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    /// Scrolls the page until `element` can be tapped.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        _ = element.waitForExistence(timeout: 3)
        var tries = 0
        while !(element.exists && element.isHittable) && tries < 10 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(element.exists && element.isHittable, "Can't reach \(element)", file: file, line: line)
        return element
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    func testSettingsOpensWithItsTitle() {
        let app = UITest.launch("settings")
        UITest.wait(app.navigationBars["Settings"])
        XCTAssertTrue(app.buttons["settings.close"].exists)
        XCTAssertTrue(app.buttons["settings.profile"].exists)
    }

    func testEachRootRowPushesItsPage() {
        let app = UITest.launch("settings")
        UITest.wait(app.navigationBars["Settings"])
        let rows: [(String, String)] = [
            ("settings.profile", "Profile"),
            ("settings.row.security", "Sign-In & Security"),
            ("settings.row.notifications", "Notifications"),
            ("settings.row.appearance", "Appearance"),
            ("settings.row.workspace", "Workspace"),
            ("settings.row.members", "Members"),
            ("settings.row.plan", "Plan"),
            ("settings.row.workspaces", "Switch Workspace"),
            ("settings.row.integrations", "Integrations"),
            ("settings.row.developers", "API and Agents"),
            ("settings.row.data", "Export Data"),
            ("settings.row.importData", "Import"),
            ("settings.row.trash", "Trash"),
        ]
        for (id, title) in rows {
            reveal(app.buttons[id], in: app).tap()
            UITest.wait(app.navigationBars[title])
            back(app)
            UITest.wait(app.navigationBars["Settings"])
        }
    }

    func testLaunchSectionOpensAPage() {
        let app = UITest.launch("settings.members")
        UITest.wait(app.navigationBars["Members"])
        XCTAssertTrue(app.buttons["settings.members.invite"].exists)
        back(app)
        UITest.wait(app.navigationBars["Settings"])
    }

    func testAppearanceSwitch() {
        let app = UITest.launch("settings.appearance")
        UITest.wait(app.navigationBars["Appearance"])
        let dark = UITest.wait(app.buttons["settings.appearance.dark"])
        let automatic = app.buttons["settings.appearance.system"]
        dark.tap()
        XCTAssertTrue(dark.isSelected, "Dark should be selected")
        XCTAssertFalse(automatic.isSelected)
        UITest.snap("appearance dark", in: self)
        // Back to Automatic, so later launches aren't left in dark mode.
        automatic.tap()
        XCTAssertTrue(automatic.isSelected)
        back(app)
        UITest.wait(app.buttons["settings.row.appearance"])
    }

    func testSignOutAsksAndCancels() {
        let app = UITest.launch("settings")
        UITest.wait(app.navigationBars["Settings"])
        reveal(app.buttons["settings.signOut"], in: app).tap()
        let confirm = UITest.wait(app.buttons["settings.signOut.confirm"])
        XCTAssertTrue(confirm.exists)
        UITest.snap("sign out confirmation", in: self)
        let cancel = app.buttons["Cancel"]
        if cancel.exists, cancel.isHittable {
            cancel.tap()
        } else {
            // iPad shows the question in a popover: tapping outside cancels it.
            app.navigationBars["Settings"].coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.buttons["settings.signOut.confirm"].waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.navigationBars["Settings"].exists, "Still signed in, still in Settings")
    }

    func testTrashRestoresATask() {
        let app = UITest.launch("settings.trash")
        UITest.wait(app.navigationBars["Trash"])
        let row = UITest.wait(app.descendants(matching: .any)["trash.row.TSK-41"])
        row.buttons["Restore"].firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 4), "Restored task leaves Trash")
    }

    func testInviteSheetNeedsAnEmail() {
        let app = UITest.launch("settings.members")
        UITest.wait(app.buttons["settings.members.invite"]).tap()
        let send = UITest.wait(app.buttons["settings.invite.send"])
        XCTAssertFalse(send.isEnabled)
        let field = app.textFields["settings.invite.emails"]
        UITest.wait(field).tap()
        field.typeText("sam@example.com")
        XCTAssertTrue(send.isEnabled)
        app.buttons["Cancel"].firstMatch.tap()
    }

    /// Welcome, without sample data: runs only when this simulator has no signed-in account.
    func testWelcomeShowsTheWaysIn() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        let email = app.buttons["welcome.email"]
        guard email.waitForExistence(timeout: 8) else {
            throw XCTSkip("This simulator is signed in; Welcome only shows when signed out.")
        }
        XCTAssertTrue(app.buttons["welcome.google"].exists)
        XCTAssertTrue(app.buttons["welcome.signUp"].exists)
        UITest.snap("welcome", in: self)
        email.tap()
        UITest.wait(app.navigationBars["Sign In"])
        XCTAssertFalse(app.buttons["signIn.submit"].isEnabled)
        app.buttons["Cancel"].firstMatch.tap()
        UITest.wait(app.buttons["welcome.email"])
    }
}
