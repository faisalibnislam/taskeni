import XCTest

/// A screenshot tour of every section, board view and common sheet, on the sample data
/// (`--demo-data`), in portrait and landscape: the evidence for a layout review.
///
/// Opt-in, as it only takes pictures: run with `TEST_RUNNER_TASKENI_TOUR=1`.
@MainActor
final class ScreenTourUITests: XCTestCase {
    private var app: XCUIApplication!
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["TASKENI_TOUR"] == nil, "Set TEST_RUNNER_TASKENI_TOUR=1 for the screenshot tour.")
        continueAfterFailure = true
        app = XCUIApplication()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testSectionsPortrait() { sections(landscape: false) }
    func testSectionsLandscape() { sections(landscape: true) }
    func testBoardViews() { boardViews(landscape: false); boardViews(landscape: true) }
    func testTaskSheets() { taskSheets(landscape: false); taskSheets(landscape: true) }
    func testLargeText() {
        for s in ["home", "inbox", "task", "board"] {
            launch(s, landscape: false, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
            snap("AX-L \(s)")
        }
    }

    private func sections(landscape: Bool) {
        var list = ["home", "mytasks", "inbox", "boards", "board", "task", "search", "activity", "reports", "team", "keni", "quickadd"]
        list += pad ? ["settings", "members", "analytics"] : ["account", "searchsheet"]
        for s in list {
            launch(s, landscape: landscape)
            snap("\(s) \(landscape ? "landscape" : "portrait")")
            if s == "home" || s == "inbox" || s == "mytasks" {
                app.swipeUp(velocity: .slow)
                snap("\(s) \(landscape ? "landscape" : "portrait") scrolled")
            }
        }
    }

    private func boardViews(landscape: Bool) {
        launch("board", landscape: landscape)
        for v in ["List", "Table", "Calendar", "Timeline"] {
            let b = app.buttons[v].firstMatch
            guard b.waitForExistence(timeout: 5) else { continue }
            b.tap()
            Thread.sleep(forTimeInterval: 1)
            snap("board \(v) \(landscape ? "landscape" : "portrait")")
        }
        let filter = app.buttons["Filter"].firstMatch
        if filter.waitForExistence(timeout: 3) { filter.tap(); Thread.sleep(forTimeInterval: 1); snap("board filters \(landscape ? "landscape" : "portrait")") }
    }

    private func taskSheets(landscape: Bool) {
        let o = landscape ? "landscape" : "portrait"
        for (id, name) in [("property.due date", "due"), ("property.priority", "priority"), ("property.labels", "labels"), ("property.assignees", "assignees")] {
            launch("task", landscape: landscape)
            let e = app.descendants(matching: .any)[id]
            guard e.waitForExistence(timeout: 6) else { continue }
            e.tap()
            Thread.sleep(forTimeInterval: 1)
            snap("task sheet \(name) \(o)")
        }
        launch("task", landscape: landscape)
        let more = app.buttons["More"].firstMatch
        if more.waitForExistence(timeout: 6) { more.tap(); Thread.sleep(forTimeInterval: 1); snap("task more \(o)") }
    }

    private func launch(_ section: String, landscape: Bool, extra: [String] = []) {
        app.terminate()
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        app.launchArguments = ["--demo-data", "--section", section] + extra
        app.launch()
        Thread.sleep(forTimeInterval: 2.5)
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
