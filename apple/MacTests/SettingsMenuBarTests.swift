import TaskeniKit
import XCTest
@testable import Taskeni

/// The menu bar panel's logic: the timer title, due-day moves, Upcoming's days, counts and the
/// quick-add chips.
@MainActor
final class SettingsMenuBarTests: XCTestCase {
    private func task(_ id: String, due: String?, done: Bool = false) -> TaskSummary {
        var t = TaskSummary(id: id, key: "TSK-\(id)", title: "Task \(id)", board: "Marketing", boardId: "b_marketing")
        t.dueDate = due
        t.done = done
        return t
    }

    func testTimerTitle() {
        XCTAssertEqual(MenuBarModel.timerTitle(key: "TSK-12", elapsed: 12), "TSK-12 0:12")
        XCTAssertEqual(MenuBarModel.timerTitle(key: "TSK-12", elapsed: 42 * 60 + 7), "TSK-12 42:07")
        XCTAssertEqual(MenuBarModel.timerTitle(key: "TSK-12", elapsed: 3600 + 2 * 60 + 3), "TSK-12 1:02:03")
        XCTAssertEqual(MenuBarModel.timerTitle(key: "", elapsed: -5), "0:00")
    }

    func testDueDayMoves() {
        XCTAssertEqual(MenuDueDay.adding(1, to: "2026-11-30"), "2026-12-01")
        XCTAssertEqual(MenuDueDay.adding(-1, to: "2026-01-01"), "2025-12-31")
        // Monday 23 Nov 2026 → the next Monday; Wednesday → the coming Monday; Sunday → the next day.
        XCTAssertEqual(MenuDueDay.nextWeek(from: "2026-11-23"), "2026-11-30")
        XCTAssertEqual(MenuDueDay.nextWeek(from: "2026-11-25"), "2026-11-30")
        XCTAssertEqual(MenuDueDay.nextWeek(from: "2026-11-29"), "2026-11-30")
        XCTAssertEqual(MenuDueDay.name("2026-11-24", today: "2026-11-23"), String(localized: "Tomorrow"))
        XCTAssertEqual(MenuDueDay.name("2026-11-23", today: "2026-11-23"), String(localized: "Today"))
    }

    func testUpcomingKeepsTheNextSevenDaysByDay() {
        let tasks = [task("1", due: "2026-11-25"), task("2", due: "2026-11-24"), task("3", due: "2026-11-25"),
                     task("4", due: "2026-12-05"), task("5", due: "2026-11-23"), task("6", due: nil)]
        let days = MenuBarModel.upcomingDays(tasks, today: "2026-11-23")
        XCTAssertEqual(days.map(\.day), ["2026-11-24", "2026-11-25"])
        XCTAssertEqual(days[1].tasks.map(\.id), ["1", "3"])
    }

    func testOpenCountSkipsDone() {
        XCTAssertEqual(MenuBarModel.openCount([task("1", due: nil), task("2", due: nil, done: true)]), 1)
    }

    func testChipsKeepTheirIdentityWhileTyping() {
        let today = "2026-11-23"
        let a = QuickAdd.parse("Call Sam tomorrow !high", context: QuickAddContext(today: today)).tokens
        let b = QuickAdd.parse("Call Sam about the brief tomorrow !high", context: QuickAddContext(today: today)).tokens
        XCTAssertFalse(a.isEmpty)
        XCTAssertEqual(MenuQuickAddComposer.chips(a).map(\.id), MenuQuickAddComposer.chips(b).map(\.id))
    }

    func testInboxLine() {
        let marco = Person(id: "u_marco", name: "Marco Ruiz")
        let ref = NotificationItem.TaskRef(id: "t1", key: "TSK-1", title: "Brief", boardId: "b", board: "Marketing", done: false)
        let n = NotificationItem(id: "n1", kind: "mention", text: "mentioned you", at: 0, read: false, actor: marco, task: ref)
        XCTAssertEqual(MenuBarModel.line(n), String(localized: "Marco Ruiz mentioned you"))
    }

    /// Services › New Taskeni Task: selected text becomes a one-line title of at most 300 characters.
    func testServiceTextIsOneLine() {
        XCTAssertEqual(MacAppDelegate.serviceText("  Call Sam\n\ttomorrow   3pm \n"), "Call Sam tomorrow 3pm")
        XCTAssertEqual(MacAppDelegate.serviceText(" \n "), "")
        XCTAssertEqual(MacAppDelegate.serviceText(String(repeating: "a", count: 400)).count, 300)
    }

    /// A new tab names the window that asked for it, read when it's asked for (two quick requests
    /// can't swap hosts); a plain window names none.
    func testNewTabPlaceNamesItsHost() {
        XCTAssertNil(WindowPlace(board: "b1").tabHost)
        XCTAssertFalse(WindowPlace(board: "b1").asTab)
        let host = UUID()
        let tab = WindowPlace(task: "TSK-1", tabHost: host, tabIndex: 2)
        XCTAssertEqual(tab.tabHost, host)
        XCTAssertTrue(tab.asTab)
        let decoded = try? JSONDecoder().decode(WindowPlace.self, from: JSONEncoder().encode(tab))
        XCTAssertEqual(decoded, tab, "Places survive SwiftUI's value round trip")
    }
}
