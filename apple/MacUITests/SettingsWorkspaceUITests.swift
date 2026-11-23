import XCTest

/// Workspace Settings in the main window, on sample data: the page list, each page's content,
/// sheets, Trash's table and the audit log.
final class SettingsWorkspaceUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--section", "workspace-settings"] + extra
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func text(_ app: XCUIApplication, _ s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", s, s)).firstMatch
    }

    func testPageListShowsEveryPageAndSwitches() {
        let app = launch()
        for page in ["workspace", "members", "plan", "keni", "integrations", "developers", "data", "importData", "trash", "audit"] {
            XCTAssertTrue(element(app, "workspace.page.\(page)").waitForExistence(timeout: 10), "page \(page)")
        }
        XCTAssertTrue(element(app, "workspace.name").waitForExistence(timeout: 5))
        element(app, "workspace.page.members").click()
        XCTAssertTrue(element(app, "workspace.member.u_marco").waitForExistence(timeout: 5), app.debugDescription)
        element(app, "workspace.page.plan").click()
        XCTAssertTrue(element(app, "workspace.plan.current").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "workspace.plan.interval").exists)
    }

    func testSettingsLinkOpensItsPage() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--section", "settings.developers"]
        app.launch()
        XCTAssertTrue(element(app, "workspace.developers.newToken").waitForExistence(timeout: 10), app.debugDescription)
    }

    func testInviteSheetOpensAndCancels() {
        let app = launch(["--workspace-page", "members"])
        let invite = element(app, "workspace.members.invite")
        XCTAssertTrue(invite.waitForExistence(timeout: 10))
        invite.click()
        let field = element(app, "workspace.invite.emails")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "workspace.sheet.confirm").isEnabled, "nothing to send yet")
        field.click()
        field.typeText("sam@example.com")
        XCTAssertTrue(element(app, "workspace.sheet.confirm").isEnabled)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    func testTrashRestoresTheSelectedTask() {
        let app = launch(["--workspace-page", "trash"])
        let table = app.outlines.matching(identifier: "trash.table").firstMatch
        XCTAssertTrue(table.waitForExistence(timeout: 10), app.debugDescription)
        let row = element(app, "trash.row.TSK-41")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.click()
        let restore = element(app, "trash.restore")
        XCTAssertTrue(restore.isEnabled)
        restore.click()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "TSK-41 left Trash")
        XCTAssertTrue(element(app, "trash.row.TSK-38").exists, "the others stay")
    }

    func testAuditLogTableAndFilters() {
        let app = launch(["--workspace-page", "audit"])
        let table = app.outlines.matching(identifier: "audit.table").firstMatch
        XCTAssertTrue(table.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertGreaterThan(table.outlineRows.count, 5)
        XCTAssertTrue(element(app, "audit.export").isEnabled)
        let area = element(app, "audit.area")
        area.click()
        app.menuItems["Plan"].click()
        let one = NSPredicate { _, _ in table.outlineRows.count == 1 }
        wait(for: [XCTNSPredicateExpectation(predicate: one, object: nil)], timeout: 5)
    }

    func testCSVImportSheetPicksABoard() {
        let app = launch(["--workspace-page", "data"])
        let button = element(app, "workspace.data.importCSV")
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.click()
        XCTAssertTrue(element(app, "workspace.csv.board").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "workspace.csv.choose").exists)
        XCTAssertFalse(element(app, "workspace.sheet.confirm").isEnabled, "no file chosen yet")
        app.typeKey(.escape, modifierFlags: [])
    }

    func testKeniPageAndRestoreSheet() {
        var app = launch(["--workspace-page", "keni"])
        XCTAssertTrue(element(app, "workspace.keni.toggle").waitForExistence(timeout: 10), app.debugDescription)
        app.terminate()
        app = launch(["--workspace-page", "data"])
        let restore = element(app, "workspace.backup.restore.bk0")
        XCTAssertTrue(restore.waitForExistence(timeout: 10), app.debugDescription)
        restore.click()
        XCTAssertTrue(element(app, "workspace.restore.board").waitForExistence(timeout: 5))
        element(app, "workspace.sheet.confirm").click()
        XCTAssertTrue(text(app, "(restored)").waitForExistence(timeout: 5), "the board comes back under a new name")
        app.typeKey(.escape, modifierFlags: [])
    }
}
