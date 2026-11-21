import XCTest

/// End-to-end flows against the local dev backend (`npx convex dev`), linked with a device token.
///
/// Run with the token in the runner's environment:
///   TEST_RUNNER_TASKENI_TOKEN=tk_… xcodebuild test -scheme Taskeni-iOS -destination …
/// Without it, the tests skip. Each test makes the task it needs through the API and tidies up after.
/// Controls are found by accessibility identifiers (task.*, board.*, topbar.*, settings.signOut), the
/// system tab bar's buttons and the navigation bar's back button.
@MainActor
final class TaskeniUITests: XCTestCase {
    private var app: XCUIApplication!
    private var token: String!
    private let api = URL(string: "http://127.0.0.1:3213/api/v1")!

    override func setUpWithError() throws {
        continueAfterFailure = false
        token = ProcessInfo.processInfo.environment["TASKENI_TOKEN"]
        try XCTSkipIf(token == nil || token.isEmpty, "Set TEST_RUNNER_TASKENI_TOKEN to run against the local backend.")
        app = XCUIApplication()
        app.launchArguments = ["--server", "local", "--token", token]
    }

    // MARK: flows

    func testMyTasksOpensTaskAndBack() throws {
        let (key, _) = try makeTask("UI open")
        app.launch()
        try openMyTasks()
        let row = app.descendants(matching: .any)["task.row.\(key)"]
        XCTAssertTrue(scrollTo(row), "\(key) isn't in My tasks")
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["task.title"].waitForExistence(timeout: 8), "The task page didn't open")
        XCTAssertFalse(tab("myTasks").isHittable, "The tab bar should step aside on the task page")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(tab("myTasks").waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Back didn't return to My tasks")
    }

    func testDueDateSheetOpens() throws {
        let (key, _) = try makeTask("UI due")
        app.launch()
        try openMyTasks()
        let row = app.descendants(matching: .any)["task.row.\(key)"]
        XCTAssertTrue(scrollTo(row))
        row.tap()
        let due = app.descendants(matching: .any)["property.due date"]
        XCTAssertTrue(due.waitForExistence(timeout: 8))
        due.tap()
        XCTAssertTrue(app.staticTexts["Due date"].waitForExistence(timeout: 5), "The due date sheet didn't open")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tomorrow'")).firstMatch.exists)
    }

    func testCompleteFromMyTasks() throws {
        let (key, _) = try makeTask("UI complete")
        app.launch()
        try openMyTasks()
        let check = app.buttons["task.check.\(key)"]
        XCTAssertTrue(scrollTo(check), "\(key)'s checkbox isn't in My tasks")
        check.tap()
        XCTAssertTrue(waitUntil { (try? self.get("tasks/\(key)"))?["done"] as? Bool == true }, "\(key) wasn't marked done on the server")
    }

    func testAddTaskOnBoard() throws {
        let board = try firstBoard()
        app.launch()
        let boards = tab("boards")
        XCTAssertTrue(boards.waitForExistence(timeout: 15))
        boards.tap()
        let card = app.descendants(matching: .any)["board.card.\(board.id)"]
        XCTAssertTrue(scrollTo(card), "\(board.name) isn't in All boards")
        card.tap()
        // The board's own New task (+) opens quick add on this board; Return there or Create adds it.
        let plus = app.descendants(matching: .any)["board.newTaskButton"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        plus.tap()
        let field = app.descendants(matching: .any)["quickAdd.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Quick add didn't open")
        field.tap()
        let title = "UI board \(Int(Date().timeIntervalSince1970))"
        field.typeText(title)
        app.descendants(matching: .any)["quickAdd.create"].tap()
        var key: String?
        XCTAssertTrue(waitUntil(timeout: 10) { key = (try? self.find(title))?["key"] as? String; return key != nil }, "The new task isn't on the server")
        if let key { tidy(key) }
    }

    func testSearchFindsTasks() throws {
        let (_, title) = try makeTask("UI search")
        app.launch()
        let search = tab("search")
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        search.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(title)
        let hit = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 10), "Search didn't find \(title)")
    }

    func testInboxAndSettings() throws {
        app.launch()
        let inbox = tab("inbox")
        XCTAssertTrue(inbox.waitForExistence(timeout: 15))
        inbox.tap()
        XCTAssertTrue(app.staticTexts["Inbox"].waitForExistence(timeout: 5))
        tab("home").tap()
        // Tabs stay alive, each with its own toolbar: tap the account menu on screen.
        let account = try onScreen(app.buttons.matching(identifier: "topbar.account"))
        account.tap()
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollTo(app.buttons["settings.signOut"]), "No Sign out in Settings")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 5))
    }

    // MARK: helpers

    /// The one element of a query that's on screen (other tab pages stay alive, hidden).
    private func onScreen(_ query: XCUIElementQuery, timeout: TimeInterval = 5) throws -> XCUIElement {
        var hit: XCUIElement?
        _ = waitUntil(timeout: timeout) { hit = query.allElementsBoundByIndex.first { $0.isHittable }; return hit != nil }
        return try XCTUnwrap(hit, "Nothing on screen matches \(query)")
    }

    /// A tab bar button, by its label.
    private func tab(_ id: String) -> XCUIElement {
        let labels = ["home": "Home", "myTasks": "My tasks", "boards": "Boards", "inbox": "Inbox", "search": "Search"]
        return app.tabBars.buttons[labels[id] ?? id].firstMatch
    }

    private func openMyTasks() throws {
        let t = tab("myTasks")
        XCTAssertTrue(t.waitForExistence(timeout: 15), "The bar didn't appear")
        t.tap()
    }

    /// A task of its own, due today and assigned to me, so it shows in My tasks.
    private func makeTask(_ prefix: String) throws -> (key: String, title: String) {
        let board = try firstBoard()
        let title = "\(prefix) \(Int(Date().timeIntervalSince1970))"
        let created = try request("tasks", method: "POST", body: ["board": board.id, "title": title, "due_date": today(), "assignees": ["me"]])
        let key = try XCTUnwrap(created["key"] as? String, "Couldn't create a task: \(created)")
        tidy(key)
        return (key, title)
    }

    /// Marks the task done once the test ends, so test tasks don't pile up in My tasks.
    private func tidy(_ key: String) {
        addTeardownBlock { @MainActor [self] in _ = try? self.patch("tasks/\(key)", ["done": true]) }
    }

    private func firstBoard() throws -> (id: String, name: String) {
        let boards = try XCTUnwrap(try get("boards")["boards"] as? [[String: Any]])
        let b = try XCTUnwrap(boards.first)
        return (try XCTUnwrap(b["id"] as? String), b["name"] as? String ?? "")
    }

    /// The task with this exact title, from the API's search.
    private func find(_ title: String) throws -> [String: Any]? {
        var comps = URLComponents(url: api.appendingPathComponent("tasks"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "q", value: title)]
        let found = try request(url: comps.url!)
        func scan(_ v: Any) -> [String: Any]? {
            if let d = v as? [String: Any] {
                if d["title"] as? String == title, d["key"] != nil { return d }
                for x in d.values { if let r = scan(x) { return r } }
            } else if let a = v as? [Any] {
                for x in a { if let r = scan(x) { return r } }
            }
            return nil
        }
        return scan(found)
    }

    /// Swipes up until the element is on screen (lists only create rows near the viewport).
    private func scrollTo(_ element: XCUIElement, attempts: Int = 10) -> Bool {
        for _ in 0..<attempts {
            if element.waitForExistence(timeout: 1.5), element.isHittable { return true }
            app.swipeUp(velocity: .slow)
        }
        return element.exists && element.isHittable
    }

    private func today() -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private func waitUntil(timeout: TimeInterval = 8, _ check: @escaping () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if check() { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    private func request(_ path: String, method: String = "GET", body: [String: Any]? = nil) throws -> [String: Any] {
        try request(url: api.appendingPathComponent(path), method: method, body: body)
    }

    private func request(url: URL, method: String = "GET", body: [String: Any]? = nil) throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(token!)", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var out: Data?
        URLSession.shared.dataTask(with: req) { data, _, _ in out = data; sem.signal() }.resume()
        sem.wait()
        return (try JSONSerialization.jsonObject(with: out ?? Data()) as? [String: Any]) ?? [:]
    }

    private func get(_ path: String) throws -> [String: Any] { try request(path) }
    @discardableResult private func patch(_ path: String, _ body: [String: Any]) throws -> [String: Any] { try request(path, method: "PATCH", body: body) }
}


/// Sample-data smoke tests run on both iPhone and iPad without credentials or server writes.
@MainActor
final class LocalInteractionUITests: XCTestCase {
    func testQuickAddOpensFromHome() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "--section", "home"]
        app.launch()
        let button = app.buttons["Add a task"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Home before Quick Add"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(button.isHittable, "Capture must be tappable before opening a sheet")
        button.tap()
        XCTAssertTrue(app.descendants(matching: .any)["quickAdd.field"].waitForExistence(timeout: 5))
    }

    func testQuickAddRetainsDismissedDraft() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "--section", "quickadd"]
        app.launch()
        let field = app.descendants(matching: .any)["quickAdd.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(" audit draft")
        let before = field.value as? String
        let close = app.buttons["quickAdd.close"]
        XCTAssertTrue(close.isHittable)
        Self.waitUntilStill(close)
        close.tap()
        let addButton = app.buttons["Add a task"].firstMatch
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        let closed = XCTAttachment(screenshot: app.screenshot())
        closed.name = "After closing Quick Add"
        closed.lifetime = .keepAlways
        add(closed)
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: addButton)], timeout: 5) == .completed)
        addButton.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, before)
        app.buttons["quickAdd.board"].tap()
        app.buttons["Website"].tap()
        XCTAssertEqual(app.buttons["quickAdd.board"].label, "Board: Website")
        let cancel = app.buttons["quickAdd.cancel"]
        if !cancel.isHittable { app.swipeUp() }
        cancel.tap()
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: addButton)], timeout: 5) == .completed)
        addButton.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, before)
        XCTAssertEqual(app.buttons["quickAdd.board"].label, "Board: Website")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Quick Add with retained draft"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTaskDetailOpensWithReadableControls() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "--section", "task"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["task.title"].waitForExistence(timeout: 10))
        let due = app.descendants(matching: .any)["property.due date"]
        XCTAssertTrue(due.waitForExistence(timeout: 5))
        due.tap()
        XCTAssertTrue(app.staticTexts["Due date"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Due date picker"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testQuickAddAtLargestAccessibilityTextSize() {
        checkQuickAddFits(landscape: false)
    }

    func testQuickAddInLandscape() {
        checkQuickAddFits(landscape: true)
    }

    /// The dialog settles above the keyboard after typing, and a swipe on its form can also drag the
    /// sheet to a taller detent or drop the keyboard; those moves start a beat after the gesture.
    /// A tap at a stale position lands on the keyboard, the field or the scrim. Waits until the
    /// element, the sheet's scroll view (when given) and the keyboard have all stayed the same for
    /// three samples in a row (0.6s), up to 6s.
    static func waitUntilStill(_ e: XCUIElement, sheet: XCUIElement? = nil) {
        let app = XCUIApplication()
        func sample() -> [String] {
            [String(describing: e.frame), String(describing: sheet?.frame ?? .zero), String(app.keyboards.firstMatch.exists)]
        }
        var last = sample()
        var steady = 0
        for _ in 0..<30 {
            Thread.sleep(forTimeInterval: 0.2)
            let now = sample()
            steady = now == last ? steady + 1 : 0
            if steady >= 3 { return }
            last = now
        }
    }

    private func checkQuickAddFits(landscape: Bool) {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "--section", "home"]
        if !landscape {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let opener = app.buttons["Add a task"].firstMatch
        XCTAssertTrue(opener.waitForExistence(timeout: 10))
        if landscape { XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height) }
        for attempt in 0..<(landscape ? 1 : 3) {
            opener.tap()
            let field = app.descendants(matching: .any)["quickAdd.field"]
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            let scroll = app.scrollViews["quickAdd.scroll"]
            let screen = app.windows.firstMatch.frame
            XCTAssertTrue(screen.contains(scroll.frame), "Quick Add must fit the visible window: \(scroll.frame) in \(screen)")
            // At large text sizes the content may scroll; every action must remain reachable.
            for _ in 0..<5 where !field.isHittable { scroll.swipeDown() }
            XCTAssertTrue(field.isHittable)
            field.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Exercise the software keyboard")
            field.typeText("Review launch email tomorrow 3pm !high #design @priya size check")
            let cancel = app.buttons["quickAdd.cancel"]
            for _ in 0..<7 where !cancel.isHittable { scroll.swipeUp() }
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = landscape ? "Quick Add landscape" : "Quick Add accessibility XXXL - \(attempt + 1)"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTAssertTrue(cancel.isHittable, "Cancel must remain reachable: \(cancel.frame), scroll: \(scroll.frame)")
            // The dialog settles above the keyboard after typing; a tap at a stale position lands on
            // a key (it typed an "r"). Wait until it stops moving.
            let target = attempt == 1 ? app.buttons["quickAdd.close"] : cancel
            Self.waitUntilStill(target, sheet: scroll)
            target.tap()
            let dismissed = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["quickAdd.cancel"])], timeout: 5) == .completed
            if !dismissed {
                let after = XCTAttachment(screenshot: app.screenshot())
                after.name = "Quick Add did not dismiss"; after.lifetime = .keepAlways; add(after)
            }
            XCTAssertTrue(dismissed, "One Close or Cancel tap must dismiss Quick Add")
        }
    }
}
