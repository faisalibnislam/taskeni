import AppKit
import XCTest

/// Home, My Tasks, Search, the ⌘K palette and Quick add on sample data.
final class HomeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES"] + extra
        app.launch()
        app.activate()
        // Now and then a relaunch right after the last test comes up with no window: ask for one
        // (New Window opens with the same launch section).
        if !app.windows.firstMatch.waitForExistence(timeout: 12) {
            app.typeKey("n", modifierFlags: [.command, .shift])
        }
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func testHomeShowsItsCards() {
        let app = launch(["--section", "home"])
        for id in ["home.glance", "home.tasks", "home.inbox"] {
            XCTAssertTrue(element(app, id).waitForExistence(timeout: 10), "\(id) on Home")
        }
        XCTAssertTrue(element(app, "home.gauge").exists)
        XCTAssertTrue(element(app, "home.catchUp").exists)
    }

    func testHomeTaskOpensInThePanel() {
        let app = launch(["--section", "home"])
        // Wait for the cards below to load, so the row doesn't move under the click.
        XCTAssertTrue(element(app, "home.week").waitForExistence(timeout: 10), app.debugDescription)
        let row = element(app, "task.row.TSK-12")
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).click()
        let panel = app.buttons["toolbar.inspector"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        XCTAssertTrue(NSPredicate(format: "label == 'Hide Task Panel'").evaluate(with: panel) || panel.label.contains("Hide"),
                      "The panel shows after selecting a task: \(panel.label)")
    }

    func testHomeOverdueWellListsTasks() {
        let app = launch(["--section", "home"])
        let well = element(app, "home.glance.overdue")
        XCTAssertTrue(well.waitForExistence(timeout: 10))
        well.click()
        XCTAssertTrue(element(app, "home.taskSet").waitForExistence(timeout: 5), app.debugDescription)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(element(app, "home.taskSet").waitForNonExistence(timeout: 5))
    }

    func testMyTasksGroupsAndSelection() {
        let app = launch(["--section", "mytasks"])
        XCTAssertTrue(element(app, "myTasks.group.overdue").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "myTasks.group.today").exists)
        XCTAssertTrue(element(app, "myTasks.board").exists)
        XCTAssertTrue(element(app, "myTasks.priority").exists)
        XCTAssertTrue(element(app, "myTasks.sort").exists)
        let row = element(app, "task.row.TSK-12")
        XCTAssertTrue(row.exists)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).click()
        XCTAssertTrue(app.buttons["toolbar.inspector"].label.contains("Hide"), app.buttons["toolbar.inspector"].label)
    }

    func testSearchFindsTasksAndComments() {
        let app = launch(["--section", "search", "--search-query", "launch"])
        XCTAssertTrue(element(app, "task.row.TSK-12").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "search.hit.TSK-9").waitForExistence(timeout: 5), "a comment match with its snippet")
    }

    func testPaletteRunsTheHighlightedRow() {
        let app = launch(["--section", "palette"])
        let field = element(app, "palette.field")
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "palette.item.a:new").exists, "actions before typing")
        // The field has focus when the palette opens.
        app.typeText("open inbox")
        XCTAssertTrue(element(app, "palette.item.a:inbox").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "palette.item.ask").exists, "Ask Keni AI is last")
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    func testPaletteEscapeCloses() {
        let app = launch(["--section", "palette"])
        let field = element(app, "palette.field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    func testQuickAddChipKeepsWordsAsText() {
        let app = launch(["--section", "quickadd"])
        let chip = element(app, "quickAdd.chip.date")
        XCTAssertTrue(chip.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "quickAdd.chip.priority").exists)
        XCTAssertTrue(element(app, "quickAdd.board").exists)
        chip.click()
        let title = element(app, "quickAdd.title")
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertTrue(title.label.contains("tomorrow"), "the date's words stay in the title: \(title.label)")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(element(app, "quickAdd.field").waitForNonExistence(timeout: 5))
    }

    func testQuickAddPastedLinesReview() {
        let app = launch(["--section", "quickadd"])
        let field = element(app, "quickAdd.field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.click()
        field.typeKey("a", modifierFlags: .command)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("- Book the venue\n- Draft the invite\n- Order snacks", forType: .string)
        field.typeKey("v", modifierFlags: .command)
        let split = element(app, "quickAdd.split")
        XCTAssertTrue(split.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(element(app, "quickAdd.findItems").exists, "Keni AI finds action items")
        split.click()
        XCTAssertTrue(element(app, "quickAdd.review").waitForExistence(timeout: 5))
        let create = element(app, "quickAdd.createDrafts")
        XCTAssertTrue(create.exists)
        XCTAssertTrue(create.label.contains("3"), create.label)
    }
}
