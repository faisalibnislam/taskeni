import AppKit
import XCTest

/// The Boards page and a board in its five views, on the sample data.
@MainActor
final class BoardUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES"] + extra
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    // MARK: Boards page

    func testBoardsPageShowsTilesAndArchived() {
        let app = launch(["--section", "boards"])
        XCTAssertTrue(element(app, "board.card.b_marketing").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "boards.filter").exists)
        let scope = element(app, "boards.scope")
        XCTAssertTrue(scope.exists)
        scope.radioButtons["Archived"].click()
        XCTAssertTrue(app.staticTexts["Q3 Retrospective"].waitForExistence(timeout: 5))
        scope.radioButtons["Active"].click()
        XCTAssertTrue(element(app, "board.card.b_marketing").waitForExistence(timeout: 5))
    }

    func testFilteringBoards() {
        let app = launch(["--section", "boards"])
        let field = element(app, "boards.filter")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.click()
        field.typeText("web")
        XCTAssertTrue(element(app, "board.card.b_website").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "board.card.b_marketing").exists)
    }

    func testNewBoardSheet() {
        let app = launch(["--section", "boards"])
        let new = element(app, "boards.new")
        XCTAssertTrue(new.waitForExistence(timeout: 10))
        new.click()
        let name = element(app, "boards.new.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "boards.new.create").isEnabled, "nothing to create without a name")
        name.typeText("Launch plan")
        element(app, "boards.new.template.sprint").click()
        XCTAssertTrue(element(app, "boards.new.create").isEnabled)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
    }

    // MARK: a board

    func testBoardViewsSwitchWithCommandNumbers() {
        let app = launch(["--section", "board-board", "--no-guide"])
        XCTAssertTrue(element(app, "board.card.TSK-12").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(element(app, "board.view").exists)
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(element(app, "board.listView").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "board.row.TSK-12").exists)
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(element(app, "board.tableView").waitForExistence(timeout: 5))
        app.typeKey("4", modifierFlags: .command)
        XCTAssertTrue(element(app, "board.calendar.mode").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(element(app, "board.event.TSK-12").exists)
        app.typeKey("5", modifierFlags: .command)
        XCTAssertTrue(element(app, "board.bar.TSK-12").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "board.bar.TSK-12").exists)
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(element(app, "board.card.TSK-12").waitForExistence(timeout: 5))
    }

    func testCommandClickSelectsSeveralAndShowsTheBulkBar() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let first = element(app, "board.card.TSK-12")
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.click()
        XCUIElement.perform(withKeyModifiers: .command) { element(app, "board.card.TSK-20").click() }
        XCTAssertTrue(element(app, "board.bulkBar").waitForExistence(timeout: 5), app.debugDescription)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(element(app, "board.bulkBar").waitForNonExistence(timeout: 5))
    }

    func testFilterPopoverAndQuickFilters() {
        let app = launch(["--section", "board-board", "--no-guide"])
        XCTAssertTrue(element(app, "board.card.TSK-30").waitForExistence(timeout: 10))
        element(app, "board.filter").click()
        XCTAssertTrue(element(app, "board.filterPopover").waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        // Hide Done takes the done card away; Clear All brings it back.
        XCTAssertTrue(element(app, "board.card.TSK-8").exists)
        element(app, "board.quick.hideDone").click()
        XCTAssertTrue(element(app, "board.card.TSK-8").waitForNonExistence(timeout: 5))
        app.buttons["Clear All"].firstMatch.click()
        XCTAssertTrue(element(app, "board.card.TSK-8").waitForExistence(timeout: 5))
    }

    func testBoardSearch() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let search = element(app, "board.search")
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.click()
        search.typeText("tour")
        XCTAssertTrue(element(app, "board.card.TSK-12").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(app, "board.card.TSK-20").exists)
    }

    func testGuideOpensForAnUnseenVersion() {
        let app = launch(["--section", "board-board", "-guideSeen.b_marketing", "old"])
        XCTAssertTrue(element(app, "board.guide").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts["How Marketing Works"].exists)
        app.buttons["Done"].firstMatch.click()
        XCTAssertTrue(element(app, "board.guide").waitForNonExistence(timeout: 5))
    }

    // MARK: best-native pass: clicks, undo, keyboard, clipboard, drag and drop

    private func waitFor(_ element: XCUIElement, _ format: String, timeout: TimeInterval = 5) -> Bool {
        let e = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: element)
        return XCTWaiter().wait(for: [e], timeout: timeout) == .completed
    }

    func testClickSelectsAtOnce() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let card = element(app, "board.card.TSK-20")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.click()
        // Read once, straight after the click: it no longer waits for the double-click interval.
        XCTAssertTrue(card.isSelected, "a single click selects without waiting for a second click")
        // A double-click still opens the task's page.
        card.doubleClick()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "double-click opens the page")
    }

    func testMarkDoneAndUndoWithCommandZ() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let card = element(app, "board.card.TSK-12")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.click()
        app.menuBars.menuBarItems["Board"].click()
        app.menuBars.menuBarItems["Board"].menus.menuItems["Mark as Done"].click()
        XCTAssertTrue(waitFor(card, "label CONTAINS ', done'"), card.label)
        sleep(1) // the demo server's answer
        // Edit › Undo is named for the edit, as in Mail and Finder.
        let edit = app.menuBars.menuBarItems["Edit"]
        edit.click()
        XCTAssertTrue(edit.menus.menuItems["Undo Mark as Done"].waitForExistence(timeout: 3),
                      edit.menus.firstMatch.debugDescription)
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor(card, "NOT (label CONTAINS ', done')"), card.label)
        // …and Redo after it.
        edit.click()
        XCTAssertTrue(edit.menus.menuItems["Redo Mark as Done"].waitForExistence(timeout: 3),
                      edit.menus.firstMatch.debugDescription)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testDeleteAsksNothingAndUndoPutsTheTaskBack() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let card = element(app, "board.card.TSK-20")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.click()
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "one task goes to Trash at once")
        XCTAssertFalse(app.sheets.firstMatch.exists, "no confirmation for one task")
        XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForExistence(timeout: 5), "the toast offers Undo")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "⌘Z takes it out of Trash")
    }

    func testShiftArrowExtendsTheSelectionAndDeselectAll() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let card = element(app, "board.card.TSK-12")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.click()
        app.typeKey(.downArrow, modifierFlags: .shift)
        XCTAssertTrue(element(app, "board.bulkBar").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(element(app, "board.card.TSK-20").isSelected)
        app.typeKey("a", modifierFlags: [.command, .shift])
        XCTAssertTrue(element(app, "board.bulkBar").waitForNonExistence(timeout: 5))
    }

    func testCopyAndPaste() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let card = element(app, "board.card.TSK-12")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.click()
        let board = NSPasteboard.general
        board.clearContents()
        app.typeKey("c", modifierFlags: .command)
        let deadline = Date().addingTimeInterval(5)
        while board.string(forType: .string) == nil, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        let text = board.string(forType: .string) ?? ""
        XCTAssertTrue(text.hasPrefix("TSK-12 Write the launch brief — "), "other apps get KEY Title — link, got \(text)")

        board.clearContents()
        board.setString("Pasted from the test", forType: .string)
        card.click()
        app.typeKey("v", modifierFlags: .command)
        let pasted = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Pasted from the test'")).firstMatch
        XCTAssertTrue(pasted.waitForExistence(timeout: 5), "a pasted line becomes a task in the focused list")
    }

    func testACardLetGoOutsideATargetDoesntOpenQuickAdd() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let card = element(app, "board.card.TSK-30")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let home = app.outlines.firstMatch.staticTexts["Home"].firstMatch
        XCTAssertTrue(home.exists, app.debugDescription)
        card.click(forDuration: 0.6, thenDragTo: home)
        XCTAssertFalse(element(app, "quickAdd.field").waitForExistence(timeout: 2), "a card is never Quick Add text")
        XCTAssertTrue(card.exists)
    }

    func testACardDroppedOnASidebarBoardMovesThere() {
        let app = launch(["--section", "board-board", "--no-guide"])
        let card = element(app, "board.card.TSK-30")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let website = element(app, "sidebar.board.b_website")
        XCTAssertTrue(website.waitForExistence(timeout: 5), app.debugDescription)
        card.click(forDuration: 0.6, thenDragTo: website)
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "the card leaves its column")
        XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForExistence(timeout: 5))
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "⌘Z brings it back")
    }

    func testSwimlanesByPriority() {
        let app = launch(["--section", "board-board", "--no-guide", "-boardLanes.b_marketing", "priority"])
        XCTAssertTrue(element(app, "board.card.TSK-12").waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'No Priority'")).firstMatch.exists, app.debugDescription)
    }
}
