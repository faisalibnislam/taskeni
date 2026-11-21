import XCTest

/// The task page (`--section task` opens TSK-12 from the sample data): properties, checklist,
/// comments and the toolbar. iPad runs in landscape, where properties sit in their own column.
@MainActor
final class TaskUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private func open(_ extra: [String] = []) -> XCUIApplication {
        let app = UITest.launch("task", landscape: UITest.isPad, extra: extra)
        // The page is open once the task's composer is (the title may already be scrolled away).
        UITest.wait(app.descendants(matching: .any)["task.composer"])
        return app
    }

    /// Swipes the page's main list until the element is on screen and clear of the comment box.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let list = app.collectionViews["task.page"].exists ? app.collectionViews["task.page"] : app.collectionViews.firstMatch
        let composer = app.descendants(matching: .any)["task.composer"]
        for _ in 0..<12 {
            if element.exists, element.isHittable, !composer.exists || element.frame.maxY < composer.frame.minY - 4 { return }
            list.swipeUp(velocity: .slow)
        }
        XCTFail("Couldn't reach \(element)", file: file, line: line)
    }

    func testOpensWithTitlePropertiesAndComposer() {
        let app = open()
        let title = app.textViews["task.title"].exists ? app.textViews["task.title"] : app.textFields["task.title"]
        XCTAssertEqual(title.value as? String, "Write the launch brief")
        for p in ["list", "assignees", "due date", "start date", "priority", "labels", "estimate"] {
            XCTAssertTrue(app.descendants(matching: .any)["property.\(p)"].exists, "Missing property \(p)")
        }
        XCTAssertTrue(app.buttons["task.check"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["task.composer"].exists)
        XCTAssertTrue(app.navigationBars["TSK-12"].exists)
    }

    func testEditStartDateWithPicker() {
        let app = open()
        let start = UITest.wait(app.buttons["property.start date"])
        XCTAssertTrue(start.label.contains("Add a Date"))
        start.tap()
        UITest.wait(app.navigationBars["Start Date"])
        UITest.wait(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch).tap()
        let predicate = NSPredicate(format: "label CONTAINS %@", "Tomorrow")
        expectation(for: predicate, evaluatedWith: app.buttons["property.start date"])
        waitForExpectations(timeout: 5)
    }

    func testEditPriorityFromMenu() {
        let app = open()
        let priority = UITest.wait(app.buttons["property.priority"])
        priority.tap()
        UITest.wait(app.buttons["High"]).tap()
        let predicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "High", "High")
        expectation(for: predicate, evaluatedWith: app.buttons["property.priority"])
        waitForExpectations(timeout: 5)
    }

    func testAssignSomeoneWithPeoplePicker() {
        let app = open()
        UITest.wait(app.buttons["property.assignees"]).tap()
        UITest.wait(app.navigationBars["Assignees"])
        UITest.wait(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Jun Wei")).firstMatch).tap()
        app.navigationBars["Assignees"].buttons.element(boundBy: app.navigationBars["Assignees"].buttons.count - 1).tap()
        let predicate = NSPredicate(format: "label CONTAINS %@", "3 people")
        expectation(for: predicate, evaluatedWith: app.buttons["property.assignees"])
        waitForExpectations(timeout: 5)
    }

    func testToggleChecklistItem() {
        let app = open()
        let item = app.descendants(matching: .any).matching(identifier: "task.checklist.item").matching(NSPredicate(format: "label == %@", "Channels and dates")).firstMatch
        reveal(item, in: app)
        XCTAssertEqual(item.value as? String, "Not done")
        item.tap()
        let done = NSPredicate(format: "value == %@", "Done")
        expectation(for: done, evaluatedWith: item)
        waitForExpectations(timeout: 5)
    }

    func testAddChecklistItem() {
        let app = open()
        let field = app.textFields["task.checklist.add"]
        reveal(field, in: app)
        field.tap()
        field.typeText("Book the room\n")
        UITest.wait(app.descendants(matching: .any).matching(identifier: "task.checklist.item").matching(NSPredicate(format: "label == %@", "Book the room")).firstMatch)
    }

    func testTypeAndSendComment() {
        let app = open()
        let composer = app.descendants(matching: .any)["task.composer"]
        UITest.wait(composer).tap()
        composer.typeText("Ready for review")
        UITest.wait(app.buttons["task.composer.send"]).tap()
        UITest.wait(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Ready for review")).firstMatch)
    }

    func testMoreMenuHasLinkAndBoardActions() {
        let app = open()
        UITest.wait(app.buttons["task.more"]).tap()
        UITest.wait(app.buttons["Copy Link"])
        XCTAssertTrue(app.buttons["Mark as Done"].exists)
        XCTAssertTrue(app.buttons["Open Marketing"].exists)
        app.buttons["Copy Link"].tap()
        XCTAssertTrue(app.buttons["task.share"].waitForExistence(timeout: 3))
    }

    func testOpenedForACommentScrollsToIt() {
        let app = open(["--task-focus", "c-cm2"])
        let comment = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "finish the messages this afternoon")).firstMatch
        XCTAssertTrue(comment.waitForExistence(timeout: 6))
        XCTAssertTrue(comment.isHittable)
    }

    // MARK: screenshots (only with TASK_SHOTS=<folder>, e.g. TEST_RUNNER_TASK_SHOTS)

    /// Writes the page's screenshots at the default and largest text sizes. The appearance is
    /// the simulator's (`xcrun simctl ui <udid> appearance dark`), named by TASK_SHOTS_APPEARANCE.
    func testScreenshots() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["TASK_SHOTS"], !dir.isEmpty else {
            throw XCTSkip("Set TASK_SHOTS to a folder to write the task page's screenshots.")
        }
        let device = UITest.isPad ? "ipad" : "iphone"
        let appearance = env["TASK_SHOTS_APPEARANCE"] ?? "light"
        do {
            for large in [false, true] {
                let extra = large ? UITest.largeText : []
                let suffix = "\(device)-\(appearance)-\(large ? "ax" : "default")"
                shoot(extra, name: "task-top-\(suffix)", dir: dir)
                shoot(extra + ["--task-scroll", "c-cm1"], name: "task-comments-\(suffix)", dir: dir)
                shoot(extra + ["--task-sheet", "due"], name: "task-picker-\(suffix)", dir: dir, settle: 2.5)
            }
        }
    }

    private func shoot(_ extra: [String], name: String, dir: String, settle: TimeInterval = 1.5) {
        let app = open(extra)
        Thread.sleep(forTimeInterval: settle)
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        app.terminate()
    }
}
