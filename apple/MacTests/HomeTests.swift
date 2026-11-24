import TaskeniKit
import XCTest
@testable import Taskeni

/// Home, My Tasks, Search, the command palette and Quick add: the rules behind the screens.
@MainActor
final class HomeTests: XCTestCase {
    private func task(_ id: String, _ title: String, board: String = "b1", boardName: String = "Alpha", due: String? = nil, priority: String = "none") -> TaskSummary {
        TaskSummary(id: id, key: "TSK-\(id)", title: title, board: boardName, boardId: board, priority: priority, dueDate: due)
    }

    private func home(overdue: [TaskSummary] = [], today: [TaskSummary] = [], upcoming: [TaskSummary] = [], later: [TaskSummary] = []) -> HomeData {
        HomeData(today: "2026-11-23", workspace: .init(id: "w", name: "W", role: "owner", plan: "free"),
                 me: .init(id: "u", name: "U", color: "gray", avatar: nil, email: "u@example.com"),
                 counts: .init(overdue: overdue.count, today: today.count, upcoming: upcoming.count, later: later.count, doneToday: 1, assignedDone: 4),
                 overdue: overdue, dueToday: today, upcoming: upcoming, later: later, boards: [], unread: 0)
    }

    // MARK: Home

    func testMinutesFormat() {
        XCTAssertEqual(HomeFormat.minutes(45), "45m")
        XCTAssertEqual(HomeFormat.minutes(120), "2h")
        XCTAssertEqual(HomeFormat.minutes(90), "1.5h")
    }

    func testColumnsByWidth() {
        XCTAssertEqual(HomeFormat.columns(width: 1200, accessibility: false), 3)
        XCTAssertEqual(HomeFormat.columns(width: 800, accessibility: false), 2)
        XCTAssertEqual(HomeFormat.columns(width: 500, accessibility: false), 1)
        XCTAssertEqual(HomeFormat.columns(width: 800, accessibility: true), 1)
    }

    func testYourTasksTabsLeaveOutDatedLaterTasks() {
        let h = home(overdue: [task("1", "a", due: "2026-11-20")], today: [task("2", "b", due: "2026-11-23")],
                     later: [task("3", "c", due: "2027-01-01"), task("4", "d")])
        XCTAssertEqual(HomeFormat.tasks(h, tab: "all").map(\.id), ["1", "2", "4"])
        XCTAssertEqual(HomeFormat.tasks(h, tab: "none").map(\.id), ["4"])
        XCTAssertEqual(HomeFormat.tasks(h, tab: "soon").map(\.id), ["2"])
    }

    func testDueLookPhrases() {
        XCTAssertEqual(HomeDueLook(task("1", "a", due: "2026-11-21"), today: "2026-11-23").chip, "Overdue · 2 days")
        XCTAssertEqual(HomeDueLook(task("1", "a", due: "2026-11-23"), today: "2026-11-23").chip, "Due today")
        XCTAssertEqual(HomeDueLook(task("1", "a", due: "2026-11-26"), today: "2026-11-23").chip, "Due in 3 days")
        XCTAssertEqual(HomeDueLook(task("1", "a"), today: "2026-11-23").chip, "No due date")
    }

    func testChunks() {
        XCTAssertEqual([1, 2, 3, 4, 5, 6, 7].homeChunks(3), [[1, 2, 3], [4, 5, 6], [7]])
        XCTAssertEqual([1, 2].homeChunks(0), [[1], [2]])
    }

    // MARK: My Tasks

    func testGroupsSkipEmptyAndSplitLater() {
        let h = home(overdue: [task("1", "a", due: "2026-11-20")], later: [task("3", "c", due: "2027-01-01"), task("4", "d")])
        let g = MyTasksModel.groups(h, board: "", priority: "", sort: "due")
        XCTAssertEqual(g.map(\.id), ["overdue", "later", "none"])
    }

    func testFiltersAndPrioritySortIsStable() {
        let h = home(today: [task("1", "a", priority: "low"), task("2", "b", board: "b2", priority: "urgent"),
                             task("3", "c", priority: "urgent"), task("4", "d", priority: "high")])
        XCTAssertEqual(MyTasksModel.groups(h, board: "", priority: "", sort: "priority")[0].tasks.map(\.id), ["2", "3", "4", "1"])
        XCTAssertEqual(MyTasksModel.groups(h, board: "b1", priority: "", sort: "due")[0].tasks.map(\.id), ["1", "3", "4"])
        XCTAssertEqual(MyTasksModel.groups(h, board: "", priority: "urgent", sort: "due")[0].tasks.map(\.id), ["2", "3"])
        XCTAssertTrue(MyTasksModel.groups(h, board: "nope", priority: "", sort: "due").isEmpty)
    }

    func testBoardSort() {
        let h = home(today: [task("1", "a", boardName: "Zed"), task("2", "b", boardName: "alpha"), task("3", "c", boardName: "Zed")])
        XCTAssertEqual(MyTasksModel.groups(h, board: "", priority: "", sort: "board")[0].tasks.map(\.id), ["2", "1", "3"])
    }

    // MARK: Search

    func testMergeKeepsCommentsAndDropsRepeats() {
        let a = task("1", "Launch brief"), b = task("2", "Other")
        let base = SearchResults(query: "launch", tasks: [a])
        let deep = [SearchHit(task: a, match: .description, snippet: "x", commentId: nil),
                    SearchHit(task: a, match: .comment, snippet: "y", commentId: "c1"),
                    SearchHit(task: b, match: .description, snippet: "z", commentId: nil)]
        let r = SearchEngine.merge(base, more: [a, b], deep: deep, limit: 40)
        XCTAssertEqual(r.tasks.map(\.id), ["1", "2"])
        // The description hit on a task already listed by title is dropped; comments stay.
        XCTAssertEqual(r.deep.map(\.id), ["1:c1"])
    }

    func testTaskKeyMatchesExactly() {
        let t = task("12", "Write the brief")
        XCTAssertTrue(SearchEngine.matches(t, q: "tsk-12", words: ["tsk-12"]))
        XCTAssertTrue(SearchEngine.matches(t, q: "write brief", words: ["write", "brief"]))
        XCTAssertFalse(SearchEngine.matches(t, q: "launch", words: ["launch"]))
    }

    func testHitDecodesServerShape() {
        let v: JSONValue = ["id": "t1", "key": "TSK-1", "title": "A", "board": "B", "board_id": "b", "list": "L", "list_id": "l",
                            "assignees": [], "priority": "none", "labels": [], "done": false, "match": "comment",
                            "snippet": "…hello…", "commentId": "c9"]
        let h = SearchEngine.hit(v)
        XCTAssertEqual(h?.task.key, "TSK-1")
        XCTAssertEqual(h?.match, .comment)
        XCTAssertEqual(h?.focus, "c-c9")
    }

    func testRecentSearches() {
        var raw = RecentSearches.adding("launch", to: "")
        raw = RecentSearches.adding("brief", to: raw)
        raw = RecentSearches.adding("Launch", to: raw)
        XCTAssertEqual(RecentSearches.list(raw), ["Launch", "brief"])
        XCTAssertEqual(RecentSearches.adding("a", to: raw), raw, "one letter isn't kept")
        for i in 0..<12 { raw = RecentSearches.adding("query \(i)", to: raw) }
        XCTAssertEqual(RecentSearches.list(raw).count, 8)
    }

    // MARK: Palette

    private func item(_ id: String, _ group: PaletteItem.Group, _ title: String, keywords: String = "") -> PaletteItem {
        PaletteItem(id: id, group: group, title: title, keywords: keywords) {}
    }

    func testWordStart() {
        XCTAssertTrue(PaletteModel.atWordStart("go dashboard", "dash"))
        XCTAssertTrue(PaletteModel.atWordStart("go dashboard", "go"))
        XCTAssertFalse(PaletteModel.atWordStart("go dashboard", "board"))
    }

    func testBeforeTypingRecentFirstThenActions() {
        let out = PaletteModel.items(query: " ", actions: [item("a", .actions, "Open Inbox")], recentSearches: [item("r", .recentSearches, "launch")],
                                     recent: [item("t", .recent, "Brief")], boards: [item("b", .boards, "Alpha")], people: [], tasks: [], smart: [], ask: nil)
        XCTAssertEqual(out.map(\.id), ["r", "t", "a"])
    }

    func testTypingFiltersAndKeepsAskLast() {
        let actions = [item("home", .actions, "Go to Home", keywords: "dashboard"), item("inbox", .actions, "Open Inbox")]
        let tasks = (0..<70).map { item("t\($0)", .tasks, "Task \($0)") }
        let out = PaletteModel.items(query: "dash", actions: actions, recentSearches: [], recent: [], boards: [item("b", .boards, "Dashboards")],
                                     people: [], tasks: tasks, smart: [], ask: item("ask", .keni, "Ask"))
        XCTAssertEqual(out.first?.id, "home")
        XCTAssertEqual(out[1].id, "b")
        XCTAssertEqual(out.count, PaletteModel.cap)
        XCTAssertEqual(out.last?.id, "ask")
    }

    func testMoveWrapsAndSkipsDisabled() {
        var undo = item("u", .actions, "Undo")
        undo.disabled = true
        let items = [item("a", .actions, "A"), undo, item("b", .actions, "B")]
        XCTAssertEqual(PaletteModel.move(0, by: 1, in: items), 2)
        XCTAssertEqual(PaletteModel.move(2, by: 1, in: items), 0)
        XCTAssertEqual(PaletteModel.move(0, by: -1, in: items), 2)
    }

    // MARK: Quick add

    func testKeepingAChipAsText() {
        let line = "Write brief tomorrow !high"
        let parsed = QuickAdd.parse(line, context: QuickAddContext(today: "2026-11-23"))
        let all = QuickAddModel.apply(line, parsed, ignored: [])
        XCTAssertEqual(all.title, "Write brief")
        XCTAssertEqual(all.dueDate, "2026-11-24")
        XCTAssertEqual(all.priority, .high)
        let date = parsed.tokens.first { $0.kind == .date }!
        let kept = QuickAddModel.apply(line, parsed, ignored: [QuickAddModel.key(date)])
        XCTAssertEqual(kept.title, "Write brief tomorrow")
        XCTAssertNil(kept.dueDate)
        XCTAssertEqual(kept.priority, .high)
    }

    func testPastedLinesDropBullets() {
        XCTAssertEqual(QuickAddModel.lines("- one\n\n* two\n3. three\n[ ] four\n• five"), ["one", "two", "three", "four", "five"])
        XCTAssertEqual(QuickAddModel.lines("single line"), ["single line"])
    }

    func testDraftsFromKeniNotes() {
        let v: JSONValue = ["tasks": [["title": "Book venue", "assigneeId": "u1", "dueDate": "2026-12-01", "priority": "high", "labelIds": ["l1"]],
                                      ["title": "  ", "assigneeId": nil, "dueDate": nil, "priority": "none", "labelIds": []]]]
        let d = QuickAddModel.drafts(fromNotes: v)
        XCTAssertEqual(d.count, 1)
        XCTAssertEqual(d[0].assigneeIds, ["u1"])
        let body = d[0].task(board: "b", list: "l")
        XCTAssertEqual(body.list, "l")
        XCTAssertEqual(body.priority, "high")
        XCTAssertEqual(body.labels, ["l1"])
    }
}
