import Foundation
import Testing
import TaskeniKit
@testable import TaskeniApp

/// Home, My tasks, Inbox, Activities and Search against the web demo's sample workspace. The expected
/// numbers were worked out by running the web app's own functions on the same snapshot.
@MainActor
struct WorkScreensTests {
    let s: AppState
    let today = T.todayISO()

    init() throws { s = Sync.buildState(try #require(DemoData.parts())) }

    private func titles(_ rows: [Doc]) -> [String] { rows.map { $0.string("title") } }

    // MARK: Home

    @Test func homeCountsMyTasks() {
        let d = HomeData(s)
        #expect(d.mineAll == 26 && d.mineDone == 16)
        #expect(d.pctLabel == "62%")
        #expect(d.overdueCount == 2 && d.soonCount == 7)
        #expect(titles(d.overdue) == ["Fix the password-reset redirect", "Pricing page FAQ"])
        #expect(d.list(tab: "all").count == 9)
        #expect(d.list(tab: "none").isEmpty)
        #expect(DueLook.chip(d.overdue[0]) == "Overdue · 2 days")
        #expect(DueLook.chip(d.upcoming[0]) == "Due today")
        #expect(DueLook.chip(d.upcoming[1]) == "Due in 1 day")
    }

    @Test func snoozedTasksLeaveTheDeckButStillCount() throws {
        var s = s
        let id = try #require(HomeData(s).overdue.first?.id)
        s.tasks[id]?["snoozedUntil"] = .string(T.addDays(today, 3))
        let d = HomeData(s)
        #expect(d.overdue.count == 1)
        #expect(d.overdueCount == 2)
        #expect(MyTasksModel(s, WorkUI.My()).open == 9)
    }

    @Test func myHomeCards() {
        let d = MineData(s)
        #expect(d.week.map(\.tasks.count) == [1, 4, 1, 1, 0, 0, 0])
        #expect(d.overdue.count == 2)
        #expect(d.blocking.isEmpty && d.review.isEmpty && d.follow.isEmpty)
        #expect(d.doneWeek.count == 10)
        #expect(d.versus == "above usual (0)")
        #expect(d.myBoards.map { $0.board.string("name") } == ["Content calendar", "Customer support", "Design studio", "Hiring pipeline", "Marketing campaigns", "Product launch"])
        #expect(d.myBoards.map(\.status) == ["attention", "attention", "good", "good", "good", "good"])
        #expect(d.myBoards[0].mineOpen == 5 && d.myBoards[0].mineOverdue == 1)
    }

    @Test func reviewListsAndTimes() {
        #expect(["In review", "Needs Approval", "QA", "Verify", "Testing"].allSatisfy(MineData.isReview))
        #expect(!["Done", "Aqua", "In progress"].contains(where: MineData.isReview))
        #expect([45, 60, 258, 318].map(MineData.fmtMin) == ["45m", "1h", "4.3h", "5.3h"])
    }

    @Test func trackRecordWords() {
        #expect(TrackBand.reason(["band": "new", "due": 2]) == "Only 2 due so far")
        #expect(TrackBand.reason(["band": "new", "due": 0]) == "Nothing due yet")
        #expect(TrackBand.reason(["band": "support", "due": 8, "onTime": 3, "overdueNow": 4]) == "38% on time · 4 overdue now")
        #expect(TrackBand.reason(["band": "great", "due": 10, "onTime": 10, "overdueNow": 0]) == "100% on time · nothing overdue")
    }

    // MARK: My tasks

    @Test func myTasksGroups() {
        let m = MyTasksModel(s, WorkUI.My())
        #expect(m.eyebrow == "Assigned to you across 6 boards")
        #expect(m.countLabel == "10 open · 16 completed")
        #expect(m.groups.map(\.title) == ["Overdue", "Today", "Upcoming", "Completed"])
        #expect(m.groups.map(\.count) == ["2", "1", "7", "16"])
        #expect(titles(m.groups[2].rows) == ["September product notes", "Empty states for Reports", "Senior engineer: portfolio review", "Launch post: native iPhone and iPad apps",
                                             "Launch email for the calendar view", "November newsletter", "Webinar: plan a quarter in a week"])
        #expect(titles(m.groups[3].rows).prefix(4) == ["October changelog", "Draft answers for plans and seats", "Launch-day support rota", "List the top ten questions from support"])
    }

    @Test func myTasksSortAndFilter() {
        var ui = WorkUI.My()
        ui.sort = "priority"
        #expect(titles(MyTasksModel(s, ui).groups[2].rows).last == "Empty states for Reports")
        #expect(titles(MyTasksModel(s, ui).groups[2].rows).first == "September product notes")
        ui.sort = "title"
        #expect(titles(MyTasksModel(s, ui).groups[2].rows).prefix(2) == ["Empty states for Reports", "Launch email for the calendar view"])
        ui.boards = T.visibleBoards(s, s.userId).filter { ["Design studio", "Content calendar"].contains($0.string("name")) }.map(\.id)
        #expect(MyTasksModel(s, ui).countLabel == "6 open · 11 completed")
        ui.priority = ["urgent"]
        #expect(titles(MyTasksModel(s, ui).groups.filter { $0.id != "Completed" }.flatMap(\.rows)) == ["Pricing page FAQ"])
    }

    @Test func myTasksAgenda() {
        let days = MyTasksModel(s, WorkUI.My()).agenda
        let want: [(Int, Int)] = [(-6, 3), (-5, 5), (-4, 6), (-3, 6), (-2, 8), (-1, 8), (0, 5), (1, 5), (2, 1), (3, 1)] + (7...14).map { ($0, 1) }
        #expect(days.map(\.id) == want.map { T.addDays(today, $0.0) })
        #expect(days.map(\.rows.count) == want.map(\.1))
        #expect(days[6].title == "Today · " + T.fmtLong(today))
        #expect(days[8].count == "1 task")
    }

    // MARK: Inbox

    @Test func inboxCardsAndCounts() {
        let m = InboxPageModel(s, WorkUI.Inbox())
        #expect(m.groups.compactMap { $0.task?.string("title") } == ["Pricing page FAQ", "Release checklist for v2.4"])
        #expect(m.unread == 1)
        #expect(m.counts == ["activity": 1, "bookmarks": 0, "mentions": 1, "assigned": 0, "archive": 0])
        #expect(m.people.map(\.label) == ["From anyone", "Amara Okafor", "Priya Nair"])
        #expect(m.boards.map(\.label) == ["All boards", "Content calendar", "Product launch"])
        let g = m.groups[0]
        #expect(InboxModel.line(g.items[0], task: g.task, in: s) == "Priya Nair mentioned you")
        #expect(InboxModel.comment(for: g.items[0], in: s)?.string("body") == "Support gets the seat question every week. Can we lead with it?")
        #expect(InboxModel.focus(m.groups[1].items[0], in: s) == "tf-assignees")
    }

    @Test func inboxFilters() {
        func count(_ change: (inout WorkUI.Inbox) -> Void) -> Int { var f = WorkUI.Inbox(); change(&f); return InboxPageModel(s, f).groups.count }
        #expect(count { $0.unread = true } == 1)
        #expect(count { $0.kinds = ["mention"] } == 1)
        #expect(count { $0.kinds = ["mention", "assigned"] } == 2)
        #expect(count { $0.kinds = ["nudge"] } == 0)
        #expect(count { $0.q = "seat question" } == 1)
        #expect(count { $0.q = "amara release" } == 1)
        #expect(count { $0.board = "b_show_3" } == 1)
        #expect(count { $0.tab = "archive" } == 0)
        var f = WorkUI.Inbox(); f.q = "x"; f.limit = 80; f.tab = "mentions"; f.clear()
        #expect(f.tab == "mentions" && f.q.isEmpty && f.limit == 40)
    }

    @Test func inboxGroupsOneCardPerTask() throws {
        var s = s
        let n = try #require(s.notifications.first { $0.str("kind") == "assigned" })
        for (i, kind) in ["comment", "deadline", "reminder"].enumerated() {
            var x = n
            x["id"] = .string("n_x\(i)"); x["kind"] = .string(kind); x["read"] = false; x["at"] = .number(Clock.nowMs + 86_400_000 + Double(i) * 1000); x["text"] = "is due tomorrow"
            s.notifications.append(x)
        }
        let g = InboxPageModel(s, WorkUI.Inbox()).groups[0]
        #expect(g.items.map { $0.string("kind") } == ["reminder", "deadline", "comment", "assigned"])
        #expect(InboxModel.line(g.items[0], task: g.task, in: s) == "Reminder for you")
        #expect(InboxModel.line(g.items[1], task: g.task, in: s) == "Is due tomorrow")
        s.prefs["notify"] = ["deadlines": false]
        #expect(InboxPageModel(s, WorkUI.Inbox()).groups[0].items.count == 3)
    }

    @Test func remindTimes() throws {
        let cal = Calendar.current
        let friday = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 10, minute: 7)))
        let t = InboxModel.remindTimes(now: friday)
        #expect(t.map(\.label) == ["Later today", "Tomorrow", "Next Monday"])
        let parts = t.map { cal.dateComponents([.day, .hour, .minute], from: Date(timeIntervalSince1970: $0.at / 1000)) }
        #expect(parts.map(\.day) == [25, 26, 28])
        #expect(parts.map(\.hour) == [13, 9, 9])
        #expect(parts[0].minute == 15)
        let late = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 22)))
        #expect(InboxModel.remindTimes(now: late).map(\.label) == ["Tomorrow", "Next Monday"])
        #expect(cal.component(.day, from: Date(timeIntervalSince1970: InboxModel.remindTimes(now: late)[1].at / 1000)) == 4)
    }

    // MARK: Activities

    private func entries(_ change: (inout ActivityFilter) -> Void = { _ in }) -> [ActivityModel.Entry] {
        var f = ActivityFilter(range: "custom")
        change(&f)
        let r = ActivityRange(f)
        return ActivityModel.entries(s, f, r, now: r.to)
    }

    @Test func activityCounts() {
        let all = entries()
        #expect(ActivityModel.counts(all) == ["done": 53, "comment": 2, "moved": 22])
        #expect(entries { $0.scope = "mine" }.count == 23)
        #expect(entries { $0.scope = "following" }.isEmpty)
        #expect(ActivityModel.counts(entries { $0.board = "b_show_3" }) == ["done": 9, "moved": 4])
        #expect(entries { $0.person = s.userId }.count == 19)
        let days = ActivityModel.days(all)
        #expect(days.count == 25)
        #expect(days.prefix(3).map(\.summary) == ["8 finished · 1 comment", "2 finished · 1 comment", "1 finished"])
        #expect(ActivityModel.search(all, "pricing comment", s).count == 2)
        #expect(ActivityModel.shown(days, limit: 10).map(\.rows.count) == [9, 1])
    }

    @Test func activityLines() {
        let p = ActivityModel.parse
        #expect(p("moved this from Requests to In progress") == .init(kind: "moved", from: "Requests", to: "In progress"))
        #expect(p("moved this to Done") == .init(kind: "moved", to: "Done"))
        #expect(p("completed this task by moving it to Done") == .init(kind: "done", to: "Done"))
        #expect(p("reopened this task") == .init(kind: "moved", label: "Reopened"))
        #expect(p("reopened this task by moving it to To do") == .init(kind: "moved", label: "Reopened", to: "To do"))
        #expect(p("moved the due date to 2026-11-08") == .init(kind: "due", due: "Nov 8"))
        #expect(p("cleared the due date") == .init(kind: "due", label: "Cleared the due date"))
        #expect(p("changed the assignees") == .init(kind: "assigned", label: "Changed who has it"))
        #expect(p("created this task") == .init(kind: "created", label: "Created"))
        #expect(p("archived this task") == .init(kind: "other", label: "Archived the task"))
        #expect(p("snoozed this until Nov 8, 2026") == .init(kind: "other", label: "Snoozed until Nov 8, 2026"))
    }

    @Test func activityBurstsAndRanges() {
        let at = Clock.nowMs
        func e(_ id: String, _ min: Double, _ kind: String = "moved", who: String = "u") -> ActivityModel.Entry {
            .init(id: id, at: T.fromISO("2026-12-10").timeIntervalSince1970 * 1000 + 12 * 3_600_000 - min * 60_000, userId: who, task: ["id": "t"], change: .init(kind: kind))
        }
        let rows = ActivityModel.days([e("a", 0), e("b", 10), e("c", 20, "comment"), e("d", 30), e("x", 40, who: "v"), e("f", 90)])[0].rows
        #expect(rows.map { $0.items.map(\.id) } == [["a", "b", "d"], ["c"], ["x"], ["f"]])
        #expect(at > 0)

        #expect(ActivityRange(ActivityFilter(), today: "2026-12-24").fromISO == "2026-12-01")
        #expect(ActivityRange(ActivityFilter(range: "year"), today: "2026-12-24").fromISO == "2026-01-01")
        let c = ActivityRange(ActivityFilter(range: "custom", from: "2026-12-20", to: "2026-12-02"), today: "2026-12-24")
        #expect([c.fromISO, c.toISO, c.label] == ["2026-12-02", "2026-12-20", "from Dec 2 to Dec 20"])
        #expect(c.to - c.from == 19 * 86_400_000)
    }

    @Test func activityFromTheServer() {
        let r = ActivityRange(ActivityFilter(range: "year"))
        let at = r.from + 5
        let remote: JSONValue = [
            "activity": [["id": "a1", "taskId": "old", "userId": "u", "text": "marked this complete", "at": .number(at)], ["id": "a2", "taskId": "gone", "text": "x", "at": .number(at)]],
            "comments": [["id": "c1", "taskId": "old", "authorId": "u", "body": "Hi", "createdAt": .number(at + 1)]],
            "tasks": [["id": "old", "title": "Old one", "key": "TSK-1", "boardId": "b_show_0", "assigneeIds": [], "followers": []]],
        ]
        #expect(ActivityModel.entries(s, ActivityFilter(range: "year"), r, remote: remote).map(\.text) == ["commented: Hi", "Finished"])
        #expect(ActivityModel.entries(s, ActivityFilter(range: "year"), r, remote: .some(.null)).isEmpty)
    }

    // MARK: Search

    @Test func searchFindsBoardsPeopleAndTasks() {
        func found(_ q: String) -> [String: Int] { Dictionary(uniqueKeysWithValues: SearchModel.local(s, q).map { ($0.title, $0.items.count) }) }
        #expect(found("pricing") == ["Tasks": 2])
        #expect(found("DESIGN")["Boards"] == 1)
        #expect(found("priya") == ["People": 1])
        #expect(found("tsk-270") == ["Tasks": 1])
        #expect(found("zzzz").isEmpty && found("  ").isEmpty)
        #expect(SearchModel.keyed(s, " tsk-270 ") == "t_show_0_0")
        #expect(SearchModel.keyed(s, "tsk-27") == nil)
        #expect(SearchModel.local(s, "pricing page faq").first?.items.first?.context.hasPrefix("Taskeni Team · Content calendar · Editing · due ") == true)
    }

    @Test func searchCommandsMatchWordStarts() {
        #expect(SearchModel.atWordStart("keni ai ask", "ask") && SearchModel.atWordStart("keni ai ask", "keni a"))
        #expect(!SearchModel.atWordStart("keni ai ask", "sk"))
        #expect(SearchModel.actions(s, "overdue").map(\.title) == ["Open Reports"])
        #expect(SearchModel.actions(s, "my").map(\.title) == ["Open My tasks"])
        #expect(SearchModel.actions(s, "").count == 8)
    }

    @Test func recentSearches() {
        #expect(SearchModel.pushRecent(["a", "B", "c"], "b") == ["b", "a", "c"])
        #expect(SearchModel.pushRecent(["1", "2", "3", "4", "5", "6"], "7") == ["7", "1", "2", "3", "4", "5"])
        var s = s
        s.prefs["recent"] = [["kind": "task", "id": "t_show_0_0"], ["kind": "board", "id": "b_show_3"], ["kind": "task", "id": "gone"]]
        #expect(SearchModel.lately(s, recents: ["faq"]).map { $0.items.map(\.title) } == [["faq", "Clear"], ["Pricing page FAQ", "Product launch"]])
    }

    @Test func serverMatchesSkipWhatIsListedAbove() {
        let hits: JSONValue = [
            ["id": "t_show_0_0", "title": "Pricing page FAQ", "match": "task", "board": "Content calendar", "snippet": "…"],
            ["id": "t_show_0_0", "title": "Pricing page FAQ", "match": "comment", "commentId": "c9", "board": "Content calendar", "snippet": "seat pricing"],
            ["id": "gone", "title": "Not mine", "match": "comment"],
        ]
        let g = SearchModel.deep(s, hits, "pricing")
        #expect(g?.items.count == 1)
        #expect(g?.items.first?.context == "TSK-270 · Content calendar · comment")
        #expect(g?.items.first?.target == .task("t_show_0_0", focus: "c-c9"))
    }
}

/// The task menu's commands on the sample workspace, each with its Undo.
@MainActor
struct WorkCommandTests {
    let engine: Engine
    let toasts = Toasts()
    let id = "t_show_0_0"

    init() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        engine = Engine(http: KitClient(server: .localDev, deviceToken: "none"), deploymentURL: "http://127.0.0.1:1", storage: dir, demo: true)
        await engine.start()
        try #require(engine.state.tasks[id] != nil)
    }

    private func undo() throws {
        let last = toasts.items.last { $0.actionLabel == "Undo" }
        let run = try #require(last?.action)
        run()
    }

    @Test func eachCommandUndoes() throws {
        let before = try #require(engine.state.tasks[id])
        let commands: [(String, () -> Void)] = [
            ("Task completed", { engine.workSetDone([id], true, toasts: toasts) }),
            ("Due date removed", { engine.workSetDue([id], nil, toasts: toasts) }),
            ("Priority set to low", { engine.workSetPriority([id], "low", toasts: toasts) }),
            ("Unassigned you", { engine.workAssignToMe([id], toasts: toasts) }),
            ("Task archived", { engine.workArchive([id], toasts: toasts) }),
            ("Moved to Trash", { engine.workTrash([id], toasts: toasts) }),
        ]
        for (title, run) in commands {
            run()
            #expect(toasts.items.last?.title == title)
            #expect(engine.state.tasks[id] != before)
            try undo()
            #expect(engine.state.tasks[id].map { JSONValue.same(.object($0), .object(before)) } == true, "\(title) wasn't undone")
        }
    }

    @Test func undoKeepsWhatOthersChangedSince() throws {
        engine.workSetPriority([id], "low", toasts: toasts)
        engine.edit { $0.tasks[id]?["title"] = "Renamed by someone else" }
        try undo()
        #expect(engine.state.tasks[id]?.string("title") == "Renamed by someone else")
        #expect(engine.state.tasks[id]?.string("priority") == "urgent")
    }

    @Test func movingToAnotherBoardKeepsLabelsByName() throws {
        let to = try #require(engine.state.boards["b_show_3"]), list = try #require(to.strings("listOrder").first)
        engine.workMoveToBoard([id], to.id, list, toasts: toasts)
        let t = try #require(engine.state.tasks[id])
        #expect(t.string("boardId") == to.id && t.string("listId") == list)
        #expect(Engine.workMapLabels(from: ["labels": [["id": "a", "name": " Docs"], ["id": "b", "name": "X"]]], to: ["labels": [["id": "z", "name": "docs"]]], ["a", "b"]) == ["z"])
        engine.workCopyToBoard([id], "b_show_0", try #require(engine.state.boards["b_show_0"]?.strings("listOrder").first), toasts: toasts)
        #expect(engine.state.tasks.values.count { $0.string("title") == "Pricing page FAQ" } == 2)
    }

    @Test func placingATask() throws {
        #expect(engine.workCanPlace)
        let list = try #require(engine.state.boards["b_show_3"]?.strings("listOrder").first)
        engine.workPlace([id], "b_show_3", list, toasts: toasts)
        #expect(engine.state.placements.count == 1)
        engine.workPlace([id], "b_show_3", list, toasts: toasts)
        #expect(engine.state.placements.count == 1)
        try undo()
        #expect(engine.state.placements.isEmpty)
    }

    @Test func inboxArchiveReadAndLike() throws {
        let g = try #require(InboxPageModel(engine.state, WorkUI.Inbox()).groups.first)
        engine.inboxArchive([g], back: false, toasts: toasts)
        #expect(InboxPageModel(engine.state, WorkUI.Inbox()).groups.count == 1)
        #expect(toasts.items.last?.title == "Archived")
        try undo()
        #expect(InboxPageModel(engine.state, WorkUI.Inbox()).unread == 1)
        engine.inboxMarkRead(g, true)
        #expect(InboxPageModel(engine.state, WorkUI.Inbox()).unread == 0)
        let c = try #require(engine.state.comments[id]?.first)
        engine.inboxToggleReaction(id, c.id)
        #expect(engine.state.comments[id]?.first?.doc("reactions").strings("like").contains(engine.state.userId) == true)
        engine.inboxToggleReaction(id, c.id)
        #expect(engine.state.comments[id]?.first?.doc("reactions").strings("like").contains(engine.state.userId) == false)
    }

    @Test func briefAndRecents() {
        let md = Engine.workBrief(engine.state, id)
        #expect(md.hasPrefix("# TSK-270: Pricing page FAQ\n\n- Board: Content calendar → Editing\n- Status: Open\n- Priority: Urgent"))
        #expect(md.contains("Link: https://app.taskeni.app/b/b_show_0/t/t_show_0_0"))
        engine.workRemember("task", id); engine.workRemember("board", "b_show_3"); engine.workRemember("task", id)
        #expect(engine.state.prefs.docs("recent").map(\.id) == [id, "b_show_3"])
    }

    @Test func snoozeDates() {
        #expect(WorkSnooze.picks("2026-12-24").map(\.date) == ["2026-12-25", "2026-12-28", "2027-01-24"])
        #expect(WorkSnooze.nextMonth("2026-01-31") == "2026-02-28")
        #expect(WorkSnooze.parse("2026-12-30", today: "2026-12-24") == "2026-12-30")
        #expect(WorkSnooze.parse("2026-12-24", today: "2026-12-24") == nil)
        #expect(WorkSnooze.parse("tomorrow", today: "2026-12-24") == "2026-12-25")
        #expect(WorkSnooze.parse("nonsense", today: "2026-12-24") == nil)
    }
}
