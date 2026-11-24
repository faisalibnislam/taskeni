import XCTest

/// Board settings on sample data: the page list, General, Lists, Labels, Custom fields, Templates,
/// Automations (idle trigger, Nudge recipe), Members, Email, Votes, Guide and Archived items.
final class BoardSettingsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(page: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--section", "boardsettings"]
            + (page.map { ["--boardsettings-page", $0] } ?? [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func text(_ app: XCUIApplication, containing s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", s, s)).firstMatch
    }

    func testPagesListAndGeneral() {
        let app = launch()
        XCTAssertTrue(element(app, "boardsettings.name").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(element(app, "boardsettings.name").value as? String, "Marketing")
        for p in ["general", "lists", "labels", "fields", "templates", "guide", "members", "sharing", "requestForm", "email", "votes", "automations", "archived", "data"] {
            XCTAssertTrue(element(app, "boardsettings.page.\(p)").exists, "page \(p) in the list")
        }
        XCTAssertTrue(element(app, "boardsettings.visibility").exists)
        XCTAssertTrue(element(app, "boardsettings.category").exists)
        // Switching pages from the source list.
        element(app, "boardsettings.page.labels").click()
        XCTAssertTrue(element(app, "boardsettings.labels.add").waitForExistence(timeout: 5))
    }

    func testRenameBoard() {
        let app = launch()
        let name = element(app, "boardsettings.name")
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.click()
        name.typeKey("a", modifierFlags: .command)
        name.typeText("Growth Marketing")
        name.typeKey(.return, modifierFlags: [])
        // Back on General after another page, the field shows the saved name.
        element(app, "boardsettings.page.labels").click()
        XCTAssertTrue(element(app, "boardsettings.labels.add").waitForExistence(timeout: 5))
        element(app, "boardsettings.page.general").click()
        let again = element(app, "boardsettings.name")
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        XCTAssertEqual(again.value as? String, "Growth Marketing")
    }

    func testAddList() {
        let app = launch(page: "lists")
        let field = element(app, "boardsettings.lists.newName")
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        field.click()
        field.typeText("Review\r")
        XCTAssertTrue(element(app, "boardsettings.list.Review").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(text(app, containing: "Someday").exists, "archived list")
    }

    func testAddLabel() {
        let app = launch(page: "labels")
        let add = element(app, "boardsettings.labels.add")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.click()
        let name = element(app, "boardsettings.label.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Research")
        element(app, "boardsettings.sheet.save").click()
        XCTAssertTrue(text(app, containing: "Research").waitForExistence(timeout: 5))
    }

    func testAddCustomField() {
        let app = launch(page: "fields")
        let add = element(app, "boardsettings.fields.add")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "{Hours} * 85").exists, "formula shown")
        add.click()
        let name = element(app, "boardsettings.field.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Story points")
        element(app, "boardsettings.sheet.save").click()
        XCTAssertTrue(text(app, containing: "Story points").waitForExistence(timeout: 5))
    }

    func testAutomationsIdleTriggerAndNudgeRecipe() {
        let app = launch(page: "automations")
        XCTAssertTrue(text(app, containing: "sits in In progress for 3 days").waitForExistence(timeout: 10), app.debugDescription)
        let recipe = element(app, "boardsettings.recipe.Nudge stalled reviews")
        XCTAssertTrue(recipe.exists, "Nudge stalled reviews recipe")
        recipe.click()
        XCTAssertTrue(element(app, "boardsettings.rule.days").waitForExistence(timeout: 5), "days stepper for the idle trigger")
        XCTAssertTrue(text(app, containing: "for 3 days: notify assignees").exists)
        element(app, "boardsettings.sheet.save").click()
        XCTAssertTrue(text(app, containing: "Ran 0 times").waitForExistence(timeout: 5), app.debugDescription)
    }

    func testTemplatesAndGuide() {
        let app = launch(page: "templates")
        XCTAssertTrue(text(app, containing: "Campaign brief").waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "1 checklist · 2 subtasks · 1h 30m estimate").exists)
        element(app, "boardsettings.page.guide").click()
        XCTAssertTrue(text(app, containing: "What this board is for").waitForExistence(timeout: 5))
        element(app, "boardsettings.guide.edit").click()
        XCTAssertTrue(element(app, "boardsettings.guide.editor").waitForExistence(timeout: 5))
    }

    func testMembersEmailVotesAndArchived() {
        let app = launch(page: "members")
        XCTAssertTrue(text(app, containing: "Amara Cole").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(text(app, containing: "sam@client.example").exists, "pending invitation")
        XCTAssertTrue(element(app, "boardsettings.members.email").exists)
        element(app, "boardsettings.page.email").click()
        XCTAssertTrue(element(app, "boardsettings.email.copy").waitForExistence(timeout: 5))
        element(app, "boardsettings.page.votes").click()
        XCTAssertTrue(element(app, "boardsettings.votes.toggle").waitForExistence(timeout: 5))
        element(app, "boardsettings.page.archived").click()
        XCTAssertTrue(text(app, containing: "Old landing page test").waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "1 task comes back with it").exists)
    }

    func testSharingAndData() {
        let app = launch(page: "sharing")
        XCTAssertTrue(element(app, "boardsettings.share.create").waitForExistence(timeout: 10), app.debugDescription)
        element(app, "boardsettings.page.requestForm").click()
        XCTAssertTrue(element(app, "boardsettings.form.enabled").waitForExistence(timeout: 5), app.debugDescription)
        element(app, "boardsettings.page.data").click()
        XCTAssertTrue(element(app, "boardsettings.data.csv").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "boardsettings.data.import").exists)
    }
}
