import XCTest

/// Settings (your own settings: every root row and its page), Appearance, Sign Out, the workspace
/// admin pages (in the Workspace section since 2026-11-24: Home on iPhone, the sidebar on iPad),
/// Trash, and the signed-out Welcome screen.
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
            ("settings.row.workspaces", "Switch Workspace"),
            ("settings.row.data", "Export My Data"),
        ]
        for (id, title) in rows {
            reveal(app.buttons[id], in: app).tap()
            UITest.wait(app.navigationBars[title])
            back(app)
            UITest.wait(app.navigationBars["Settings"])
        }
        // The workspace's admin pages aren't in Settings any more.
        for id in ["settings.row.workspace", "settings.row.members", "settings.row.plan", "settings.row.integrations",
                   "settings.row.developers", "settings.row.importData", "settings.row.trash"] {
            XCTAssertFalse(app.buttons[id].exists, "\(id) belongs in the Workspace section")
        }
    }

    /// A link to an admin page (settings.members) opens it in the Workspace section, not the sheet.
    func testLaunchSectionOpensAWorkspacePage() {
        let app = UITest.launch("settings.members")
        UITest.wait(app.navigationBars["Members"])
        XCTAssertTrue(app.buttons["settings.members.invite"].exists)
        XCTAssertFalse(app.buttons["settings.close"].exists, "Members isn't in the Settings sheet")
        if !UITest.isPad {
            // Pushed onto Home.
            back(app)
            UITest.wait(app.navigationBars["Home"])
        }
    }

    /// Every admin page opens from the Workspace section: Home's Workspace card on iPhone, the
    /// sidebar on iPad.
    func testWorkspaceSectionOpensEachAdminPage() {
        let app = UITest.launch("home", landscape: UITest.isPad)
        let pages: [(String, String)] = [
            ("workspace", "Workspace Settings"), ("members", "Members"), ("plan", "Plan"),
            ("integrations", "Integrations"), ("developers", "API and Agents"), ("workspaceData", "Data and Trash"),
        ]
        for (id, title) in pages {
            if UITest.isPad {
                // The entry in the sidebar (the page may show the same word, e.g. a "Members" count).
                let matches = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND (elementType == %d OR elementType == %d OR elementType == %d)",
                                                                                 title, XCUIElement.ElementType.button.rawValue,
                                                                                 XCUIElement.ElementType.cell.rawValue,
                                                                                 XCUIElement.ElementType.staticText.rawValue))
                let sidebarEdge = app.frame.width * 0.3
                func sidebarTab() -> XCUIElement? {
                    matches.allElementsBoundByIndex.first { $0.exists && $0.frame.midX < sidebarEdge && $0.isHittable }
                }
                // The sidebar's lower entries are below the fold: scroll the sidebar to them.
                var tries = 0
                while sidebarTab() == nil && tries < 6 {
                    let sidebar = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8))
                    sidebar.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.4)))
                    tries += 1
                }
                guard let tab = sidebarTab() else { return XCTFail("No sidebar entry \(title)") }
                tab.tap()
                UITest.wait(app.navigationBars[title])
            } else {
                reveal(app.descendants(matching: .any).matching(identifier: "home.workspace.\(id)").firstMatch, in: app).tap()
                UITest.wait(app.navigationBars[title])
                back(app)
                UITest.wait(app.navigationBars["Home"])
            }
        }
    }

    func testDataAndTrashPushesImportAndTrash() {
        let app = UITest.launch("settings.workspaceData")
        UITest.wait(app.navigationBars["Data and Trash"])
        XCTAssertTrue(app.buttons["settings.data.workspace"].exists)
        UITest.wait(app.buttons["settings.row.trash"]).tap()
        UITest.wait(app.navigationBars["Trash"])
        back(app)
        UITest.wait(app.buttons["settings.row.importData"]).tap()
        UITest.wait(app.navigationBars["Import"])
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
            app.navigationBars["Settings"].coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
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
