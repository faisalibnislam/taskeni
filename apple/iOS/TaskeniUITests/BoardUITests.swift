import XCTest

/// Boards, a board's five views, its filters and its settings, on the sample data.
/// iPad runs in landscape, where the sidebar sits beside the board instead of over it.
@MainActor
final class BoardUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private func launch(_ section: String, extra: [String] = []) -> XCUIApplication {
        UITest.launch(section, landscape: UITest.isPad, extra: extra)
    }

    /// Picks a view: the segmented control on iPad, the View menu on iPhone.
    private func pick(_ view: String, in app: XCUIApplication) {
        if UITest.isPad {
            UITest.wait(app.segmentedControls["board.view"].buttons[view]).tap()
        } else {
            UITest.wait(app.buttons["board.view"]).tap()
            UITest.wait(app.buttons[view].firstMatch).tap()
        }
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    func testBoardsListOpensABoardAndNewBoard() {
        let app = launch("boards")
        UITest.wait(element("board.card.b_marketing", in: app))
        // + is New Task on a tap; touch and hold for New Board.
        UITest.wait(app.buttons["toolbar.addTask"]).press(forDuration: 1)
        UITest.wait(app.buttons["boards.new"]).tap()
        UITest.wait(app.textFields["boards.new.name"])
        app.buttons["Cancel"].firstMatch.tap()
        element("board.card.b_marketing", in: app).tap()
        UITest.wait(app.buttons["board.filter"])
    }

    func testSwitchesThroughTheFiveViews() {
        let app = launch("board-board")
        UITest.wait(element("board.card.b_marketing-TSK-12", in: app))
        pick("List", in: app)
        UITest.wait(element("board.row.b_marketing-TSK-12", in: app))
        pick("Table", in: app)
        if UITest.isPad {
            UITest.wait(app.staticTexts["Write the launch brief"].firstMatch)
        } else {
            UITest.wait(element("board.table.sort", in: app))
        }
        pick("Calendar", in: app)
        UITest.wait(element("board.calendar.add", in: app))
        pick("Timeline", in: app)
        UITest.wait(element("board.timeline.b_marketing-TSK-12", in: app))
        pick("Board", in: app)
        UITest.wait(element("board.card.b_marketing-TSK-12", in: app))
    }

    func testAddsATaskInAColumn() {
        let app = launch("board-board")
        UITest.wait(element("board.column.add.l1", in: app)).tap()
        let field = UITest.wait(element("board.newTask", in: app))
        if (field.value(forKey: "hasKeyboardFocus") as? Bool) != true { field.tap() }
        field.typeText("Ship the press kit")
        UITest.wait(app.buttons["board.addTask"]).tap()
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Ship the press kit'")).firstMatch
        if !card.waitForExistence(timeout: 6) { print("DEBUG-TREE", app.debugDescription) }
        XCTAssertTrue(card.exists, "The new card didn't appear")
        // The composer stays open for the next task.
        XCTAssertTrue(app.buttons["board.addTask"].exists)
    }

    func testOpensFiltersAndShowsTheActiveFilter() {
        let app = launch("board-list")
        UITest.wait(app.buttons["board.filter"]).tap()
        let mine = UITest.wait(app.switches["board.filter.mine"])
        // Tap the switch itself (a Form toggle's label doesn't toggle it).
        mine.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(mine.value as? String, "1")
        UITest.wait(app.buttons["board.filter.done"]).tap()
        UITest.wait(app.buttons["Remove filter Assigned to Me"])
    }

    func testOpensSettingsAndAutomations() {
        let app = launch("board-board")
        UITest.wait(app.buttons["board.more"]).tap()
        UITest.wait(app.buttons["Board Settings"].firstMatch).tap()
        UITest.wait(app.navigationBars["Board Settings"])
        UITest.wait(element("boardsettings.automations", in: app)).tap()
        UITest.wait(app.staticTexts["Review handoff"].firstMatch)
        UITest.wait(app.buttons["boardsettings.automations.new"]).tap()
        UITest.wait(app.navigationBars["New Rule"])
    }

    func testCardOpensTheTask() {
        let app = launch("board-board")
        UITest.wait(element("board.card.b_marketing-TSK-12", in: app)).tap()
        XCTAssertTrue(app.buttons["board.filter"].waitForNonExistence(timeout: 5))
    }

    // MARK: screenshots

    /// Writes every board screen to `BOARD_SHOTS_DIR` (set `TEST_RUNNER_BOARD_SHOTS_DIR` and
    /// `TEST_RUNNER_BOARD_SHOTS_VARIANT` when running xcodebuild). Skipped otherwise.
    func testScreenshots() throws {
        guard let dir = ProcessInfo.processInfo.environment["BOARD_SHOTS_DIR"], !dir.isEmpty else { throw XCTSkip("No BOARD_SHOTS_DIR") }
        let device = UITest.isPad ? "ipad" : "iphone"
        // The appearance and text size are set on the simulator (`simctl ui`) before each run;
        // BOARD_SHOTS_VARIANT only names the files ("light-default", "dark-ax", …).
        let variant = ProcessInfo.processInfo.environment["BOARD_SHOTS_VARIANT"] ?? "light-default"
        let args: [String] = []
        do {
            func save(_ name: String) {
                sleep(1)
                let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(device)-\(variant).png")
                try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
            }
            for section in ["boards", "board-board", "board-list", "board-table", "board-calendar", "board-timeline", "boardsettings"] {
                let app = launch(section, extra: args)
                _ = app.wait(for: .runningForeground, timeout: 5)
                sleep(2)
                save(section)
                switch section {
                case "boards":
                    if app.buttons["toolbar.addTask"].waitForExistence(timeout: 3) {
                        app.buttons["toolbar.addTask"].press(forDuration: 1)
                        UITest.wait(app.buttons["boards.new"]).tap()
                        save("boards-new")
                    }
                case "board-list":
                    if app.buttons["board.filter"].waitForExistence(timeout: 3) {
                        app.buttons["board.filter"].tap()
                        save("board-filters")
                    }
                case "boardsettings":
                    for (id, name) in [("boardsettings.lists", "boardsettings-lists"), ("boardsettings.labels", "boardsettings-labels"),
                                       ("boardsettings.automations", "boardsettings-automations"), ("boardsettings.form", "boardsettings-form"),
                                       ("boardsettings.share", "boardsettings-share")] {
                        let row = element(id, in: app)
                        var tries = 0
                        while !row.isHittable, tries < 6 { app.swipeUp(); tries += 1 }
                        guard row.isHittable else { continue }
                        row.tap()
                        save(name)
                        if name == "boardsettings-automations", app.buttons["boardsettings.automations.new"].waitForExistence(timeout: 2) {
                            app.buttons["boardsettings.automations.new"].tap()
                            save("boardsettings-rule")
                            app.buttons["Cancel"].firstMatch.tap()
                        }
                        let back = app.navigationBars.buttons["BackButton"]
                        (back.exists ? back : app.navigationBars.buttons["Board Settings"].firstMatch).tap()
                        sleep(1)
                    }
                default: break
                }
            }
        }
    }
}
