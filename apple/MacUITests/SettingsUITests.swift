import XCTest

/// Sign-in (the Debug welcome preview, nothing sent) and the Settings window, on sample data.
/// The menu bar and Workspace Settings have their own classes (SettingsMenuBarUITests,
/// SettingsWorkspaceUITests).
final class SettingsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES"] + extra
        app.launch()
        app.activate()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func labelled(_ app: XCUIApplication, _ s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR title == %@", s, s)).firstMatch
    }

    // MARK: sign-in

    func testSignInFormValidatesAndSwitchesModes() {
        let app = launch(["--welcome-preview"])
        let email = app.textFields["signIn.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.buttons["welcome.apple"].exists)
        XCTAssertTrue(app.buttons["welcome.google"].exists)
        let submit = app.buttons["signIn.submit"]
        XCTAssertFalse(submit.isEnabled, "Sign In waits for an email and password")

        email.click()
        email.typeText("priya@example.com")
        let password = app.secureTextFields["signIn.password"]
        password.click()
        password.typeText("secret")
        XCTAssertTrue(submit.isEnabled)

        element(app, "welcome.signUp").click()
        XCTAssertTrue(app.textFields["signIn.name"].waitForExistence(timeout: 5), "Create an Account asks for a name")
        element(app, "signIn.toSignIn").click()
        element(app, "signIn.forgot").click()
        XCTAssertFalse(app.secureTextFields["signIn.password"].waitForExistence(timeout: 2), "Reset asks only for the email")
        XCTAssertTrue(element(app, "signIn.back").exists)
    }

    func testTwoStepCodeStep() {
        let app = launch(["--welcome-step", "code"])
        XCTAssertTrue(app.textFields["signIn.code"].waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertFalse(app.buttons["signIn.continue"].isEnabled)
    }

    func testWorkspaceStepShowsInvitationsAndCreates() {
        let app = launch(["--welcome-step", "workspaces"])
        XCTAssertTrue(element(app, "signIn.workspace.ws_demo").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(element(app, "signIn.join.inv3").exists, "the invitation can be joined")
        app.buttons["signIn.newWorkspace"].click()
        let name = app.textFields["signIn.workspaceName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Priya's Team")
        XCTAssertTrue(app.buttons["signIn.continue"].isEnabled)
        app.buttons["Back"].click()
        XCTAssertTrue(element(app, "signIn.workspace.ws_demo").waitForExistence(timeout: 5))
    }

    // MARK: Settings window

    func testLinkOpensAccountPane() {
        let app = launch(["--section", "settings.profile"])
        let name = app.textFields["settings.profile.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertEqual(name.value as? String, "Priya Shah")
        XCTAssertTrue(app.buttons["settings.security.password"].exists)
        XCTAssertTrue(app.buttons["settings.signOut"].exists)
        XCTAssertTrue(app.buttons["settings.security.delete"].exists)
    }

    func testChangePasswordSheetValidates() {
        let app = launch(["--section", "settings.security"])
        let change = app.buttons["settings.security.password"]
        XCTAssertTrue(change.waitForExistence(timeout: 15), app.debugDescription)
        change.click()
        let save = app.sheets.buttons["Change Password"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(save.isEnabled)
        app.sheets.buttons["Cancel"].click()
        XCTAssertFalse(save.waitForExistence(timeout: 2))
    }

    /// Each pane opened directly (XCUITest's clicks on the Settings window's toolbar don't switch
    /// panes, though a real click does; the toolbar's buttons are checked instead).
    func testEachPaneShowsItsSettings() {
        var app = launch(["--section", "settings.root", "--settings-tab", "general"])
        XCTAssertTrue(element(app, "settings.general.dock").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(element(app, "settings.general.menuBar").exists)
        XCTAssertTrue(element(app, "settings.general.hotKeyRecorder").exists)
        XCTAssertTrue(element(app, "settings.general.defaultBoard").exists)
        XCTAssertTrue(element(app, "settings.general.startPage").exists)
        // Sparkle's settings (Debug: the updater never starts, so Check Now stays off).
        XCTAssertTrue(element(app, "settings.general.autoCheck").exists)
        XCTAssertTrue(element(app, "settings.general.autoDownload").exists)
        XCTAssertFalse(element(app, "settings.general.checkNow").isEnabled)
        for pane in ["General", "Account", "Notifications", "Appearance", "Shortcuts"] {
            XCTAssertTrue(app.toolbars.buttons[pane].exists, pane)
        }
        app.terminate()

        app = launch(["--section", "settings.notifications"])
        XCTAssertTrue(element(app, "settings.notify.assigned").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(element(app, "settings.notifications.email").exists)
        XCTAssertTrue(element(app, "settings.notifications.push").exists)
        app.terminate()

        app = launch(["--section", "settings.appearance"])
        let dark = element(app, "settings.appearance.dark")
        XCTAssertTrue(dark.waitForExistence(timeout: 15), app.debugDescription)
        dark.click()
        XCTAssertEqual(dark.value as? String, "Selected", app.debugDescription)
        element(app, "settings.appearance.system").click()
        app.terminate()

        app = launch(["--section", "settings.root", "--settings-tab", "shortcuts"])
        XCTAssertTrue(labelled(app, "Quick Add").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(labelled(app, "New Task").exists)
    }
}
