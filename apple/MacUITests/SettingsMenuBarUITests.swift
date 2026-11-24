import XCTest

/// The menu bar panel and the floating quick-add bar on sample data.
@MainActor
final class SettingsMenuBarUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES"] + extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func testPanelShowsTodayThenSwitchesTabsFromTheKeyboard() {
        let app = launch(["--menubar-panel", "--menubar-tab", "today"])
        XCTAssertTrue(element(app, "menubar.tabs").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(element(app, "menubar.task.TSK-12").waitForExistence(timeout: 5), "Today lists TSK-12")

        app.typeKey("3", modifierFlags: [.command, .control])
        XCTAssertTrue(element(app, "menubar.showAllInbox").waitForExistence(timeout: 5), "⌃⌘3 shows the Inbox")
        XCTAssertFalse(element(app, "menubar.task.TSK-12").exists)

        app.typeKey("1", modifierFlags: [.command, .control])
        XCTAssertTrue(element(app, "menubar.task.TSK-12").waitForExistence(timeout: 5), "⌃⌘1 goes back to Today")
    }

    func testQuickAddInThePanel() {
        let app = launch(["--menubar-panel", "--menubar-tab", "today"])
        let field = element(app, "menubar.quickadd")
        XCTAssertTrue(field.waitForExistence(timeout: 15), app.debugDescription)
        field.click()
        field.typeText("Call Sam tomorrow !high\r")
        XCTAssertTrue(element(app, "quickadd.added").waitForExistence(timeout: 5), "Added TSK-… after Return")
    }

    /// A click on the status item opens the panel without bringing the main window forward, and
    /// another click closes it.
    func testStatusItemClickTogglesThePanel() throws {
        let app = launch([])
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15), app.debugDescription)
        // The item lives in the menu bar's own process on macOS 26 and later.
        let hosts = [app, XCUIApplication(bundleIdentifier: "com.apple.controlcenter"), XCUIApplication(bundleIdentifier: "com.apple.systemuiserver")]
        let candidates = hosts.map { $0.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'menubar.item' OR label BEGINSWITH 'Taskeni'")).matching(NSPredicate(format: "elementType == %d OR elementType == %d", XCUIElement.ElementType.statusItem.rawValue, XCUIElement.ElementType.menuBarItem.rawValue)).firstMatch }
        guard let item = candidates.first(where: { $0.waitForExistence(timeout: 3) }) else {
            throw XCTSkip("The status item isn't reachable from XCUITest here")
        }
        item.click()
        XCTAssertTrue(element(app, "menubar.panel").waitForExistence(timeout: 5), app.debugDescription)
        item.click()
        XCTAssertTrue(element(app, "menubar.panel").waitForNonExistence(timeout: 5), "a second click closes the panel")
    }

    func testMoreMenuOpensSettings() {
        let app = launch(["--menubar-panel"])
        let more = element(app, "menubar.more")
        XCTAssertTrue(more.waitForExistence(timeout: 15), app.debugDescription)
        more.click()
        app.menuItems["Settings…"].firstMatch.click()
        let settings = app.windows.matching(NSPredicate(format: "identifier CONTAINS[c] 'settings'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5), app.debugDescription)
    }

    func testTimerCardStops() {
        let app = launch(["--menubar-panel", "--menubar-timer"])
        let stop = element(app, "menubar.stopTimer")
        XCTAssertTrue(stop.waitForExistence(timeout: 15), app.debugDescription)
        stop.click()
        XCTAssertTrue(element(app, "menubar.timer").waitForNonExistence(timeout: 5), "Stop removes the timer card")
    }

    func testSignedOutPanelOffersSignIn() {
        let app = launch(["--menubar-panel", "--menubar-signed-out"])
        XCTAssertTrue(element(app, "menubar.signIn").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertFalse(element(app, "menubar.tabs").exists)
    }

    func testFloatingBarParsesAddsAndCloses() {
        let app = launch(["--quickadd-bar"])
        let field = element(app, "quickaddbar.field")
        XCTAssertTrue(field.waitForExistence(timeout: 15), app.debugDescription)
        let chip = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Due Tomorrow")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "the date shows as a chip")
        XCTAssertTrue(element(app, "quickadd.board").exists, "the board pill")

        // ⌘Return adds and keeps the bar open for another.
        field.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(element(app, "quickadd.added").waitForExistence(timeout: 5), "Added TSK-…")
        XCTAssertTrue(field.exists)

        // Esc closes it.
        field.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "Esc closes the bar")
    }
}
