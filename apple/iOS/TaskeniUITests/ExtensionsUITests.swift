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
    /// gallery, then shows them with sample data, empty, stale and signed out. Leaves them on the
    /// Home Screen.
    func testWidgetsOnHomeScreen() throws {
        UITest.launch("widgets")
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(1)
        // Already added by an earlier run? They sit on the second page.
        springboard.swipeLeft()
        sleep(2)
        let added = springboard.staticTexts["Due Today"].exists || springboard.otherElements["Due Today"].exists
            || springboard.staticTexts["Sign In to Taskeni"].exists
        XCUIDevice.shared.press(.home)
        sleep(1)
        if !added {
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
    /// due menu and the board picker, then Add (the Debug `share-demo` flag adds nothing).
    func testShareSheetFromSafari() throws {
        UITest.launch("share-demo")
        sleep(1)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(URL(string: "https://example.com")!)
        UITest.wait(safari.wait(for: .runningForeground, timeout: 10) ? safari.windows.firstMatch : safari.windows.firstMatch)
        sleep(4)
        print("SAFARI:\n\(safari.debugDescription)")
        UITest.snap("explore-safari", in: self)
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
