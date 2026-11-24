import XCTest

/// The Mail-style Inbox and Keni AI's panel on sample data (`--demo-data`).
@MainActor
final class InboxUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--inbox-tab", "activity"] + extra
        app.launch()
        return app
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Text on screen: a static text's value (Mac) or an element's label (rows, buttons).
    private func shows(_ app: XCUIApplication, _ s: String, timeout: TimeInterval = 5) -> Bool {
        let value = app.staticTexts.matching(NSPredicate(format: "value CONTAINS %@", s)).firstMatch
        let label = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
        let end = Date().addingTimeInterval(timeout)
        repeat {
            if value.exists || label.exists { return true }
            usleep(250_000)
        } while Date() < end
        return false
    }

    func testSelectingACardShowsItsThreadAndReply() {
        let app = launch(["--section", "inbox"])
        let row = any(app, "inbox.row")
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(any(app, "inbox.tab.activity").exists)
        XCTAssertTrue(shows(app, "No Card Selected", timeout: 0))
        row.click()
        XCTAssertTrue(any(app, "inbox.thread").waitForExistence(timeout: 5))
        XCTAssertTrue(any(app, "inbox.reply.field").exists)
        XCTAssertTrue(any(app, "inbox.thread.open").exists)
        XCTAssertTrue(any(app, "inbox.like").exists)
    }

    func testReplyPostsWithCommandReturnAndCompletesMentions() {
        let app = launch(["--section", "inbox", "--inbox-select"])
        let field = any(app, "inbox.reply.field")
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        field.click()
        field.typeText("Thanks @Mar")
        XCTAssertTrue(any(app, "inbox.reply.mentions").waitForExistence(timeout: 3), "mention suggestions")
        field.typeKey(.tab, modifierFlags: [])
        XCTAssertEqual(field.value as? String, "Thanks @Marco ")
        field.typeText("on it")
        field.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(shows(app, "Reply posted", timeout: 5))
        XCTAssertTrue(shows(app, "Thanks @Marco on it", timeout: 5))
    }

    func testKeysArchiveAndBookmarkWithUndo() {
        let app = launch(["--section", "inbox"])
        let row = any(app, "inbox.row")
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.click()
        app.typeKey("b", modifierFlags: [])
        app.typeKey("e", modifierFlags: [])
        XCTAssertTrue(shows(app, "Archived", timeout: 5))
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.click()
        any(app, "inbox.tab.bookmarks").click()
        XCTAssertTrue(shows(app, "Write the launch brief", timeout: 5), "bookmarked with B")
    }

    /// Delete archives the selected card like Mail, the next card is selected, and ⌘Z brings the
    /// card back.
    func testDeleteArchivesAndSelectsTheNextCard() {
        let app = launch(["--section", "inbox"])
        let row = any(app, "inbox.row")
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        let before = app.descendants(matching: .any).matching(identifier: "inbox.row").count
        row.click()
        XCTAssertTrue(any(app, "inbox.thread").waitForExistence(timeout: 5))
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(shows(app, "Archived", timeout: 5))
        XCTAssertTrue(any(app, "inbox.thread").waitForExistence(timeout: 3), "the next card is selected and shown")
        XCTAssertFalse(shows(app, "No Card Selected", timeout: 0))
        let fewer = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before - 1),
                                              object: app.descendants(matching: .any).matching(identifier: "inbox.row"))
        XCTAssertEqual(XCTWaiter().wait(for: [fewer], timeout: 5), .completed)
        app.typeKey("z", modifierFlags: .command)
        let back = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before),
                                             object: app.descendants(matching: .any).matching(identifier: "inbox.row"))
        XCTAssertEqual(XCTWaiter().wait(for: [back], timeout: 5), .completed, "⌘Z brings the card back")
    }

    func testTabsChipsAndFilters() {
        let app = launch(["--section", "inbox"])
        let row = any(app, "inbox.row")
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.click() // makes the window key: plain buttons don't take the click that activates a window
        any(app, "inbox.tab.archive").click()
        XCTAssertTrue(shows(app, "Book venue for team offsite", timeout: 5))
        any(app, "inbox.tab.activity").click()
        any(app, "inbox.chip.nudge").click()
        XCTAssertTrue(shows(app, "Nothing Matches", timeout: 5))
        // The empty list's Clear Filters, mid-window: the header's Clear sits at the window's right
        // edge, where other apps' alerts (crash reports) can cover it on a shared test Mac.
        app.windows.firstMatch.buttons["Clear Filters"].click()
        XCTAssertTrue(any(app, "inbox.row").waitForExistence(timeout: 5))
        any(app, "inbox.filter").click()
        let unread = any(app, "inbox.filters.unread")
        XCTAssertTrue(unread.waitForExistence(timeout: 3))
        unread.click()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertFalse(shows(app, "Amara Cole joined the workspace", timeout: 0), "read cards hidden with Unread Only")
    }

    func testOpenTaskFromACard() {
        let app = launch(["--section", "inbox", "--inbox-select"])
        let open = any(app, "inbox.thread.panel")
        XCTAssertTrue(open.waitForExistence(timeout: 10), app.debugDescription)
        open.click()
        // The task panel opens beside the Inbox.
        XCTAssertTrue(app.buttons["toolbar.inspector"].waitForExistence(timeout: 3))
        XCTAssertFalse(any(app, "keni.panel").exists)
    }

    // MARK: Keni AI

    func testKeniProposedChangesApplyAndUndo() {
        let app = launch(["--section", "panel-keni"])
        let apply = any(app, "keni.apply")
        XCTAssertTrue(apply.waitForExistence(timeout: 10), app.debugDescription)
        any(app, "keni.change.0").click()
        // Unticking a change also unticks the comment that needs it.
        XCTAssertTrue(shows(app, "Apply 2 Changes", timeout: 3))
        apply.click()
        XCTAssertTrue(any(app, "keni.undo").waitForExistence(timeout: 5))
        any(app, "keni.undo").click()
        XCTAssertTrue(shows(app, "Undone", timeout: 5))
    }

    func testKeniComposerReturnSendsShiftReturnBreaksLine() {
        let app = launch(["--section", "panel-keni"])
        let composer = any(app, "keni.composer")
        XCTAssertTrue(composer.waitForExistence(timeout: 10), app.debugDescription)
        composer.click()
        composer.typeText("Who has the")
        composer.typeKey(.return, modifierFlags: .shift)
        composer.typeText("most work")
        XCTAssertEqual(composer.value as? String, "Who has the\nmost work")
        composer.typeKey(.return, modifierFlags: [])
        // Sent: the composer empties. (No whole-tree text search after an answer arrives: that
        // snapshot crashes SwiftUI's macOS accessibility, see the report.)
        let emptied = NSPredicate(format: "value == ''")
        expectation(for: emptied, evaluatedWith: composer)
        waitForExpectations(timeout: 5)
    }

    func testKeniNewChatShowsWelcome() {
        let app = launch(["--section", "panel-keni"])
        let new = any(app, "keni.newChat")
        XCTAssertTrue(new.waitForExistence(timeout: 10), app.debugDescription)
        new.click()
        XCTAssertTrue(any(app, "keni.prompts").waitForExistence(timeout: 5))
        any(app, "keni.close").click()
        XCTAssertFalse(any(app, "keni.panel").waitForExistence(timeout: 2))
    }
}
