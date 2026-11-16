import XCTest

/// iPad layout with the software keyboard up, in both orientations, on the sample data
/// (`--demo-data`), so they run on a simulator or a connected iPad without a server.
///
/// Each test attaches screenshots (kept) as evidence. They skip on iPhone.
@MainActor
final class IPadLayoutUITests: XCTestCase {
    private var app: XCUIApplication!
    private static let suggestionsBar: CGFloat = 55

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "iPad layout; run on an iPad.")
        app = XCUIApplication()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    // MARK: Quick Add

    /// The New task dialog ends where its form does: it used to stay 620pt tall, with a blank band
    /// between "Add another after this one" and the buttons.
    func testQuickAddDialogHugsItsContentInPortrait() throws {
        launch(section: "home", landscape: false)
        let opener = app.buttons["Add a task"].firstMatch
        XCTAssertTrue(opener.waitForExistence(timeout: 10))
        opener.tap()
        let field = element("quickAdd.field")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let toggle = app.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let cancel = app.buttons["quickAdd.cancel"]
        snap("Quick Add, portrait")
        let gap = cancel.frame.minY - toggle.frame.maxY
        XCTAssertLessThan(gap, 60, "Blank space between the form and its buttons: \(gap)pt")
    }

    /// Landscape with the keyboard up: the field and both buttons show above the keyboard.
    func testQuickAddInLandscapeKeepsFieldAndButtonsAboveKeyboard() throws {
        launch(section: "home", landscape: true)
        let opener = app.buttons["Add a task"].firstMatch
        XCTAssertTrue(opener.waitForExistence(timeout: 10))
        opener.tap()
        let field = element("quickAdd.field")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let keyboard = try waitForKeyboard()
        field.typeText("Review launch email tomorrow 3pm")
        snap("Quick Add, landscape, keyboard up")
        for id in ["quickAdd.field", "quickAdd.cancel", "quickAdd.create"] {
            assertAbove(element(id), keyboard, id)
        }
    }

    // MARK: Board

    /// A list's Add task field and its buttons stay above the keyboard. In landscape the board's
    /// header took the room and the field sat behind the keyboard.
    func testBoardAddTaskStaysAboveKeyboardInLandscape() throws {
        try checkBoardComposer(landscape: true)
    }

    func testBoardAddTaskStaysAboveKeyboardInPortrait() throws {
        try checkBoardComposer(landscape: false)
    }

    private func checkBoardComposer(landscape: Bool) throws {
        launch(section: "board", landscape: landscape)
        let add = app.buttons.matching(NSPredicate(format: "label == 'Add task'")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10), "The sample board didn't open")
        snap("Board, \(landscape ? "landscape" : "portrait")")
        add.tap()
        let field = element("board.newTask")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let keyboard = try waitForKeyboard()
        field.typeText("Plan the webinar")
        // The header steps aside with an animation, then the list brings the composer up.
        Thread.sleep(forTimeInterval: 1)
        snap("Board Add task, \(landscape ? "landscape" : "portrait"), keyboard up")
        assertAbove(field, keyboard, "Add task field")
        let cancel = app.buttons.matching(NSPredicate(format: "label == 'Cancel'")).firstMatch
        assertAbove(cancel, keyboard, "Cancel")
        cancel.tap()
        // The header comes back once the field is put away.
        XCTAssertTrue(app.buttons["Filter"].waitForExistence(timeout: 5), "The board header didn't come back")
    }

    /// Beside the sidebar in portrait the board's name and New task stay whole (they read
    /// "Conten…" and "Ne…").
    func testBoardHeaderInPortraitKeepsTheNameAndActions() throws {
        // The name's and New task's full widths, from landscape, where they have room.
        launch(section: "board", landscape: true)
        XCTAssertTrue(app.buttons["Filter"].waitForExistence(timeout: 10), "The sample board didn't open")
        let title = try pageText("Marketing")
        let newTask = app.buttons["New task"].firstMatch
        let fullTitle = title.frame.width, fullButton = newTask.frame.width
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1)
        snap("Board header, portrait")
        let portraitTitle = try pageText("Marketing")
        XCTAssertTrue(newTask.isHittable)
        // "Marketi…" is a little narrower than the whole name.
        XCTAssertGreaterThanOrEqual(portraitTitle.frame.width, fullTitle - 2, "The board's name is cut short: \(portraitTitle.frame.width) of \(fullTitle)pt")
        // New task is either whole or an icon button, never a squeezed "New…".
        let w = newTask.frame.width
        XCTAssertTrue(w >= fullButton - 1 || w <= 48, "New task is squeezed: \(w) of \(fullButton)pt")
        XCTAssertLessThanOrEqual(portraitTitle.frame.maxX, newTask.frame.minX, "The board's name runs into its buttons")
    }

    // MARK: Settings

    /// A focused settings field sits clear of the keyboard, not half behind it.
    func testSettingsFieldClearsKeyboardInLandscape() throws {
        launch(section: "settings", landscape: true)
        let field = app.textFields["Design lead"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "No Job title field in Settings")
        field.tap()
        let keyboard = try waitForKeyboard()
        Thread.sleep(forTimeInterval: 0.6)
        snap("Settings Job title, landscape, keyboard up")
        // The row's own padding below the field shows too: it used to sit behind the keyboard.
        assertAbove(field, keyboard, "Job title", margin: 12)
    }

    // MARK: Titles

    /// Search and Reports name the page once (the sidebar layout added a second title).
    func testSearchAndReportsShowTheirTitleOnce() throws {
        launch(section: "search", landscape: false)
        XCTAssertTrue(element("search.field").waitForExistence(timeout: 10) || app.textFields.firstMatch.waitForExistence(timeout: 5))
        snap("Search")
        XCTAssertEqual(pageTexts("Search"), 1, "Search shows its title more than once")
        app.buttons["Reports"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Reports"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        snap("Reports")
        XCTAssertEqual(pageTexts("Reports"), 1, "Reports shows its title more than once")
    }

    // MARK: helpers

    private func launch(section: String, landscape: Bool) {
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        app.launchArguments = ["--demo-data", "--section", section]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        // The sidebar layout needs the regular width; a narrow window shows the phone's tabs.
        if landscape { XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height) }
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    /// The one static text with this label in the page (not the sidebar or the top bar).
    private func pageText(_ label: String) throws -> XCUIElement {
        return try XCTUnwrap(app.staticTexts.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
            .first { $0.exists && $0.frame.minX > 270 && $0.frame.minY > 110 }, "No “\(label)” in the page")
    }

    /// Static texts with this label in the page: right of the sidebar and below the top bar (whose
    /// search button reads "Search" in portrait).
    private func pageTexts(_ label: String) -> Int {
        let sidebarEdge: CGFloat = 270, topBarEdge: CGFloat = 110
        return app.staticTexts.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minX > sidebarEdge && $0.frame.minY > topBarEdge }.count
    }

    private func waitForKeyboard() throws -> XCUIElement {
        let keyboard = app.keyboards.firstMatch
        if !keyboard.waitForExistence(timeout: 5) {
            // A connected hardware keyboard leaves only the shortcut bar on screen.
            snap("No software keyboard")
            throw XCTSkip("The software keyboard didn't come up: disconnect the hardware keyboard to run this check.")
        }
        // Let it finish sliding in.
        Thread.sleep(forTimeInterval: 0.8)
        return keyboard
    }

    private func assertAbove(_ element: XCUIElement, _ keyboard: XCUIElement, _ name: String, margin: CGFloat = 0, file: StaticString = #filePath, line: UInt = #line) {
        // The keyboard element is the keys; the suggestions bar above them (about 55pt on iPad)
        // isn't part of it but covers the app all the same.
        let top = keyboard.frame.minY - Self.suggestionsBar
        XCTAssertTrue(element.exists, "\(name) is gone", file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(name) can't be tapped: \(element.frame)", file: file, line: line)
        XCTAssertLessThanOrEqual(element.frame.maxY + margin, top + 0.5,
                                 "\(name) (\(element.frame)) is behind the keyboard (top \(top))", file: file, line: line)
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
