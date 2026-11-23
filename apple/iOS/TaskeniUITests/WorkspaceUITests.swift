import XCTest

/// Keni AI and the workspace pages (Team, a person's 1:1 page, Reports, Activity, Analytics), on
/// the sample data.
@MainActor
final class WorkspaceUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    /// iPad in landscape, where the sidebar sits beside the page instead of over it.
    private func launch(_ section: String) -> XCUIApplication {
        UITest.launch(section, landscape: UITest.isPad)
    }

    /// The element with an identifier, whatever kind it is (a vertical text field is a text view).
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// A longer wait than the default: launches are slow while other suites share the Mac.
    @discardableResult
    private func wait(_ element: XCUIElement, timeout: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        UITest.wait(element, timeout: timeout, file: file, line: line)
    }

    private func text(_ app: XCUIApplication, containing s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }

    // MARK: Keni AI

    func testKeniShowsConversationAndSendsAPrompt() {
        let app = launch("keni")
        let composer = wait(any(app, "keni.composer"))
        wait(app.buttons["keni.apply"])
        composer.tap()
        composer.typeText("Catch me up")
        wait(app.buttons["keni.send"]).tap()
        wait(text(app, containing: "where things stand"), timeout: 20)
        UITest.snap("keni-answer", in: self)
    }

    func testKeniAppliesProposedChangesAndUndoes() {
        let app = launch("keni")
        let apply = wait(app.buttons["keni.apply"])
        // Unticking a change it depends on also unticks the comment: 4 → 2 changes.
        wait(app.buttons["keni.change.0"]).tap()
        XCTAssertTrue(text(app, containing: "Apply 2 Changes").waitForExistence(timeout: 3))
        apply.tap()
        let undo = wait(app.buttons["keni.undo"])
        undo.tap()
        wait(text(app, containing: "Undone"))
    }

    func testKeniCloses() {
        let app = launch("keni")
        wait(app.buttons["keni.close"]).tap()
        XCTAssertTrue(app.buttons["keni.close"].waitForNonExistence(timeout: 4))
    }

    // MARK: Team

    func testTeamOpensAPerson() {
        let app = launch("team")
        wait(app.buttons["team.person.u_marco"]).tap()
        wait(app.navigationBars["Marco Ruiz"])
        wait(text(app, containing: "Time vs Estimate"))
    }

    func testTeamTabsAndBriefing() {
        let app = launch("team")
        wait(app.buttons["team.brief"]).tap()
        wait(text(app, containing: "Keni's Briefing"), timeout: 20)
        app.segmentedControls["team.tabs"].buttons["Today"].tap()
        wait(text(app, containing: "Standup"))
        app.segmentedControls["team.tabs"].buttons["Boards"].tap()
        wait(text(app, containing: "All Boards"))
        app.segmentedControls["team.tabs"].buttons["Insights"].tap()
        wait(text(app, containing: "Logged Time vs Estimate"))
    }

    func testPersonAddsANote() {
        let app = launch("person")
        wait(app.navigationBars["Marco Ruiz"])
        let field = any(app, "person.noteField")
        var tries = 0
        while !(field.exists && field.isHittable) && tries < 10 { app.swipeUp(); tries += 1 }
        field.tap()
        field.typeText("Talk about the press kit")
        app.buttons["person.addNote"].tap()
        wait(text(app, containing: "Talk about the press kit"))
    }

    // MARK: Reports, Activity, Analytics

    func testReportsShowsChartsAndCSV() {
        let app = launch("reports")
        wait(text(app, containing: "Median, latest week"))
        XCTAssertTrue(app.buttons["reports.csv.cycle"].exists)
        app.buttons["4 Weeks"].firstMatch.tap()
        wait(text(app, containing: "Throughput"))
    }

    func testActivityShowsUpdatesAndRecap() {
        let app = launch("activity")
        wait(text(app, containing: "Write the launch brief"))
        wait(app.buttons["activity.summarise"]).tap()
        wait(text(app, containing: "Keni's Recap"), timeout: 20)
    }

    func testActivityOpensATask() {
        let app = launch("activity")
        let row = wait(text(app, containing: "Fix signup form validation"))
        row.tap()
        XCTAssertTrue(app.navigationBars["Activity"].waitForNonExistence(timeout: 4) || !app.navigationBars["Activity"].isHittable)
    }

    // MARK: Screenshots

    /// Saves every screen (light and dark, default and the largest text) as PNGs, iPad in
    /// landscape, when `WORKSPACE_SHOTS` names a folder (pass `TEST_RUNNER_WORKSPACE_SHOTS=<folder>`
    /// to xcodebuild). Skipped otherwise.
    func testCaptureScreens() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["WORKSPACE_SHOTS"], !dir.isEmpty else { throw XCTSkip("Set TEST_RUNNER_WORKSPACE_SHOTS to save screenshots.") }
        let device = UITest.isPad ? "ipad" : "iphone"
        for mode in ["light", "dark"] {
            for size in ["default", "ax"] {
                for screen in ["keni", "team", "person", "reports", "activity", "analytics"] {
                    let file = URL(fileURLWithPath: dir).appendingPathComponent("\(screen)-\(device)-\(mode)-\(size).png")
                    // Resumable: a run that was cut short picks up where it stopped.
                    if env["WORKSPACE_SHOTS_RESUME"] != nil, FileManager.default.fileExists(atPath: file.path) { continue }
                    var extra: [String] = []
                    if mode == "dark" { extra += UITest.dark }
                    if size == "ax" { extra += UITest.largeText }
                    let app = UITest.launch(screen, landscape: UITest.isPad, extra: extra)
                    Thread.sleep(forTimeInterval: 4)
                    let png = XCUIScreen.main.screenshot().pngRepresentation
                    try png.write(to: file)
                    app.terminate()
                }
            }
        }
    }

    func testAnalyticsShowsCardsAndBoardFilter() {
        let app = launch("analytics")
        wait(text(app, containing: "Every Board at a Glance"))
        wait(app.buttons["analytics.boards"]).tap()
        wait(app.navigationBars["Boards"])
    }
}
