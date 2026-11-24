import XCTest

/// Signed in end to end against a local web app and backend (`npm run dev` on :3100 and
/// `npx convex dev`), with a local test account from `scripts/dev-test-accounts.json`:
///
///   TEST_RUNNER_TASKENI_EMAIL=… TEST_RUNNER_TASKENI_PASSWORD=… xcodebuild test … \
///     -only-testing:Taskeni-iOSShellUITests/ShellSignedInUITests
///
/// Skipped without an account. What the shell does after the page links it (the device token,
/// widget snapshot, push registration) is checked from outside the app by the caller.
final class ShellSignedInUITests: XCTestCase {
    private var app: XCUIApplication!
    private var email = ""
    private var password = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        email = env["TASKENI_EMAIL"] ?? ""
        password = env["TASKENI_PASSWORD"] ?? ""
        try XCTSkipIf(email.isEmpty || password.isEmpty, "Needs TEST_RUNNER_TASKENI_EMAIL and TEST_RUNNER_TASKENI_PASSWORD")
        app = XCUIApplication()
        app.launchArguments = ["--ui-test", "--server-local"]
        // The notification prompt that follows the first link: allow it, so push registers.
        addUIInterruptionMonitor(withDescription: "Notifications") { alert in
            let allow = alert.buttons["Allow"]
            if allow.exists { allow.tap(); return true }
            return false
        }
    }

    /// Sign in inside the shell; the page links the device and Home shows. A relaunch stays signed in.
    func test1SignsInAndLinks() {
        app.launch()
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 30))
        // Already signed in (an earlier run): nothing to type.
        if web.secureTextFields.firstMatch.waitForExistence(timeout: 20) {
            let field = web.textFields.firstMatch
            field.tap()
            field.typeText(email)
            let secure = web.secureTextFields.firstMatch
            secure.tap()
            secure.typeText(password)
            shot("10-sign-in-filled")
            web.buttons["Sign in"].firstMatch.tap()
        }
        // Home (or the last board) replaces the sign-in page.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: web.secureTextFields.firstMatch)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 45), .completed, "Still on the sign-in page")
        sleep(4)
        app.tap() // lets the interruption monitor answer the notification prompt
        sleep(4)
        shot("11-signed-in")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 30))
        sleep(6)
        XCTAssertFalse(app.webViews.firstMatch.secureTextFields.firstMatch.exists, "Signed out after a relaunch")
        shot("12-relaunched")
    }

    /// A timer started in the web app shows as a Live Activity outside the app.
    /// Needs test1 first (signed in) and a task key (`TASKENI_TASK_KEY`).
    func test2TimerStartsLiveActivity() throws {
        let env = ProcessInfo.processInfo.environment
        let key = env["TASKENI_TASK_KEY"] ?? ""
        try XCTSkipIf(key.isEmpty, "Needs TEST_RUNNER_TASKENI_TASK_KEY")
        app.launch()
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 30))
        sleep(5)
        // The shell's own task link (notifications, Shortcuts): looks the key up over the API.
        app.open(URL(string: "taskeni://task?key=" + key)!)
        // A timer left running by an earlier run: stop it first.
        let running = web.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stop'")).firstMatch
        if running.waitForExistence(timeout: 5) { running.tap(); sleep(2) }
        let start = web.buttons["Start timer"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 20), "No Start timer button")
        start.tap()
        sleep(3)
        shot("20-timer-started")
        XCUIDevice.shared.press(.home)
        // The compact Dynamic Island shows only the timer, so this is checked on the screenshot
        // (and in the app's log: "Timer Live Activity started").
        sleep(6)
        shot("21-live-activity-home")
        // Stop it again from the web app; the activity ends with it.
        app.activate()
        let stop = web.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stop'")).firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 10), "No Stop button")
        stop.tap()
        sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(4)
        shot("22-live-activity-ended")
        app.activate()
    }

    /// The share extension's hand-off (`taskeni://add`) creates the task through the API and opens it.
    func test3SharedTaskIsAdded() {
        app.launch()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 30))
        sleep(5)
        let title = "Shared from Safari \(Int(Date().timeIntervalSince1970))"
        app.open(URL(string: "taskeni://add?title=" + title.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)!)
        // The task page shows the title as an editable button.
        let opened = app.webViews.firstMatch.descendants(matching: .any)[title].firstMatch
        XCTAssertTrue(opened.waitForExistence(timeout: 30), "The shared task didn't open")
        shot("30-shared-task")
    }

    /// Tapping a card on a board opens its task (on the Duo a slow simulator tap once only
    /// focused it; fixed in the web app). Needs `TASKENI_BOARD_PATH` and `TASKENI_TASK`.
    func test4CardTapOpensTask() throws {
        let env = ProcessInfo.processInfo.environment
        let board = env["TASKENI_BOARD_PATH"] ?? "", task = env["TASKENI_TASK"] ?? ""
        try XCTSkipIf(board.isEmpty || task.isEmpty, "Needs TEST_RUNNER_TASKENI_BOARD_PATH and TEST_RUNNER_TASKENI_TASK")
        app.launch()
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 30))
        sleep(5)
        app.open(URL(string: "taskeni://open?path=" + board.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)!)
        let card = web.staticTexts[task].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 30), "No task card \(task)")
        // Bring the cards above the floating tab bar, then tap the card's visible title.
        web.swipeUp()
        sleep(1)
        shot("41-board-before-tap")
        XCTAssertTrue(card.isHittable, "Task card \(task) isn't on screen")
        card.tap()
        sleep(2)
        shot("42-after-tap")
        let page = web.buttons.matching(NSPredicate(format: "label == 'Start timer' OR label BEGINSWITH 'Stop'")).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 15), "The card tap didn't open the task")
        shot("40-card-tap-opened")
    }

    /// A task's date picker stays inside the window's safe area (the iPhone Duo's side column).
    /// Needs `TASKENI_TASK_KEY`.
    func test5DatePickerStaysInSafeArea() throws {
        let key = ProcessInfo.processInfo.environment["TASKENI_TASK_KEY"] ?? ""
        try XCTSkipIf(key.isEmpty, "Needs TEST_RUNNER_TASKENI_TASK_KEY")
        app.launch()
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 30))
        sleep(5)
        app.open(URL(string: "taskeni://task?key=" + key)!)
        let row = web.staticTexts["Start date"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "No Start date row")
        row.tap()
        sleep(2)
        shot("50-date-picker")
        // The picker's days: the rightmost one must end inside the page's own area.
        let days = web.buttons.matching(NSPredicate(format: "label MATCHES '^[0-9]{1,2}$' OR label MATCHES '.*[0-9]{4}.*'"))
        let page = web.otherElements["main"].firstMatch
        if page.exists, days.count > 0 {
            let right = days.allElementsBoundByIndex.map { $0.frame.maxX }.max() ?? 0
            XCTAssertLessThanOrEqual(right, page.frame.maxX + 1, "The date picker reaches past the page into the side column")
        }
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
