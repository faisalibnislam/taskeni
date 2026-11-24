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

    /// A window screenshot as a kept attachment (UI tests can't write outside their sandbox).
    private func capture(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Scrolls the page's main column until the element can be clicked.
    private func reveal(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let page = element(app, "task.page")
        for _ in 0..<30 {
            let e = element(app, id)
            if e.exists, e.isHittable { return e }
            page.scroll(byDeltaX: 0, deltaY: -120)
        }
        return element(app, id)
    }

    func testAddChecklistItem() {
        let app = launch("task-page")
        XCTAssertTrue(element(app, "task.page").waitForExistence(timeout: 15), app.debugDescription)
        let field = reveal(app, "task.checklist.add")
        XCTAssertTrue(field.isHittable, app.debugDescription)
        field.click()
        field.typeText("Proofread the brief\n")
        XCTAssertTrue(app.checkBoxes["Proofread the brief"].waitForExistence(timeout: 5), app.debugDescription)
    }

    func testAddSubtask() {
        let app = launch("task-page")
        XCTAssertTrue(element(app, "task.page").waitForExistence(timeout: 15), app.debugDescription)
        let field = reveal(app, "task.subtask.add")
        XCTAssertTrue(field.isHittable, app.debugDescription)
        field.click()
        field.typeText("Book the photographer\n")
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Book the photographer")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
    }

    func testPostCommentWithCommandReturn() {
        let app = launch()
        let composer = element(app, "task.composer")
        XCTAssertTrue(composer.waitForExistence(timeout: 10), app.debugDescription)
        composer.click()
        app.typeText("Shipping this today")
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Comment posted"].waitForExistence(timeout: 5), app.debugDescription)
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
        for item in ["Snooze Until", "Duplicate", "Save as Template", "Copy as Brief", "Copy Key", "Archive", "Move to Trash", "Move or Copy to Another Board…", "Also Show On…"] {
            XCTAssertTrue(more.menuItems[item].waitForExistence(timeout: 3), "\(item) in the task menu")
        }
        more.menuItems["Move or Copy to Another Board…"].click()
        XCTAssertTrue(element(app, "task.boardPicker").waitForExistence(timeout: 5), app.debugDescription)
    }

    /// The menu bar's Task menu acts on the task in the panel: Mark as Done (⌘↩) is enabled, and the
    /// other task actions are listed.
    func testTaskMenuInTheMenuBar() {
        let app = launch()
        XCTAssertTrue(element(app, "task.title").waitForExistence(timeout: 10), app.debugDescription)
        app.activate()
        let menu = app.menuBars.menuBarItems["Task"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "a Task menu in the menu bar")
        menu.click()
        let done = menu.menuItems["Mark as Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Mark as Done in the Task menu")
        XCTAssertTrue(done.isEnabled, "Mark as Done is enabled for the panel's task")
        for item in ["Snooze", "Duplicate", "Save as Template", "Copy Link", "Archive", "Move to Trash",
                     "Due Date", "Priority", "Labels", "Move To", "Move or Copy to Another Board…", "Also Show On…",
                     "Start Timer", "Copy Key", "Copy as Brief", "Share", "Open in New Tab"] {
            XCTAssertTrue(menu.menuItems[item].exists, "\(item) in the Task menu")
        }
        XCTAssertTrue(menu.menuItems["Follow"].exists || menu.menuItems["Unfollow"].exists, "Follow in the Task menu")
        XCTAssertTrue(menu.menuItems["Assign to Me"].exists || menu.menuItems["Unassign Me"].exists, "Assign to Me in the Task menu")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// A task page (TSK-12) with its subtask in the panel: ⌘↩ marks the task whose screen has
    /// keyboard focus (the panel's), not the page's, and Edit › Undo names the step.
    func testTaskMenuActsOnTheFocusedTask() {
        let app = launch("task-page")
        XCTAssertTrue(element(app, "task.page").waitForExistence(timeout: 15), app.debugDescription)
        // The subtask's row in the page (scrolled into view); a click opens it in the panel.
        let page = element(app, "task.page")
        // (A related-task row reads as its done button, with the title as its value.)
        let sub = page.buttons.matching(NSPredicate(format: "value BEGINSWITH %@ AND identifier != 'task.check'", "Draft the email")).firstMatch
        XCTAssertTrue(sub.waitForExistence(timeout: 5), app.debugDescription)
        for _ in 0..<30 {
            let top = page.frame.minY + 80, bottom = page.frame.maxY - 120
            if sub.frame.minY < top { page.scroll(byDeltaX: 0, deltaY: 120) } else if sub.frame.maxY > bottom { page.scroll(byDeltaX: 0, deltaY: -120) } else { break }
        }
        // Its title (right of the done circle) opens it in the panel.
        sub.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        let check = { (title: String) in
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'task.check' AND value == %@", title)).firstMatch
        }
        let titleField = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'task.title' AND value == %@", "Draft the email announcement")).firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "the subtask in the panel\n\(app.debugDescription)")
        titleField.click()
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(check("Draft the email announcement").waitForExistence(timeout: 5))
        XCTAssertTrue(poll(5) { check("Draft the email announcement").label == "Mark as Not Done" }, "the panel's task is done")
        XCTAssertEqual(check("Write the launch brief").label, "Mark as Done", "the page's task stays open")
        // Leave the title field (a text field being edited keeps ⌘Z for its own typing).
        app.typeKey(.escape, modifierFlags: [])
        // Edit › Undo (⌘Z) reopens it. (XCUITest reads the item's title as plain "Undo".)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(poll(5) { check("Draft the email announcement").label == "Mark as Done" }, "⌘Z reopened it")
    }

    /// Polls until the condition holds or the time runs out.
    private func poll(_ seconds: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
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
    func testScreenshots() throws {
        let variants: [(String, [String])] = [("panel-light", ["--appearance", "light"]),
                                              ("panel-dark", ["--appearance", "dark", "-AppleInterfaceStyle", "Dark"]),
                                              ("panel-dark-xxxl", ["--appearance", "dark", "-AppleInterfaceStyle", "Dark", "--type-size", "xxxLarge"])]
        let all = variants.map { ($0.0, "panel-task", $0.1) } + variants.map { ($0.0.replacingOccurrences(of: "panel", with: "page"), "task-page", $0.1) }
        for (name, section, args) in all {
            let app = XCUIApplication()
            app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--section", section] + args
            app.launch()
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
            if section == "panel-task", !element(app, "task.title").waitForExistence(timeout: 4) { app.buttons["toolbar.inspector"].click() }
            XCTAssertTrue(element(app, "task.title").waitForExistence(timeout: 10))
            sleep(2)
            capture(app, name)
            // Further down: checklists, subtasks, files, Keni AI and the conversation.
            let column = element(app, section == "panel-task" ? "task.panel" : "task.page")
            for (i, delta) in [-900.0, -900.0].enumerated() {
                column.scroll(byDeltaX: 0, deltaY: delta)
                sleep(1)
                capture(app, "\(name)-\(i + 2)")
            }
            app.terminate()
        }
    }

    func testRepeatsEditorOpens() {
        let app = launch()
        let edit = app.buttons["Edit…"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 10), app.debugDescription)
        edit.click()
        XCTAssertTrue(element(app, "task.seriesEditor").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Skip Next"].exists)
    }
}
