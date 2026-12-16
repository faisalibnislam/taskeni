import SwiftUI
import TaskeniKit

/// Keni AI (features/assistant/AssistantPanel.jsx): chats kept on the server, ask, and proposed
/// changes applied here (apply.js) with Apply / Discard. Full screen on phones, a panel on iPad.
struct KeniChat: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var threadId: String?
    @State private var threads: [JSONValue] = []
    @State private var messages: [JSONValue] = []
    @State private var question = ""
    @State private var asking = false
    @State private var error: String?
    @State private var configured: Bool?
    @State private var picked: [String: Set<Int>] = [:]
    @FocusState private var focused: Bool

    private let suggestions = ["What’s overdue for me this week?", "Move everything tagged launch to next Monday", "Set up a board for our product launch"]

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(TK.borderSubtle).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if messages.isEmpty && !asking { welcome }
                        ForEach(messages.indices, id: \.self) { i in message(messages[i]).id(i) }
                        if asking {
                            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Keni is thinking…") }
                                .tkFont(.bodySm).foregroundStyle(TK.textTertiary).id("thinking")
                        }
                        if let error {
                            Text(error).tkFont(.bodySm).foregroundStyle(TK.textDanger)
                                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(TK.surfaceDangerSubtle, in: .rect(cornerRadius: 6))
                        }
                    }
                    .padding(20)
                }
                .onChange(of: messages.count) { _, n in withAnimation { proxy.scrollTo(n - 1, anchor: .bottom) } }
                .onChange(of: asking) { _, a in if a { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } } }
            }
            Rectangle().fill(TK.borderSubtle).frame(height: 1)
            composer
        }
        .background(TK.surfaceDefault)
        .task { await loadStatus() }
        .task(id: engine.state.currentWorkspaceId) { await watchThreads() }
        .task(id: threadId) { await watchMessages() }
    }

    // MARK: pieces

    private var header: some View {
        HStack(spacing: 12) {
            Image("KeniMark").resizable().frame(width: 24, height: 24)
            Menu {
                Button("New chat", systemImage: "plus") { threadId = nil; messages = [] }
                if !threads.isEmpty { Divider() }
                ForEach(threads.indices, id: \.self) { i in
                    let t = threads[i]
                    Button(t["title"].string ?? "Chat") { threadId = t["id"].string }
                }
                if let id = threadId {
                    Divider()
                    Button("Delete This Chat", systemImage: "trash", role: .destructive) {
                        Task { try? await engine.mutation("assistant:deleteThread", ["threadId": .string(id)]); threadId = nil; messages = [] }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(threads.first { $0["id"].string == threadId }?["title"].string ?? "New chat").font(.custom("Geist-Medium", size: 14, relativeTo: .body)).lineLimit(1)
                    TKIcon("chevron-down", size: 14)
                }
                .foregroundStyle(TK.textPrimary)
            }
            Spacer()
            TKIconButton("x", label: "Close", size: .md) { router.keniOpen = false; dismiss() }
        }
        .padding(.horizontal, 16).frame(height: 56)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image("KeniMark").resizable().frame(width: 40, height: 40).padding(.top, 40)
            Text("Ask Keni AI About Your Work").tkFont(.h3).foregroundStyle(TK.textPrimary)
            Text("Ask about the work you can see, or describe a change to tasks, boards, lists, or rules. Nothing changes until you tap Apply.")
                .tkFont(.body).foregroundStyle(TK.textSecondary)
            if configured == false {
                Text(engine.isDemo ? "Keni AI answers when you’re signed in to your workspace." : "Keni AI isn’t set up for this workspace. An owner or admin can turn it on in Settings › Keni AI.")
                    .tkFont(.bodySm).foregroundStyle(TK.textWarning)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(TK.surfaceWarningSubtle, in: .rect(cornerRadius: 6))
            }
            ForEach(suggestions, id: \.self) { s in
                Button { question = s; send() } label: {
                    Text(s).tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(TK.surfaceSubtle, in: .rect(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Ask", text: $question, prompt: Text("Ask Keni AI, or describe a change…").foregroundStyle(TK.textPlaceholder), axis: .vertical)
                .lineLimit(2...6).font(.custom("Geist-Regular", size: 15, relativeTo: .body))
                .focused($focused)
                .padding(12)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? TK.accent : TK.borderDefault, lineWidth: 1))
            HStack {
                Text("Keni can make mistakes. Check before you apply.").tkFont(.meta).foregroundStyle(TK.textTertiary)
                Spacer()
                TKButton("Ask", icon: "keni-ai", variant: .keni, size: .sm, loading: asking, action: send)
                    .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || asking)
            }
        }
        .padding(12)
    }

    private func message(_ m: JSONValue) -> some View {
        let mine = m["role"].string == "user"
        let changes = m["changes"].array
        let mid = m["id"].string ?? ""
        let proposed = changes.indices.filter { (changes[$0]["state"].string ?? "proposed") == "proposed" }
        return VStack(alignment: mine ? .trailing : .leading, spacing: 8) {
            Text((try? AttributedString(markdown: m["text"].string ?? "", options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(m["text"].string ?? ""))
                .tkFont(.body).foregroundStyle(TK.textPrimary).textSelection(.enabled)
                .padding(mine ? 12 : 0)
                .background(mine ? TK.surfaceMuted : .clear, in: .rect(cornerRadius: 8))
                .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
            if !proposed.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("PROPOSED CHANGES").tkFont(.eyebrow).foregroundStyle(TK.textTertiary)
                    ForEach(proposed, id: \.self) { i in
                        let on = picked[mid, default: Set(proposed)].contains(i)
                        HStack(alignment: .top, spacing: 10) {
                            TKCheckbox(checked: on, size: 15, label: changes[i]["line"].string ?? "Change") {
                                var set = picked[mid, default: Set(proposed)]
                                if on { set.remove(i) } else { set.insert(i) }
                                picked[mid] = set
                            }
                            Text(changes[i]["line"].string ?? "A change").tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                        }
                    }
                    Text("Nothing changes until you tap Apply.").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    HStack(spacing: 8) {
                        Spacer()
                        TKButton("Discard", variant: .subtle, size: .sm) { settle(mid, changes, picked: []) }
                        let n = picked[mid, default: Set(proposed)].count
                        TKButton(n == 1 ? "Apply 1 change" : "Apply \(n) changes", icon: "check", variant: .primary, size: .sm) {
                            settle(mid, changes, picked: picked[mid, default: Set(proposed)])
                        }
                        .disabled(n == 0)
                    }
                }
                .padding(12)
                .background(TK.surfaceSubtle, in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
            }
            let done = changes.indices.filter { (changes[$0]["state"].string ?? "proposed") != "proposed" }
            ForEach(done, id: \.self) { i in
                let st = changes[i]["state"].string ?? ""
                HStack(alignment: .top, spacing: 8) {
                    TKTag(text: ["applied": "Applied", "undone": "Undone", "skipped": "Skipped", "failed": "Failed"][st] ?? "Not applied",
                          tone: ["applied": "green", "skipped": "yellow", "failed": "red"][st] ?? "gray", size: .sm)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(changes[i]["line"].string ?? "").tkFont(.bodySm).foregroundStyle(st == "applied" ? TK.textPrimary : TK.textSecondary)
                        if let note = changes[i]["stateNote"].string { Text(note).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                    }
                }
            }
        }
    }

    // MARK: actions

    private func send() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !asking, let ws = engine.state.currentWorkspaceId else { return }
        if engine.isDemo {
            messages.append(["role": "user", "text": .string(q)])
            messages.append(["role": "model", "text": "This is a demo workspace, so Keni AI can’t answer here. Sign in to ask about your own work."])
            question = ""
            return
        }
        asking = true
        error = nil
        messages.append(["role": "user", "text": .string(q)])
        question = ""
        Task {
            defer { asking = false }
            do {
                let r = try await engine.action("assistant:ask", ["wsId": .string(ws), "question": .string(q), "threadId": threadId.map(JSONValue.string) ?? .null])
                if let id = r["threadId"].string, threadId != id { threadId = id }
                else { await reloadMessages() }
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "Keni AI couldn’t answer. Try again."
            }
        }
    }

    /// Applies the picked changes (apply.js), then records each change's state on the server.
    private func settle(_ messageId: String, _ changes: [JSONValue], picked: Set<Int>) {
        var updates: [JSONValue] = []
        var applied = 0
        for (i, c) in changes.enumerated() where (c["state"].string ?? "proposed") == "proposed" {
            if picked.contains(i) {
                let result = KeniApply.apply(c.object, engine: engine)
                if let failure = result {
                    updates.append(["index": .num(i), "state": "failed", "note": .string(failure)])
                } else {
                    applied += 1
                    updates.append(["index": .num(i), "state": "applied"])
                }
            } else {
                updates.append(["index": .num(i), "state": .string(picked.isEmpty ? "dismissed" : "skipped")])
            }
        }
        Task {
            try? await engine.mutation("assistant:setChangeStates", ["messageId": .string(messageId), "updates": .array(updates)])
            await reloadMessages()
        }
        if applied > 0 { toasts.push(Toast(tone: .success, title: applied == 1 ? "1 change applied" : "\(applied) changes applied")) }
    }

    // MARK: data

    private func loadStatus() async {
        guard let ws = engine.state.currentWorkspaceId, !engine.isDemo else { configured = false; return }
        let s = try? await engine.query("ai:status", ["wsId": .string(ws), "now": .number(Clock.nowMs)])
        configured = s?["configured"].bool ?? false
    }

    private func watchThreads() async {
        guard let ws = engine.state.currentWorkspaceId, !engine.isDemo else { return }
        for await page in engine.watch("assistant:threads", ["wsId": .string(ws), "paginationOpts": ["numItems": 20, "cursor": .null]]) {
            threads = page["page"].array
        }
    }

    private func watchMessages() async {
        guard let id = threadId, !engine.isDemo else { return }
        for await page in engine.watch("assistant:messages", ["threadId": .string(id), "paginationOpts": ["numItems": 30, "cursor": .null]]) {
            messages = page["page"].array.reversed()
        }
    }

    private func reloadMessages() async {
        guard let id = threadId, !engine.isDemo,
              let page = try? await engine.query("assistant:messages", ["threadId": .string(id), "paginationOpts": ["numItems": 30, "cursor": .null]]) else { return }
        messages = page["page"].array.reversed()
    }
}

/// The task, board and list changes Keni proposes, applied like apply.js. Returns nil when applied,
/// or why it couldn't be.
@MainActor
enum KeniApply {
    static func apply(_ c: Doc, engine: Engine) -> String? {
        let type = c.string("type")
        var failure: String?
        engine.edit { s in failure = run(type, c, &s) }
        return failure
    }

    private static func run(_ type: String, _ c: Doc, _ s: inout AppState) -> String? {
        let me = s.userId
        if type == "create" {
            guard let b = c.str("boardId"), let l = c.str("listId"), s.lists[l]?.str("boardId") == b, !c.string("title").isEmpty else { return "Its board or list no longer exists." }
            let assignees = c.strings("userIds").isEmpty ? (c.str("userId").map { [$0] } ?? []) : c.strings("userIds")
            var extra: Doc = ["assigneeIds": .strings(assignees), "labelIds": .strings(c.strings("labelIds")), "priority": .string(c.str("priority") ?? "none"),
                              "description": .string(c.string("description")), "followers": .strings(Array(Set([me] + assignees)))]
            if let d = c.str("date") { extra["dueDate"] = .string(d); if let t = c.str("time") { extra["dueTime"] = .string(t) } }
            if let d = c.str("startDate") { extra["startDate"] = .string(d) }
            if let p = c.str("parentId") { extra["parentId"] = .string(p) }
            let id = Engine.addTask(&s, board: b, list: l, title: c.string("title"), extra: extra)
            Engine.logAct(&s, id, "created this with Keni AI")
            if let t = s.tasks[id] { for u in assignees where u != me { Engine.notify(&s, u, "assigned", t, "assigned you to") } }
            return nil
        }
        if c.str("taskId") == nil {
            guard let bid = c.str("boardId"), var b = s.boards[bid] else { return "That board no longer exists." }
            switch type {
            case "rename_board": b["name"] = c["name"]
            case "describe_board": b["description"] = .string(c.string("description"))
            case "board_icon": b["icon"] = c["icon"]
            case "board_visibility": b["visibility"] = .string(c.str("visibility") == "private" ? "private" : "workspace")
            case "archive_board": b["archived"] = true
            case "create_list":
                let id = UID.make("l")
                s.lists[id] = ["id": .string(id), "boardId": .string(bid), "name": c["name"] ?? "List", "order": .num(b.strings("listOrder").count), "archived": false]
                b["listOrder"] = .strings(b.strings("listOrder") + [id])
            case "rename_list", "wip_limit", "archive_list":
                guard let lid = c.str("listId"), s.lists[lid] != nil else { return "That list no longer exists." }
                if type == "rename_list" { s.lists[lid]?["name"] = c["name"] }
                if type == "wip_limit" { s.lists[lid]?["wipLimit"] = (c.num("limit") ?? 0) > 0 ? c["limit"] : .null }
                if type == "archive_list" { s.lists[lid]?["archived"] = true; b["listOrder"] = .strings(b.strings("listOrder").filter { $0 != lid }) }
            case "create_label":
                b["labels"] = .docs(b.docs("labels") + [["id": .string(UID.make("lb")), "name": c["name"] ?? "Label", "tone": c["tone"] ?? "gray"]])
            default: return "This kind of change can only be applied on the web for now."
            }
            s.boards[bid] = b
            return nil
        }
        guard let tid = c.str("taskId"), var t = s.tasks[tid], !t.bool("archived") else { return "That task no longer exists." }
        let board = s.boards[t.string("boardId")] ?? [:]
        var log: String?
        switch type {
        case "move":
            guard let lid = c.str("listId"), let to = s.lists[lid], to.str("boardId") == t.str("boardId") else { return "That list no longer exists." }
            if t.str("listId") == lid { return "It’s already there." }
            let from = t.string("listId")
            t["order"] = .num(s.tasks.values.filter { $0.str("listId") == lid }.count)
            t["listId"] = .string(lid)
            if board.str("completionListId") == lid && !t.bool("done") { t["done"] = true; t["completedAt"] = .nowMs }
            else if board.str("completionListId") == from && t.bool("done") { t["done"] = false; t["completedAt"] = .null }
            log = "moved this to " + to.string("name")
        case "rename": t["title"] = c["title"]; log = "renamed this to “\(c.string("title"))”"
        case "describe":
            let cur = t.string("description").trimmingCharacters(in: .whitespacesAndNewlines)
            t["description"] = .string(c.str("mode") == "append" ? (cur.isEmpty ? c.string("description") : cur + "\n\n" + c.string("description")) : c.string("description"))
            log = c.str("mode") == "append" ? "added to the description" : "edited the description"
        case "due":
            t["dueDate"] = c["date"] ?? .null
            t["dueTime"] = c.str("date") != nil ? (c["time"] ?? .null) : .null
            log = c.str("date").map { "set the due date to " + T.fmtLong($0) } ?? "removed the due date"
        case "start": t["startDate"] = c["date"] ?? .null; log = c.str("date").map { "set the start date to " + T.fmtLong($0) } ?? "removed the start date"
        case "snooze": t["snoozedUntil"] = c["date"] ?? .null; log = c.str("date").map { "snoozed this until " + T.fmtLong($0) } ?? "unsnoozed this"
        case "assign":
            guard let u = c.str("userId") else { return nil }
            if t.strings("assigneeIds").contains(u) { return "They’re already on it." }
            t["assigneeIds"] = .strings(t.strings("assigneeIds") + [u])
            if !t.strings("followers").contains(u) { t["followers"] = .strings(t.strings("followers") + [u]) }
            if u != me { Engine.notify(&s, u, "assigned", t, "assigned you to") }
            log = "changed the assignees"
        case "unassign":
            guard let u = c.str("userId"), t.strings("assigneeIds").contains(u) else { return "They aren’t on it any more." }
            t["assigneeIds"] = .strings(t.strings("assigneeIds").filter { $0 != u }); log = "changed the assignees"
        case "follow": if let u = c.str("userId"), !t.strings("followers").contains(u) { t["followers"] = .strings(t.strings("followers") + [u]) }
        case "unfollow": t["followers"] = .strings(t.strings("followers").filter { $0 != c.str("userId") })
        case "label", "unlabel":
            guard let lid = c.str("labelId"), let label = board.docs("labels").first(where: { $0.id == lid }) else { return "That label no longer exists." }
            let cur = t.strings("labelIds")
            t["labelIds"] = .strings(type == "label" ? Array(Set(cur + [lid])) : cur.filter { $0 != lid })
            log = (type == "label" ? "added the label " : "removed the label ") + label.string("name")
        case "priority": t["priority"] = c["priority"]; log = "set priority to " + c.string("priority")
        case "complete", "reopen":
            let target = type == "complete"
            if t.bool("done") == target { return target ? "It’s already done." : "It’s already open." }
            t["done"] = .bool(target); t["completedAt"] = target ? .nowMs : .null
            if target, let cl = board.str("completionListId"), s.lists[cl] != nil, t.str("listId") != cl {
                t["order"] = .num(s.tasks.values.filter { $0.str("listId") == cl }.count); t["listId"] = .string(cl)
            }
            log = target ? "marked this complete" : "reopened this task"
        case "comment":
            guard !c.string("body").isEmpty else { return "Nothing to say." }
            s.comments[tid, default: []].append(["id": .string(UID.make("c")), "authorId": .string(me), "body": c["body"]!, "createdAt": .nowMs,
                                                 "editedAt": .null, "reactions": .object([:]), "pin": .null])
            for f in t.strings("followers") where f != me { Engine.notify(&s, f, "comment", t, "commented on") }
        case "checklist":
            var lists = t.docs("checklists")
            lists.append(["id": .string(UID.make("cl")), "title": c["title"] ?? "Checklist",
                          "items": .docs(c.strings("items").map { ["id": .string(UID.make("ci")), "text": .string($0), "done": false] })])
            t["checklists"] = .docs(lists); log = "added a checklist"
        case "estimate": t["estimate"] = c["minutes"] ?? .null; log = "set the estimate"
        case "archive_task": t["archived"] = true; log = "archived this task"
        default: return "This kind of change can only be applied on the web for now."
        }
        t["updatedAt"] = .nowMs
        s.tasks[tid] = t
        if let log { Engine.logAct(&s, tid, log) }
        return nil
    }
}
