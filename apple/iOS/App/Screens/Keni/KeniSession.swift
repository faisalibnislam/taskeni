import Foundation
import Observation
import TaskeniKit

/// One workspace's Keni AI conversation on this device: which chat is open, what's typed, what's
/// being asked, and what happened to proposed changes. It outlives the panel, so closing Keni AI
/// (or expanding it) loses nothing. Chats themselves live on the server (convex/assistant.ts).
@MainActor
@Observable
final class KeniSession {
    struct Message: Identifiable, Equatable {
        let id: String
        let mine: Bool
        let text: String
        let at: Double
        var changes: [Doc]
        let dropped: [String]
        let credits: Double?
        let note: String?

        init(_ v: JSONValue) {
            id = v["id"].string ?? UUID().uuidString
            mine = v["role"].string == "user"
            text = v["text"].string ?? ""
            at = v["createdAt"].double ?? 0
            changes = v["changes"].array.map(\.object)
            dropped = v["dropped"].array.compactMap(\.string)
            credits = v["credits"].double
            note = v["note"].string
        }

        /// Changes still waiting for Apply or Discard.
        var proposed: [Int] { changes.indices.filter { changes[$0].string("state", "proposed") == "proposed" } }
    }

    struct Pending: Equatable { var question: String; var answer: String? }

    private static var sessions: [String: KeniSession] = [:]

    static func of(_ engine: Engine) -> KeniSession {
        let ws = engine.state.currentWorkspaceId ?? ""
        if let s = sessions[ws], s.engine === engine { return s }
        let s = KeniSession(engine: engine, ws: ws)
        sessions[ws] = s
        return s
    }

    @ObservationIgnored let engine: Engine
    let ws: String
    private(set) var threadId: String?
    var status: KeniStatus?
    var statusError: String?
    var threads: [JSONValue] = []
    var threadsDone = true
    var threadLimit = 20
    var messages: [Message] = []
    var messagesDone = true
    var messageLimit = 30
    /// The open chat's messages have arrived.
    var loaded = false
    var question = ""
    private(set) var pending: Pending?
    var error: String?
    /// What was asked when it failed, for Try again.
    private(set) var failed: String?
    var picked: [String: Set<Int>] = [:]
    private(set) var applying: String?
    private(set) var undos: [String: (undo: TaskUndo, covered: [Int])] = [:]
    private(set) var links: [String: [(index: Int, url: String)]] = [:]
    @ObservationIgnored private var asking: Task<Void, Never>?

    init(engine: Engine, ws: String) {
        self.engine = engine
        self.ws = ws
        threadId = engine.isDemo ? nil : UserDefaults.standard.string(forKey: "tk:keni-thread:" + ws)
    }

    var busy: Bool { pending != nil && pending?.answer == nil }
    /// The question on its way, until its answer shows among the messages.
    var showsPending: Bool { pending.map { p in p.answer.map { a in !messages.contains { $0.id == a } } ?? true } ?? false }
    var current: JSONValue? { threads.first { $0["id"].string == threadId } }

    // MARK: chats

    func open(_ id: String?) {
        guard id != threadId else { return }
        threadId = id
        messages = []
        loaded = false
        messageLimit = 30
        UserDefaults.standard.set(id, forKey: "tk:keni-thread:" + ws)
    }

    func newChat() { open(nil); pending = nil; error = nil; failed = nil }
    func choose(_ id: String) { open(id); pending = nil; error = nil; failed = nil }

    func loadStatus() async {
        do { status = try await engine.keniStatus(); statusError = nil } catch { if status == nil { statusError = Engine.message(error) } }
    }

    private static func page(_ n: Int) -> JSONValue { ["numItems": .num(n), "cursor": .null] }

    func watchThreads() async {
        guard !engine.isDemo, status?.configured == true else { return }
        for await v in engine.watch("assistant:threads", ["wsId": .string(ws), "paginationOpts": Self.page(threadLimit)]) {
            threads = v["page"].array
            threadsDone = v["isDone"].bool ?? true
            // A remembered chat that's gone (deleted on another device) means a fresh one.
            if threadsDone, threadId != nil, current == nil, pending == nil { newChat() }
        }
    }

    func watchMessages() async {
        guard let id = threadId, !engine.isDemo else { return }
        for await v in engine.watch("assistant:messages", ["threadId": .string(id), "paginationOpts": Self.page(messageLimit)]) {
            guard id == threadId else { return }
            messages = v["page"].array.reversed().map(Message.init)
            messagesDone = v["isDone"].bool ?? true
            loaded = true
        }
    }

    func rename(_ title: String, _ toasts: Toasts) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = threadId, !t.isEmpty else { return }
        Task {
            do { try await engine.mutation("assistant:renameThread", ["threadId": .string(id), "title": .string(t)]) } catch {
                toasts.push(Toast(tone: .error, title: "Couldn’t rename the chat", description: Engine.message(error)))
            }
        }
    }

    func deleteChat(_ toasts: Toasts) {
        guard let id = threadId else { return }
        newChat()
        Task {
            do {
                try await engine.mutation("assistant:deleteThread", ["threadId": .string(id)])
                toasts.push(Toast(title: "Chat deleted"))
            } catch { toasts.push(Toast(tone: .error, title: "Couldn’t delete the chat", description: Engine.message(error))) }
        }
    }

    // MARK: asking

    func ask(_ text: String? = nil) {
        let q = (text ?? question).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !busy, status?.ready == true else { return }
        error = nil
        failed = nil
        pending = Pending(question: q)
        question = ""
        asking = Task {
            do {
                let r = try await KeniMotion.shared.run { try await engine.taskAction("assistant:ask", ["wsId": .string(ws), "question": .string(q), "threadId": .from(threadId)]) }
                if Task.isCancelled { return }
                pending = Pending(question: q, answer: r["messageId"].string)
                if let id = r["threadId"].string, id != threadId { open(id) }
                if r["declined"].string != nil { KeniMotion.shared.react(.no) }
                await loadStatus()
            } catch {
                if Task.isCancelled { return }
                pending = nil
                question = q
                let why = Engine.message(error)
                self.error = why
                failed = q
                if why.contains("isn’t available any more") { open(nil) }
            }
        }
    }

    /// Stops waiting. The question goes back in the box; if the server finishes anyway, the answer is in the chat.
    func stop() {
        guard busy, let q = pending?.question else { return }
        asking?.cancel()
        pending = nil
        if question.isEmpty { question = q }
    }

    func retry() { if let q = failed { ask(q) } }

    // MARK: proposed changes

    func chosen(_ m: Message) -> Set<Int> { picked[m.id] ?? Set(m.proposed) }

    /// Unticking something also unticks what needs it; ticking something also ticks what it needs.
    static func toggled(_ i: Int, _ on: Set<Int>, _ changes: [Doc], proposed: Set<Int>) -> Set<Int> {
        let deps = { (c: Doc) in (c["deps"]?.array ?? []).compactMap(\.int) }
        var on = on, stack = [i]
        if on.contains(i) {
            while let x = stack.popLast() {
                on.remove(x)
                stack += changes.indices.filter { on.contains($0) && deps(changes[$0]).contains(x) }
            }
        } else {
            while let x = stack.popLast() {
                guard proposed.contains(x), !on.contains(x) else { continue }
                on.insert(x)
                stack += deps(changes[x])
            }
        }
        return on
    }

    func toggle(_ m: Message, _ i: Int) { picked[m.id] = Self.toggled(i, chosen(m), m.changes, proposed: Set(m.proposed)) }

    func apply(_ m: Message, _ toasts: Toasts) {
        let on = chosen(m)
        guard !on.isEmpty, applying == nil else { return }
        applying = m.id
        Task {
            defer { applying = nil }
            let plain = m.changes.map { c -> Doc in var c = c; c["state"] = nil; c["stateNote"] = nil; return c }
            let r = await engine.applyKeni(plain, picked: on)
            let open = Set(m.proposed)
            await setStates(m, r.results.enumerated().compactMap { i, x in x.flatMap { open.contains(i) ? (i, $0) : nil } }, toasts)
            if !r.links.isEmpty { links[m.id] = r.links }
            if let u = r.undo { undos[m.id] = (u, r.covered) }
            KeniMotion.shared.react(r.results.contains { if case .failed = $0 { true } else { false } } ? .no : .ok)
            guard r.applied > 0 else { return }
            let extra = r.applied - (r.undo == nil ? 0 : r.covered.count)
            let about = [r.skipped > 0 ? "\(r.skipped) couldn’t be applied." : "",
                         r.undo == nil ? "Undo doesn’t cover these." : extra > 0 ? "Undo reverts the \(r.covered.count) that it covers." : "One Undo reverts the whole batch."]
            toasts.push(Toast(tone: .success, title: r.applied == 1 ? "1 change applied" : "\(r.applied) changes applied",
                              description: about.filter { !$0.isEmpty }.joined(separator: " "), actionLabel: r.undo == nil ? nil : "Undo",
                              action: r.undo == nil ? nil : { [weak self] in self?.undo(m, toasts) }))
        }
    }

    func discard(_ m: Message, _ toasts: Toasts) { Task { await setStates(m, m.proposed.map { ($0, .dismissed) }, toasts) } }

    func canUndo(_ m: Message) -> Bool {
        guard let u = undos[m.id], m.changes.contains(where: { $0.str("state") == "applied" }) else { return false }
        return u.undo.isLatest(in: engine.state)
    }

    func undo(_ m: Message, _ toasts: Toasts) {
        guard let u = undos.removeValue(forKey: m.id) else { return }
        engine.undo(u.undo, toasts: toasts)
        Task { await setStates(m, u.covered.map { ($0, nil) }, toasts) }
    }

    /// Records what happened to each change with the answer (nil: undone). On screen at once; the
    /// server's copy follows.
    private func setStates(_ m: Message, _ updates: [(Int, KeniApply.Outcome?)], _ toasts: Toasts) async {
        guard !updates.isEmpty else { return }
        let rows = updates.map { i, o -> Doc in
            var d: Doc = ["index": .num(i)]
            switch o {
            case .applied: d["state"] = "applied"; if links[m.id]?.contains(where: { $0.index == i }) == true || m.changes[i].str("type") == "share_link" { d["note"] = "Link created. Copy it now: it’s shown only once." }
            case .skipped(let why): d["state"] = "skipped"; d["note"] = .string(why)
            case .failed(let why): d["state"] = "failed"; d["note"] = .string(why)
            case .dismissed: d["state"] = "dismissed"
            case nil: d["state"] = "undone"
            }
            return d
        }
        if let at = messages.firstIndex(where: { $0.id == m.id }) {
            for r in rows { if let i = r.int("index"), messages[at].changes.indices.contains(i) { messages[at].changes[i]["state"] = r["state"]; messages[at].changes[i]["stateNote"] = r["note"] ?? .null } }
        }
        guard !engine.isDemo else { return }
        do { try await engine.mutation("assistant:setChangeStates", ["messageId": .string(m.id), "updates": .docs(rows)]) } catch {
            toasts.push(Toast(tone: .warning, title: "Couldn’t update this chat", description: "Your changes are fine, but the chat may still show them as proposed. " + Engine.message(error)))
        }
    }
}
