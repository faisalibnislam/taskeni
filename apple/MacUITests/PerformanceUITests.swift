import XCTest

/// Scrolling long lists and boards (`--demo-scale 2000`: about 2,000 board cards and Inbox rows)
/// under XCTest's hitch and CPU metrics. Run on their own:
/// `apple/scripts/mac-build.sh test -only-testing:Taskeni-macOSUITests/PerformanceUITests`.
/// Results land in the test log ("Hitch Time Ratio", "CPU Time") and the .xcresult.
@MainActor
final class PerformanceUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ section: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "--demo-scale", "2000", "--no-guide", "-ApplePersistenceIgnoreState", "YES",
                               "--section", section]
        app.launch()
        app.activate()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
        return app
    }

    /// Scrolls the page's content down and back up a few times, in the middle of the window.
    private func measureScrolling(_ section: String, at point: CGVector = CGVector(dx: 0.6, dy: 0.6)) {
        let app = launch(section)
        // Let the sample data load and the first layout settle.
        _ = app.windows.firstMatch.waitForExistence(timeout: 3)
        Thread.sleep(forTimeInterval: 2)
        let spot = app.windows.firstMatch.coordinate(withNormalizedOffset: point)
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTHitchMetric(application: app), XCTCPUMetric(application: app), XCTClockMetric()], options: options) {
            for _ in 0..<4 { spot.scroll(byDeltaX: 0, deltaY: -1500) }
            for _ in 0..<4 { spot.scroll(byDeltaX: 0, deltaY: 1500) }
        }
        app.terminate()
    }

    func testScrollBoardColumns() { measureScrolling("board", at: CGVector(dx: 0.4, dy: 0.6)) }
    func testScrollBoardTable() { measureScrolling("board-table") }
    func testScrollBoardList() { measureScrolling("board-list") }
    func testScrollInbox() { measureScrolling("inbox", at: CGVector(dx: 0.35, dy: 0.6)) }
    func testScrollMyTasks() { measureScrolling("mytasks") }
}
