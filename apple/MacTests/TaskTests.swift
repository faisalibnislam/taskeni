import TaskeniKit
import XCTest
@testable import Taskeni

/// The task's pure parts (recurrence, formulas, mentions, the brief) and the engine's local edits
/// on the sample workspace (writes go nowhere without a session).
@MainActor
final class TaskTests: XCTestCase {
    private let today = "2026-11-23" // a Monday

    // MARK: recurrence

    func testWeeklySummaryAndOccurrences() {
        var r = RecurrenceRule(startDate: "2026-11-23")
        r.freq = .weekly
        r.weekdays = [3, 1]
        XCTAssertEqual(r.summary, "Weekly on Mon, Wed")
        XCTAssertEqual(Array(r.occurrences(max: 4)), ["2026-11-23", "2026-11-25", "2026-11-30", "2026-12-02"])
    }

    func testCustomIntervalWithCount() {
        var r = RecurrenceRule(startDate: "2026-10-12")
        r.freq = .custom
        r.unit = "week"
        r.interval = 2
        r.weekdays = [1]
        r.end = .after
        r.endCount = 12
        XCTAssertEqual(r.summary, "Every 2 weeks on Mon, 12 times")
        XCTAssertEqual(r.occurrences(max: 100).count, 12)
        XCTAssertEqual(r.occurrences()[1], "2026-10-26")
    }

    func testMonthlyClampsToShortMonths() {
        var r = RecurrenceRule(startDate: "2026-01-31")
        r.freq = .monthly
        r.monthDay = 31
        let dates = r.occurrences(max: 3)
        XCTAssertEqual(dates, ["2026-01-31", "2026-02-28", "2026-03-31"])
        XCTAssertTrue(r.isClamped("2026-02-28"))
        XCTAssertFalse(r.isClamped("2026-03-31"))
    }

    func testWeekdaysSkipWeekendAndEndDate() {
        var r = RecurrenceRule(startDate: "2026-11-27") // Friday
        r.freq = .weekdays
        r.end = .on
        r.endDate = "2026-12-01"
        XCTAssertEqual(r.occurrences(), ["2026-11-27", "2026-11-30", "2026-12-01"])
    }

    func testRuleRoundTripsThroughJSON() {
        var r = RecurrenceRule(startDate: today)
        r.freq = .custom
        r.unit = "day"
        r.interval = 3
        r.end = .on
        r.endDate = "2027-01-01"
        let back = RecurrenceRule(r.json, fallbackStart: "2000-01-01")
        XCTAssertEqual(back, r)
    }

    // MARK: formulas, mentions

    func testFormula() {
        XCTAssertEqual(TaskFormula.evaluate("{Hours} * {Rate}", values: ["hours": 3, "rate": 40]), 120)
        XCTAssertEqual(TaskFormula.evaluate("({a} + 2) / 4", values: ["a": 6]), 2)
        XCTAssertEqual(TaskFormula.evaluate("-{a} − 1", values: ["a": 1]), -2)
        XCTAssertNil(TaskFormula.evaluate("{a} / 0", values: ["a": 1]))
        XCTAssertNil(TaskFormula.evaluate("{missing} + 1", values: [:]))
        XCTAssertNil(TaskFormula.evaluate("2 +", values: [:]))
    }

    func testMentions() {
        let people = [(id: "u1", name: "Priya Shah"), (id: "u2", name: "Marco Ruiz"), (id: "u3", name: "Maria Lopez")]
        XCTAssertEqual(Mentions.mentioned(in: "Thanks @priya and @Marco!", people: people), ["u1", "u2"])
        XCTAssertEqual(Mentions.mentioned(in: "email me@marcopolo.com", people: people), [])
        XCTAssertEqual(Mentions.query(in: "Hi @Ma"), "Ma")
        XCTAssertNil(Mentions.query(in: "mail@ex"))
        XCTAssertEqual(Mentions.matches("ma", in: people).map(\.id), ["u2", "u3"])
    }

    // MARK: the engine on sample data

    private func loaded() -> TaskEngine {
        let e = TaskEngine.shared
        e.meOverride = "u_priya"
        let d = TaskDemo.snapshot(today: today)
        e.apply(core: d.core, tasks: d.tasks, comments: d.comments, placements: d.placements)
        return e
    }

    func testSnapshotFindsTaskByKeyAndBuildsBoard() throws {
        let e = loaded()
        let t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertEqual(t.id, "t3")
        let b = try XCTUnwrap(e.board(t.boardId))
        XCTAssertEqual(b.lists.map(\.name), ["To do", "In progress", "Done"])
        XCTAssertEqual(e.subtasks(of: t.id).map(\.key), ["TSK-13", "TSK-14"])
        XCTAssertEqual(e.blockers(of: t).map(\.key), ["TSK-8"])
        XCTAssertEqual(e.placements(of: t.id).map(\.boardId), ["b_website"])
        XCTAssertEqual(e.comments(of: t.id).first?.reactions["like"]?.count, 2)
        XCTAssertEqual(e.seriesRule(t)?.rule.freq, .monthly)
    }

    func testDoneMovesToCompletionListAndBack() throws {
        let e = loaded()
        let t = try XCTUnwrap(e.task("TSK-12"))
        e.setDone(t, true)
        let done = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertTrue(done.done)
        XCTAssertEqual(done.listId, "l3")
        // Its card on the other board moves to that board's completion list too.
        XCTAssertEqual(e.placements(of: t.id).first?.listId, "w3")
        e.move(done, toList: "l1")
        let reopened = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertFalse(reopened.done)
        XCTAssertEqual(reopened.listId, "l1")
    }

    func testChecklistEdits() throws {
        let e = loaded()
        var t = try XCTUnwrap(e.task("TSK-12"))
        let item = try XCTUnwrap(t.checklists.first?.items.first)
        e.toggleItem(t, item)
        t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertEqual(t.checklists[0].items[0].done, !item.done)
        e.moveItem(t, item, by: 1)
        t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertEqual(t.checklists[0].items[1].id, item.id)
        e.addItem(t, to: t.checklists[0].id, text: "  Ship it  ")
        t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertEqual(t.checklists[0].items.last?.text, "Ship it")
        let id = e.addChecklist(t)
        t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertEqual(t.checklists.count, 2)
        e.renameChecklist(t, id, to: "QA")
        t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertEqual(t.checklists.last?.title, "QA")
        e.deleteChecklist(t, id)
        XCTAssertEqual(e.task("TSK-12")?.checklists.count, 1)
    }

    func testCommentsReactionsAndPins() throws {
        let e = loaded()
        let t = try XCTUnwrap(e.task("TSK-12"))
        let before = e.comments(of: t.id).count
        e.addComment(t, body: "Ready for review")
        XCTAssertEqual(e.comments(of: t.id).count, before + 1)
        let c = try XCTUnwrap(e.comments(of: t.id).first { $0.id == "cm2" })
        e.toggleReaction(c, "great")
        let reacted = try XCTUnwrap(e.comments(of: t.id).first { $0.id == "cm2" })
        XCTAssertEqual(reacted.reactions["great"]?.count, 1)
        let pinned = try XCTUnwrap(e.comments(of: t.id).first { $0.pin != nil })
        e.setPinResolved(pinned, true)
        XCTAssertEqual(e.comments(of: t.id).first { $0.id == pinned.id }?.pin?.resolved, true)
        e.deleteComment(reacted)
        XCTAssertNil(e.comments(of: t.id).first { $0.id == "cm2" })
    }

    func testTimeLogsKeepBillable() throws {
        let e = loaded()
        var t = try XCTUnwrap(e.task("TSK-12"))
        let log = try XCTUnwrap(t.timeLogs.first { $0.id == "tl2" })
        XCTAssertFalse(log.billable)
        e.toggleBillable(t, log)
        t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertTrue(t.timeLogs.first { $0.id == "tl2" }?.billable == true)
        XCTAssertTrue(t.timeLogs.first { $0.id == "tl1" }?.billable == true)
        e.setEstimate(t, minutes: 90)
        XCTAssertEqual(e.task("TSK-12")?.estimate, 90)
    }

    func testDependenciesAndSubtasks() throws {
        let e = loaded()
        var t = try XCTUnwrap(e.task("TSK-12"))
        let blocker = try XCTUnwrap(e.task("TSK-8"))
        e.removeBlocker(t, blocker)
        t = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertTrue(e.blockers(of: t).isEmpty)
        XCTAssertTrue(e.blockerCandidates(for: t).contains { $0.id == blocker.id })
        e.addSubtask(t, title: "Proofread")
        XCTAssertTrue(e.subtasks(of: t.id).contains { $0.title == "Proofread" })
    }

    func testBriefHasTheEssentials() throws {
        let e = loaded()
        let t = try XCTUnwrap(e.task("TSK-12"))
        let md = e.brief(t)
        XCTAssertTrue(md.hasPrefix("# TSK-12: Write the launch brief"))
        XCTAssertTrue(md.contains("- Board: Marketing → In progress"))
        XCTAssertTrue(md.contains("- Priority: Urgent"))
        XCTAssertTrue(md.contains("## Brief\n- [x] Audience and problem"))
        XCTAssertTrue(md.contains("- Blocked by: TSK-8 Final pricing decision"))
        XCTAssertTrue(md.contains("- Budget: 4,800") || md.contains("- Budget: 4800"))
    }

    func testSyncFieldsLeaveOutServerFieldsAndURLs() throws {
        let e = loaded()
        let t = try XCTUnwrap(e.task("TSK-12"))
        let f = t.syncFields
        XCTAssertNil(f["key"])
        XCTAssertNil(f["createdAt"])
        XCTAssertNil(f["prs"])
        XCTAssertEqual(f["boardId"], "b_marketing")
        XCTAssertTrue(f["attachments"]?.array.allSatisfy { $0["url"].isNull } ?? false)
    }

    // MARK: undo

    /// An undo manager of the test's own (no window), grouping by hand as the run loop would.
    private func undoManager(_ e: TaskEngine) -> UndoManager {
        let um = UndoManager()
        um.groupsByEvent = false
        e.undoManagerOverride = um
        addTeardownBlock { @MainActor in e.undoManagerOverride = nil }
        return um
    }

    private func step(_ um: UndoManager, _ body: () -> Void) {
        um.beginUndoGrouping()
        body()
        um.endUndoGrouping()
    }

    func testUndoAndRedoAPropertyEdit() throws {
        let e = loaded()
        let um = undoManager(e)
        let t = try XCTUnwrap(e.task("TSK-12"))
        let before = t.priority
        let next = before == "urgent" ? "low" : "urgent"
        step(um) { e.setPriority(t, next) }
        XCTAssertEqual(um.undoActionName, "Change Priority")
        um.undo()
        XCTAssertEqual(e.task("TSK-12")?.priority, before)
        XCTAssertEqual(um.redoActionName, "Change Priority")
        um.redo()
        XCTAssertEqual(e.task("TSK-12")?.priority, next)
        um.undo()
        XCTAssertEqual(e.task("TSK-12")?.priority, before)
    }

    /// Edits with an Undo toast name it (`undoName`: the toast puts it on ⌘Z) and don't register
    /// themselves too.
    func testMarkAsDoneUndoIsTheToasts() throws {
        let e = loaded()
        let um = undoManager(e)
        let t = try XCTUnwrap(e.task("TSK-12"))
        step(um) { e.setDone(t, true) }
        XCTAssertEqual(um.undoActionName, "", "the toast registers it, not the engine")
        let toast = try XCTUnwrap(e.lastToast)
        XCTAssertEqual(toast.undoName, "Mark as Done")
        try XCTUnwrap(toast.undo)()
        let back = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertFalse(back.done)
        XCTAssertEqual(back.listId, t.listId)
        // Reopening shows no Undo toast, so it goes on the stack itself.
        step(um) { e.setDone(back, true) }
        let done = try XCTUnwrap(e.task("TSK-12"))
        step(um) { e.setDone(done, false) }
        XCTAssertEqual(um.undoActionName, "Mark as Not Done")
    }

    func testTrashUndoIsTheToasts() throws {
        let e = loaded()
        let um = undoManager(e)
        let t = try XCTUnwrap(e.task("TSK-12"))
        step(um) { e.trash(t) }
        XCTAssertNil(e.task("TSK-12"))
        XCTAssertEqual(um.undoActionName, "")
        let toast = try XCTUnwrap(e.lastToast)
        XCTAssertEqual(toast.undoName, "Move to Trash")
        try XCTUnwrap(toast.undo)()
        XCTAssertNotNil(e.task("TSK-12"))
    }

    func testUndoDuplicateAndChecklistItem() throws {
        let e = loaded()
        let um = undoManager(e)
        let t = try XCTUnwrap(e.task("TSK-12"))
        let count = e.tasks.count
        step(um) { e.duplicate(t) }
        XCTAssertEqual(e.tasks.count, count + 1)
        let toast = try XCTUnwrap(AppState.shared.toast)
        XCTAssertEqual(toast.undoName, "Duplicate")
        try XCTUnwrap(toast.undo)()
        XCTAssertEqual(e.tasks.count, count)
        let items = t.checklists.first?.items.count ?? 0
        step(um) { e.addItem(t, to: t.checklists.first?.id, text: "Proofread") }
        XCTAssertEqual(e.task("TSK-12")?.checklists.first?.items.count, items + 1)
        XCTAssertEqual(um.undoActionName, "Add Item")
        um.undo()
        XCTAssertEqual(e.task("TSK-12")?.checklists.first?.items.count, items)
        um.redo()
        XCTAssertEqual(e.task("TSK-12")?.checklists.first?.items.count, items + 1)
    }

    func testMoveToBoardMapsLabelsByName() throws {
        let e = loaded()
        let t = try XCTUnwrap(e.task("TSK-12"))
        e.moveToBoard(t, board: "b_website", list: "w1")
        let moved = try XCTUnwrap(e.task("TSK-12"))
        XCTAssertEqual(moved.boardId, "b_website")
        // "Copy" exists on Website (wl2); "Launch" doesn't, so it's dropped.
        XCTAssertEqual(moved.labelIds, ["wl2"])
        // It no longer also shows on its new home.
        XCTAssertTrue(e.placements(of: t.id).isEmpty)
    }
}
