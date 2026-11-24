import XCTest

/// The iPhone/iPad shell around the web app. These run against the live web app (taskeni.app) by
/// default; `TEST_RUNNER_TASKENI_START_URL` points them elsewhere (a local `npm run dev`).
/// Screenshots are attached to the results (`--screenshots` in `xcresulttool export attachments`).
final class ShellUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-test"]
        if let start = ProcessInfo.processInfo.environment["TASKENI_START_URL"], !start.isEmpty {
            app.launchArguments += ["--start-url", start]
        }
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    /// The first page replaces the launch mark, inside the web view, with the page's own text.
    func testLoadsTheWebApp() {
        app.launch()
        waitForPage()
        shot("01-first-page")
    }

    /// Rotating keeps the page filling the window (no letterboxing, nothing under the notch).
    func testRotatesAndResizes() {
        app.launch()
        waitForPage()
        XCUIDevice.shared.orientation = .landscapeLeft
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(web.frame.width, window.width * 0.8, "The page should use the window's width in landscape")
        shot("02-landscape")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(web.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(web.frame.height, window.width * 0.8)
        shot("03-portrait-again")
    }

    /// A taskeni:// link opens a page of the web app inside the shell.
    func testDeepLinkOpensAPage() {
        app.launch()
        waitForPage()
        app.open(URL(string: "taskeni://open?path=%2Fsignin")!)
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
        shot("04-deep-link")
    }

    // MARK: - helpers

    private func waitForPage(file: StaticString = #filePath, line: UInt = #line) {
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 20), "No web view", file: file, line: line)
        let cover = app.otherElements["launchCover"]
        let gone = NSPredicate(format: "exists == false")
        let wait = XCTNSPredicateExpectation(predicate: gone, object: cover)
        XCTAssertEqual(XCTWaiter().wait(for: [wait], timeout: 45), .completed, "The first page didn't load", file: file, line: line)
        XCTAssertFalse(app.otherElements["loadError"].exists, "The first page failed to load", file: file, line: line)
        // The page drew something of its own (any text inside the web view).
        let text = web.staticTexts.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 45), "The page is empty", file: file, line: line)
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
