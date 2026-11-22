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
        // The board opens in the view last used on it: switch to the lists.
        let boardView = app.buttons["Board"].firstMatch
        if boardView.waitForExistence(timeout: 8) { boardView.tap() }
        let adds = app.buttons.matching(NSPredicate(format: "label == 'Add task'"))
        XCTAssertTrue(adds.firstMatch.waitForExistence(timeout: 10), "The sample board didn't open")
        // Every list has one; take the first list's, on screen.
        let w = app.windows.firstMatch.frame
        let add = try XCTUnwrap(adds.allElementsBoundByIndex.filter { $0.exists && w.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }.min { $0.frame.minX < $1.frame.minX }, "No Add task on screen")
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

    /// The board's name is the navigation bar's title and New task a toolbar button, in both
    /// orientations (in portrait they used to squeeze to "Conten…" and "Ne…").
    func testBoardHeaderInPortraitKeepsTheNameAndActions() throws {
        for landscape in [true, false] {
            launch(section: "board", landscape: landscape)
            XCTAssertTrue(app.buttons["Filter"].waitForExistence(timeout: 10), "The sample board didn't open")
            Thread.sleep(forTimeInterval: 0.6)
            snap("Board header, \(landscape ? "landscape" : "portrait")")
            XCTAssertTrue(app.navigationBars["Marketing"].exists || app.staticTexts["Marketing"].firstMatch.exists, "The board's name isn't in the bar")
            let newTask = app.buttons["board.newTaskButton"].firstMatch
            let more = app.buttons["More"].firstMatch
            XCTAssertTrue(newTask.isHittable || more.isHittable, "New task (or the bar's overflow) should be reachable")
            app.terminate()
        }
    }

    // MARK: Settings

    /// A focused settings field sits clear of the keyboard, not half behind it.
    func testSettingsFieldClearsKeyboardInLandscape() throws {
        launch(section: "settings", landscape: true)
        // Settings is the native grouped form, as on iPhone; Job title is on the profile page.
        let profile = app.buttons["settings.profile"].firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 10), "No profile row in Settings")
        profile.tap()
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

    /// Search and Reports name the page once: the navigation bar's title, with no second title
    /// drawn in the page under it (the old sidebar layout drew one).
    func testSearchAndReportsShowTheirTitleOnce() throws {
        for (section, title) in [("search", "Search"), ("reports", "Reports")] {
            launch(section: section, landscape: false)
            let bar = app.navigationBars[title]
            XCTAssertTrue(bar.waitForExistence(timeout: 10), "\(title) has no navigation bar title")
            Thread.sleep(forTimeInterval: 0.5)
            snap(title)
            let below = app.staticTexts.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex
                .filter { $0.exists && $0.frame.minY > bar.frame.maxY + 4 && !bar.frame.contains($0.frame) }
            XCTAssertEqual(below.count, 0, "\(title) draws its title again in the page")
            app.terminate()
        }
    }

    // MARK: Reported on the real iPad (2026-11-16)

    /// Inbox, portrait: a card's actions stay on one row (Mark unread and Archive had wrapped to a
    /// second, right-aligned row), and an update's time follows its line.
    func testInboxCardActionsStayOnOneRow() throws {
        launch(section: "inbox", landscape: false)
        // The Inbox opens on the tab last used on this device: the cards are under Activity.
        let activity = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Activity'")).firstMatch
        if activity.waitForExistence(timeout: 8) { activity.tap() }
        let card = app.descendants(matching: .any).matching(identifier: "inbox.card").firstMatch
        let found = card.waitForExistence(timeout: 20)
        snap("Inbox, portrait")
        XCTAssertTrue(found, "No Inbox card")
        let reply = card.buttons["Reply"].firstMatch
        let archive = card.buttons["Archive"].firstMatch
        XCTAssertTrue(reply.exists && archive.exists, "Reply and Archive should be on the card")
        XCTAssertEqual(reply.frame.midY, archive.frame.midY, accuracy: 2, "The card's actions wrapped onto two rows")
    }

    /// Team › Boards: the picker's search field sits right under the title, with no blank band, and
    /// the sheet is a centred card rather than a full-width strip.
    func testTeamBoardsSheetHasNoGapAndIsCentred() throws {
        launch(section: "team", landscape: false, extra: ["--demo-many-boards"])
        let scope = app.buttons["Boards: All boards"].firstMatch
        XCTAssertTrue(scope.waitForExistence(timeout: 10))
        scope.tap()
        let field = app.descendants(matching: .any).matching(identifier: "teamBoards.search").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snap("Team › Boards sheet")
        let title = app.staticTexts.matching(NSPredicate(format: "label == 'Boards'")).allElementsBoundByIndex.filter { $0.frame.maxY < field.frame.minY }.max { $0.frame.minY < $1.frame.minY }
        let titleBottom = try XCTUnwrap(title, "No sheet title above the search field").frame.maxY
        // The title is the system sheet's navigation bar now; its own spacing sits a little over 40pt.
        XCTAssertLessThan(field.frame.minY - titleBottom, 56, "Blank space between the sheet's title and its search field")
        let window = app.windows.firstMatch.frame
        XCTAssertLessThan(field.frame.width, window.width * 0.8, "The sheet should be a card, not the window's width")
    }

    /// Task page, landscape: the comment field lines up with the task card (it ran from the
    /// old sidebar's edge).
    func testTaskCommentFieldAlignsWithTheCard() throws {
        launch(section: "task", landscape: true)
        let card = element("task.card")
        let composer = element("task.composer")
        XCTAssertTrue(card.waitForExistence(timeout: 10) && composer.waitForExistence(timeout: 5))
        snap("Task, landscape")
        // The field's own label ("Add a comment…") is the first text-entry element on the page.
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Add a comment…' OR label == 'Add a comment…'")).firstMatch
        XCTAssertTrue(field.exists, "No comment field")
        XCTAssertEqual(field.frame.minX, card.frame.minX, accuracy: 20, "The comment field should start where the task card does: \(field.frame) vs \(card.frame)")
    }

    /// Accessibility text sizes: the task's property labels stay whole words (they broke as
    /// "Assig / nees" in their fixed column).
    func testTaskPropertiesAtLargeTextKeepWholeLabels() throws {
        app.launchArguments = ["--demo-data", "--section", "task", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let label = app.staticTexts["Assignees"].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 10))
        snap("Task at accessibility L")
        let one = app.staticTexts["Priority"].firstMatch
        XCTAssertTrue(one.exists)
        // One line: about the height of one line of the text style, not two.
        XCTAssertLessThan(label.frame.height, one.frame.height * 1.5 + 1)
        XCTAssertLessThan(label.frame.height, 44, "The label wrapped: \(label.frame)")
    }

    // MARK: Tab bar

    /// iPad uses the bottom tab bar, as iPhone does, in both orientations (iPadOS would put it at the
    /// top, or a sidebar). Boards open inside Boards, with a back button.
    func testTabBarSitsAtTheBottom() throws {
        for landscape in [false, true] {
            launch(section: "home", landscape: landscape)
            let bar = app.tabBars.firstMatch
            XCTAssertTrue(bar.waitForExistence(timeout: 10), "No tab bar")
            let window = app.windows.firstMatch.frame
            XCTAssertGreaterThan(bar.frame.minY, window.height * 0.8, "The tab bar should sit at the bottom: \(bar.frame) in \(window)")
            for tab in ["Home", "My tasks", "Boards", "Inbox", "Search"] {
                XCTAssertTrue(bar.buttons[tab].exists, "No \(tab) tab")
            }
            snap("Tab bar, \(landscape ? "landscape" : "portrait")")
            app.terminate()
        }
    }

    // MARK: helpers

    private func launch(section: String, landscape: Bool, extra: [String] = []) {
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        app.launchArguments = ["--demo-data", "--section", section] + extra
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        if landscape { XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height) }
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    /// The one static text with this label in the page (not the navigation bar or the tab bar).
    private func pageText(_ label: String) throws -> XCUIElement {
        return try XCTUnwrap(app.staticTexts.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
            .first { inPage($0) }, "No “\(label)” in the page")
    }

    /// Static texts with this label in the page: below the navigation bar and above the bottom tab
    /// bar (whose Search tab reads "Search").
    private func pageTexts(_ label: String) -> Int {
        app.staticTexts.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.filter { inPage($0) }.count
    }

    private func inPage(_ e: XCUIElement) -> Bool {
        let tabBarTop = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : app.windows.firstMatch.frame.maxY
        return e.exists && e.frame.minY > 110 && e.frame.maxY < tabBarTop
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
