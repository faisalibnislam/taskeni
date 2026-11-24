import Foundation
import Observation
import SwiftUI
import UIKit
import TaskeniKit

/// The five ways to look at a board, as in the web app.
enum BoardViewKind: String, CaseIterable, Identifiable {
    case board, list, calendar, timeline, table
    var id: String { rawValue }
    /// The web's tab order: Board, List, Table, Calendar, Timeline.
    static let webOrder: [BoardViewKind] = [.board, .list, .table, .calendar, .timeline]
    var label: String {
        switch self {
        case .board: "Board"
        case .list: "List"
        case .calendar: "Calendar"
        case .timeline: "Timeline"
        case .table: "Table"
        }
    }
    var icon: String {
        switch self {
        case .board: "rectangle.split.3x1"
        case .list: "list.bullet"
        case .calendar: "calendar"
        case .timeline: "chart.bar.xaxis"
        case .table: "tablecells"
        }
    }
}

/// One board on screen: its lists, every task, the people and labels, the chosen view and filters.
/// Changes show at once and are sent in the background; a failure puts things back and says so.
/// While the board is on screen it refreshes every 20 seconds, so teammates' changes appear.
@MainActor
@Observable
final class BoardStore {
    let boardId: String
    @ObservationIgnored private let state: AppState
    @ObservationIgnored private var poller: Task<Void, Never>?
    @ObservationIgnored private let apiOverride: TaskeniAPI?
    private let sessionRevision: Int
    @ObservationIgnored private var loadRevision = 0
    @ObservationIgnored private var editRevision = 0
    private(set) var pendingEdits: Set<String> = []
    struct FailedAdd: Codable, Identifiable {
        let id: UUID
        let title: String
        let listId: String
        let due: String?
        /// The failed create's client key, resent on retry so a create that reached the server
        /// after all comes back as that task instead of a duplicate.
        let clientKey: String?
        init(title: String, listId: String, due: String?, clientKey: String?) {
            id = UUID(); self.title = title; self.listId = listId; self.due = due; self.clientKey = clientKey
        }
    }
    private(set) var failedAdds: [FailedAdd] {
        get { state.failedBoardAdds[boardId] ?? [] }
        set { if sessionRevision == state.webRevision { state.keepFailedAdds(newValue, board: boardId) } }
    }

    func retryAdd(_ item: FailedAdd) {
        guard failedAdds.contains(where: { $0.id == item.id }) else { return }
        failedAdds.removeAll { $0.id == item.id }
        addTask(item.title, list: item.listId, due: item.due, clientKey: item.clientKey)
    }

    private var api: TaskeniAPI? { apiOverride }

    // Polls started before a write cannot replace optimistic state. Writes to the same task
    // are held until acknowledged; failures roll back only that task, never the whole board.
    private func beginEdit(_ id: String) -> Bool {
        guard sessionRevision == state.webRevision, !pendingEdits.contains(id) else { return false }
        pendingEdits.insert(id)
        editRevision += 1
        return true
    }

    private func finishEdit(_ id: String) {
        pendingEdits.remove(id)
        editRevision += 1
        if pendingEdits.isEmpty { Task { await load(quietly: true) } }
    }

    private(set) var detail: BoardDetail? {
        didSet {
            peopleById = Dictionary((detail?.people ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            labelsById = Dictionary((detail?.labels ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            listNames = Dictionary((detail?.lists ?? []).map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        }
    }
    private(set) var tasks: [BoardTask] = [] { didSet { refilter() } }
    private(set) var error: String?
    private(set) var loading = false

    var view: BoardViewKind {
        didSet { UserDefaults.standard.set(view.rawValue, forKey: "boardView.\(boardId)") }
    }
    var search = "" { didSet { if search != oldValue { refilter() } } }
    /// A list's Add task field has the keyboard: the board's header steps aside if the lists
    /// would otherwise have no room above the keyboard (iPad in landscape).
    var composingInList = false
    var mine = false { didSet { if mine != oldValue { refilter() } } }
    var dueThisWeek = false { didSet { if dueThisWeek != oldValue { refilter() } } }
    var hideDone = false { didSet { if hideDone != oldValue { refilter() } } }
    var labelFilter: Set<String> = [] { didSet { if labelFilter != oldValue { refilter() } } }
    var peopleFilter: Set<String> = [] { didSet { if peopleFilter != oldValue { refilter() } } }
    var priorityFilter: Set<String> = [] { didSet { if priorityFilter != oldValue { refilter() } } }

    init(boardId: String, state: AppState, api: TaskeniAPI? = nil) {
        self.boardId = boardId
        self.state = state
        self.apiOverride = api ?? state.session.api()
        self.sessionRevision = state.webRevision
        view = UserDefaults.standard.string(forKey: "boardView.\(boardId)").flatMap(BoardViewKind.init(rawValue:)) ?? .board
    }

    // MARK: reading

    var lists: [BoardDetail.List] { detail?.lists ?? [] }
    var today: String { state.today }
    var me: String? { state.home?.me.id }
    var completionListId: String? { detail?.completionListId }
    var canEdit: Bool { true }

    // Lookups and the filtered tasks are kept, not recomputed per call: every card asks for its
    // people and labels, and every column for its tasks, on each render.
    @ObservationIgnored private var peopleById: [String: Person] = [:]
    @ObservationIgnored private var labelsById: [String: LabelTag] = [:]
    @ObservationIgnored private var listNames: [String: String] = [:]

    func people(_ ids: [String]) -> [Person] { ids.compactMap { peopleById[$0] } }
    func labels(_ ids: [String]) -> [LabelTag] { ids.compactMap { labelsById[$0] } }
    func listName(_ id: String) -> String { listNames[id] ?? "" }

    var filtersActive: Bool { mine || dueThisWeek || hideDone || !labelFilter.isEmpty || !peopleFilter.isEmpty || !priorityFilter.isEmpty }
    var activeFilterCount: Int {
        (mine ? 1 : 0) + (dueThisWeek ? 1 : 0) + (hideDone ? 1 : 0) + labelFilter.count + peopleFilter.count + priorityFilter.count
    }

    func clearFilters() {
        mine = false; dueThisWeek = false; hideDone = false
        labelFilter = []; peopleFilter = []; priorityFilter = []
    }

    /// The tasks every view shows: filtered and searched. Kept up to date as tasks, the search and
    /// the filters change, with each list's tasks in order.
    private(set) var visibleTasks: [BoardTask] = []
    @ObservationIgnored private var byList: [String: [BoardTask]] = [:]

    /// Bumped whenever `visibleTasks` changes: the key of the Table's and Timeline's derived rows.
    @ObservationIgnored private var visibleRevision = 0

    private func refilter() {
        let visible = filtered()
        byList = Dictionary(grouping: visible, by: \.listId).mapValues { $0.sorted { $0.order < $1.order } }
        if visible != visibleTasks {
            visibleTasks = visible
            visibleRevision += 1
        }
    }

    // The Table's sorted rows and the Timeline's bars, derived from `visibleTasks` once per change
    // instead of on every render (a render also follows each 12-row step of the scroll).
    @ObservationIgnored private var tableCache: (sort: BoardSort, revision: Int, lists: [String], rows: [BoardTask])?
    @ObservationIgnored private var timelineCache: (revision: Int, today: String, value: BoardTimeline)?

    /// The visible tasks in the Table's order.
    func tableRows(sortedBy sort: BoardSort) -> [BoardTask] {
        let tasks = visibleTasks // read for observation
        let listIds = lists.map(\.id)
        if let c = tableCache, c.sort == sort, c.revision == visibleRevision, c.lists == listIds { return c.rows }
        let rows = sort.sorted(tasks, listOrder: listIds)
        tableCache = (sort, visibleRevision, listIds, rows)
        return rows
    }

    /// The visible tasks laid out as Timeline bars.
    func timeline() -> BoardTimeline {
        let tasks = visibleTasks // read for observation
        let today = today
        if let c = timelineCache, c.revision == visibleRevision, c.today == today { return c.value }
        let value = BoardTimeline(tasks: tasks, today: today)
        timelineCache = (visibleRevision, today, value)
        return value
    }

    private func filtered() -> [BoardTask] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let weekEnd = DueText.add(7, to: today)
        return tasks.filter { t in
            if hideDone && t.done { return false }
            if mine, let me, !t.assigneeIds.contains(me) { return false }
            if dueThisWeek && (t.done || (t.dueDate ?? "9999") > weekEnd) { return false }
            if !labelFilter.isEmpty && labelFilter.isDisjoint(with: t.labelIds) { return false }
            if !peopleFilter.isEmpty && peopleFilter.isDisjoint(with: t.assigneeIds) { return false }
            if !priorityFilter.isEmpty && !priorityFilter.contains(t.priority) { return false }
            if !q.isEmpty && !t.title.lowercased().contains(q) && !t.key.lowercased().contains(q) { return false }
            return true
        }
    }

    func tasks(in listId: String) -> [BoardTask] {
        // Reads `visibleTasks` so a column re-renders when its tasks change.
        _ = visibleTasks.count
        return byList[listId] ?? []
    }

    // MARK: loading

    /// Loads the board. Returns false when the request failed.
    @discardableResult
    func load(quietly: Bool = false) async -> Bool {
        guard sessionRevision == state.webRevision, pendingEdits.isEmpty else { return true }
        #if DEBUG
        // `--demo-data`: the sample board, with no server.
        if state.isDemo, let d = state.boardDetails[boardId] {
            if detail == nil { detail = d; tasks = state.demoBoardTasks(boardId) }
            error = nil
            return true
        }
        #endif
        guard let api else { error = "This device isn't signed in."; return false }
        loadRevision += 1
        let request = loadRevision
        let revision = editRevision
        if !quietly { loading = detail == nil }
        #if DEBUG
        // `--slow-load`: hold the first load so the loading state can be checked.
        if detail == nil, ProcessInfo.processInfo.arguments.contains("--slow-load") { try? await Task.sleep(for: .seconds(6)) }
        #endif
        do {
            let d = try await api.boardDetail(boardId, tasks: true)
            guard sessionRevision == state.webRevision, request == loadRevision, revision == editRevision, pendingEdits.isEmpty, !Task.isCancelled else {
                if request == loadRevision { loading = false }
                return true
            }
            // The live poll usually finds nothing new; don't rebuild the board for that.
            if d != detail { detail = d }
            let fresh = (d.tasks ?? []).filter { $0.parentId == nil }
            if fresh != tasks { tasks = fresh }
            error = nil
        } catch {
            if request == loadRevision, !Task.isCancelled, detail == nil { self.error = state.message(for: error) }
            if request == loadRevision { loading = false }
            return false
        }
        if request == loadRevision { loading = false }
        return true
    }

    /// Live refresh while the board is on screen: every 20 seconds, stretching to 40 and then 60
    /// while nothing changes (and after a failure), back to 20 on any change. It waits while the
    /// app isn't active or the device is offline, rather than fetching the whole board for nothing.
    func startLiveUpdates() {
        poller?.cancel()
        poller = Task { [weak self] in
            var interval: Double = 20
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard let self, !Task.isCancelled else { return }
                guard self.state.isOnline, UIApplication.shared.applicationState == .active else { continue }
                let before = (self.detail, self.tasks)
                let failed = await self.load(quietly: true) == false
                let changed = before.0 != self.detail || before.1 != self.tasks
                interval = changed ? 20 : min(60, interval + 20)
                if failed { interval = 60 }
            }
        }
    }

    func stopLiveUpdates() {
        poller?.cancel()
        poller = nil
    }

    // MARK: changes

    /// Moves a task to `index` among the list's other tasks (nil = the end).
    func move(_ taskId: String, to listId: String, index: Int?) {
        guard !taskId.hasPrefix("pending-"), let i = tasks.firstIndex(where: { $0.id == taskId }), !pendingEdits.contains(taskId) else { return }
        let before = tasks[i]
        var t = tasks[i]
        let fromList = t.listId
        var siblings = tasks.filter { $0.listId == listId && $0.id != taskId }.sorted { $0.order < $1.order }
        let at = min(max(index ?? siblings.count, 0), siblings.count)
        if fromList == listId, let old = tasks.filter({ $0.listId == listId }).sorted(by: { $0.order < $1.order }).firstIndex(where: { $0.id == taskId }), old == at { return }
        guard lists.contains(where: { $0.id == listId }), beginEdit(taskId) else { return }
        t.listId = listId
        if listId == completionListId && !t.done { t.done = true }
        else if fromList == completionListId && listId != completionListId && t.done { t.done = false }
        siblings.insert(t, at: at)
        var next = tasks.filter { $0.listId != listId && $0.id != taskId }
        for (n, var s) in siblings.enumerated() { s.order = Double(n); next.append(s) }
        Motion.perform(Motion.move) { tasks = next }
        // A drop on or off the completion list counts as a completion (its haptic); any other
        // move ticks.
        if t.done != before.done { countCompletion(t.done) } else { Haptics.select() }
        let key = t.key
        Task {
            defer { finishEdit(taskId) }
            do {
                guard let api else { throw APIError.missingToken }
                try await api.moveTask(key, list: listId, index: at)
            } catch {
                Motion.perform(Motion.move) {
                    if let current = tasks.firstIndex(where: { $0.id == taskId }) { tasks[current] = before }
                }
                fail("Couldn't move \(key)", error)
            }
        }
    }

    /// A completion the person made (a menu, swipe, drop or button), for the board's one haptic:
    /// live updates, rollbacks and Undo change `done` without touching it, so they don't buzz.
    struct CompletionFeedback: Equatable {
        var count = 0
        var done = false
    }
    private(set) var completionFeedback = CompletionFeedback()

    private func countCompletion(_ done: Bool) {
        completionFeedback = CompletionFeedback(count: completionFeedback.count + 1, done: done)
    }

    /// The done value each in-flight `setDone` is sending, and a later tap's value waiting for it.
    @ObservationIgnored private var sendingDone: [String: Bool] = [:]
    @ObservationIgnored private var queuedDone: [String: Bool] = [:]

    /// Marks a task done or not done. `feedback`: count it for the board's haptic (false when the
    /// control plays its own, as the completion button does).
    ///
    /// A second change while the first is still on its way shows at once and is sent when the
    /// first returns, so a quick done-then-undone isn't dropped.
    func setDone(_ taskId: String, _ done: Bool, feedback: Bool = true) {
        guard !taskId.hasPrefix("pending-"), let i = tasks.firstIndex(where: { $0.id == taskId }), tasks[i].done != done else { return }
        if pendingEdits.contains(taskId) {
            // Only another done change can queue behind one; a move in flight still holds the task.
            guard sendingDone[taskId] != nil else { return }
            queuedDone[taskId] = done
            if feedback { countCompletion(done) }
            Motion.perform(Motion.standard) { tasks[i].done = done }
            return
        }
        guard beginEdit(taskId) else { return }
        let serverDone = tasks[i].done
        if feedback { countCompletion(done) }
        Motion.perform(Motion.standard) { tasks[i].done = done }
        send(done: done, for: taskId, key: tasks[i].key, serverDone: serverDone)
    }

    /// Sends one done change; when it returns, sends the queued one if it differs from what the
    /// server now has, else settles: a failure puts the task back to the server's value.
    private func send(done: Bool, for taskId: String, key: String, serverDone: Bool, changed: Bool = false) {
        sendingDone[taskId] = done
        Task {
            var confirmed = serverDone
            var failure: Error?
            do {
                guard let api else { throw APIError.missingToken }
                _ = try await api.setDone(key, done)
                confirmed = done
            } catch {
                failure = error
            }
            if let next = queuedDone.removeValue(forKey: taskId), next != confirmed {
                send(done: next, for: taskId, key: key, serverDone: confirmed, changed: changed || failure == nil)
                return
            }
            sendingDone[taskId] = nil
            // A failure matters only if the task now shows something the server doesn't have.
            if let failure, let current = tasks.firstIndex(where: { $0.id == taskId }), tasks[current].done != confirmed {
                Motion.perform(Motion.move) { tasks[current].done = confirmed }
                fail("Couldn't update \(key)", failure)
            }
            // finishEdit refreshes once every pending write has settled.
            if changed || failure == nil { await state.refreshHome() }
            finishEdit(taskId)
        }
    }

    /// Adds a task at the end of a list. The title understands the quick-add syntax (dates, !priority).
    func addTask(_ title: String, list listId: String, due: String? = nil, clientKey: String? = nil) {
        let clientKey = clientKey ?? UUID().uuidString
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let boardLabels = detail?.labels ?? []
        let draft = QuickAdd.parse(text, context: QuickAddContext(
            today: today,
            members: (detail?.people ?? []).map { QuickAddMember(id: $0.id, name: $0.name) },
            labels: boardLabels.map { QuickAddLabel(id: $0.id, name: $0.name) }))
        let priority = draft.priority.rawValue
        let labelNames = draft.labelIds.compactMap { id in boardLabels.first { $0.id == id }?.name }
        let temp = BoardTask(id: "pending-\(UUID().uuidString)", key: "", title: draft.title.isEmpty ? text : draft.title, listId: listId,
                             order: Double(tasks(in: listId).count), priority: priority, dueDate: due ?? draft.dueDate, dueTime: draft.dueTime,
                             assigneeIds: draft.assigneeIds, labelIds: draft.labelIds)
        guard beginEdit(temp.id) else { return }
        Motion.perform(Motion.move) { tasks.append(temp) }
        Haptics.tap()
        Task {
            defer { finishEdit(temp.id) }
            do {
                guard let api else { throw APIError.missingToken }
                _ = try await api.createTask(NewTask(board: boardId, list: listId, title: temp.title, assignees: draft.assigneeIds.isEmpty ? nil : draft.assigneeIds,
                                                     dueDate: temp.dueDate, dueTime: temp.dueTime, priority: priority == "none" ? nil : priority,
                                                     labels: labelNames.isEmpty ? nil : labelNames, clientKey: clientKey))
                await state.refreshHome()
            } catch {
                Motion.perform(Motion.move) { tasks.removeAll { $0.id == temp.id } }
                failedAdds.append(FailedAdd(title: text, listId: listId, due: due, clientKey: clientKey))
                fail("Couldn't add the task. Your draft is kept on this board", error)
            }
        }
    }

    func addList(_ name: String) {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            do {
                guard sessionRevision == state.webRevision, let api else { throw APIError.missingToken }
                _ = try await api.addList(board: boardId, name: text)
                Haptics.success()
                await load(quietly: true)
            } catch { fail("Couldn't add the list", error) }
        }
    }

    func renameList(_ id: String, to name: String) {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, var d = detail, let i = d.lists.firstIndex(where: { $0.id == id }) else { return }
        let before = d.lists[i].name
        d.lists[i].name = text
        detail = d
        Task {
            do {
                guard sessionRevision == state.webRevision, let api else { throw APIError.missingToken }
                try await api.renameList(id, name: text)
            } catch {
                if var d = detail, let j = d.lists.firstIndex(where: { $0.id == id }) { d.lists[j].name = before; detail = d }
                fail("Couldn't rename the list", error)
            }
        }
    }

    private func fail(_ what: String, _ error: Error) {
        guard sessionRevision == state.webRevision else { return }
        Haptics.warning()
        state.toast = ToastMessage(text: "\(what). \(state.message(for: error))", isError: true)
    }

    // MARK: links

    var webURL: URL { state.server.appURL(path: "/b/\(boardId)") }
    func taskURL(_ t: BoardTask) -> URL { state.server.appURL(path: "/b/\(boardId)/t/\(t.id)") }
}
