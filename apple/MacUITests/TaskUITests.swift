import XCTest

/// The task panel and page on sample data ("Write the launch brief", TSK-12).
final class TaskUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ section: String = "panel-task") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--section", section]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        // The panel opened at launch may need the toolbar's panel button (the task stays selected).
        if section == "panel-task", !element(app, "task.title").waitForExistence(timeout: 4) {
            app.buttons["toolbar.inspector"].click()
        }
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func testPanelShowsTheTask() {
        let app = launch()
        let title = element(app, "task.title")
        XCTAssertTrue(title.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(title.value as? String, "Write the launch brief")
        for id in ["property.due", "property.assignees", "property.labels", "property.repeats", "task.comments", "task.time", "task.composer"] {
            XCTAssertTrue(element(app, id).exists, "\(id) in the panel")
        }
        XCTAssertTrue(app.staticTexts["Pull Requests"].exists || app.staticTexts["Launch page: hero and pricing copy"].exists)
    }

    func testPageShowsTheTask() {
        let app = launch("task-page")
        XCTAssertTrue(element(app, "task.page").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "task.title").exists)
        XCTAssertTrue(element(app, "task.toolbar.done").exists)
    }

    func testAddChecklistItem() {
        let app = launch()
        let field = element(app, "task.checklist.add")
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        field.click()
        field.typeText("Proofread the brief\n")
        XCTAssertTrue(app.staticTexts["Proofread the brief"].waitForExistence(timeout: 5))
    }

    func testAddSubtask() {
        let app = launch()
        let field = element(app, "task.subtask.add")
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        field.click()
        field.typeText("Book the photographer\n")
        XCTAssertTrue(app.staticTexts["Book the photographer"].waitForExistence(timeout: 5))
    }

    func testPostCommentWithCommandReturn() {
        let app = launch()
        let composer = element(app, "task.composer")
        XCTAssertTrue(composer.waitForExistence(timeout: 10), app.debugDescription)
        composer.click()
        app.typeText("Shipping this today")
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Shipping this today"].waitForExistence(timeout: 5), app.debugDescription)
    }

    func testMentionPicker() {
        let app = launch()
        let composer = element(app, "task.composer")
        XCTAssertTrue(composer.waitForExistence(timeout: 10))
        composer.click()
        app.typeText("Thanks @Ma")
        XCTAssertTrue(element(app, "task.mentions").waitForExistence(timeout: 5), app.debugDescription)
    }

    func testTaskMenuHasTheWebActions() {
        let app = launch()
        let more = element(app, "task.more")
        XCTAssertTrue(more.waitForExistence(timeout: 10), app.debugDescription)
        more.click()
        for item in ["Snooze Until", "Duplicate", "Save as Template", "Copy as Brief", "Copy Key", "Archive", "Delete…", "Move or Copy to Another Board…", "Also Show On…"] {
            XCTAssertTrue(app.menuItems[item].waitForExistence(timeout: 3), "\(item) in the task menu")
        }
        app.menuItems["Move or Copy to Another Board…"].click()
        XCTAssertTrue(element(app, "task.boardPicker").waitForExistence(timeout: 5), app.debugDescription)
    }

    func testCompleteFromTheHeader() {
        let app = launch()
        let check = element(app, "task.check")
        XCTAssertTrue(check.waitForExistence(timeout: 10))
        check.click()
        XCTAssertTrue(app.staticTexts["Completed and moved to Done"].waitForExistence(timeout: 5), app.debugDescription)
    }

    /// Screenshots of the panel (light, dark, dark at xxxLarge) into /private/tmp/taskeni-shots/task
    /// (and as attachments), since the panel needs the toolbar button after launch.
    func testPanelScreenshots() throws {
        let variants: [(String, [String])] = [("panel-light", ["--appearance", "light"]),
                                              ("panel-dark", ["--appearance", "dark", "-AppleInterfaceStyle", "Dark"]),
                                              ("panel-dark-xxxl", ["--appearance", "dark", "-AppleInterfaceStyle", "Dark", "--type-size", "xxxLarge"])]
        for (name, args) in variants {
            let app = XCUIApplication()
            app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--section", "panel-task"] + args
            app.launch()
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
            if !element(app, "task.title").waitForExistence(timeout: 4) { app.buttons["toolbar.inspector"].click() }
            XCTAssertTrue(element(app, "task.title").waitForExistence(timeout: 10))
            sleep(2)
            let shot = app.windows.firstMatch.screenshot()
            let a = XCTAttachment(screenshot: shot)
            a.name = name
            a.lifetime = .keepAlways
            add(a)
            let dir = URL(fileURLWithPath: "/private/tmp/taskeni-shots/task")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
            app.terminate()
        }
    }

    func testRepeatsEditorOpens() {
        let app = launch()
        let repeats = element(app, "property.repeats")
        XCTAssertTrue(repeats.waitForExistence(timeout: 10))
        repeats.buttons.firstMatch.click()
        XCTAssertTrue(element(app, "task.seriesEditor").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Skip Next"].exists)
    }
}
