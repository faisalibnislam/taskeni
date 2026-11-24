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

    /// The toolbar's panel button reads "Hide Task Panel" once a task shows beside the list.
    private func panelShows(_ app: XCUIApplication) -> Bool {
        let button = app.buttons["toolbar.inspector"]
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Hide'"), object: button)
        return XCTWaiter().wait(for: [shown], timeout: 5) == .completed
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
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3)).click()
        XCTAssertTrue(panelShows(app), "The panel shows after selecting a task")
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
        // Other apps' windows on the shared test screen can come forward meanwhile.
        app.activate()
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3)).click()
        // The row is selected (the toolbar's panel button can sit in the overflow menu while the
        // page's filters fill the toolbar, so the selection is the signal here).
        let cell = app.cells.containing(.any, identifier: "task.row.TSK-12").firstMatch
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: cell)
        XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 5), .completed, app.debugDescription)
    }

    /// ⌘-click selects a second task; the context menu then acts on both, and ⌘Z undoes it.
    func testMyTasksMultipleSelectionMarksBothDoneWithUndo() {
        let app = launch(["--section", "mytasks"])
        XCTAssertTrue(element(app, "myTasks.group.today").waitForExistence(timeout: 10), app.debugDescription)
        // Two different rows (an id can match both a cell and the row inside it).
        let ids = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'task.row.'"))
            .allElementsBoundByIndex.map { $0.identifier }
        let keys = ids.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        XCTAssertGreaterThanOrEqual(keys.count, 2, app.debugDescription)
        let first = element(app, keys[0]), second = element(app, keys[1])
        app.activate()
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3)).click()
        XCUIElement.perform(withKeyModifiers: .command) {
            second.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3)).click()
        }
        for key in keys.prefix(2) {
            let cell = app.cells.containing(.any, identifier: key).firstMatch
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: cell)
            XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 5), .completed, "\(key) selected\n\(app.debugDescription)")
        }

        second.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3)).rightClick()
        // The Task menu in the menu bar carries the same item, so take the one in the open
        // context menu (the only one on screen).
        let named = app.menuItems.matching(NSPredicate(format: "title == %@", "Mark 2 Tasks as Done"))
        XCTAssertTrue(named.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        let markDone = named.allElementsBoundByIndex.first(where: { $0.isHittable }) ?? named.firstMatch
        markDone.click()
        // Sample data has no server, so Home rolls the edit back at once; what's checked here is
        // the one toast for both tasks and the single step on Edit › Undo.
        let toast = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Completed 2 tasks' OR value CONTAINS 'Completed 2 tasks'")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 5), app.debugDescription)
        // ⌘Z reaches the edit (one step for both): undoing it also takes its toast away.
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(toast.waitForNonExistence(timeout: 3), "⌘Z undid the batch")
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
