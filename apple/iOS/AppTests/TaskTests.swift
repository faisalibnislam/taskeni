import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// A small workspace: two boards, two open tasks and a teammate.
@MainActor
enum TaskFixture {
    static func parts() -> ServerParts {
        func task(_ id: String, _ key: String, _ title: String, _ order: Int, _ more: Doc = [:]) -> JSONValue {
            var t: Doc = ["id": .string(id), "key": .string(key), "wsId": "ws", "boardId": "b", "listId": "l_todo", "order": .num(order), "title": .string(title),
                          "description": "Old text", "assigneeIds": .array([]), "labelIds": .array([]), "followers": .array([]), "checklists": .array([]), "attachments": .array([]),
                          "priority": "none", "done": false, "archived": false, "createdAt": .num(order), "createdBy": "me", "updatedAt": 1]
            for (k, v) in more { t[k] = v }
            return .object(t)
        }
        return ServerParts(
            boot: ["signedIn": true, "userId": "me", "currentWorkspaceId": "ws", "account": ["sessionStartedAt": 1], "myInvitations": [],
                   "users": ["me": ["id": "me", "name": "Dana Reyes"], "priya": ["id": "priya", "name": "Priya Shah"]],
                   "workspaces": ["ws": ["id": "ws", "name": "Team", "timezone": "UTC", "plan": "pro", "ownerId": "me", "memberIds": ["me", "priya"], "roles": ["me": "owner", "priya": "member"]]]],
            prefs: [:],
            core: ["boards": [
                ["id": "b", "wsId": "ws", "name": "Sprint", "visibility": "workspace", "memberIds": [], "archived": false, "completionListId": "l_done", "listOrder": ["l_todo", "l_doing", "l_done"],
                 "labels": [["id": "lb", "name": "Launch", "tone": "blue"]], "templates": [],
                 "fields": [["id": "cf", "name": "Points", "type": "number"], ["id": "rate", "name": "Rate", "type": "number"], ["id": "cost", "name": "Cost", "type": "formula", "expr": "{Points} * ({rate} + 1)"]]],
                ["id": "b2", "wsId": "ws", "name": "Marketing", "visibility": "workspace", "memberIds": [], "archived": false, "completionListId": "l_out", "listOrder": ["l_ideas", "l_out"],
                 "labels": [["id": "lb2", "name": "launch ", "tone": "teal"]], "fields": [], "templates": []]],
                "lists": [["id": "l_todo", "boardId": "b", "name": "To do", "archived": false], ["id": "l_doing", "boardId": "b", "name": "Doing", "archived": false], ["id": "l_done", "boardId": "b", "name": "Done", "archived": false],
                          ["id": "l_ideas", "boardId": "b2", "name": "Ideas", "archived": false], ["id": "l_out", "boardId": "b2", "name": "Published", "archived": false]],
                "series": [], "invitations": [], "categories": [], "stars": []],
            tasks: [task("t1", "TSK-1", "Write brief", 0, ["checklists": [["id": "cl", "title": "Steps", "items": [["id": "ci", "text": "Outline", "done": false]]]]]), task("t2", "TSK-2", "Review", 1)],
            comments: [], activity: [], notes: [], votes: [], placements: [], wsId: "ws")
    }

    static var state: AppState { Sync.buildState(parts()) }

    static func engine() -> Engine {
        Engine(http: KitClient(server: .localDev, deviceToken: "tk_test"), deploymentURL: "http://127.0.0.1:9",
               storage: FileManager.default.temporaryDirectory.appendingPathComponent("task-" + UUID().uuidString), demo: true, seed: parts())
    }
}

@MainActor
struct TaskRecurrenceTests {
    private func rule(_ d: Doc) -> Doc { d }

    // The cases of src/shared/core.test.ts.
    @Test func datesMatchTheWeb() {
        #expect(TaskRecurrence.occurrences(["freq": "weekly", "weekdays": [1, 3], "startDate": "2026-10-12", "end": ["type": "after", "count": 4]]) == ["2026-10-12", "2026-10-14", "2026-10-19", "2026-10-21"])
        #expect(TaskRecurrence.occurrences(["freq": "custom", "unit": "week", "interval": 2, "weekdays": [1], "startDate": "2026-10-12", "end": ["type": "after", "count": 3]]) == ["2026-10-12", "2026-10-26", "2026-11-09"])
        #expect(TaskRecurrence.occurrences(["freq": "weekdays", "startDate": "2026-10-16", "end": ["type": "on", "date": "2026-10-20"]]) == ["2026-10-16", "2026-10-19", "2026-10-20"])
        #expect(TaskRecurrence.occurrences(["freq": "daily", "startDate": "2026-12-30", "end": ["type": "never"]], max: 3) == ["2026-12-30", "2026-12-31", "2027-01-01"])
        #expect(TaskRecurrence.occurrences(["freq": "custom", "unit": "day", "interval": 3, "startDate": "2026-02-26"], max: 3) == ["2026-02-26", "2026-03-01", "2026-03-04"])
        // No weekdays ticked: the start date's own day.
        #expect(TaskRecurrence.occurrences(["freq": "weekly", "weekdays": [], "startDate": "2026-10-14"], max: 2) == ["2026-10-14", "2026-10-21"])
        #expect(TaskRecurrence.occurrences(["freq": "weekly", "startDate": "soon"]).isEmpty)
    }

    @Test func aMonthlyRuleLandsOnTheLastDayOfShortMonths() {
        let r: Doc = ["freq": "monthly", "monthDay": 31, "startDate": "2026-01-31", "end": ["type": "after", "count": 3]]
        #expect(TaskRecurrence.occurrences(r) == ["2026-01-31", "2026-02-28", "2026-03-31"])
        #expect(TaskRecurrence.isClamped(r, "2026-02-28"))
        #expect(!TaskRecurrence.isClamped(r, "2026-03-31"))
        #expect(TaskRecurrence.addMonthsClamped("2026-11-30", 3) == "2027-02-28")
        #expect(TaskRecurrence.addMonthsClamped("2026-01-15", -1) == "2025-12-15")
    }

    @Test func summariesReadLikeTheWeb() {
        #expect(TaskRecurrence.summary(nil) == "Does not repeat")
        #expect(TaskRecurrence.summary(["freq": "weekly", "weekdays": [3], "startDate": "2026-10-14"]) == "Weekly on Wed")
        #expect(TaskRecurrence.summary(["freq": "custom", "unit": "week", "interval": 2, "weekdays": [1], "startDate": "2026-10-12", "end": ["type": "after", "count": 12]]) == "Every 2 weeks on Mon, 12 times")
        #expect(TaskRecurrence.summary(["freq": "monthly", "startDate": "2026-10-14", "end": ["type": "on", "date": "2027-03-01"]]) == "Monthly on day 14, until Mar 1, 2027")
    }

    @Test func savingMakesASeriesWithTheTaskAsItsFirstOccurrence() throws {
        var s = TaskFixture.state
        s.tasks["t1"]?["dueDate"] = "2026-12-28"
        TaskRecurrence.save(&s, "t1", rule: ["freq": "weekly", "weekdays": [1], "startDate": "2026-12-28"])
        let t = try #require(s.tasks["t1"]), series = try #require(TaskRecurrence.series(s, of: t))
        #expect(t.str("occurrenceDate") == "2026-12-28")
        #expect(series.doc("generated").str("2026-12-28") == "t1")
        #expect(series.doc("template").string("title") == "Write brief")
        #expect(series.doc("template").docs("checklists").first?.docs("items").first == ["text": "Outline"])
        #expect(s.activity["t1"]?.last?.string("text") == "made this task recurring")
        // Saving again changes the same series.
        TaskRecurrence.save(&s, "t1", rule: ["freq": "daily", "startDate": "2026-12-28"])
        #expect(s.series.count == 1)
        #expect(s.series[series.id]?.doc("rule").string("freq") == "daily")
    }

    @Test func anEditIsForThisOneOrAllFollowing() throws {
        var s = TaskFixture.state
        TaskRecurrence.save(&s, "t1", rule: ["freq": "daily", "startDate": "2026-12-28"])
        let sid = try #require(s.tasks["t1"]?.str("seriesId"))
        TaskRecurrence.scopedPatch(&s, "t1", ["title": "Just today"], label: "renamed this task", future: false)
        #expect(s.series[sid]?.doc("template").string("title") == "Write brief")
        #expect(s.activity["t1"]?.last?.string("text") == "renamed this task (this occurrence)")
        TaskRecurrence.scopedPatch(&s, "t1", ["title": "From now on"], label: "renamed this task", future: true)
        #expect(s.series[sid]?.doc("template").string("title") == "From now on")
        #expect(s.tasks["t1"]?.string("title") == "From now on")
        TaskRecurrence.scopedPatch(&s, "t2", ["title": "Plain"], label: "renamed this task", future: nil)
        #expect(s.activity["t2"]?.last?.string("text") == "renamed this task")
    }

    @Test func reschedulingMovesOneOrTheSeriesAndKeepsTheLength() throws {
        var s = TaskFixture.state
        s.tasks["t1"]?["startDate"] = "2026-12-10"
        s.tasks["t1"]?["dueDate"] = "2026-12-12"
        TaskRecurrence.reschedule(&s, "t1", to: "2026-12-20", future: false)
        #expect(s.tasks["t1"]?.str("startDate") == "2026-12-20")
        #expect(s.tasks["t1"]?.str("dueDate") == "2026-12-22")
        TaskRecurrence.save(&s, "t2", rule: ["freq": "weekly", "weekdays": [1], "monthDay": 1, "startDate": "2026-12-28"])
        let sid = try #require(s.tasks["t2"]?.str("seriesId"))
        TaskRecurrence.reschedule(&s, "t2", to: "2026-12-31", future: true)
        #expect(s.series[sid]?.doc("rule")["weekdays"] == [4])
        #expect(s.series[sid]?.doc("rule").int("monthDay") == 31)
        #expect(s.tasks["t2"]?.str("dueDate") == "2026-12-31")
    }

    @Test func skippingTakesTheNextDateAndItsTask() throws {
        var s = TaskFixture.state
        TaskRecurrence.save(&s, "t1", rule: ["freq": "daily", "startDate": "2026-12-24"])
        let sid = try #require(s.tasks["t1"]?.str("seriesId"))
        s.tasks["next"] = ["id": "next", "boardId": "b", "listId": "l_todo", "title": "Write brief", "seriesId": .string(sid)]
        s.series[sid]?["generated"] = ["2026-12-24": "t1", "2026-12-25": "next"]
        #expect(TaskRecurrence.skipNext(&s, sid, today: "2026-12-24") == "2026-12-25")
        #expect(s.tasks["next"] == nil)
        #expect(TaskRecurrence.next(try #require(s.series[sid]), after: "2026-12-24") == "2026-12-26")
        s.series[sid]?["rule"] = ["freq": "daily", "startDate": "2026-12-24", "end": ["type": "after", "count": 1]]
        #expect(TaskRecurrence.skipNext(&s, sid, today: "2026-12-24") == nil)
        TaskRecurrence.detach(&s, "t1")
        #expect(TaskRecurrence.series(s, of: try #require(s.tasks["t1"])) == nil)
    }

    @Test func deletingAnOccurrenceSkipsItsDate() throws {
        var s = TaskFixture.state
        TaskRecurrence.save(&s, "t1", rule: ["freq": "daily", "startDate": "2026-12-24"])
        let sid = try #require(s.tasks["t1"]?.str("seriesId"))
        #expect(TaskOps.delete(&s, "t1"))
        #expect(s.series[sid]?.strings("skipped") == ["2026-12-24"])
        #expect(s.series[sid]?.doc("generated").isEmpty == true)
        #expect(!TaskOps.delete(&s, "t2"))
    }
}

@MainActor
struct TaskTimeTests {
    @Test func readsDurationsLikeTheWeb() {
        #expect(["45m", "1h 30m", "2h", "90", "1.5h", "1h30", "", "soon"].map(TaskNumbers.parseDuration) == [45, 90, 120, 90, 90, 60, 0, 0])
        #expect([0, 45, 60, 150, 72_000].map { TaskNumbers.fmtMins($0) } == ["0m", "45m", "1h", "2h 30m", "1,200h"])
    }

    @Test func aTimerLogsWhatItRan() {
        var s = TaskFixture.state
        let start = 1_000_000.0
        TaskOps.startTimer(&s, "t1", now: start)
        #expect(s.tasks["t1"]?.doc("timer").num("startedAt") == start)
        #expect(TaskOps.stopTimer(&s, "t1", now: start + 25.4 * 60_000) == 25)
        #expect(s.tasks["t1"]?["timer"] == .null)
        #expect(s.tasks["t1"].map(TaskNumbers.logged) == 25)
        #expect(s.activity["t1"]?.last?.string("text") == "logged 25m")
        // A few seconds still count as a minute, and there is nothing to stop twice.
        TaskOps.startTimer(&s, "t1", now: start)
        #expect(TaskOps.stopTimer(&s, "t1", now: start + 4000) == 1)
        #expect(TaskOps.stopTimer(&s, "t1", now: start) == nil)
    }

    @Test func startingElsewhereSavesTheRunningOne() {
        var s = TaskFixture.state
        s.tasks["t2"]?["timer"] = ["userId": "priya", "startedAt": 5]
        TaskOps.startTimer(&s, "t1", now: 0)
        TaskOps.startTimer(&s, "t2", now: 10 * 60_000)
        #expect(s.tasks["t1"]?["timer"] == .null)
        #expect(s.tasks["t1"].map(TaskNumbers.logged) == 10)
        #expect(s.tasks["t2"]?.doc("timer").str("userId") == "me")
    }

    @Test func entriesCanBeAddedMarkedAndRemoved() throws {
        var s = TaskFixture.state
        TaskOps.logTime(&s, "t1", minutes: 90)
        TaskOps.logTime(&s, "t1", minutes: 30)
        let first = try #require(s.tasks["t1"]?.docs("timeLogs").first)
        TaskOps.toggleBillable(&s, "t1", entry: first.id)
        #expect(s.tasks["t1"]?.docs("timeLogs").first?.bool("billable") == true)
        TaskOps.toggleBillable(&s, "t1", entry: first.id)
        #expect(s.tasks["t1"]?.docs("timeLogs").first?["billable"] == nil)
        TaskOps.removeTime(&s, "t1", entry: first.id)
        #expect(s.tasks["t1"].map(TaskNumbers.logged) == 30)
        TaskOps.setEstimate(&s, "t1", minutes: 240)
        #expect(s.tasks["t1"]?.num("estimate") == 240)
        TaskOps.setEstimate(&s, "t1", minutes: 0)
        #expect(s.tasks["t1"]?["estimate"] == .null)
    }

    @Test func subtasksAddUp() {
        let fields = TaskFixture.state.boards["b"]?.docs("fields") ?? []
        let r = TaskNumbers.rollup([
            ["estimate": 60, "timeLogs": [["minutes": 15], ["minutes": 5]], "custom": ["cf": 2, "rate": 4]],
            ["estimate": 30, "custom": ["cf": "3"]],
        ], fields: fields)
        #expect(r.estimate == 90 && r.logged == 20)
        #expect(r.fields["cf"] == 5 && r.counted["cf"] == 2)
        #expect(r.fields["cost"] == 10 && r.counted["cost"] == 1)
    }

    @Test func formulasWorkOutOrStayEmpty() {
        let v = { (e: String) in TaskFormula.parse(e).flatMap { TaskFormula.eval($0) { ["a": 6, "b": 0][$0] } } }
        #expect(v("{a} ÷ 4 − 0.5") == 1)
        #expect(v("-(2 + 3) × 2") == -10)
        #expect(v("{a} / {b}") == nil)
        #expect(v("{missing} + 1") == nil)
        #expect(TaskFormula.parse("2 +") == nil)
        #expect(TaskFormula.parse("(1") == nil)
        let loop: [Doc] = [["id": "x", "name": "X", "type": "formula", "expr": "{Y}"], ["id": "y", "name": "Y", "type": "formula", "expr": "{X}"]]
        #expect(TaskFormula.values(custom: [:], fields: loop).isEmpty)
    }

    /// The Live Activity's Stop button finds the running timer by its task's key.
    @Test func theLiveActivityStopsTheRightTimer() {
        var s = TaskFixture.state
        #expect(TaskTimerStop.running(s, "TSK-1") == nil)
        TaskOps.startTimer(&s, "t2")
        #expect(TaskTimerStop.running(s, "TSK-2") == "t2")
        s.tasks["t2"]?["key"] = ""
        #expect(TaskTimerStop.running(s, "") == "t2")
    }

    /// The button itself: the intent stops the timer in the store and the time is logged.
    @Test func theStopIntentLogsTheTime() async throws {
        let engine = TaskFixture.engine()
        engine.edit { TaskOps.startTimer(&$0, "t1", now: Clock.nowMs - 8 * 60_000) }
        let installed = TimerStopHandler.run
        defer { TimerStopHandler.run = installed }
        #expect(installed != nil, "the app installs it at launch")
        TimerStopHandler.run = { await TaskTimerStop.stop(taskKey: $0, engine: { engine }) }
        _ = try await StopTimerIntent(taskKey: "TSK-1").perform()
        #expect(engine.state.tasks["t1"].map(TaskNumbers.logged) == 8)
        #expect(engine.state.tasks["t1"].flatMap { TaskOps.timer($0, of: "me") } == nil)
    }
}

@MainActor
struct TaskOpsTests {
    @Test func completingMovesHereAndOnOtherBoards() {
        var s = TaskFixture.state
        #expect(TaskOps.place(&s, "t1", board: "b2", list: "l_ideas"))
        #expect(!TaskOps.place(&s, "t1", board: "b2", list: "l_ideas"), "once per board")
        #expect(!TaskOps.place(&s, "t1", board: "b", list: "l_doing"), "never on its home board")
        #expect(TaskOps.toggleDone(&s, "t1") == "Done")
        #expect(s.tasks["t1"]?.str("listId") == "l_done")
        #expect(TaskOps.placement(s, of: "t1", on: "b2")?.str("listId") == "l_out")
        #expect(TaskOps.toggleDone(&s, "t1") == nil)
        #expect(s.tasks["t1"]?.bool("done") == false)
    }

    @Test func movingToAnotherBoardMapsLabelsAndCopyingMakesANewTask() throws {
        var s = TaskFixture.state
        s.tasks["t1"]?["labelIds"] = ["lb"]
        let copy = try #require(TaskOps.copyToBoard(&s, "t1", board: "b2", list: "l_ideas"))
        #expect(s.tasks[copy]?.strings("labelIds") == ["lb2"])
        #expect(s.tasks["t1"]?.str("boardId") == "b")
        TaskOps.moveToBoard(&s, "t1", board: "b2", list: "l_ideas")
        #expect(s.tasks["t1"]?.str("boardId") == "b2" && s.tasks["t1"]?.strings("labelIds") == ["lb2"])
        #expect(s.tasks["t1"]?.string("key") == "TSK-1")
    }

    @Test func undoPutsBackAndKnowsWhenItIsStale() throws {
        let engine = TaskFixture.engine(), toasts = Toasts()
        let u = try #require(engine.undoable("Moved to Trash") { TaskOps.delete(&$0, "t1") })
        #expect(engine.state.tasks["t1"] == nil)
        #expect(u.isLatest(in: engine.state))
        engine.undo(u, toasts: toasts)
        #expect(engine.state.tasks["t1"]?.string("key") == "TSK-1")
        #expect(toasts.items.last?.title == "Undone: Moved to Trash")
        let p = try #require(engine.undoable("Priority") { TaskOps.patch(&$0, "t2", ["priority": "high"]) })
        engine.edit { $0.tasks["t2"]?["title"] = "Something else" }
        #expect(p.isLatest(in: engine.state))
        engine.edit { $0.tasks["t2"]?["priority"] = "low" }
        #expect(!p.isLatest(in: engine.state))
    }

    @Test func checklistsReactionsPinsVotesAndLabels() throws {
        var s = TaskFixture.state
        TaskOps.toggleItem(&s, "t1", "cl", "ci")
        #expect(s.activity["t1"]?.last?.string("text") == "checked \"Outline\"")
        TaskOps.editChecklist(&s, "t1", "cl") { $0["items"] = .docs($0.docs("items") + [["id": "x", "text": "Send", "done": false]]) }
        TaskOps.moveItem(&s, "t1", "cl", "x", by: -1)
        #expect(s.tasks["t1"]?.docs("checklists").first?.docs("items").map(\.id) == ["x", "ci"])
        #expect(TaskOps.addPin(&s, "t1", attachment: "f", x: 0.5, y: 0.25, "Too low, @Priya") == 1)
        #expect(TaskOps.addPin(&s, "t1", attachment: "f", x: 0.1, y: 0.1, "Again") == 2)
        #expect(s.notifications.contains { $0.str("userId") == "priya" && $0.str("kind") == "mention" })
        let c = try #require(s.comments["t1"]?.first)
        TaskOps.resolvePin(&s, "t1", c.id, true)
        #expect(s.comments["t1"]?.first?.doc("pin").bool("resolved") == true)
        TaskOps.toggleReaction(&s, "t1", c.id, "like")
        #expect(s.comments["t1"]?.first?.doc("reactions").strings("like") == ["me"])
        TaskOps.toggleReaction(&s, "t1", c.id, "like")
        #expect(s.comments["t1"]?.first?.doc("reactions").strings("like") == [])
        TaskOps.toggleVote(&s, "t1")
        #expect(s.votes["t1"] == nil, "votes are off on this board")
        s.boards["b"]?["votes"] = true
        TaskOps.toggleVote(&s, "t1")
        #expect(TaskOps.voteCount(s, "t1") == 1 && TaskOps.voters(s, "t1") == "Dana")
        let labels = s.boards["b"]?.docs("labels") ?? []
        #expect(TaskOps.labelProblem(" launch", labels) == "This board has that label")
        #expect(TaskOps.labelProblem("Due date", labels) == "“Due date” is already a task field")
        #expect(TaskOps.labelProblem("Launch", labels, selfId: "lb") == nil)
        #expect(TaskOps.nextLabelTone(labels) == "teal")
    }

    @Test func snoozeReadsTypedDates() {
        #expect(TaskOps.parseSnooze("2026-12-31", today: "2026-12-24") == "2026-12-31")
        #expect(TaskOps.parseSnooze("2026-12-24", today: "2026-12-24") == nil)
        #expect(TaskOps.parseSnooze("2026-02-31", today: "2026-01-01") == nil)
        #expect(TaskOps.parseSnooze("tomorrow", today: "2026-12-24") == "2026-12-25")
        #expect(TaskOps.parseSnooze("whenever", today: "2026-12-24") == nil)
        #expect(TaskOps.snoozePicks("2026-12-24").map(\.date) == ["2026-12-25", "2026-12-28", "2027-01-24"])
    }

    @Test func aChangeIsOnlyATeammatesWhenItIs() {
        let users: [String: Doc] = ["priya": ["name": "Priya Shah"]]
        #expect(TaskPage.whoChanged([["userId": "me"]], me: "me", waiting: false, users: users) == nil)
        #expect(TaskPage.whoChanged([], me: "me", waiting: true, users: users) == nil)
        #expect(TaskPage.whoChanged([["userId": "me"], ["userId": "priya"]], me: "me", waiting: true, users: users) == "Priya")
        #expect(TaskPage.whoChanged([], me: "me", waiting: false, users: users) == "A teammate")
    }

    @Test func mentionsCompleteWhereTheCaretIs() throws {
        let people: [Doc] = [["id": "a", "name": "Omar Haddad"], ["id": "b", "name": "Priya Shah"], ["id": "c", "name": "Sofia Prado"]]
        let m = try #require(TaskMention.at("Hi @pr and more", caret: 6))
        #expect(m == TaskMention(start: 3, query: "pr"))
        #expect(TaskMention.matches(people, "pr").map(\.id) == ["b", "c"])
        let r = m.inserting(people[1], into: "Hi @pr and more", caret: 6)
        #expect(r.text == "Hi @Priya  and more" && r.caret == 10)
        #expect(TaskMention.at("mail me@pr", caret: 10) == nil)
        #expect(TaskMention.at("@", caret: 1)?.query == "")
    }

    @Test func quickAddKeepsWhatYouSwitchOff() {
        let ctx = QuickAddContext(today: "2026-12-24", members: [QuickAddMember(id: "priya", name: "Priya Shah")], labels: [])
        let text = "Review launch email tomorrow 3pm @priya !high", p = QuickAdd.parse(text, context: ctx)
        let f = TaskQuickAdd.fields(text, p, ignoring: [])
        #expect(f.title == "Review launch email" && f.assignees == ["priya"] && f.priority == "high" && f.due == "2026-12-25" && f.time == "15:00")
        let off = Set(p.tokens.filter { $0.kind == .priority || $0.kind == .assignee }.map(TaskQuickAdd.key))
        let g = TaskQuickAdd.fields(text, p, ignoring: off)
        // The space before "!" goes, as on the web (applyTokens tidies punctuation).
        #expect(g.title == "Review launch email @priya!high" && g.assignees.isEmpty && g.priority == "none")
        #expect(TaskQuickAdd.fields("Plain", QuickAdd.parse("Plain", context: ctx), ignoring: [], due: "2027-01-01").due == "2027-01-01")
        #expect(TaskQuickAdd.lines("- One\n\n2) Two\n[x] Three") == ["One", "Two", "Three"])
        var s = TaskFixture.state
        let id = f.add(to: &s, board: "b", list: "l_todo")
        #expect(s.tasks[id]?.strings("followers") == ["me", "priya"])
        #expect(s.notifications.first?.str("userId") == "priya")
    }

    @Test func markdownReadsLikeTheWeb() {
        typealias M = TaskMarkdown
        #expect(M.parse("# Plan\nTwo **bold** words\n- [x] Done\n- [ ] Open\n  - nested") == [
            .heading(1, [.text("Plan")]), .paragraph([.text("Two "), .strong([.text("bold")]), .text(" words")]),
            .list(M.List(ordered: false, start: 1, items: [
                M.Item(checked: true, line: 2, children: [.text("Done")]),
                M.Item(checked: false, line: 3, children: [.text("Open")], lists: [M.List(ordered: false, start: 1, items: [M.Item(checked: nil, line: 4, children: [.text("nested")])])]),
            ])),
        ])
        #expect(M.inline("See TSK-12, @Priya and https://taskeni.app.", names: ["Priya"]) == [
            .text("See "), .taskKey("TSK-12"), .text(", "), .mention("@Priya"), .text(" and "), .autolink("https://taskeni.app", "https://taskeni.app"), .text("."),
        ])
        #expect(M.inline("[x](javascript:alert) a*b `c*d*`") == [.text("x"), .text(" a*b "), .code("c*d*")])
        #expect(M.inline("snake_case_name") == [.text("snake_case_name")])
        #expect(M.parse("> quoted\n\n```\ncode\n```\n---\n3. three") == [
            .quote([.paragraph([.text("quoted")])]), .code("code"), .rule, .list(M.List(ordered: true, start: 3, items: [M.Item(checked: nil, line: 6, children: [.text("three")])])),
        ])
        #expect(M.toggle("a\n- [ ] b", line: 1, checked: true) == "a\n- [x] b")
    }

    @Test func theBriefHasWhatTheWebPuts() {
        var s = TaskFixture.state
        s.tasks["t1"]?["priority"] = "high"
        s.comments["t1"] = [["id": "c", "authorId": "priya", "body": "On it", "createdAt": 0]]
        #expect(TaskOps.brief(s, "t1", url: "https://x/t") == "# TSK-1: Write brief\n\n- Board: Sprint → To do\n- Status: Open\n- Priority: High\n- Link: https://x/t\n\n## Description\nOld text\n\n## Steps\n- [ ] Outline\n\n## Recent comments\n**Priya Shah** (1970-01-01):\nOn it\n")
    }
}
