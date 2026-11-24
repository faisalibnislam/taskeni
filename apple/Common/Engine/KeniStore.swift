import Observation
import SwiftUI
import TaskeniKit

/// Keni AI for one workspace: whether it can answer, the person's saved chats, the open chat's
/// messages, asking, and applying what an answer proposes (convex/assistant.ts, ai.ts).
@MainActor
@Observable
final class KeniStore {
    private(set) var status: KeniStatus?
    private(set) var statusError: String?
    private(set) var threads: [KeniThread] = []
    private(set) var threadsCursor: String?
    private(set) var messages: [KeniMessage] = []
    private(set) var messagesCursor: String?
    private(set) var loadingMessages = false
    private(set) var threadId: String?
    /// The question being answered (shown as the person's bubble until the answer is saved).
    private(set) var pending: String?
    private(set) var applying: String?
    var error: String?
    /// Indexes the person ticked, per message (default: every proposed change).
    var picked: [String: Set<Int>] = [:]
    /// Share links just created, shown once (never saved).
    private(set) var links: [String: [(index: Int, url: URL)]] = [:]
    /// The Undo for each answer's last applied batch, while the app is open.
    private(set) var undo: [String: (ops: [JSONValue], indexes: [Int])] = [:]

    /// The unsent question. Stored here (so the view updates as it changes) and kept per
    /// workspace while the app is open.
    var draft = "" {
        didSet { Self.drafts[draftKey] = draft }
    }
    private var draftKey = ""

    /// Picks up the unsent question for the current workspace (after switching workspace).
    private func syncDraft() {
        let key = wsId ?? ""
        guard key != draftKey else { return }
        draftKey = key
        draft = Self.drafts[key] ?? ""
    }

    private static var drafts: [String: String] = [:]

    private var app: AppState { AppState.shared }
    private var account: AccountStore { AccountStore.shared }
    var wsId: String? { account.wsId }
    var busy: Bool { pending != nil }
    var current: KeniThread? { threads.first { $0.id == threadId } }

    private func client() throws -> ConvexClient {
        guard let c = app.session.convex() else { throw ConvexClient.Failure.signedOut }
        return c
    }

    private var threadKey: String { "keni-thread." + (wsId ?? "") }

    // MARK: loading

    /// What was last loaded, kept while the app is open, so Keni AI opens on it at once (no spinner,
    /// no jump) and refreshes underneath.
    private static var statusCache: [String: KeniStatus] = [:]
    private static var threadsCache: [String: [KeniThread]] = [:]
    private static var messagesCache: [String: [KeniMessage]] = [:]
    /// Thread ids in `messagesCache`, least recently stored first, so it keeps only the newest.
    private static var messagesOrder: [String] = []
    private static let messagesCacheLimit = 20

    private static func cacheMessages(_ messages: [KeniMessage], for threadId: String) {
        messagesCache[threadId] = messages
        messagesOrder.removeAll { $0 == threadId }
        messagesOrder.append(threadId)
        while messagesOrder.count > messagesCacheLimit {
            messagesCache[messagesOrder.removeFirst()] = nil
        }
    }

    /// Forgets every cached status, chat list, chat and unsent question (on signing out, so the
    /// next account doesn't open on the last one's chats).
    static func resetCaches() {
        statusCache = [:]
        threadsCache = [:]
        messagesCache = [:]
        messagesOrder = []
        drafts = [:]
    }

    /// Waits up to 10 seconds for the workspace (opened from a link at launch, it may still be
    /// loading), waking when it's known instead of checking on a timer.
    private func waitForWorkspace() async {
        guard wsId == nil else { return }
        let found = Task { @MainActor [weak self] in
            guard let self else { return }
            let ids = Observations { @MainActor in self.wsId }
            for await id in ids {
                if id != nil { break }
            }
        }
        // Gives up after 10 seconds (cancelling ends the observation).
        let timeout = Task {
            try? await Task.sleep(for: .seconds(10))
            found.cancel()
        }
        // Cancelling the caller ends both (unstructured tasks don't inherit it), so neither holds
        // the store until the timeout.
        await withTaskCancellationHandler {
            await found.value
        } onCancel: {
            found.cancel()
            timeout.cancel()
        }
        timeout.cancel()
    }

    func start() async {
        syncDraft()
        threadId = UserDefaults.standard.string(forKey: threadKey)
        if let wsId {
            status = status ?? Self.statusCache[wsId]
            if threads.isEmpty { threads = Self.threadsCache[wsId] ?? [] }
        }
        if let threadId, messages.isEmpty { messages = Self.messagesCache[threadId] ?? [] }
        // The three loads at once, not one after another.
        async let s: Void = loadStatus()
        async let t: Void = loadThreads()
        async let m: Void = loadMessages()
        _ = await (s, t, m)
        guard status?.configured == true else { return }
        // A remembered chat that's gone (deleted on another device) means a fresh one.
        if let id = threadId, !threads.contains(where: { $0.id == id }), threadsCursor == nil { setThread(nil) }
    }

    func loadStatus() async {
        await waitForWorkspace()
        guard let wsId else {
            statusError = "Couldn't find your workspace. Check your connection and try again."
            return
        }
        do {
            status = KeniStatus(try await client().query("ai:status", ["wsId": .string(wsId), "now": .number(Date().timeIntervalSince1970 * 1000)]))
            Self.statusCache[wsId] = status
            statusError = nil
        } catch {
            statusError = errorText(error)
        }
    }

    func loadThreads(more: Bool = false) async {
        guard let wsId else { return }
        let cursor: JSONValue = more ? .from(threadsCursor) : .null
        guard let r = try? await client().query("assistant:threads", ["wsId": .string(wsId), "paginationOpts": ["numItems": 20, "cursor": cursor]]) else { return }
        let page = r["page"].array.compactMap(KeniThread.init)
        threads = more ? threads + page.filter { p in !threads.contains { $0.id == p.id } } : page
        threadsCursor = r["isDone"].bool == true ? nil : r["continueCursor"].string
        Self.threadsCache[wsId] = threads
    }

    func loadMessages(earlier: Bool = false) async {
        guard let threadId else { messages = []; messagesCursor = nil; return }
        loadingMessages = true
        defer { loadingMessages = false }
        guard let page = await fetchMessages(earlier: earlier), threadId == self.threadId else { return }
        assign(page, earlier: earlier)
    }

    /// One page of the open chat's messages, oldest first, without showing it yet.
    private func fetchMessages(earlier: Bool = false) async -> (messages: [KeniMessage], cursor: String?)? {
        guard let threadId else { return nil }
        let cursor: JSONValue = earlier ? .from(messagesCursor) : .null
        guard let r = try? await client().query("assistant:messages", ["threadId": .string(threadId), "paginationOpts": ["numItems": 30, "cursor": cursor]]),
              threadId == self.threadId else { return nil }
        return (Array(r["page"].array.compactMap(KeniMessage.init).reversed()), r["isDone"].bool == true ? nil : r["continueCursor"].string)
    }

    private func assign(_ page: (messages: [KeniMessage], cursor: String?), earlier: Bool = false) {
        guard let threadId else { return }
        messages = earlier ? page.messages + messages : page.messages
        Self.cacheMessages(messages, for: threadId)
        if !earlier || messagesCursor != nil { messagesCursor = page.cursor }
    }

    /// The answer arrives in one animated step: the saved question and answer replace the pending
    /// bubble and the thinking row together (they used to overlap during a second round trip).
    private func showAnswer(_ page: (messages: [KeniMessage], cursor: String?)) {
        Motion.perform {
            assign(page)
            pending = nil
        }
    }

    func setThread(_ id: String?) {
        threadId = id
        if let id { UserDefaults.standard.set(id, forKey: threadKey) } else { UserDefaults.standard.removeObject(forKey: threadKey) }
        messages = []
        messagesCursor = nil
        error = nil
    }

    func open(_ id: String?) async {
        guard !busy else { return }
        setThread(id)
        await loadMessages()
    }

    // MARK: asking

    func ask(_ text: String? = nil) async {
        let question = (text ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !busy, status?.ready == true, let wsId else { return }
        error = nil
        pending = question
        draft = ""
        let before = (thread: threadId, newest: messages.last?.id, known: Set(threads.map(\.id)))
        do {
            let r = try await client().action("assistant:ask", ["wsId": .string(wsId), "question": .string(question), "threadId": .from(threadId)])
            if let id = r["threadId"].string, id != threadId { setThread(id) }
            if let page = await fetchMessages() { showAnswer(page) } else { pending = nil }
            Haptics.success()
            // The chat list (a new chat's title) and the credits catch up after the answer shows.
            await loadThreads()
            await loadStatus()
        } catch ConvexClient.Failure.offline {
            // Long answers can outlast the request; the answer is still saved. Look for it.
            if await waitForAnswer(to: question, before: before) {
                Haptics.success()
            } else {
                fail(question, "Keni AI didn’t answer in time. Check your connection and try again.")
            }
        } catch {
            let msg = errorText(error)
            fail(question, msg)
            if msg.contains("isn’t available any more") { setThread(nil) }
        }
    }

    private func fail(_ question: String, _ msg: String) {
        Motion.perform {
            pending = nil
            error = msg
        }
        draft = question
        Haptics.warning()
    }

    private func waitForAnswer(to question: String, before: (thread: String?, newest: String?, known: Set<String>)) async -> Bool {
        for _ in 0..<30 {
            try? await Task.sleep(for: .seconds(3))
            if before.thread == nil {
                await loadThreads()
                guard let fresh = threads.first(where: { !before.known.contains($0.id) }) else { continue }
                setThread(fresh.id)
            }
            // Looked at without showing it, so the pending bubble isn't drawn twice meanwhile.
            guard let page = await fetchMessages() else { continue }
            if let last = page.messages.last, !last.isUser, last.id != before.newest,
               page.messages.dropLast().last?.text == question {
                showAnswer(page)
                await loadThreads()
                return true
            }
        }
        return false
    }

    // MARK: chats

    func rename(_ title: String) async {
        guard let id = threadId, !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        do {
            try await client().mutation("assistant:renameThread", ["threadId": .string(id), "title": .string(title)])
            await loadThreads()
        } catch { self.error = errorText(error) }
    }

    func deleteCurrent() async {
        guard let id = threadId else { return }
        setThread(nil)
        do {
            try await client().mutation("assistant:deleteThread", ["threadId": .string(id)])
            app.toast = ToastMessage(text: "Chat deleted", icon: "trash")
        } catch { self.error = errorText(error) }
        await loadThreads()
    }

    func turnOn() async {
        guard let wsId else { return }
        do {
            try await client().mutation("ai:setEnabled", ["wsId": .string(wsId), "enabled": true])
            await loadStatus()
            await loadThreads()
        } catch { self.error = errorText(error) }
    }

    // MARK: proposed changes

    func chosen(_ m: KeniMessage) -> Set<Int> {
        picked[m.id] ?? Set(m.proposedIndexes)
    }

    /// Ticking something also ticks what it needs; unticking also unticks what needs it.
    func toggle(_ m: KeniMessage, _ i: Int) {
        var on = chosen(m)
        let proposed = Set(m.proposedIndexes)
        var stack = [i]
        if on.contains(i) {
            while let x = stack.popLast() {
                on.remove(x)
                for (j, c) in m.changes.enumerated() where on.contains(j) && c.deps.contains(x) { stack.append(j) }
            }
        } else {
            while let x = stack.popLast() {
                guard proposed.contains(x), !on.contains(x) else { continue }
                on.insert(x)
                stack.append(contentsOf: m.changes[x].deps)
            }
        }
        picked[m.id] = on
        Haptics.select()
    }

    func apply(_ m: KeniMessage) async {
        let selected = chosen(m).intersection(m.proposedIndexes)
        guard !selected.isEmpty, applying == nil, let wsId, let me = account.me?.id, let client = try? client() else { return }
        applying = m.id
        defer { applying = nil }
        let r = await KeniApplier(client: client, wsId: wsId, me: me).apply(m.changes, selected: selected)
        let open = Set(m.proposedIndexes)
        let updates: [JSONValue] = r.states.keys.sorted().compactMap { i in
            guard open.contains(i), let s = r.states[i] else { return nil }
            var u: [String: JSONValue] = ["index": .number(Double(i)), "state": .string(s.state)]
            if let n = s.note { u["note"] = .string(n) }
            return .object(u)
        }
        await setStates(m.id, updates)
        if !r.links.isEmpty { links[m.id] = r.links }
        if let ops = r.undoOps { undo[m.id] = (ops, r.undoIndexes) }
        await loadMessages()
        let applied = r.states.values.filter { $0.state == "applied" }.count
        let skipped = r.states.values.filter { $0.state == "skipped" || $0.state == "failed" }.count
        if applied > 0 {
            Haptics.success()
            let messageId = m.id
            var toast = ToastMessage(text: (applied == 1 ? "1 change applied" : "\(applied) changes applied") + (skipped > 0 ? ". \(skipped) couldn’t be." : ""))
            if r.undoOps != nil {
                toast.undoTitle = "Undo"
                toast.undo = { [weak self] in
                    Task { await self?.undoLast(messageId) }
                }
            }
            app.toast = toast
        } else if skipped > 0 {
            Haptics.warning()
        }
        for b in r.boards { NotificationCenter.default.post(name: .taskeniBoardChanged, object: b) }
        await app.refreshAll()
    }

    func discard(_ m: KeniMessage) async {
        await setStates(m.id, m.proposedIndexes.map { ["index": .number(Double($0)), "state": "dismissed"] })
        await loadMessages()
    }

    func canUndo(_ m: KeniMessage) -> Bool {
        guard let u = undo[m.id] else { return false }
        return u.indexes.contains { m.changes.indices.contains($0) && m.changes[$0].state == "applied" }
    }

    func undoLast(_ messageId: String) async {
        guard let u = undo[messageId], let client = try? client() else { return }
        do {
            try await client.apply(u.ops)
            undo[messageId] = nil
            await setStates(messageId, u.indexes.map { ["index": .number(Double($0)), "state": "undone"] })
            await loadMessages()
            app.toast = ToastMessage(text: "Undone", icon: "arrow.uturn.backward")
            await app.refreshAll()
        } catch { self.error = errorText(error) }
    }

    private func setStates(_ messageId: String, _ updates: [JSONValue]) async {
        guard !updates.isEmpty else { return }
        _ = try? await client().mutation("assistant:setChangeStates", ["messageId": .string(messageId), "updates": .array(updates)])
    }
}

#if DEBUG
// MARK: - Demo mode (`--demo-data`)

/// Lets the Keni AI screen's sample conversation (Features/Keni/KeniDemo.swift) fill the store
/// without a server. Debug builds only, used only when `AppState.shared.isDemo`.
extension KeniStore {
    func demoLoad(status: KeniStatus, threads: [KeniThread], threadId: String?, messages: [KeniMessage]) {
        self.status = status
        statusError = nil
        self.threads = threads
        threadsCursor = nil
        self.threadId = threadId
        self.messages = messages
        messagesCursor = nil
    }

    func demoOpen(_ threadId: String?, messages: [KeniMessage]) {
        self.threadId = threadId
        self.messages = messages
        error = nil
    }

    func demoBegin(_ question: String) {
        error = nil
        pending = question
        draft = ""
    }

    func demoFinish(_ new: [KeniMessage], threads: [KeniThread]? = nil, threadId: String? = nil) {
        Motion.perform {
            pending = nil
            messages += new
        }
        if let threads { self.threads = threads }
        if let threadId { self.threadId = threadId }
    }

    func demoApplying(_ id: String?) { applying = id }

    /// Sets what happened to an answer's changes; `undoIndexes` (when given) make Undo available.
    func demoSetStates(_ messageId: String, _ states: [Int: (state: String, note: String?)], undoIndexes: [Int]? = nil) {
        guard let i = messages.firstIndex(where: { $0.id == messageId }) else { return }
        for (index, s) in states where messages[i].changes.indices.contains(index) {
            messages[i].changes[index].state = s.state
            messages[i].changes[index].stateNote = s.note
        }
        if let undoIndexes { undo[messageId] = ([], undoIndexes) } else { undo[messageId] = nil }
    }

    func demoLinks(_ messageId: String, _ links: [(index: Int, url: URL)]) { self.links[messageId] = links }
}
#endif
