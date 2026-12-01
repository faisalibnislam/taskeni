import XCTest
import Sentry
@testable import Taskeni

/// Sentry must stay off without a DSN, and URLs must lose their query strings.
final class CrashReporterTests: XCTestCase {
    func testNoDSNMeansNoStart() {
        XCTAssertNil(CrashReporter.dsn(from: nil))
        XCTAssertNil(CrashReporter.dsn(from: [:]))
        XCTAssertNil(CrashReporter.dsn(from: ["SentryDSN": ""]))
        XCTAssertNil(CrashReporter.dsn(from: ["SentryDSN": "   "]))
        XCTAssertNil(CrashReporter.dsn(from: ["SentryDSN": "$(SENTRY_DSN)"]))
        // What an unescaped "https://…" in an xcconfig turns into.
        XCTAssertNil(CrashReporter.dsn(from: ["SentryDSN": "https:"]))
        XCTAssertNil(CrashReporter.dsn(from: ["SentryDSN": "https://o1.ingest.sentry.io/2"]))   // no key
        XCTAssertEqual(CrashReporter.dsn(from: ["SentryDSN": " https://abc@o1.ingest.sentry.io/2 "]),
                       "https://abc@o1.ingest.sentry.io/2")
    }

    func testThisBuildHasNoDSNAndDoesNotStart() {
        // The test host is built without SENTRY_DSN: the plist value is empty and start() is a no-op.
        XCTAssertNil(CrashReporter.dsn(from: Bundle.main.infoDictionary))
        XCTAssertFalse(CrashReporter.start())
        XCTAssertFalse(CrashReporter.isRunning)
        XCTAssertFalse(SentrySDK.isEnabled)
    }

    func testQueryStringsAreStripped() {
        XCTAssertEqual(CrashReporter.stripQuery("https://taskeni.app/api/x?token=tk_secret#frag"), "https://taskeni.app/api/x")
        XCTAssertEqual(CrashReporter.stripQuery("https://taskeni.app/inbox"), "https://taskeni.app/inbox")
        XCTAssertEqual(CrashReporter.stripQuery("not a url? really"), "not a url? really")
        XCTAssertEqual(CrashReporter.stripURLs(in: "GET https://a.example/p?k=1 failed"), "GET https://a.example/p failed")

        let crumb = Breadcrumb(level: .info, category: "http")
        crumb.message = "https://a.example/p?token=1"
        crumb.setData(value: "https://a.example/p?token=1", key: "url")
        crumb.setData(value: "token=1", key: "http.query")
        crumb.setData(value: 200, key: "status_code")
        let out = CrashReporter.scrub(crumb)
        XCTAssertEqual(out?.message, "https://a.example/p")
        XCTAssertEqual(out?.data?["url"] as? String, "https://a.example/p")
        XCTAssertNil(out?.data?["http.query"])
        XCTAssertEqual(out?.data?["status_code"] as? Int, 200)
    }

    func testEventLosesPersonalFields() {
        let event = Event(level: .error)
        let user = User(userId: "u1")
        user.email = "a@b.c"; user.username = "x"; user.name = "Name"; user.ipAddress = "1.2.3.4"
        event.user = user
        event.serverName = "Someone's Mac"
        event.context = ["device": ["name": "Someone's Mac", "model": "Mac"]]
        let out = CrashReporter.scrub(event)
        XCTAssertNil(out?.serverName)
        XCTAssertNil(out?.user?.email); XCTAssertNil(out?.user?.username)
        XCTAssertNil(out?.user?.name); XCTAssertNil(out?.user?.ipAddress)
        XCTAssertNil(out?.context?["device"]?["name"])
        XCTAssertEqual(out?.context?["device"]?["model"] as? String, "Mac")
    }
}
