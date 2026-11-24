import Foundation
import Observation
import TaskeniKit

/// One open task (the panel or the page): finds it in `TaskEngine`, reads its history, watches
/// for teammates' changes, keeps presence, and runs Keni AI's Catch me up and Suggest steps.
@MainActor
@Observable
final class TaskStore {
    let key: String
    private(set) var activity: [TaskActivityLine] = []
    private(set) var loaded = false
    private(set) var missing = false
    /// "Marco just updated this task." (a teammate's change arrived while it was open).
    var remoteNote: String?
    /// Teammates looking at this task now.
    private(set) var present: [String] = []
    /// What the page should scroll to and wash ("c-<comment>", "a-<activity>", "tf-due"…).
    var flash: String?

    // What the views show (the keyboard shortcuts open these too).
    enum Picker: String { case due, start, labels, assignees, move, estimate, log }
    var picker: Picker?
    /// E: edit the title.
    var focusTitle = false
    /// Text to put in the comment box (Quote in a Reply).
    var quote: String?
    /// A downloaded file shown in Quick Look.
    var preview: URL?
    /// The image whose feedback pins are open.
    var proof: TaskAttachment?
    var editingSeries = false
    var confirmingDelete = false
    var movingToBoard = false
    var placing = false
    var snoozing = false
    /// Task › Due Date › Pick a Date…
    var pickingDue = false
    var scrollTarget: String?

    enum KeniBusy { case catchUp, steps }
    struct SummaryPoint: Identifiable { let id = UUID(); let text: String; let refs: [String] }
    struct Step: Identifiable { let id = UUID(); var text: String; var on = true }
    private(set) var keniBusy: KeniBusy?
    private(set) var summary: (points: [SummaryPoint], newCount: Int)?
    var steps: [Step]?

    @ObservationIgnored private var knownActivity: Set<String> = []
    @ObservationIgnored private var knownComments = 0
    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private var presenceTask: Task<Void, Never>?
    @ObservationIgnored private let sessionId = UUID().uuidString
    @ObservationIgnored private var sessionToken: String?

    init(key: String) { self.key = key }

    var engine: TaskEngine { .shared }
    var task: TaskDoc? { engine.task(key) }
    var board: TaskBoardInfo? { task.flatMap { engine.board($0.boardId) } }
    var canEdit: Bool { engine.myRole != "guest" || (board?.memberIds.contains(engine.me ?? "") ?? false) }

    var keniOn: Bool {
        if engine.isDemo { return true }
        guard let ai = AccountStore.shared.ai else { return false }
        return ai["configured"].bool == true && ai["enabled"].bool == true
    }

    /// History: the server's lines and the ones written here since, newest first.
    var history: [TaskActivityLine] {
        guard let t = task else { return activity }
        let local = engine.localActivity[t.id] ?? []
        let fresh = local.filter { l in !activity.contains { $0.text == l.text && abs($0.at - l.at) < 120_000 } }
        return (activity + fresh).sorted { $0.at > $1.at }
    }

    // MARK: - loading

    func load() async {
        await engine.ensureLoaded()
        if task == nil { await engine.refresh() }
        missing = task == nil
        loaded = true
        await readHistory(initial: true)
        if let t = task {
            knownComments = engine.comments(of: t.id).count
            RecentTasks.add(key: t.key, title: t.title, detail: "\(t.key) · \(board?.name ?? "")")
        }
    }

    private func readHistory(initial: Bool = false) async {
        guard let t = task else { return }
        guard let d = try? await AppState.shared.taskDetail(t.key.isEmpty ? t.id : t.key) else { return }
        let lines = d.activity.enumerated().map { i, a in TaskActivityLine(id: a.id ?? "r\(i)-\(a.at)", who: a.who, text: a.text, at: a.at) }
        if !initial {
            let myName = engine.me.map(engine.name)
            let fresh = lines.filter { !knownActivity.contains($0.id) && $0.who != myName }
            if let who = fresh.last?.who { remoteNote = String(localized: "\(who.split(separator: " ").first.map(String.init) ?? who) just updated this task. You're seeing the latest version.") }
        }
        knownActivity.formUnion(lines.map(\.id))
        activity = lines
        AppState.shared.taskDetailCache[d.key] = d
    }

    /// While the task is showing: checks for teammates' changes every 15 seconds and keeps this
    /// person present on it.
    func start() {
        guard watcher == nil, !engine.isDemo else { return }
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard let self, !Task.isCancelled else { return }
                let before = self.task?.updatedAt ?? 0
                await self.readHistory()
                await self.engine.refresh()
                if let t = self.task {
                    let count = self.engine.comments(of: t.id).count
                    let others = self.engine.comments(of: t.id).suffix(max(0, count - self.knownComments)).filter { $0.authorId != self.engine.me }
                    if let c = others.last, self.remoteNote == nil {
                        self.remoteNote = String(localized: "\(self.engine.firstName(c.authorId)) just commented. You're seeing the latest version.")
                    } else if t.updatedAt > before + 1, self.engine.pendingWrites == 0, self.remoteNote == nil, before > 0, self.activity.first.map({ $0.who != self.engine.me.map(self.engine.name) }) == true {
                        self.remoteNote = String(localized: "\(self.activity.first?.who ?? String(localized: "Someone")) just updated this task. You're seeing the latest version.")
                    }
                    self.knownComments = count
                }
            }
        }
        presenceTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.heartbeat()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func stop() {
        watcher?.cancel()
        watcher = nil
        presenceTask?.cancel()
        presenceTask = nil
        if let token = sessionToken, let client = AppState.shared.session.convex() {
            Task { _ = try? await client.mutation("presence:disconnect", ["sessionToken": .string(token)]) }
        }
        sessionToken = nil
        markSeen()
    }

    private func heartbeat() async {
        guard let t = task, let me = engine.me, let client = AppState.shared.session.convex() else { return }
        do {
            let r = try await client.mutation("presence:heartbeat", ["roomId": .string("task:\(t.id)"), "userId": .string(me), "sessionId": .string(sessionId), "interval": 10_000])
            sessionToken = r["sessionToken"].string
            guard let room = r["roomToken"].string else { return }
            let list = try await client.query("presence:list", ["roomToken": .string(room)])
            let ids = list.array.filter { $0["online"].bool != false }.compactMap { $0["userId"].string }.filter { $0 != me }
            if ids != present { present = Array(Set(ids)).sorted() }
        } catch {
            // Presence is a nicety: a failed beat just leaves the faces as they were.
        }
    }

    /// Remembers when this person last looked (Keni's Catch me up starts there).
    private func markSeen() {
        guard let t = task, !engine.isDemo else { return }
        var seen = AccountStore.shared.prefs["seen"]?.object ?? [:]
        seen[t.id] = .number(Date().ms)
        if seen.count > 300 {
            let keep = seen.sorted { ($0.value.double ?? 0) > ($1.value.double ?? 0) }.prefix(300)
            seen = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        Task { try? await AccountStore.shared.setPref("seen", .object(seen)) }
    }

    // MARK: - Keni AI

    func catchUp() {
        guard let t = task, keniBusy == nil else { return }
        keniBusy = .catchUp
        Task {
            defer { keniBusy = nil }
            if engine.isDemo {
                try? await Task.sleep(for: .seconds(0.8))
                summary = ([SummaryPoint(text: "Marco added the channel list and asked you to check the dates.", refs: ["cm1"]),
                            SummaryPoint(text: "Dana flagged that the hero's headline sits too low (pin 1).", refs: ["cm3"]),
                            SummaryPoint(text: "You plan to finish the key messages this afternoon.", refs: ["cm2"])], 3)
                return
            }
            guard let client = AppState.shared.session.convex(), let wsId = engine.wsId else { return }
            let since = AccountStore.shared.prefs["seen"]?[t.id].double ?? (Date().ms - 7 * 86_400_000)
            do {
                let r = try await client.action("ai:catchUpTask", ["wsId": .string(wsId), "taskId": .string(t.id), "since": .number(since)])
                summary = (r["points"].array.map { SummaryPoint(text: $0["text"].string ?? "", refs: $0["refs"].array.compactMap(\.string)) }, r["newCount"].int ?? 0)
            } catch {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't summarise. \(errorText(error))"), isError: true)
            }
        }
    }

    func closeSummary() { summary = nil }

    func suggestSteps() {
        guard let t = task, keniBusy == nil else { return }
        keniBusy = .steps
        Task {
            defer { keniBusy = nil }
            if engine.isDemo {
                try? await Task.sleep(for: .seconds(0.8))
                steps = ["Confirm the launch date with Dana", "List the three audiences", "Write one message per audience", "Pick channels and owners", "Share the draft for sign-off"].map { Step(text: $0) }
                return
            }
            guard let client = AppState.shared.session.convex(), let wsId = engine.wsId else { return }
            do {
                let r = try await client.action("ai:breakdown", ["wsId": .string(wsId), "taskId": .string(t.id)])
                steps = r["steps"].array.compactMap(\.string).map { Step(text: $0) }
            } catch {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't suggest steps. \(errorText(error))"), isError: true)
            }
        }
    }

    /// Adds the ticked steps as a "Steps" checklist, or as subtasks in the same list.
    func addSteps(asSubtasks: Bool) {
        guard let t = task, let chosen = steps?.filter({ $0.on }).map({ $0.text.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }), !chosen.isEmpty else { return }
        if asSubtasks {
            engine.undoGroup(String(localized: "Add Subtasks")) {
                for text in chosen {
                    let id = engine.create(board: t.boardId, list: t.listId, title: text, extra: ["parentId": .string(t.id)], act: "created this from suggested steps")
                    engine.undoableCreate(String(localized: "Add Subtasks"), id: id, board: t.boardId)
                }
            }
            AppState.shared.toast = ToastMessage(text: String(localized: "\(chosen.count) subtasks added"), icon: "git-branch")
        } else {
            let list = TaskChecklist(id: AccountStore.uid("cl"), title: "Steps", items: chosen.map { .init(id: AccountStore.uid("ci"), text: $0, done: false) })
            engine.put(t.id, ["checklists": .array((t.checklists + [list]).map(\.json))], act: "added \(chosen.count) suggested steps",
                       toast: ToastMessage(text: String(localized: "\(chosen.count) checklist items added"), icon: "list-checks"), undo: String(localized: "Add Steps"))
        }
        steps = nil
    }
}
