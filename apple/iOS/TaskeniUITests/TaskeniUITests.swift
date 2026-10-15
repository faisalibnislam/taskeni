import XCTest

/// End-to-end flows against the local dev backend (`npx convex dev`), linked with a device token.
///
/// Run with the token in the runner's environment:
///   TEST_RUNNER_TASKENI_TOKEN=tk_… xcodebuild test -scheme Taskeni-iOS -destination …
/// Without it, the tests skip. Tests write to local data and tidy up after themselves.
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
        app.launch()
    }

    // MARK: flows

    func testHomeOpensTaskDetailAndBack() throws {
        let row = try firstTaskRow()
        let title = row.label
        row.tap()
        let titleField = app.descendants(matching: .any)["Title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 8), "Task detail didn't open for \(title)")
        XCTAssertTrue(app.staticTexts["Due"].exists)
        XCTAssertTrue(app.staticTexts["Priority"].exists)
        XCTAssertFalse(app.buttons["Add a task"].isHittable, "Quick add bar should hide on task screens")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Add a task"].waitForExistence(timeout: 5))
    }

    func testDueDateSheetOpensAndCancels() throws {
        try firstTaskRow().tap()
        let due = app.buttons["property.due"]
        XCTAssertTrue(due.waitForExistence(timeout: 8))
        due.tap()
        XCTAssertTrue(app.navigationBars["Due date"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Due date"].waitForNonExistence(timeout: 5))
    }

    func testQuickAddCreatesTask() throws {
        let bar = app.buttons["Add a task"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        bar.tap()
        let field = app.textViews["New task"].exists ? app.textViews["New task"] : app.textFields["New task"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let title = "UI test \(Int(Date().timeIntervalSince1970))"
        field.typeText("\(title) tomorrow !high")
        let chip = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Due Tomorrow'")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 3), "Quick add didn't show the Tomorrow chip")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Priority High'")).firstMatch.exists)
        let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add to'")).firstMatch
        XCTAssertTrue(add.isEnabled)
        add.tap()
        let toast = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Added TSK-'")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 10), "No 'Added' toast after quick add")
        let key = toast.label.components(separatedBy: CharacterSet(charactersIn: " .,")).first { $0.hasPrefix("TSK-") }
        let created = try XCTUnwrap(key.flatMap { try? get("tasks/\($0)") })
        XCTAssertEqual(created["title"] as? String, title)
        XCTAssertEqual(created["priority"] as? String, "high")
        if let key { try patch("tasks/\(key)", ["done": true]) } // tidy up
    }

    func testSwipeToComplete() throws {
        // A task of its own (due today, so it shows on Home), completed with the leading swipe.
        let boards = try XCTUnwrap(try get("boards")["boards"] as? [[String: Any]])
        let board = try XCTUnwrap(boards.first?["id"] as? String)
        let title = "UI swipe \(Int(Date().timeIntervalSince1970))"
        let created = try request("tasks", method: "POST", body: ["board": board, "title": title, "due_date": today(), "assignees": ["me"]])
        let key = try XCTUnwrap(created["key"] as? String)
        app.terminate()
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(app.buttons["Add a task"].waitForExistence(timeout: 15))
        XCTAssertTrue(scrollTo(row), "New task \(key) isn't on Home")
        row.swipeRight()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        done.tap()
        XCTAssertTrue(waitUntil { (try? self.get("tasks/\(key)"))?["done"] as? Bool == true }, "\(key) wasn't marked done on the server")
    }

    func testSearchFindsTasks() throws {
        let tab = app.tabBars.buttons["Search"].exists ? app.tabBars.buttons["Search"] : app.buttons["Search"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("release")
        let hit = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'release'")).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 8), "Search returned nothing for 'release'")
    }

    func testInboxAndSettings() throws {
        let inbox = app.tabBars.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Inbox'")).firstMatch
        XCTAssertTrue(inbox.waitForExistence(timeout: 10))
        inbox.tap()
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Home"].tap()
        let account = app.buttons["Account and settings"]
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        account.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Members and invitations"].exists)
        XCTAssertTrue(scrollTo(app.buttons["Sign out"]), "No Sign out in Settings")
        app.buttons["Done"].tap()
    }

    // MARK: helpers

    /// The first task row on Home (rows combine into one button whose label includes the key).
    private func firstTaskRow() throws -> XCUIElement {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'TSK-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "Home has no task rows")
        return row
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
        var req = URLRequest(url: api.appendingPathComponent(path))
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
