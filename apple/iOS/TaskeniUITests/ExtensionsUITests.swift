import XCTest

/// The extensions seen from the system: the timer Live Activity on the Lock Screen and in the
/// Dynamic Island, and the widgets on the Home Screen. Uses the Debug demo sections
/// `live-activity` and `widgets…` (TimerStopObserver.applyDemoSection), and SpringBoard.
/// iPhone only (the Dynamic Island and the widget gallery's layout).
@MainActor
final class ExtensionsUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(UITest.isPad, "The Dynamic Island and widget gallery steps are written for iPhone.")
    }

    func testLiveActivityOnLockScreenAndDynamicIsland() throws {
        UITest.launch("live-activity")
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(2)
        UITest.snap("dynamic-island-compact", in: self)

        // Expanded: touch and hold the island.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.04)).press(forDuration: 1.2)
        sleep(1)
        UITest.snap("dynamic-island-expanded", in: self)
        XCTAssertTrue(springboard.buttons["Stop Timer"].waitForExistence(timeout: 4), "The expanded island has a Stop button")
        XCUIDevice.shared.press(.home)
        sleep(1)

        // The Lock Screen: lock, then wake.
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(2)
        // The system asks once whether to allow (and later whether to keep allowing) them.
        for name in ["Allow", "Always Allow"] where springboard.buttons[name].exists {
            springboard.buttons[name].tap()
            sleep(1)
        }
        UITest.wait(springboard.staticTexts["Draft the onboarding email series"], timeout: 10)
        XCTAssertTrue(springboard.buttons["Stop Timer"].exists, "The Live Activity has a Stop button")
        UITest.snap("live-activity-lock-screen", in: self)

        // Stop ends the activity (StopTimerIntent).
        springboard.buttons["Stop Timer"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: springboard.staticTexts["Draft the onboarding email series"])
        waitForExpectations(timeout: 8)
        unlock()
    }

    /// Adds every Home Screen widget (large, medium, small Due Today and Quick Add) from the
    /// gallery, then shows them with sample data, empty, stale and signed out. Run it on a fresh
    /// simulator (`xcrun simctl erase`), or with TEST_RUNNER_TASKENI_WIDGETS_ADDED=1 once they're
    /// there.
    func testWidgetsOnHomeScreen() throws {
        UITest.launch("widgets")
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(1)
        // TEST_RUNNER_TASKENI_WIDGETS_ADDED=1: the widgets are already on the Home Screen.
        if ProcessInfo.processInfo.environment["TASKENI_WIDGETS_ADDED"] == nil {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(forDuration: 1.6)
            UITest.wait(springboard.buttons["Edit"])
            // Gallery pages: Due Today small, medium, large; Quick Add.
            for page in [2, 1, 0, 3] { addFromGallery(page: page) }
            springboard.buttons["Done"].firstMatch.tap()
            sleep(2)
        }
        showHomePages("widgets-full")

        for state in ["widgets-empty", "widgets-stale", "widgets-signed-out"] {
            UITest.launch(state)
            sleep(2)
            XCUIDevice.shared.press(.home)
            sleep(3)
            showHomePages(state)
        }
        // Back to the sample data for later runs.
        UITest.launch("widgets")
        sleep(1)
        XCUIDevice.shared.press(.home)
    }

    /// Shares a page from Safari to Taskeni: the compose sheet with the page's title and link, the
    /// due menu and the board picker, then Add (the Debug `share-demo` flag adds nothing). Then the
    /// signed-out sheet.
    func testShareSheetFromSafari() throws {
        UITest.launch("share-demo")
        sleep(1)
        let safari = openShareSheetInSafari()
        let title = UITest.wait(safari.textViews["share.title"].exists ? safari.textViews["share.title"] : safari.textFields["share.title"], timeout: 10)
        XCTAssertTrue((title.value as? String)?.contains("Example Domain") == true, "The page title is the task name")
        UITest.snap("share-compose", in: self)

        safari.buttons["share.due"].tap()
        UITest.wait(safari.buttons["Tomorrow"]).tap()
        sleep(1)
        safari.buttons["share.board"].tap()
        UITest.wait(safari.buttons["Website"]).tap()
        sleep(1)
        UITest.snap("share-compose-filled", in: self)

        UITest.wait(safari.buttons["share.add"]).tap()
        let added = safari.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Added TSK-58'")).firstMatch
        UITest.wait(added, timeout: 3)
        UITest.snap("share-added", in: self)
        // The sheet closes by itself once the task is added.
        let closed = NSPredicate(format: "exists == false")
        expectation(for: closed, evaluatedWith: safari.buttons["share.add"])
        waitForExpectations(timeout: 6)

        // Signed out: the real state without the demo flag.
        UITest.launch("share-signed-out")
        sleep(1)
        let again = openShareSheetInSafari()
        UITest.wait(again.staticTexts["Sign In to Taskeni"], timeout: 10)
        UITest.snap("share-signed-out", in: self)
        again.buttons["share.cancel"].tap()
    }

    /// Opens example.com in Safari and picks Taskeni in its share sheet.
    private func openShareSheetInSafari() -> XCUIApplication {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(URL(string: "https://example.com")!)
        _ = safari.wait(for: .runningForeground, timeout: 10)
        sleep(4)
        // Large text sizes put Share in the toolbar; otherwise it's in the page menu.
        let direct = safari.buttons.matching(NSPredicate(format: "identifier == 'ShareButton' OR label == 'Share'")).firstMatch
        if direct.exists, direct.isHittable { direct.tap() } else {
            UITest.wait(safari.buttons["MoreMenuButton"]).tap()
            UITest.wait(safari.buttons["Share"]).tap()
        }
        // The app row scrolls sideways at large text sizes.
        let taskeni = safari.cells["Taskeni"].firstMatch
        for _ in 0..<4 where !(taskeni.exists && taskeni.isHittable) {
            let row = safari.cells.matching(identifier: "shareCell").firstMatch
            guard row.waitForExistence(timeout: 3) else { break }
            let y = row.frame.midY / safari.frame.height
            safari.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: y))
                .press(forDuration: 0.01, thenDragTo: safari.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: y)),
                       withVelocity: .fast, thenHoldForDuration: 0)
            sleep(1)
        }
        UITest.wait(taskeni).tap()
        sleep(2)
        return safari
    }

    /// The widgets in the Home Screen's Tinted and Clear looks (accented rendering), then back to
    /// Default. Needs the widgets on the Home Screen (`testWidgetsOnHomeScreen`).
    func testWidgetsTintedAndClear() throws {
        UITest.launch("widgets")
        sleep(1)
        for look in ["Tinted", "Clear", "Default"] {
            setHomeScreenLook(look)
            if look != "Default" { showHomePages("look-\(look.lowercased())") }
        }
    }

    private func setHomeScreenLook(_ look: String) {
        XCUIDevice.shared.press(.home)
        sleep(1)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(forDuration: 1.6)
        UITest.wait(springboard.buttons["Edit"]).tap()
        UITest.wait(springboard.buttons["Customize"]).tap()
        UITest.wait(springboard.buttons[look]).tap()
        sleep(2)
        // Close the sheet and leave editing.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(1)
    }

    /// Adds the Lock Screen widgets (Due and Overdue rectangular and circular, Quick Add, and the
    /// inline one above the clock) and shows them with the sample data. Adds them on every run unless
    /// TEST_RUNNER_TASKENI_WIDGETS_ADDED=1.
    func testLockScreenWidgets() throws {
        UITest.launch("widgets")
        sleep(1)
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(2)
        // TEST_RUNNER_TASKENI_WIDGETS_ADDED=1: they're already on the Lock Screen.
        if ProcessInfo.processInfo.environment["TASKENI_WIDGETS_ADDED"] == nil {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 2)
            UITest.wait(springboard.buttons["Customize"]).tap()
            sleep(4)

            // The widget row under the clock.
            UITest.wait(springboard.buttons["grouped-widgets-reticle-view"].firstMatch).tap()
            sleep(3)
            let cell = springboard.cells["Taskeni"].firstMatch
            if !cell.isHittable { springboard.cells["News"].firstMatch.swipeUp(); sleep(1) }
            cell.tap()
            sleep(2)
            let due = springboard.buttons.matching(NSPredicate(format: "label == 'Taskeni, Due and Overdue'"))
            UITest.wait(due.element(boundBy: 1)).tap()
            sleep(1)
            due.element(boundBy: 0).tap()
            sleep(1)
            let quickAdd = springboard.buttons["Taskeni, Quick Add"]
            if !quickAdd.isHittable { due.element(boundBy: 0).swipeLeft(); sleep(1) }
            if quickAdd.isHittable { quickAdd.tap(); sleep(1) }
            springboard.buttons["close"].tap()
            sleep(2)

            // The inline widget above the clock.
            let inlineSlot = springboard.buttons["inline-widget-reticle-view"].firstMatch
            if inlineSlot.waitForExistence(timeout: 3), inlineSlot.isHittable { inlineSlot.tap() } else {
                springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09)).tap()
            }
            sleep(3)
            let inlineCell = springboard.cells["Taskeni"].firstMatch
            UITest.snap("lock-screen-inline-gallery", in: self)
            if !inlineCell.isHittable, springboard.cells["News"].firstMatch.isHittable {
                springboard.cells["News"].firstMatch.swipeUp()
                sleep(1)
            }
            if inlineCell.isHittable {
                inlineCell.tap()
                sleep(2)
                springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Taskeni, Due and Overdue'")).firstMatch.tap()
                sleep(1)
            }
            if springboard.buttons["close"].exists { springboard.buttons["close"].tap(); sleep(1) }
            UITest.snap("lock-screen-editing", in: self)
            springboard.buttons["editing-done"].tap()
            sleep(3)
            XCUIDevice.shared.press(.home)
            sleep(2)
        }

        // Show it: lock and wake.
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(3)
        UITest.snap("lock-screen-widgets", in: self)
        unlock()
    }

    // MARK: helpers

    private func addFromGallery(page: Int) {
        springboard.buttons["Edit"].tap()
        let add = springboard.buttons["Add Widget"]
        UITest.wait(add).tap()
        let search = UITest.wait(springboard.searchFields["Search Widgets"])
        search.tap()
        search.typeText("Taskeni")
        UITest.wait(springboard.cells["Taskeni"].firstMatch).tap()
        sleep(2)
        for _ in 0..<page {
            // Swipe below the preview (dragging the preview itself picks the widget up).
            let start = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.76))
            start.press(forDuration: 0.01, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.76)),
                        withVelocity: .fast, thenHoldForDuration: 0)
            sleep(1)
        }
        // The sheet's Add Widget button isn't always exposed to accessibility: tap where it is.
        let addButton = springboard.buttons["Add Widget"]
        if addButton.exists { addButton.tap() } else {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.905)).tap()
        }
        sleep(2)
    }

    /// Screenshots of the Home Screen pages after the first (where the widgets land).
    private func showHomePages(_ name: String) {
        XCUIDevice.shared.press(.home)
        sleep(1)
        for page in 2...3 {
            springboard.swipeLeft()
            sleep(2)
            UITest.snap("\(name)-page\(page)", in: self)
        }
        XCUIDevice.shared.press(.home)
        sleep(1)
    }

    private func unlock() {
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99))
        bottom.press(forDuration: 0.05, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        sleep(1)
    }
}
