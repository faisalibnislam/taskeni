import XCTest
@testable import Taskeni

/// Handoff activities match the Mac app's types and carry what the other device needs.
final class HandoffTests: XCTestCase {
    func testTaskActivityCarriesLinkAndIds() {
        let a = NSUserActivity(activityType: Handoff.taskType)
        let url = URL(string: "https://app.taskeni.app/b/b1/t/t1")!
        Handoff.describeTask(a, id: "t1", key: "TSK-12", title: "Write the launch brief", boardId: "b1", url: url)
        XCTAssertEqual(Handoff.taskType, "app.taskeni.task.view")
        XCTAssertEqual(a.title, "TSK-12 Write the launch brief")
        XCTAssertEqual(a.webpageURL, url)
        XCTAssertEqual(a.userInfo?["taskId"] as? String, "t1")
        XCTAssertEqual(a.userInfo?["boardId"] as? String, "b1")
        XCTAssertEqual(a.userInfo?["key"] as? String, "TSK-12")
        XCTAssertTrue(a.isEligibleForHandoff)
    }

    func testPageActivityCarriesLink() {
        let a = NSUserActivity(activityType: Handoff.pageType)
        let url = URL(string: "https://app.taskeni.app/b/b1")!
        Handoff.describePage(a, title: "Marketing", url: url)
        XCTAssertEqual(Handoff.pageType, "app.taskeni.page.view")
        XCTAssertEqual(a.title, "Marketing")
        XCTAssertEqual(a.webpageURL, url)
        XCTAssertTrue(a.isEligibleForHandoff)
    }

    func testDeclaredInInfoPlist() {
        let types = Bundle.main.object(forInfoDictionaryKey: "NSUserActivityTypes") as? [String] ?? []
        XCTAssertTrue(types.contains(Handoff.taskType))
        XCTAssertTrue(types.contains(Handoff.pageType))
    }
}
