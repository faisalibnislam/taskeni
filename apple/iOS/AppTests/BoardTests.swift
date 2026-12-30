import Foundation
import Testing
import TaskeniKit
@testable import TaskeniApp

/// The boards' ported rules. Expected values come from the web's own tests (src/shared/*.test.ts) or
/// from running its functions on the same input.
@MainActor
struct BoardTests {
    let today = T.todayISO()

    private func task(_ id: String, _ more: Doc = [:]) -> Doc {
        var t: Doc = ["id": .string(id), "title": .string(id), "boardId": "b", "listId": "l", "priority": "none", "done": false, "archived": false,
                      "assigneeIds": [], "labelIds": [], "checklists": [], "custom": [:]]
        for (k, v) in more { t[k] = v }
        return t
    }

    private func ids(_ rows: [Doc]) -> [String] { rows.map(\.id) }

    // MARK: filters and sorting

    @Test func filtersPassLikeTheWeb() {
        var f = BoardFilters()
        #expect(f.isEmpty && f.pass(task("a"), today: today))
        f.q = " LAUNCH "
        #expect(f.pass(task("a", ["title": "The launch email"]), today: today))
        #expect(!f.pass(task("a", ["title": "Email"]), today: today))
        #expect(f.isEmpty) // a search isn't a filter

        f = BoardFilters(); f.assignees = ["u1"]; f.priority = ["high", "urgent"]
        #expect(f.pass(task("a", ["assigneeIds": ["u2", "u1"], "priority": "high"]), today: today))
        #expect(!f.pass(task("a", ["assigneeIds": ["u1"]]), today: today))
        #expect(!f.pass(task("a", ["priority": "high"]), today: today))

        f = BoardFilters(); f.due = "overdue"
        let late: JSONValue = .string(T.addDays(today, -1))
        #expect(f.pass(task("a", ["dueDate": late]), today: today))
        #expect(!f.pass(task("a", ["dueDate": late, "done": true]), today: today))
        #expect(!f.pass(task("a", ["dueDate": .string(today)]), today: today))
        f.due = "week"
        #expect(f.pass(task("a", ["dueDate": .string(T.addDays(today, 7))]), today: today))
        #expect(!f.pass(task("a", ["dueDate": .string(T.addDays(today, 8))]), today: today))
        #expect(!f.pass(task("a", ["dueDate": late]), today: today))
        f.due = "none"
        #expect(f.pass(task("a"), today: today) && !f.pass(task("a", ["dueDate": late]), today: today))

        f = BoardFilters(); f.done = "open"
        #expect(f.pass(task("a"), today: today) && !f.pass(task("a", ["done": true]), today: today))
    }

    @Test func filterChipsDropOneThingEach() {
        let board: Doc = ["id": "b", "labels": [["id": "x", "name": "Bug"]]]
        var f = BoardFilters(); f.assignees = ["u1"]; f.labels = ["x"]; f.due = "today"
        let chips = f.active(board: board, users: ["u1": ["id": "u1", "name": "Dana Fisk"]])
        #expect(chips.map(\.label) == ["Dana Fisk", "Bug", "Due: today"])
        #expect(chips[1].without.labels.isEmpty && chips[1].without.assignees == ["u1"])
    }

    @Test func sorting() {
        let rows = [task("a", ["priority": "low", "dueDate": "2026-03-02", "updatedAt": 5]), task("b", ["priority": "urgent", "updatedAt": 9]),
                    task("c", ["priority": "low", "dueDate": "2026-03-01", "updatedAt": 7]), task("d", ["dueDate": "2026-03-01", "dueTime": "09:00"])]
        #expect(ids(BoardSort.manual.sorted(rows, votes: [:])) == ["a", "b", "c", "d"])
        #expect(ids(BoardSort.due.sorted(rows, votes: [:])) == ["c", "d", "a", "b"])
        #expect(ids(BoardSort.priority.sorted(rows, votes: [:])) == ["b", "c", "a", "d"])
        #expect(ids(BoardSort.updated.sorted(rows, votes: [:])) == ["b", "c", "a", "d"])
        let votes: [String: Doc] = ["b": ["id": "b", "ids": ["u"], "pub": 2], "c": ["id": "c", "ids": ["u"], "pub": 0]]
        #expect(ids(BoardSort.byVotes([task("a"), task("c"), task("b"), task("d")], votes)) == ["b", "c", "a", "d"])
    }

    // MARK: swimlanes (lanes.test.ts)

    private let lanes: Doc = [
        "id": "b", "memberIds": ["u1", "u2"],
        "labels": [["id": "lb_a", "name": "Bug", "tone": "danger"], ["id": "lb_b", "name": "UX", "tone": "blue"]],
        "fields": [["id": "f_size", "name": "Size", "type": "select", "options": ["S", "M", "L"]], ["id": "f_n", "name": "Hours", "type": "number"]],
    ]

    @Test func laneChoicesAndKeys() {
        #expect(BoardLanes.choices(lanes).map(\.value) == ["none", "assignee", "priority", "label", "field:f_size"])
        #expect(BoardLanes.clean("field:f_size", lanes) == "field:f_size")
        #expect(["field:f_n", "field:gone", nil].allSatisfy { BoardLanes.clean($0, lanes) == "none" })
        #expect(BoardLanes.key(of: ["assigneeIds": ["u2", "u1"]], by: "assignee", lanes) == "u2")
        #expect(BoardLanes.key(of: ["assigneeIds": []], by: "assignee", lanes) == BoardLanes.none)
        #expect(BoardLanes.key(of: ["labelIds": ["gone", "lb_b", "lb_a"]], by: "label", lanes) == "lb_b")
        #expect(BoardLanes.key(of: [:], by: "priority", lanes) == "none")
        #expect(BoardLanes.key(of: ["custom": ["f_size": ""]], by: "field:f_size", lanes) == BoardLanes.none)
    }

    @Test func lanesListEveryValueThenTheRest() {
        let people: [String: Doc] = ["u1": ["id": "u1", "name": "Dana"], "u2": ["id": "u2", "name": "Priya"], "u3": ["id": "u3", "name": "Gus"]]
        let tasks: [Doc] = [["id": "1", "assigneeIds": ["u3"]], ["id": "2", "custom": ["f_size": "XL"]]]
        let names = { (by: String) in BoardLanes.lanes(by: by, lanes, tasks: tasks, users: people).map(\.name) }
        #expect(names("assignee") == ["Dana", "Priya", "Gus", "No assignee"])
        #expect(names("label") == ["Bug", "UX", "No label"])
        #expect(names("field:f_size") == ["S", "M", "L", "XL", "No Size"])
    }

    @Test func droppingInALaneChangesThatField() {
        let two: Doc = ["assigneeIds": ["u1", "u2"]]
        #expect(BoardLanes.change(two, by: "assignee", to: "u3", lanes) == ["assigneeIds": ["u3", "u2"]])
        #expect(BoardLanes.change(two, by: "assignee", to: "u2", lanes) == ["assigneeIds": ["u2"]])
        #expect(BoardLanes.change(["assigneeIds": ["u1"]], by: "assignee", to: "u1", lanes) == nil)
        #expect(BoardLanes.change(["labelIds": ["lb_a", "x"]], by: "label", to: "lb_b", lanes) == ["labelIds": ["lb_b", "x"]])
        #expect(BoardLanes.change(["custom": ["f_size": "S", "f_n": 2]], by: "field:f_size", to: "L", lanes) == ["custom": ["f_size": "L", "f_n": 2]])
        #expect(BoardLanes.change(["custom": ["f_size": "S"]], by: "field:f_size", to: BoardLanes.none, lanes) == ["custom": [:]])
    }

    @Test func aLaneSpotIsAColumnSpot() {
        // The cell shows a and c of the column a, b, c, d.
        #expect(BoardLanes.columnIndex(cell: ["a", "c"], siblings: ["a", "b", "c", "d"], at: 1) == 2)
        #expect(BoardLanes.columnIndex(cell: ["a", "c"], siblings: ["a", "b", "c", "d"], at: 2) == 3)
        #expect(BoardLanes.columnIndex(cell: ["a", "c"], siblings: ["a", "b", "c", "d"], at: 0) == 0)
        #expect(BoardLanes.columnIndex(cell: [], siblings: ["a", "b"], at: 0) == 2)
    }

    // MARK: calendar and timeline

    @Test func monthsAndWeeks() {
        #expect(BoardCal.addMonthsClamped("2026-01-31", 1) == "2026-02-28")
        #expect(BoardCal.addMonthsClamped("2028-01-31", 1) == "2028-02-29")
        #expect(BoardCal.addMonthsClamped("2026-12-15", 1) == "2027-01-15")
        #expect(BoardCal.addMonthsClamped("2026-01-15", -1) == "2025-12-15")
        #expect(BoardCal.daysBetween("2026-02-27", "2026-03-02") == 3)
        #expect(BoardCal.isISODate("2026-11-05") && !BoardCal.isISODate("2026-02-30") && !BoardCal.isISODate("soon"))
        let month = BoardCalendarModel(mode: .month, anchor: "2026-12-24", today: "2026-12-24", tasks: [], series: [])
        #expect(month.days.first?.iso == "2026-11-29" && month.days.count % 7 == 0)
        #expect(month.days.first?.outside == true && month.days.filter { !$0.outside }.count == 31)
        #expect(month.label == "December 2026" && month.step(1).hasPrefix("2027-01") && month.step(-1).hasPrefix("2026-11"))
        let week = BoardCalendarModel(mode: .week, anchor: "2026-12-24", today: "2026-12-24", tasks: [], series: [])
        #expect(week.days.map(\.iso) == (20...26).map { "2026-12-\($0)" })
        #expect(week.step(1) == "2026-12-31")
    }

    @Test func aTaskShowsOnEveryDayItSpans() {
        let t = task("a", ["startDate": "2026-12-22", "dueDate": "2026-12-24"]), u = task("b")
        let m = BoardCalendarModel(mode: .month, anchor: "2026-12-01", today: "2026-12-10", tasks: [t, u], series: [])
        #expect(m.days.filter { !$0.events.isEmpty }.map(\.iso) == ["2026-12-22", "2026-12-23", "2026-12-24"])
        #expect(ids(m.unscheduled) == ["b"])
    }

    @Test func repeatingRules() {
        let weekly: Doc = ["freq": "weekly", "interval": 1, "weekdays": [1, 3], "startDate": "2026-11-04", "end": ["type": "after", "count": 4]]
        #expect(BoardRecurrence.occurrences(weekly) == ["2026-11-04", "2026-11-09", "2026-11-11", "2026-11-16"])
        // Day 31 comes back after a short month.
        let monthly: Doc = ["freq": "monthly", "interval": 1, "monthDay": 31, "startDate": "2026-01-31", "end": ["type": "on", "date": "2026-04-30"]]
        #expect(BoardRecurrence.occurrences(monthly) == ["2026-01-31", "2026-02-28", "2026-03-31", "2026-04-30"])
    }

    @Test func timelineRows() {
        let rows = [task("in", ["startDate": "2026-12-18", "dueDate": "2026-12-20"]), task("cut", ["startDate": "2026-12-01", "dueDate": "2026-12-18"]),
                    task("late", ["dueDate": "2027-02-01"]), task("none"), task("done", ["dueDate": "2026-12-19", "done": true])]
        let m = BoardTimelineModel(tasks: rows, start: "2026-12-17", today: "2026-12-24")
        #expect(m.days.count == 28 && m.days.last == "2027-01-13")
        #expect(m.range == "Dec 17, 2026 – Jan 13, 2027")
        #expect(m.undated == 1)
        let by = Dictionary(uniqueKeysWithValues: m.rows.map { ($0.id, $0) })
        #expect(Set(by.keys) == ["in", "cut", "done"])
        #expect(by["in"]?.start == 1 && by["in"]?.length == 3 && by["in"]?.look == .overdue)
        #expect(by["cut"]?.start == 0 && by["cut"]?.length == 2)
        #expect(by["done"]?.look == .done)
        #expect(BoardTimelineModel.isWeekend("2026-12-19") && !BoardTimelineModel.isWeekend("2026-12-21"))
    }

    @Test func slidingABar() {
        #expect(BoardTimelineModel.slide(start: "2026-12-18", due: "2026-12-20", part: .all, days: -2) == ("2026-12-16", "2026-12-18"))
        #expect(BoardTimelineModel.slide(start: nil, due: "2026-12-20", part: .all, days: 1) == (nil, "2026-12-21"))
        #expect(BoardTimelineModel.slide(start: "2026-12-18", due: "2026-12-20", part: .end, days: 3) == ("2026-12-18", "2026-12-23"))
        // An end never passes the other.
        #expect(BoardTimelineModel.slide(start: "2026-12-18", due: "2026-12-20", part: .start, days: 9) == ("2026-12-20", "2026-12-20"))
        #expect(BoardTimelineModel.slide(start: "2026-12-18", due: "2026-12-20", part: .end, days: -9) == ("2026-12-18", "2026-12-18"))
    }

    @Test func idleTasks() {
        let now = 1_790_000_000_000.0, day = BoardStale.day, review: Doc = ["name": "Review", "staleDays": 5]
        #expect(BoardStale.chip(["listEnteredAt": .num(now - 9 * day)], review, now: now) == "9d in Review")
        #expect(BoardStale.chip(["listEnteredAt": .num(now - 4 * day)], review, now: now) == nil)
        #expect(BoardStale.chip(["listEnteredAt": .num(now - 9 * day), "done": true], review, now: now) == nil)
        #expect(!BoardStale.isUntouched(["updatedAt": .num(now - 6 * day)], 2, now: now))
        #expect(BoardStale.isUntouched(["updatedAt": .num(now - 8 * day)], 2, now: now))
        #expect(!BoardStale.isUntouched(["updatedAt": .num(now - 8 * day)], 10, now: now))
    }

    // MARK: numbers and formulas (formula.test.ts, numbers.test.ts)

    private func run(_ src: String, _ vals: [String: Double] = [:]) -> Double? {
        guard case .success(let p) = BoardFormula.parse(src) else { Issue.record("no parse: \(src)"); return nil }
        return BoardFormula.eval(p.ast) { vals[$0.lowercased()] }
    }

    @Test func formulas() {
        for (src, v) in [("1 + 2 * 3", 7), ("(1 + 2) * 3", 9), ("10 - 4 - 3", 3), ("12 / 3 / 2", 2), ("2 × 3 ÷ 4", 1.5), ("-2 * -(3 + 1)", 8), ("8 − 3", 5), (".5 + 1.", 1.5), ("0.1 + 0.2", 0.3)] {
            #expect(run(src) == v, "\(src)")
        }
        #expect(run("{Hours} * {Rate}", ["hours": 3, "rate": 50]) == 150)
        #expect(run("1 / 0") == nil && run("{Missing} + 1") == nil)
        for bad in ["", "1 +", "(1 + 2", "1 + 2)", "{Hours", "{}", "alert(1)", "1 ** 2", "2 ^ 3", "a.b", "1 2", String(repeating: "1+", count: 300) + "1", String(repeating: "(", count: 60) + "1" + String(repeating: ")", count: 60)] {
            guard case .failure = BoardFormula.parse(bad) else { Issue.record("parsed: \(bad.prefix(20))"); continue }
        }
    }

    private func field(_ id: String, _ name: String, _ type: String, _ expr: String? = nil) -> Doc {
        ["id": .string(id), "name": .string(name), "type": .string(type), "options": [], "expr": .from(expr)]
    }

    @Test func formulaProblemsAndChains() {
        let base = [field("h", "Hours", "number"), field("r", "Rate", "number"), field("s", "Stage", "select")]
        #expect(BoardFormula.problem(field("c", "Cost", "formula", "{Hours} * {Rate}"), base) == nil)
        #expect(BoardFormula.problem(field("c", "Cost", "formula", "{Hourz} * 2"), base)?.contains("no field called Hourz") == true)
        #expect(BoardFormula.problem(field("c", "Cost", "formula", "{Stage} * 2"), base)?.contains("isn’t a number field") == true)
        let loop = base + [field("a", "A", "formula", "{B} + 1"), field("b", "B", "formula", "{C} * 2"), field("c", "C", "formula", "{Hours}")]
        #expect(BoardFormula.problem(field("c", "C", "formula", "{A} + {Hours}"), loop)?.contains("loop: C → A → B → C") == true)
        let chain = Array(base.prefix(2)) + [field("c", "Cost", "formula", "{Hours} * {Rate}"), field("t", "With tax", "formula", "{Cost} * 1.2")]
        #expect(BoardFormula.compute(["h": 2, "r": 50], chain) == ["c": 100, "t": 120])
        #expect(BoardFormula.compute([:], [field("a", "A", "formula", "{B} + 1"), field("b", "B", "formula", "{A} + 1")]).isEmpty)
    }

    @Test func totals() {
        let fields = [field("pts", "Points", "number"), field("rate", "Rate", "number"), field("cost", "Cost", "formula", "{Points} * {Rate}"), field("stage", "Stage", "select")]
        let tasks: [Doc] = [["estimate": 60, "timeLogs": [["minutes": 30], ["minutes": 15]], "custom": ["pts": 3, "rate": 10]],
                            ["estimate": .null, "timeLogs": [], "custom": ["pts": 5]], ["estimate": 120, "custom": [:]]]
        #expect(BoardNumbers.sources(fields).map(\.value) == ["estimate", "logged", "field:pts", "field:rate", "field:cost"])
        let sum = { (src: String, op: String) in BoardNumbers.aggregate(tasks, src, op, fields) }
        #expect(sum("estimate", "sum") == (180, 2) && sum("estimate", "avg") == (90, 2) && sum("logged", "sum") == (45, 1))
        #expect(sum("field:pts", "avg") == (4, 2) && sum("field:cost", "sum") == (30, 1))
        #expect([0, 45, 90, 120, 62.6, 72000].map { BoardNumbers.minutes($0) } == ["0m", "45m", "1h 30m", "2h", "1h 3m", "1,200h"])
        #expect(BoardNumbers.number(1234.567) == "1,234.57" && BoardNumbers.format(nil, "field:pts") == "—")
    }

    // MARK: guide and labels (guide.test.ts)

    @Test func theGuideShowsOncePerVersion() {
        #expect(BoardGuideText.hash("  ") == "" && BoardGuideText.hash("Hello") == BoardGuideText.hash("  Hello\n") && BoardGuideText.hash("Hello") != BoardGuideText.hash("Hello!"))
        #expect(!BoardGuideText.shouldShow("", seen: [:], board: "b") && BoardGuideText.shouldShow("Rules", seen: [:], board: "b"))
        #expect(!BoardGuideText.shouldShow("Rules", seen: ["b": .string(BoardGuideText.hash("Rules"))], board: "b"))
        let board: Doc = ["listOrder": ["l2", "l1", "gone", "l3"], "completionListId": "l3", "labels": [["id": "a", "name": "Bug", "tone": "red"], ["id": "b", "name": " "]]]
        let lists: [String: Doc] = ["l1": ["id": "l1", "name": "Doing", "wipLimit": 3, "staleDays": 1], "l2": ["id": "l2", "name": "To do"], "l3": ["id": "l3", "name": "Done", "staleDays": 5]]
        let legend = BoardGuideText.legend(board, lists)
        #expect(legend.columns.map(\.notes) == [[], ["limit 3 tasks", "flags tasks idle for more than 1 day"], ["tasks moved here are done", "flags tasks idle for more than 5 days"]])
        #expect(legend.labels.map(\.id) == ["a"])
    }

    // MARK: files

    @Test func csvFieldsAndRoundTrip() {
        for (v, want) in [("a,b", "\"a,b\""), ("say \"hi\"", "\"say \"\"hi\"\"\""), (" lead", "\" lead\""), ("plain text", "plain text"), ("=SUM(A1:A2)", "'=SUM(A1:A2)"), ("+1 555", "'+1 555"), ("-12.75", "-12.75"), ("-1-1", "'-1-1")] {
            #expect(BoardCSV.field(v) == want)
        }
        #expect(BoardCSV.text([["a", "b"], ["c", "d"]]) == "\u{FEFF}a,b\r\nc,d\r\n")
        let rows = [["Title", "Notes"], ["He said \"go\"", "a,b,c"], ["two\nlines", ""]]
        #expect(BoardCSV.parse(BoardCSV.text(rows)) == rows)
    }

    @Test func csvBecomesTasks() {
        let board: Doc = ["id": "b1", "name": "Launch", "listOrder": ["l2", "l1"], "labels": [["id": "lb1", "name": "Bug"]]]
        let lists: [Doc] = [["id": "l2", "name": "To do", "boardId": "b1"], ["id": "l1", "name": "Doing", "boardId": "b1"]]
        let users: [Doc] = [["id": "u1", "name": "Ada Lovelace", "email": "ada@example.com"]]
        let r = BoardCSV.drafts("Title,List,Due,Assignee,Labels,Priority\r\nWrite copy,doing,2026-03-04,Ada Lovelace,bug,High\r\nPlain,,,,,\r\n", board: board, lists: lists, users: users)
        #expect(r.drafts.map(\.title) == ["Write copy", "Plain"])
        #expect(r.drafts[0].listId == "l1" && r.drafts[0].dueDate == "2026-03-04" && r.drafts[0].assigneeIds == ["u1"] && r.drafts[0].labelIds == ["lb1"] && r.drafts[0].priority == "high")
        #expect(r.drafts[1].listId == "l2")
    }

    @Test func trelloImportMatchesTheWeb() throws {
        let members: [Doc] = [("u-me", "me@taskeni.app", "Me Myself"), ("u-fox", "fox@fbi.gov", "F. Mulder"), ("u-walter", "ws@fbi.gov", "Walter Skinner"), ("u-dana", "dana@fbi.gov", "Dana Scully")]
            .map { ["id": .string($0.0), "email": .string($0.1), "name": .string($0.2)] }
        let cases = try JSONDecoder().decode(JSONValue.self, from: Data(boardTrelloFixture.utf8)).array
        #expect(cases.count == 3)
        for c in cases {
            let name = Comment(rawValue: c["name"].string ?? ""), want = c["want"].object
            let r = try BoardTrello.map(c["source"], ws: "ws1", me: "u-me", members: members, today: "2026-04-01", now: 1_790_000_000_000)
            let board = try #require(r.boards.first)
            let list = { (id: String) in r.lists.first { $0.id == id }?.string("name") ?? "?" }
            let label = { (id: String) in board.docs("labels").first { $0.id == id }?.string("name") ?? "?" }
            #expect(board.string("name") == want.string("board") && board.string("description") == want.string("description"), name)
            #expect(board.strings("listOrder").map(list) == want.strings("lists") && list(board.string("completionListId")) == want.string("completion"), name)
            #expect(board.docs("labels").map { $0.string("name") + "|" + $0.string("tone") } == want.strings("labels"), name)
            #expect(r.summary == want.string("summary"), name)
            let tasks = want.docs("tasks")
            #expect(r.tasks.count == tasks.count, name)
            for (t, w) in zip(r.tasks, tasks) {
                let at = Comment(rawValue: w.string("title"))
                #expect(t.string("title") == w.string("title") && list(t.string("listId")) == w.string("list") && t.int("order") == w.int("order"), at)
                #expect(t.string("description") == w.string("description"), at)
                #expect(t.bool("done") == w.bool("done") && t.bool("archived") == w.bool("archived") && (t.str("dueDate") != nil) == w.bool("dated"), at)
                #expect(t.strings("assigneeIds") == w.strings("people") && t.strings("labelIds").map(label) == w.strings("labels"), at)
                #expect(t.docs("checklists").map { c in c.string("title") + ": " + c.docs("items").map { ($0.bool("done") ? "[x] " : "[ ] ") + $0.string("text") }.joined(separator: ", ") } == w.strings("checklists"), at)
            }
        }
        #expect(throws: BoardImportError.self) { try BoardTrello.map(["foo": 1], ws: "w", me: "u", members: [], today: today) }
    }

    // MARK: the store

    private func engine() async -> Engine {
        let e = Engine(http: KitClient(server: ServerConfig.localDev, deviceToken: "tk_x"), deploymentURL: "http://127.0.0.1:9",
                       storage: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), demo: true)
        await e.start()
        return e
    }

    private let demo = "b_show_0"
    private func column(_ e: Engine, _ i: Int) -> (id: String, tasks: [String]) {
        let l = e.state.boards[demo]!.strings("listOrder")[i]
        return (l, Engine.boardColumn(e.state, l).map(\.id))
    }

    @Test func movingWithinAndBetweenLists() async {
        let e = await engine(), a = column(e, 0), b = column(e, 1)
        e.moveTask(a.tasks[0], to: a.id, index: 2)
        #expect(column(e, 0).tasks == [a.tasks[1], a.tasks[2], a.tasks[0], a.tasks[3]])
        e.moveTask(a.tasks[0], to: b.id, index: 1)
        #expect(column(e, 1).tasks == [b.tasks[0], a.tasks[0]] + b.tasks.dropFirst())
        #expect(column(e, 0).tasks.count == 3)
        #expect(e.state.tasks[a.tasks[0]]?.string("listId") == b.id)
    }

    @Test func theCompletionListCompletesAndReopens() async throws {
        let e = await engine(), a = column(e, 0), toasts = Toasts()
        let done = try #require(e.state.boards[demo]?.str("completionListId"))
        e.moveTask(a.tasks[0], to: done, index: 0, toasts: toasts)
        #expect(e.state.tasks[a.tasks[0]]?.bool("done") == true && toasts.items.last?.title == "Task completed")
        e.moveTask(a.tasks[0], to: a.id, index: 0, toasts: toasts)
        #expect(e.state.tasks[a.tasks[0]]?.bool("done") == false && toasts.items.last?.title == "Task reopened")
    }

    @Test func aLaneMoveChangesTheTaskToo() async {
        let e = await engine(), a = column(e, 0), b = column(e, 1)
        e.setLanes(board: demo, ["by": "priority"])
        #expect(Engine.laneBy(e.state, e.state.boards[demo]) == "priority")
        e.moveTask(a.tasks[0], to: b.id, lane: "urgent", cell: [], at: 0)
        #expect(e.state.tasks[a.tasks[0]]?.string("priority") == "urgent" && e.state.tasks[a.tasks[0]]?.string("listId") == b.id)
    }

    @Test func oneTaskOnTwoBoards() async throws {
        let e = await engine(), id = column(e, 0).tasks[0], toasts = Toasts()
        let other = try #require(e.state.boards["b_show_1"]), lists = other.strings("listOrder")
        let home = e.state.tasks[id]?.string("listId")
        e.workPlace([id], other.id, lists[0], toasts: toasts)
        #expect(Engine.boardColumn(e.state, lists[0]).contains { $0.id == id && $0.str("_placement") != nil })
        e.moveTask(id, to: lists[1], index: 0)
        #expect(Engine.boardColumn(e.state, lists[1]).first?.id == id)
        #expect(e.state.tasks[id]?.string("listId") == home) // its home board doesn't change
        let p = try #require(Engine.placement(e.state, of: id, on: other.id))
        e.unplace(p.id, toasts: toasts)
        #expect(Engine.placement(e.state, of: id, on: other.id) == nil && e.state.tasks[id] != nil)
    }

    @Test func bulkEditsUndo() async throws {
        let e = await engine(), picked = Array(column(e, 0).tasks.prefix(2)), toasts = Toasts(), before = e.state.tasks
        let same = { picked.allSatisfy { id in ["listId", "priority", "done", "archived", "dueDate", "assigneeIds"].allSatisfy { (e.state.tasks[id]?[$0] ?? .null) == (before[id]?[$0] ?? .null) } } }
        let edits: [(String, () -> Void)] = [
            ("priority", { e.workSetPriority(picked, "urgent", toasts: toasts) }), ("done", { e.workSetDone(picked, true, toasts: toasts) }),
            ("due", { e.workSetDue(picked, T.addDays(today, 40), toasts: toasts) }), ("move", { e.workMoveToList(picked, column(e, 2).id, toasts: toasts) }),
            ("archive", { e.workArchive(picked, toasts: toasts) }), ("trash", { e.workTrash(picked, toasts: toasts) }),
        ]
        for (name, run) in edits {
            run()
            #expect(!same(), "\(name) did nothing")
            let undo = try #require(toasts.items.last?.action)
            undo()
            #expect(same(), "undo \(name)")
        }
    }

    @Test func newTasksGoLastAndListsReorder() async {
        let e = await engine(), a = column(e, 0)
        let id = e.addTask(board: demo, list: a.id, title: "New")
        #expect(column(e, 0).tasks == a.tasks + [id])
        #expect(Engine.listOrder(["a", "b", "c"], moving: "a", onto: "b") == ["b", "a", "c"])
        #expect(Engine.listOrder(["a", "b", "c"], moving: "a", onto: "c") == ["b", "c", "a"])
        #expect(Engine.listOrder(["a", "b", "c"], moving: "c", onto: "a") == ["c", "a", "b"])
    }

    @Test func archivingAListUndoesInPlace() async throws {
        let e = await engine(), toasts = Toasts(), order = e.state.boards[demo]!.strings("listOrder"), a = column(e, 1)
        e.archiveList(a.id, toasts: toasts)
        #expect(e.state.boards[demo]?.strings("listOrder").contains(a.id) == false && e.state.tasks[a.tasks[0]]?.bool("archived") == true)
        let undo = try #require(toasts.items.last?.action)
        undo()
        #expect(e.state.boards[demo]?.strings("listOrder") == order && column(e, 1).tasks == a.tasks)
    }

    @Test func aCopiedBoardAndAnExportComeBackWhole() async throws {
        let e = await engine(), n = Engine.boardTasks(e.state, demo).count
        let timed = try #require(Engine.boardTasks(e.state, demo).first).id
        e.edit { s in
            s.tasks[timed]?["timeLogs"] = .array([["id": "tl1", "userId": "u1", "minutes": 30, "at": 1]])
            s.tasks[timed]?["timer"] = ["userId": "u1", "startedAt": 1]
        }
        let copy = e.duplicateBoard(demo, withTasks: true)
        // Hours stay on the original, so they aren't counted twice.
        #expect(e.state.tasks[timed]?.docs("timeLogs").count == 1)
        #expect(Engine.boardTasks(e.state, copy).allSatisfy { $0.docs("timeLogs").isEmpty && ($0["timer"] ?? .null) == .null })
        let before = Set(e.state.tasks.keys)
        e.workDuplicate(timed, toasts: Toasts())
        let made = try #require(e.state.tasks.values.first { !before.contains($0.id) })
        #expect(made.docs("timeLogs").isEmpty && (made["timer"] ?? .null) == .null)
        e.edit { $0.tasks[made.id] = nil }
        #expect(e.state.boards[copy]?.string("name") == "Content calendar (copy)")
        #expect(Engine.boardTasks(e.state, copy).count == n)
        let file = BoardTaskeniFile.export(e.state, board: demo)
        #expect(BoardTaskeniFile.isFile(file))
        let r = try BoardTaskeniFile.map(file, ws: e.state.boards[demo]!.string("wsId"), me: e.state.userId, members: Array(e.state.users.values), today: today, keepFiles: true, pro: true)
        #expect(r.boards.count == 1 && r.lists.count == e.state.boards[demo]!.strings("listOrder").count)
        #expect(Set(r.boards.map(\.id)).isDisjoint(with: e.state.boards.keys) && Set(r.tasks.map(\.id)).isDisjoint(with: e.state.tasks.keys))
        #expect(r.tasks.count { !$0.bool("archived") } == Engine.boardTasks(e.state, demo).count { !$0.bool("archived") })
    }

    @Test func whereACardLands() {
        let mid: [String: CGFloat] = ["a": 50, "b": 150, "c": 250]
        let at = { (y: CGFloat) in BoardDrops.index(ids: ["a", "b", "c", "offscreen"], midY: { mid[$0] }, y: y) }
        #expect([10, 60, 160, 400].map(at) == [0, 1, 2, 3])
        #expect(BoardDrops.index(ids: ["x"], midY: { _ in nil }, y: 5) == 1)
        #expect(BoardDrops.index(ids: [], midY: { _ in nil }, y: 5) == 0)
    }
}
