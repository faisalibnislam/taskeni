import XCTest

/// Shared launching and waiting for the UI tests. Every test runs on the sample data
/// (`--demo-data`, Debug builds), so no account or network is needed.
@MainActor
enum UITest {
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Launches the app at a screen: `--demo-data --section <section>` plus `extra` arguments
    /// (for example `largeText`). Sections are listed in `Router.applyLaunchSection`.
    @discardableResult
    static func launch(_ section: String = "home", landscape: Bool = false, extra: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "--section", section] + extra
        app.launch()
        return app
    }

    /// The largest accessibility text size.
    static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    /// Dark appearance.
    static let dark = ["-AppleInterfaceStyle", "Dark"]

    /// Waits for an element to exist (default 8 seconds) and fails the test if it doesn't.
    @discardableResult
    static func wait(_ element: XCUIElement, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing: \(element)", file: file, line: line)
        return element
    }

    /// Keeps a screenshot in the test results.
    static func snap(_ name: String, in test: XCTestCase) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        test.add(shot)
    }
}
