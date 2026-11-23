import TaskeniKit
import XCTest
@testable import Taskeni

/// The Mac Inbox's pure parts: @mention completion, list times, update lines and filters.
@MainActor
final class InboxTests: XCTestCase {
    private let people = [Person(id: "u1", name: "Marco Ruiz", color: "blue"), Person(id: "u2", name: "Maria Lopez", color: "teal"),
                          Person(id: "u3", name: "Priya Shah", color: "teal")]

    func testMentionQueryOnlyAtAWordStart() {
        XCTAssertEqual(MentionCompletion.query(in: "Thanks @Mar"), "Mar")
        XCTAssertEqual(MentionCompletion.query(in: "@"), "")
        XCTAssertNil(MentionCompletion.query(in: "mail me at a@b"))
        XCTAssertNil(MentionCompletion.query(in: "@Marco done"))
        XCTAssertNil(MentionCompletion.query(in: "no mention"))
    }

    func testMentionSuggestionsMatchFirstAndLastNames() {
        XCTAssertEqual(MentionCompletion.suggestions(for: "hi @mar", people: people).map(\.id), ["u1", "u2"])
        XCTAssertEqual(MentionCompletion.suggestions(for: "hi @shah", people: people).map(\.id), ["u3"])
        XCTAssertTrue(MentionCompletion.suggestions(for: "hi @zz", people: people).isEmpty)
        XCTAssertTrue(MentionCompletion.suggestions(for: "hi there", people: people).isEmpty)
    }

    func testMentionCompletesToTheFirstName() {
        XCTAssertEqual(MentionCompletion.complete("Thanks @Mar", with: people[0]), "Thanks @Marco ")
        XCTAssertEqual(MentionCompletion.complete("@p", with: people[2]), "@Priya ")
    }

    func testListTimes() {
        let now = Date()
        XCTAssertEqual(InboxTime.short(now.ms, now: now), now.formatted(date: .omitted, time: .shortened))
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        XCTAssertEqual(InboxTime.short(yesterday.ms, now: now), "Yesterday")
        let old = Calendar.current.date(byAdding: .day, value: -40, to: now)!
        XCTAssertTrue(InboxTime.short(old.ms, now: now).contains(old.formatted(.dateTime.month(.abbreviated))))
    }

    func testUpdateLines() {
        let task = NotificationItem.TaskRef(id: "t1", key: "TSK-1", title: "Brief", boardId: "b", board: "Marketing", done: false)
        let marco = Person(id: "u1", name: "Marco Ruiz", color: "blue")
        func item(_ kind: String, _ text: String = "x", task: NotificationItem.TaskRef? = task, comment: String? = nil) -> NotificationItem {
            NotificationItem(id: kind, kind: kind, text: text, at: 0, read: false, actor: marco, task: task,
                             comment: comment.map { .init(id: "c", body: $0) })
        }
        XCTAssertEqual(MacInboxActions.line(item("mention")), "Marco Ruiz mentioned you")
        XCTAssertEqual(MacInboxActions.line(item("reminder")), "Reminder for you")
        XCTAssertEqual(MacInboxActions.line(item("deadline", "due tomorrow")), "Due tomorrow")
        XCTAssertEqual(MacInboxActions.line(item("team", "joined the workspace", task: nil)), "Marco Ruiz joined the workspace")
        XCTAssertEqual(MacInboxActions.preview(item("comment", comment: "**Looks** good\nship it")), "Marco Ruiz commented: Looks good ship it")
    }

    func testFilterCounts() {
        var f = InboxFilters()
        XCTAssertTrue(f.isEmpty)
        f.kinds = ["comment"]
        XCTAssertEqual(f.popoverCount, 0)
        f.unreadOnly = true
        f.person = "u1"
        XCTAssertEqual(f.popoverCount, 2)
        XCTAssertFalse(f.isEmpty)
    }
}
