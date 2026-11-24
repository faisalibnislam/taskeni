import XCTest

/// The Inbox on the sample data: tabs, card actions, Undo, filters and Mark All Read.
@MainActor
final class InboxUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private func cards(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "inbox.card")
    }

    /// Launches the Inbox on the All tab (the tab is remembered between launches).
    private func launch() -> XCUIApplication {
        let app = UITest.launch("inbox", landscape: UITest.isPad)
        let all = app.descendants(matching: .any).matching(identifier: "inbox.tab.activity").firstMatch
        UITest.wait(all).tap()
        return app
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// A card action in the first card's More menu (Bookmark, Remind Me, Read, Archive).
    private func moreAction(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        UITest.wait(any(app, "inbox.action.more")).tap()
        return UITest.wait(any(app, id))
    }

    func testCardsAndTabs() {
        let app = launch()
        UITest.wait(cards(app).firstMatch)
        XCTAssertEqual(cards(app).count, 3)
        UITest.snap("inbox", in: self)
        any(app, "inbox.tab.bookmarks").tap()
        XCTAssertTrue(app.staticTexts["Approve homepage hero, round two"].waitForExistence(timeout: 3))
        XCTAssertEqual(cards(app).count, 1)
        let archive = any(app, "inbox.tab.archive")
        app.scrollViews.containing(.button, identifier: "inbox.tab.activity").firstMatch.swipeLeft()
        archive.tap()
        XCTAssertTrue(app.staticTexts["Book venue for team offsite"].waitForExistence(timeout: 3))
        app.scrollViews.containing(.button, identifier: "inbox.tab.activity").firstMatch.swipeRight()
        any(app, "inbox.tab.activity").tap()
        XCTAssertTrue(cards(app).firstMatch.waitForExistence(timeout: 3))
    }

    func testArchiveWithUndo() {
        let app = launch()
        UITest.wait(cards(app).firstMatch)
        moreAction(app, "inbox.action.archive").tap()
        UITest.wait(app.buttons["Undo"])
        XCTAssertEqual(cards(app).count, 2)
        // One toast, under the navigation bar rather than over its buttons.
        XCTAssertEqual(app.buttons.matching(identifier: "Undo").count, 1)
        let bar = app.navigationBars["Inbox"].frame
        XCTAssertGreaterThanOrEqual(app.buttons["Undo"].frame.minY, bar.maxY - 1, "The toast sits below the bar")
        UITest.snap("inbox archive toast", in: self)
        app.buttons["Undo"].tap()
        let back = NSPredicate(format: "count == 3")
        expectation(for: back, evaluatedWith: cards(app))
        waitForExpectations(timeout: 4)
    }

    func testMarkReadAndUnread() {
        let app = launch()
        UITest.wait(cards(app).firstMatch)
        let read = moreAction(app, "inbox.action.read")
        XCTAssertEqual(read.label, "Mark as Read")
        read.tap()
        XCTAssertEqual(moreAction(app, "inbox.action.read").label, "Mark as Unread")
    }

    func testFiltersUnreadOnly() {
        let app = launch()
        UITest.wait(cards(app).firstMatch)
        any(app, "inbox.filter").tap()
        let toggle = UITest.wait(app.switches["inbox.filters.unread"].firstMatch)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
        any(app, "inbox.filters.done").tap()
        XCTAssertTrue(app.navigationBars["Filters"].waitForNonExistence(timeout: 4))
        XCTAssertTrue(cards(app).firstMatch.waitForExistence(timeout: 3))
        XCTAssertEqual(cards(app).count, 3)
    }

    func testMarkAllReadWithUndo() {
        let app = launch()
        UITest.wait(cards(app).firstMatch)
        any(app, "inbox.more").tap()
        UITest.wait(app.buttons["Mark All Read"].firstMatch).tap()
        UITest.wait(app.staticTexts["3 marked read"])
        XCTAssertTrue(app.buttons["Undo"].exists)
    }

    func testReplyBoxOpens() {
        let app = launch()
        UITest.wait(cards(app).firstMatch)
        any(app, "inbox.action.reply").tap()
        UITest.wait(any(app, "inbox.reply.field"))
        XCTAssertFalse(any(app, "inbox.reply.post").isEnabled)
    }
}
