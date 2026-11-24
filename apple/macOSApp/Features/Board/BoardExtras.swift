import Foundation
import Observation
import TaskeniKit

/// What the board's REST detail doesn't carry, read from the synced store the web app uses
/// (`app.workspaceCore`, `workspaceTasks`, `workspaceVotes`, `coldTasks`) and written through
/// `sync.apply`: custom fields and their values, saved filters, the guide, votes, list totals and
/// limits, snoozes, recurring series, archived tasks and lists, the board's category.
///
/// With `--demo-data` it holds sample values and keeps edits on this Mac.
@MainActor
@Observable
final class BoardExtras {
    struct TaskExtra: Equatable {
        var custom: [String: JSONValue] = [:]
        var snoozedUntil: String?
        var seriesId: String?
        /// Minutes.
        var estimate: Double?
        var logged: Double = 0
        var updatedAt: Double = 0
        var description: String?
    }

    struct ArchivedTask: Identifiable, Equatable {
        let id: String
        let key: String
        let title: String
        let listId: String
    }

    struct ListMeta: Equatable {
        var wipLimit: Int?
        var staleDays: Int?
    }

    let boardId: String
    private(set) var fields: [BoardViewField] = []
    private(set) var savedFilters: [SavedBoardFilter] = []
    private(set) var guide = ""
    private(set) var votesOn = false
    private(set) var listTotals: BoardListTotals?
    private(set) var memberIds: [String] = []
    private(set) var categoryId: String?
    private(set) var categories: [HomeData.Category] = []
    private(set) var completionListId: String?
    private(set) var listMeta: [String: ListMeta] = [:]
    private(set) var archivedLists: [BoardAdmin.List] = []
    private(set) var tasks: [String: TaskExtra] = [:]
    private(set) var archivedTasks: [ArchivedTask] = []
    private(set) var votes: [String: Int] = [:]
    private(set) var series: [BoardSeries] = []
    /// Tasks done more than 60 days ago that came back with "Show older".
    private(set) var coldLoaded = false
    private(set) var loaded = false
    /// Bumped on every change, so derived views know to recompute.
    private(set) var revision = 0

    @ObservationIgnored private let state: AppState

    init(boardId: String, state: AppState = .shared) {
        self.boardId = boardId
        self.state = state
    }

    var isDemo: Bool { state.isDemo }
    private var wsId: String? { AccountStore.shared.wsId }

    private func client() throws -> ConvexClient {
        guard let c = state.session.convex() else { throw ConvexClient.Failure.signedOut }
        return c
    }

    func extra(_ id: String) -> TaskExtra? { tasks[id] }
    func voteCount(_ id: String) -> Int { votes[id] ?? 0 }
    func field(_ id: String) -> BoardViewField? { fields.first { $0.id == id } }

    // MARK: loading

    func load() async {
        #if DEBUG
        if state.isDemo { if !loaded { loadDemo() }; return }
        #endif
        guard let wsId, let c = try? client() else { return }
        async let coreQ = try? c.query("app:workspaceCore", ["wsId": .string(wsId)])
        async let tasksQ = try? c.query("app:workspaceTasks", ["wsId": .string(wsId)])
        async let votesQ = try? c.query("app:workspaceVotes", ["wsId": .string(wsId)])
        let (core, taskRows, voteRows) = await (coreQ, tasksQ, votesQ)
        if let core { readCore(core) }
        if let taskRows { readTasks(taskRows.array.filter { $0["boardId"].string == boardId }, replace: true) }
        if let voteRows {
            var v: [String: Int] = [:]
            for e in voteRows.array {
                guard let id = e["id"].string ?? e["taskId"].string else { continue }
                v[id] = e["ids"].array.count + (e["pub"].int ?? 0)
            }
            if v != votes { votes = v }
        }
        loaded = true
        revision += 1
    }

    /// "Show older": the board's tasks done more than 60 days ago, with their fields.
    func loadCold(_ on: Bool) async {
        coldLoaded = on
        revision += 1
        guard on, !state.isDemo, let wsId, let c = try? client() else { return }
        let cutoff = Date().timeIntervalSince1970 * 1000 - 60 * 86_400_000
        if let r = try? await c.query("app:coldTasks", ["wsId": .string(wsId), "boardIds": [.string(boardId)], "cutoff": .number(cutoff)]) {
            readTasks(r["tasks"].array, replace: false)
            revision += 1
        }
    }

    private func readCore(_ core: JSONValue) {
        guard let b = core["boards"].array.first(where: { $0["id"].string == boardId }) else { return }
        fields = (try? b["fields"].decode([BoardViewField].self)) ?? []
        savedFilters = (try? b["savedFilters"].decode([SavedBoardFilter].self)) ?? []
        guide = b["guide"].string ?? ""
        votesOn = b["votes"].bool ?? false
        listTotals = b["listTotals"].isNull ? nil : try? b["listTotals"].decode(BoardListTotals.self)
        memberIds = b["memberIds"].array.compactMap(\.string)
        categoryId = b["categoryId"].string
        completionListId = b["completionListId"].string
        categories = core["categories"].array.compactMap { c in
            guard let id = c["id"].string, let name = c["name"].string else { return nil }
            return HomeData.Category(id: id, name: name)
        }
        let lists = core["lists"].array.filter { $0["boardId"].string == boardId }
        var meta: [String: ListMeta] = [:]
        var archived: [BoardAdmin.List] = []
        for l in lists {
            guard let id = l["id"].string else { continue }
            meta[id] = ListMeta(wipLimit: l["wipLimit"].int, staleDays: l["staleDays"].int)
            if l["archived"].bool == true, let list = try? l.decode(BoardAdmin.List.self) { archived.append(list) }
        }
        listMeta = meta
        archivedLists = archived
        series = core["series"].array.filter { $0["boardId"].string == boardId }.compactMap { s in
            guard let id = s["id"].string, let rule = try? s["rule"].decode(BoardRecurrenceRule.self) else { return nil }
            return BoardSeries(id: id, boardId: boardId, listId: s["listId"].string, rule: rule, title: s["template"]["title"].string ?? String(localized: "Recurring task"),
                               paused: s["paused"].bool ?? false, ended: s["ended"].bool ?? false, skipped: s["skipped"].array.compactMap(\.string),
                               generated: Set(s["generated"].object.keys))
        }
    }

    private func readTasks(_ rows: [JSONValue], replace: Bool) {
        var out = replace ? [:] : tasks
        var archived = replace ? [] : archivedTasks
        for r in rows {
            guard let id = r["id"].string else { continue }
            if r["archived"].bool == true {
                archived.append(ArchivedTask(id: id, key: r["key"].string ?? "", title: r["title"].string ?? "", listId: r["listId"].string ?? ""))
                continue
            }
            out[id] = TaskExtra(custom: r["custom"].object, snoozedUntil: r["snoozedUntil"].string, seriesId: r["seriesId"].string,
                                estimate: r["estimate"].double, logged: r["timeLogs"].array.reduce(0) { $0 + ($1["minutes"].double ?? 0) },
                                updatedAt: r["updatedAt"].double ?? 0, description: r["description"].string)
        }
        if out != tasks { tasks = out }
        if archived != archivedTasks { archivedTasks = archived }
    }

    // MARK: writing

    /// Writes ops through sync.apply (nothing leaves the Mac in demo mode).
    private func write(_ ops: [JSONValue]) async throws {
        if state.isDemo { return }
        try await client().apply(ops)
    }

    private func fail(_ what: String, _ error: Error) {
        state.toast = ToastMessage(text: "\(what). \(state.message(for: error))", isError: true)
    }

    /// Changes board fields; `undo` puts the local copy back if the write fails.
    private func board(_ fields: [String: JSONValue], what: String, undo: @escaping () -> Void) {
        revision += 1
        Task {
            do { try await write([ConvexClient.op("boards", boardId, fields)]) } catch {
                undo(); revision += 1
                fail(what, error)
            }
        }
    }

    func setCustom(_ taskId: String, field: String, _ value: JSONValue?) {
        var e = tasks[taskId] ?? TaskExtra()
        let before = e
        if let value { e.custom[field] = value } else { e.custom.removeValue(forKey: field) }
        tasks[taskId] = e
        revision += 1
        let custom = JSONValue.object(e.custom)
        Task {
            do { try await write([ConvexClient.op("tasks", taskId, ["custom": custom])]) } catch {
                tasks[taskId] = before; revision += 1
                fail(String(localized: "Couldn't change the field"), error)
            }
        }
    }

    func saveFilter(name: String, filters: BoardFilterSpec, q: String) {
        let before = savedFilters
        savedFilters.append(SavedBoardFilter(id: AccountStore.uid("sf"), name: name, filters: filters, q: q.isEmpty ? nil : q, ownerId: AccountStore.shared.me?.id))
        board(["savedFilters": encoded(savedFilters)], what: String(localized: "Couldn't save the filter")) { [weak self] in self?.savedFilters = before }
    }

    func removeFilter(_ id: String) {
        let before = savedFilters
        savedFilters.removeAll { $0.id == id }
        board(["savedFilters": encoded(savedFilters)], what: String(localized: "Couldn't remove the filter")) { [weak self] in self?.savedFilters = before }
    }

    func setGuide(_ text: String) {
        let before = guide
        guide = String(text.prefix(BoardGuideText.maxLength)).replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
        board(["guide": .string(guide)], what: String(localized: "Couldn't save the guide")) { [weak self] in self?.guide = before }
    }

    func setListTotals(_ t: BoardListTotals?) {
        let before = listTotals
        listTotals = t
        board(["listTotals": t.map { ["source": .string($0.source), "op": .string($0.op)] } ?? .null], what: String(localized: "Couldn't change list totals")) { [weak self] in self?.listTotals = before }
    }

    func setCategory(_ id: String?) {
        let before = categoryId
        categoryId = id
        board(["categoryId": id.map(JSONValue.string) ?? .null], what: String(localized: "Couldn't move the board")) { [weak self] in self?.categoryId = before }
    }

    func setLimit(_ listId: String, _ limit: Int?) {
        let before = listMeta[listId]
        listMeta[listId, default: ListMeta()].wipLimit = limit
        revision += 1
        Task {
            do { try await write([ConvexClient.op("lists", listId, ["wipLimit": limit.map { .number(Double($0)) } ?? .null])]) } catch {
                listMeta[listId] = before; revision += 1
                fail(String(localized: "Couldn't set the limit"), error)
            }
        }
    }

    /// Archives or restores tasks. Local lists follow at once; the board's tasks reload after.
    func setArchived(_ ids: [String], _ archived: Bool, titles: [String: (key: String, title: String, listId: String)] = [:]) async throws {
        if archived {
            archivedTasks += ids.compactMap { id in titles[id].map { ArchivedTask(id: id, key: $0.key, title: $0.title, listId: $0.listId) } }
        } else {
            archivedTasks.removeAll { ids.contains($0.id) }
        }
        revision += 1
        try await write(ids.map { ConvexClient.op("tasks", $0, ["archived": .bool(archived)]) })
    }

    /// Moves tasks to Trash (30 days, restorable from Settings).
    func trash(_ ids: [String]) async throws {
        try await write(ids.map { ConvexClient.deleteOp("tasks", $0) })
    }

    /// Takes tasks out of Trash (Workspace Settings › Trash's Restore, `platform:restore`).
    func untrash(_ ids: [String]) async throws {
        if state.isDemo { return }
        let c = try client()
        for id in ids { _ = try await c.mutation("platform:restore", ["taskId": .string(id)]) }
    }

    func snooze(_ ids: [String], until: String?) async throws {
        for id in ids { tasks[id, default: TaskExtra()].snoozedUntil = until }
        revision += 1
        try await write(ids.map { ConvexClient.op("tasks", $0, ["snoozedUntil": until.map(JSONValue.string) ?? .null]) })
    }

    /// New orders for a list's tasks (Sort list by…).
    func reorder(_ ids: [String]) async throws {
        try await write(ids.enumerated().map { ConvexClient.op("tasks", $1, ["order": .number(Double($0))]) })
    }

    /// Shows tasks on another board too (a placement per task), at the end of `listId` there.
    /// Returns the new placements' ids (for Undo).
    @discardableResult
    func place(_ ids: [String], onBoard: String, list: String) async throws -> [String] {
        guard let wsId = wsId ?? (state.isDemo ? "ws_demo" : nil), let me = AccountStore.shared.me?.id ?? (state.isDemo ? "u_priya" : nil) else { throw ConvexClient.Failure.signedOut }
        let now = Date().timeIntervalSince1970 * 1000
        let placed = ids.map { _ in AccountStore.uid("pl") }
        try await write(ids.enumerated().map { i, id in
            ConvexClient.op("placements", placed[i], ["wsId": .string(wsId), "taskId": .string(id), "boardId": .string(onBoard), "listId": .string(list),
                                                     "order": .number(now + Double(i)), "createdBy": .string(me), "createdAt": .number(now)])
        })
        return placed
    }

    /// Takes placements away again (Undo of Also Show On).
    func unplace(_ placements: [String]) async throws {
        try await write(placements.map { ConvexClient.deleteOp("placements", $0) })
    }

    func restoreList(_ list: BoardAdmin.List) async throws {
        archivedLists.removeAll { $0.id == list.id }
        revision += 1
        try await write([ConvexClient.op("lists", list.id, ["archived": .bool(false)])])
    }

    func archiveList(_ id: String, name: String) async throws {
        archivedLists.append(BoardAdmin.List(id: id, boardId: boardId, name: name, order: 0, archived: true, wipLimit: nil))
        revision += 1
        try await write([ConvexClient.op("lists", id, ["archived": .bool(true)])])
    }

    func reorderLists(_ ids: [String]) async throws {
        var ops = ids.enumerated().map { ConvexClient.op("lists", $1, ["order": .number(Double($0))]) }
        ops.append(ConvexClient.op("boards", boardId, ["listOrder": .array((ids + archivedLists.map(\.id)).map { .string($0) })]))
        try await write(ops)
    }

    /// The board as JSON (the web's Export JSON, `dataExport.exportBoard`): the file's text, or nil
    /// when the export was too big and the server returned a download link instead.
    func exportJSON() async throws -> (name: String, json: String?, url: URL?) {
        if state.isDemo { return ("Marketing", #"{"board":"Marketing","demo":true}"#, nil) }
        let r = try await client().action("dataExport:exportBoard", ["boardId": .string(boardId)])
        return (r["name"].string ?? "board", r["json"].string, r["url"].string.flatMap(URL.init(string:)))
    }

    // MARK: presence

    /// People on this board right now (`presence.heartbeat` every 10 s while it's open).
    private(set) var present: [String] = []
    @ObservationIgnored private var presenceTask: Task<Void, Never>?

    func startPresence() {
        presenceTask?.cancel()
        guard !state.isDemo, let me = AccountStore.shared.me?.id, let c = try? client() else {
            #if DEBUG
            if state.isDemo { present = ["u_marco", "u_jun"] }
            #endif
            return
        }
        let session = UUID().uuidString
        let room = "board:\(boardId)"
        presenceTask = Task { [weak self] in
            while !Task.isCancelled {
                if let r = try? await c.mutation("presence:heartbeat", ["roomId": .string(room), "userId": .string(me), "sessionId": .string(session), "interval": .number(10_000)]),
                   let token = r["roomToken"].string,
                   let list = try? await c.query("presence:list", ["roomToken": .string(token)]) {
                    let ids = list.array.filter { $0["online"].bool != false }.compactMap { $0["userId"].string }.filter { $0 != me }
                    if self?.present != ids { self?.present = ids }
                }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func stopPresence() {
        presenceTask?.cancel()
        presenceTask = nil
    }

    private func encoded<T: Encodable>(_ value: T) -> JSONValue {
        guard let data = try? JSONEncoder().encode(value), let v = try? JSONDecoder().decode(JSONValue.self, from: data) else { return .null }
        return v
    }

    // MARK: demo

    #if DEBUG
    private func loadDemo() {
        let b = boardId
        fields = [
            BoardViewField(id: "f_points", name: "Points", type: "number"),
            BoardViewField(id: "f_stage", name: "Stage", type: "select", options: ["Draft", "Review", "Final"]),
            BoardViewField(id: "f_link", name: "Brief", type: "url"),
        ]
        let custom: [String: [String: JSONValue]] = [
            "TSK-30": ["f_points": .number(3), "f_stage": .string("Draft")],
            "TSK-21": ["f_points": .number(2), "f_stage": .string("Review")],
            "TSK-12": ["f_points": .number(5), "f_stage": .string("Review"), "f_link": .string("taskeni.app/brief")],
            "TSK-20": ["f_points": .number(1), "f_stage": .string("Final")],
            "TSK-8": ["f_points": .number(2)],
        ]
        var t: [String: TaskExtra] = [:]
        for (i, key) in ["TSK-30", "TSK-21", "TSK-33", "TSK-12", "TSK-20", "TSK-8"].enumerated() {
            t["\(b)-\(key)"] = TaskExtra(custom: custom[key] ?? [:], estimate: [120, 60, 30, 240, 90, 60][i], logged: [30, 0, 0, 150, 45, 60][i],
                                         updatedAt: Date().timeIntervalSince1970 * 1000 - Double(i) * 3_600_000)
        }
        tasks = t
        votes = ["\(b)-TSK-12": 4, "\(b)-TSK-30": 2, "\(b)-TSK-21": 1]
        votesOn = true
        guide = """
        ## How this board works
        Ideas start in **To do**. Move a card to **In progress** when you pick it up, and assign yourself.

        - Keep *In progress* under four cards.
        - Anything for the launch gets the **Launch** label.
        - Moving a card to **Done** completes it.
        """
        savedFilters = [SavedBoardFilter(id: "sf_launch", name: "Launch work", filters: { var f = BoardFilterSpec(); f.labels = ["lb1"]; return f }(), q: nil, ownerId: "u_priya")]
        memberIds = ["u_priya", "u_marco", "u_jun"]
        listMeta = ["l2": ListMeta(wipLimit: 4)]
        categories = state.home?.categories ?? []
        let today = QuickAdd.today()
        series = [BoardSeries(id: "s_news", boardId: b, listId: "l1", rule: BoardRecurrenceRule(freq: "weekly", weekdays: [Recurrence.weekday(today), (Recurrence.weekday(today) + 3) % 7], startDate: DueText.add(-14, to: today)),
                              title: "Send the weekly newsletter", paused: false, ended: false, skipped: [], generated: [])]
        archivedTasks = [ArchivedTask(id: "\(b)-TSK-4", key: "TSK-4", title: "Old launch checklist", listId: "l1")]
        loaded = true
        revision += 1
    }
    #endif
}
