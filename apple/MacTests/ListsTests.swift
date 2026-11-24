import AppKit
import TaskeniKit
import UniformTypeIdentifiers
import XCTest
@testable import Taskeni

/// My Tasks, Search, Inbox and Activity lists: caching, multiple selection, copying.
@MainActor
final class ListsTests: XCTestCase {
    private func task(_ id: String, board: String = "b1", priority: String = "none", due: String? = nil, done: Bool = false) -> TaskSummary {
        var t = TaskSummary(id: id, key: "TSK-\(id)", title: "Task \(id)", board: "Alpha", boardId: board, priority: priority, dueDate: due)
        t.done = done
        return t
    }

    private func home(today: [TaskSummary], later: [TaskSummary] = []) -> HomeData {
        HomeData(today: "2026-11-23", workspace: .init(id: "w", name: "W", role: "owner", plan: "free"),
                 me: .init(id: "u", name: "U", color: "gray", avatar: nil, email: "u@example.com"),
                 counts: .init(overdue: 0, today: today.count, upcoming: 0, later: later.count, doneToday: 0, assignedDone: 0),
                 overdue: [], dueToday: today, upcoming: [], later: later, boards: [], unread: 0)
    }

    // MARK: My Tasks

    func testMyTasksCacheRegroupsOnlyWhenInputsChange() {
        let cache = MyTasksModel.Cache()
        let h = home(today: [task("1", priority: "low"), task("2", priority: "urgent")])
        XCTAssertEqual(cache.groups(h, board: "", priority: "", sort: "due")[0].tasks.map(\.id), ["1", "2"])
        XCTAssertEqual(cache.groups(h, board: "", priority: "", sort: "priority")[0].tasks.map(\.id), ["2", "1"])
        let h2 = home(today: [task("1", priority: "low"), task("2", priority: "urgent"), task("3", priority: "high")])
        XCTAssertEqual(cache.groups(h2, board: "", priority: "", sort: "priority")[0].tasks.map(\.id), ["2", "3", "1"])
        XCTAssertEqual(cache.groups(h2, board: "", priority: "urgent", sort: "priority")[0].tasks.map(\.id), ["2"])
    }

    func testMyTasksSelectionResolvesInListOrder() {
        let h = home(today: [task("1"), task("2")], later: [task("3")])
        let groups = MyTasksModel.groups(h, board: "", priority: "", sort: "due")
        XCTAssertEqual(MyTasksView.tasks(["TSK-3", "TSK-1"], in: groups).map(\.id), ["1", "3"])
        XCTAssertEqual(MyTasksModel.all(h).map(\.id), ["1", "2", "3"])
    }

    func testListSelectionReadsCurrentTasks() {
        var tasks = [task("1"), task("2")]
        let selection = TaskListSelection()
        selection.source = { tasks }
        selection.refs = ["TSK-2", "TSK-9"]
        XCTAssertEqual(selection.tasks.map(\.id), ["2"])
        tasks[1].done = true
        XCTAssertEqual(selection.tasks.first?.done, true)
    }

    // MARK: Search

    func testSearchAllTasksKeepsOrderAndDropsRepeats() {
        let a = task("1"), b = task("2")
        let r = SearchResults(query: "x", tasks: [a], deep: [SearchHit(task: a, match: .comment, snippet: "", commentId: "c1"),
                                                             SearchHit(task: b, match: .description, snippet: "", commentId: nil)])
        XCTAssertEqual(r.allTasks.map(\.id), ["1", "2"])
    }

    // MARK: Copy

    func testCopyPutsEveryTaskOnThePasteboardAndAllLinesInTheFirstText() throws {
        let items = [TaskDragItem(id: "1", key: "TSK-1", title: "One", boardId: "b", url: URL(string: "https://taskeni.app/b/b/t/1")!),
                     TaskDragItem(id: "2", key: "TSK-2", title: "Two", boardId: "b", url: URL(string: "https://taskeni.app/b/b/t/2")!)]
        let providers = TaskCopy.providers(items)
        XCTAssertEqual(providers.count, 2)
        XCTAssertEqual(providers[0].registeredTypeIdentifiers,
                       [UTType.taskeniTask.identifier, UTType.url.identifier, UTType.utf8PlainText.identifier])
        let text = expectation(description: "text")
        providers[0].loadDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier) { data, _ in
            XCTAssertEqual(data.flatMap { String(data: $0, encoding: .utf8) }, TaskDragItem.text(items))
            text.fulfill()
        }
        let task = expectation(description: "task")
        providers[1].loadDataRepresentation(forTypeIdentifier: UTType.taskeniTask.identifier) { data, _ in
            XCTAssertEqual(data.flatMap { try? JSONDecoder().decode(TaskDragItem.self, from: $0) }, items[1])
            task.fulfill()
        }
        wait(for: [text, task], timeout: 2)
    }

    // MARK: Activity

    private func entry(_ id: String, at: Double, kind: String = "comment", user: String = "u1", board: String = "b1", title: String = "Launch") -> ActivityStore.Entry {
        ActivityStore.Entry(id: id, at: at, userId: user,
                            task: .init(id: "t" + id, key: "TSK-\(id)", title: title, boardId: board, assigneeIds: ["me"], followers: []),
                            kind: kind, body: "hello")
    }

    private func key(_ entries: [ActivityStore.Entry], board: String = "all", kinds: Set<String> = [], words: String = "") -> ActivityDerived.Key {
        ActivityDerived.Key(entries: entries, from: 0, to: 1e15, board: board, person: "all", scope: "all", me: "me",
                            kinds: kinds, words: words, names: ["b1": "Alpha"])
    }

    func testActivityFeedFiltersCountsAndIndexes() {
        let now = Date().timeIntervalSince1970 * 1000
        let entries = [entry("1", at: now, kind: "comment"), entry("2", at: now - 1000, kind: "done", board: "b2"),
                       entry("3", at: now - 2000, kind: "comment", title: "Budget")]
        let derived = ActivityDerived()
        let all = derived.feed(key(entries))
        XCTAssertEqual(all.list.count, 3)
        XCTAssertEqual(all.counts["comment"], 2)
        XCTAssertNotNil(all.byId["2"])
        XCTAssertEqual(derived.feed(key(entries, kinds: ["done"])).list.map(\.id), ["2"])
        // Counts are by kind before the kind filter, so the chips keep their numbers.
        XCTAssertEqual(derived.feed(key(entries, kinds: ["done"])).counts["comment"], 2)
        XCTAssertEqual(derived.feed(key(entries, board: "b1")).list.map(\.id), ["1", "3"])
        XCTAssertEqual(derived.feed(key(entries, words: "budget")).list.map(\.id), ["3"])
        XCTAssertEqual(derived.feed(key(entries, words: "alpha launch")).list.map(\.id), ["1"])
    }
}
