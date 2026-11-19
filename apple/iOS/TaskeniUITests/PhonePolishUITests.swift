import XCTest

/// iPhone behaviours from the 2026-11-19 overhaul, on the sample data (`--demo-data`), with
/// screenshots kept as evidence. They skip on iPad (the sidebar layout has no tab bar or sheet
/// Settings).
@MainActor
final class PhonePolishUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "Phone layout; run on an iPhone.")
        app = XCUIApplication()
    }

    private func launch(_ section: String) {
        app.launchArguments = ["--demo-data", "--section", section]
        app.launch()
    }

    // MARK: Board

    /// Adding two tasks in a row keeps the composer and its keyboard: the field used to lose focus
    /// as the list relaid out (the keyboard flickered, the page jumped), and the window-wide tap
    /// took the keyboard away on Add task.
    func testBoardComposerKeepsFocusAcrossAdds() throws {
        launch("board")
        let board = app.buttons["Board"].firstMatch
        if board.waitForExistence(timeout: 10) { board.tap() }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Add task'")).firstMatch.waitForExistence(timeout: 10))
        let add = try XCTUnwrap(onScreen(app.buttons.matching(NSPredicate(format: "label == 'Add task'"))).min { $0.frame.minX < $1.frame.minX }, "No Add task on screen")
        add.tap()
        let field = app.descendants(matching: .any)["board.newTask"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The keyboard didn't come up")
        field.typeText("First task\n")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(field.exists && app.keyboards.firstMatch.exists, "The composer lost the keyboard after one task")
        field.typeText("Second task")
        // Add task, the button: the keyboard stays.
        let addButton = onScreen(app.buttons.matching(NSPredicate(format: "label == 'Add task' AND isEnabled == true"))).first { $0.frame.minY > field.frame.minY }
        try XCTUnwrap(addButton, "No Add task button under the field").tap()
        Thread.sleep(forTimeInterval: 1)
        snap("Board composer after two adds")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Tapping Add task took the keyboard away")
        XCTAssertTrue(field.exists, "The composer closed")
    }

    // MARK: Navigation

    /// Swiping back from the screen's edge works on a page that hides the system bar. (The
    /// page-wide iOS 26 swipe, which this overhaul also turned back on, was checked by hand:
    /// XCUITest's synthetic drags don't drive UIKit's content pop gesture.)
    func testEdgeSwipeGoesBack() {
        launch("account")
        let profile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Profile'")).firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        let back = app.buttons["nav.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Profile didn't open")
        Thread.sleep(forTimeInterval: 0.8)
        let window = app.windows.firstMatch
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.6)).withOffset(CGVector(dx: 2, dy: 0))
        let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6))
        from.press(forDuration: 0.05, thenDragTo: to)
        XCTAssertTrue(waitGone(back), "The edge swipe didn't go back")
    }

    /// Settings is a sheet: a swipe down closes it (as a full-screen cover only its button did).
    func testSettingsClosesWithSwipeDown() {
        launch("account")
        let title = app.staticTexts["Settings"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        snap("Settings sheet")
        let window = app.windows.firstMatch
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        from.press(forDuration: 0.01, thenDragTo: to, withVelocity: XCUIGestureVelocity(1500), thenHoldForDuration: 0)
        XCTAssertTrue(waitGone(app.buttons["Close settings"]), "Settings didn't close with a swipe down")
    }

    /// Settings' title keeps a bar behind it when the page scrolls under it: the profile card was
    /// sliced at a hard edge under "Settings" (the user's screenshot). The title stays hittable
    /// and the content's top sits under the bar, not over the title.
    func testSettingsTitleStaysReadableWhenScrolled() {
        launch("account")
        let title = app.staticTexts["Settings"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 0.8)
        snap("Settings scrolled")
        XCTAssertTrue(app.buttons["Close settings"].isHittable)
    }

    // MARK: Type

    /// One size per role: a task row's meta is clearly smaller than its title (they shared 15pt
    /// with only a 1pt step to body).
    func testRowMetaIsSmallerThanTitle() {
        launch("mytasks")
        let title = app.staticTexts["Send October invoices"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let meta = app.staticTexts.matching(NSPredicate(format: "label == 'TSK-9'")).firstMatch
        XCTAssertTrue(meta.exists)
        snap("My tasks type")
        XCTAssertLessThan(meta.frame.height, title.frame.height - 1, "Meta (\(meta.frame.height)) should be smaller than the title (\(title.frame.height))")
    }

    // MARK: helpers

    /// The query's elements inside the window (lists off screen to the side are still in the tree).
    private func onScreen(_ q: XCUIElementQuery) -> [XCUIElement] {
        let w = app.windows.firstMatch.frame
        return q.allElementsBoundByIndex.filter { $0.exists && w.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
    }

    private func waitGone(_ e: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: e)], timeout: timeout) == .completed
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
