import SwiftUI
import TaskeniKit

/// Quick add (features/QuickAdd.jsx): "Review launch email tomorrow @lena #email !high" is read as
/// you type; what was recognised shows as chips you can switch off. Several lines become several
/// tasks, after a review. "every monday" opens the Repeats dialog once the task is there.
struct QuickAddSheet: View {
    var boardId: String?
    var listId: String?
    var dueDate: String?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var details = ""
    @State private var board = ""
    @State private var list = ""
    @State private var ignored: Set<String> = []
    @State private var drafts: [Draft]?
    @State private var keni: KeniStatus?
    @State private var busy = false
    @State private var error: String?
    @State private var focused = false
    @State private var detailsFocused = false
    @State private var repeating: Repeating?

    struct Draft: Identifiable { let id = UUID(); var on = true; var task: TaskQuickAdd.Fields }
    private struct Repeating: Identifiable { let id: String; let rule: Doc }

    var body: some View {
        let s = engine.state
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let b = s.boards[board]
        let lists = (b?.strings("listOrder") ?? []).compactMap { s.lists[$0] }.filter { !$0.bool("archived") }
        let ctx = TaskQuickAdd.context(s, board: b)
        let lines = TaskQuickAdd.lines(text), multi = lines.count > 1
        let parsed = multi ? nil : QuickAdd.parse(text, context: ctx)
        let result = parsed.map { TaskQuickAdd.fields(text, $0, ignoring: ignored, due: dueDate) }
        TKDialog(drafts.map { "Review \($0.count) tasks" } ?? "New task", large: true) {
            if boards.isEmpty {
                Text("Create a board first. Tasks live on boards.").tkFont(.bodySm).foregroundStyle(TK.textPrimary)
            } else if drafts != nil { review(b) } else { form(boards, lists, lines, parsed, result) }
        } footer: {
            TaskFooter {
                if boards.isEmpty { TKButton("Close", fullWidth: true) { dismiss() } } else if let drafts {
                    let n = drafts.count(where: \.on)
                    TKButton("Back", variant: .subtle, fullWidth: true) { self.drafts = nil }
                    TKButton("Create \(n) tasks", variant: .primary, fullWidth: true, action: createAll).disabled(n == 0)
                } else {
                    TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
                    if multi {
                        if keni?.enabled == true { TKButton(busy ? "Keni AI is reading…" : "Find action items", icon: "keni-ai", fullWidth: true, action: extract).disabled(busy) }
                        TKButton("One task per line (\(lines.count))", variant: .primary, fullWidth: true) { split(lines, ctx) }
                    } else {
                        TKButton("Create task", variant: .primary, fullWidth: true) { create(result) }.disabled(result?.title.isEmpty ?? true)
                    }
                }
            }
        }
        .onAppear(perform: begin)
        .task { keni = try? await engine.keniStatus() }
        .sheet(item: $repeating, onDismiss: { dismiss() }) { r in
            TaskRepeatsDialog(engine: engine, toasts: toasts, taskId: r.id, start: r.rule) { repeating = nil }
        }
    }

    // MARK: one task

    @ViewBuilder private func form(_ boards: [Doc], _ lists: [Doc], _ lines: [String], _ parsed: QuickAddResult?, _ result: TaskQuickAdd.Fields?) -> some View {
        let multi = lines.count > 1
        VStack(alignment: .leading, spacing: 16) {
            if let error { TKErrorState(title: "Couldn’t add the task", description: error) }
            TaskTextArea(label: "Task", placeholder: "Review launch email tomorrow 3pm @lena #email !high", text: Binding { text } set: { text = $0; ignored = [] }, focused: $focused,
                         rows: multi ? 6 : 2,
                         hint: multi ? "\(lines.count) lines. Create them as separate tasks below."
                            : "Use @person, #label, !priority, dates like “tomorrow 3pm” or “next fri”, and “every monday”. ⌘↩ to create.",
                         onSubmit: { if multi { split(lines, TaskQuickAdd.context(engine.state, board: engine.state.boards[board])) } else { create(result) } })
            if let parsed, !parsed.tokens.isEmpty {
                FlowRow(spacing: 8) { ForEach(Array(parsed.tokens.enumerated()), id: \.offset) { _, tk in chip(tk) } }.padding(.top, -8)
                if let result, !result.title.isEmpty {
                    Text("Title: \(Text(result.title).foregroundStyle(TK.textPrimary))\(result.repeats == nil ? "" : " · the schedule opens next")").tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
            }
            if let dueDate, !multi, parsed?.dueDate == nil { TKTag(text: "Due " + T.fmtShort(dueDate), tone: "blue", icon: "calendar") }
            // What another app shared along with the title.
            if !details.isEmpty || detailsFocused {
                TaskTextArea(label: "Description", placeholder: "Add a description…", text: $details, focused: $detailsFocused, rows: 3)
            }
            TaskSpringRow(spacing: 12, lineSpacing: 12) {
                TaskBoardSelect(boards: boards, selection: Binding { board } set: { pick($0) }).frame(width: 260)
                VStack(alignment: .leading, spacing: 8) {
                    Text("List").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TKSelect(options: lists.map { ($0.id, $0.string("name")) }, selection: $list, placeholder: "Choose a list")
                }
                .frame(width: 260)
            }
        }
    }

    private func chip(_ t: QuickAddToken) -> some View {
        let key = TaskQuickAdd.key(t), off = ignored.contains(key)
        let icon = ["assignee": "user", "label": "tag", "priority": "flag", "date": "calendar", "time": "clock", "repeat": "repeat"][t.kind.rawValue] ?? "tag"
        return Button { if off { ignored.remove(key) } else { ignored.insert(key) } } label: {
            HStack(spacing: 4) {
                TKIcon(icon, size: 12)
                Text(t.display).strikethrough(off)
                if !off { Text("×").opacity(0.6) }
            }
            .tkFont(.labelSm).foregroundStyle(off ? TK.textTertiary : TK.textPrimary)
            .padding(.horizontal, 8).frame(minHeight: 26)
            .background(off ? .clear : TK.surfaceAccentSubtle, in: .capsule)
            .overlay(Capsule().strokeBorder(off ? TK.borderDefault : TK.accent, lineWidth: 1))
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text(t.display)).accessibilityHint(Text(off ? "Use this as \(t.kind.rawValue)" : "Keep it as text")).accessibilityAddTraits(off ? [] : .isSelected)
    }

    // MARK: several tasks

    private func review(_ b: Doc?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Nothing is created until you confirm. Untick anything you don’t want.").tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.bottom, 8)
            ForEach(Binding { drafts ?? [] } set: { drafts = $0 }) { $d in
                HStack(alignment: .top, spacing: 12) {
                    TKCheckbox(checked: d.on, label: d.task.title) { d.on.toggle() }.padding(.top, 3)
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Task title", text: $d.task.title, axis: .vertical).tkFont(TKType.bodySm.with(size: 16, weight: .medium)).foregroundStyle(TK.textPrimary)
                        let people = d.task.assignees.compactMap { engine.state.users[$0]?.string("name").split(separator: " ").first.map(String.init) }
                        FlowRow(spacing: 8) {
                            if !people.isEmpty { TKTag(text: people.joined(separator: ", "), tone: "blue", size: .sm) }
                            if let due = d.task.due { TKTag(text: T.fmtShort(due), tone: "amber", size: .sm) }
                            if d.task.priority != "none" { TKTag(text: d.task.priority, tone: "orange", size: .sm) }
                            ForEach((b?.docs("labels") ?? []).filter { d.task.labels.contains($0.id) }, id: \.id) { TKTag(text: $0.string("name"), size: .sm) }
                        }
                    }
                }
                .padding(.vertical, 8)
                .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            }
        }
    }

    private func split(_ lines: [String], _ ctx: QuickAddContext) {
        focused = false
        drafts = lines.prefix(50).map { Draft(task: TaskQuickAdd.fields($0, QuickAdd.parse($0, context: ctx), ignoring: [], due: dueDate)) }
    }

    private func extract() {
        guard let ws = engine.state.currentWorkspaceId else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let r = try await KeniMotion.shared.run { try await engine.taskAction("ai:parseNotes", ["wsId": .string(ws), "boardId": .string(board), "text": .string(text)]) }
                let tasks = r["tasks"].array.map { TaskQuickAdd.Fields(keni: $0.object) }
                if tasks.isEmpty { toasts.push(Toast(title: "No action items found")) } else { drafts = tasks.map { Draft(task: $0) } }
            } catch { toasts.push(Toast(tone: .error, title: "Couldn't read the notes", description: Engine.message(error))) }
        }
    }

    // MARK: where, and creating

    private func begin() {
        guard board.isEmpty else { return }
        let s = engine.state
        if let d = router.quickAddDraft { text = d.title; details = d.description ?? "" }
        let visible = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let start = [boardId, listId.flatMap { s.lists[$0]?.str("boardId") }, currentBoard(s)].compactMap { $0 }.first { id in visible.contains { $0.id == id } }
        pick(start ?? visible.first?.id ?? "")
        if let listId, s.lists[listId]?.str("boardId") == board { list = listId }
        focused = true
        #if DEBUG
        if let q = TaskLaunch.state, q.hasPrefix("quick:") { text = String(q.dropFirst(6)).replacingOccurrences(of: "\\n", with: "\n") }
        #endif
    }

    private func pick(_ b: String) {
        let s = engine.state
        board = b
        ignored = []
        list = (s.boards[b]?.strings("listOrder") ?? []).first { s.lists[$0].map { !$0.bool("archived") } ?? false } ?? ""
    }

    private func currentBoard(_ s: AppState) -> String? {
        for r in router.stack.reversed() {
            if case .board(let id, _) = r { return id }
            if case .task(let id) = r { return s.tasks[id]?.str("boardId") }
        }
        return nil
    }

    /// Why a task can't go there, or nil: the board or list may have gone while this was open.
    private func problem() -> String? {
        let s = engine.state
        guard let b = s.boards[board], !b.bool("archived"), T.canSeeBoard(s, b, s.userId) else { return "That board isn’t there any more. Pick another one." }
        guard let l = s.lists[list], l.str("boardId") == board, !l.bool("archived") else { return "This board has no list to add to. Pick another board or list." }
        return nil
    }

    private func create(_ r: TaskQuickAdd.Fields?) {
        guard var r, !r.title.isEmpty else { return }
        if let why = problem() { error = why; return }
        r.description = details.trimmingCharacters(in: .whitespacesAndNewlines)
        var id = ""
        engine.edit { id = r.add(to: &$0, board: board, list: list) }
        guard engine.state.tasks[id] != nil else { error = "Something went wrong on this device. Your text is still here, so try again."; return }
        toasts.push(Toast(tone: .success, title: "Task created", actionLabel: "Open") { [router] in router.go(.task(id)) })
        if let again = r.repeats {
            repeating = Repeating(id: id, rule: TaskRecurrence.rule(from: again, start: r.due ?? T.todayISO(), time: r.time))
        } else { dismiss() }
    }

    private func createAll() {
        let chosen = (drafts ?? []).filter { $0.on && !$0.task.title.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !chosen.isEmpty else { return }
        if let why = problem() { drafts = nil; error = why; return }
        let undo = engine.undoable("Created \(chosen.count) tasks") { s in for d in chosen { _ = d.task.add(to: &s, board: board, list: list) } }
        dismiss()
        toasts.push(Toast(tone: .success, title: "\(chosen.count) tasks created", actionLabel: undo == nil ? nil : "Undo",
                          action: undo.map { u in { [engine, toasts] in engine.undo(u, toasts: toasts) } }))
    }
}

/// What a quick-add line means, once the person has kept or switched off what was recognised.
@MainActor
enum TaskQuickAdd {
    struct Fields: Equatable {
        var title = ""
        var description = ""
        var assignees: [String] = []
        var labels: [String] = []
        var priority = "none"
        var due: String?
        var time: String?
        var repeats: QuickAddRepeat?

        init(title: String) { self.title = title }

        /// A task Keni AI found in pasted notes (`ai:parseNotes`).
        init(keni d: Doc) {
            title = d.string("title")
            assignees = d.str("assigneeId").map { [$0] } ?? []
            labels = d.strings("labelIds")
            priority = d.string("priority", "none")
            due = d.str("dueDate")
        }

        /// Adds the task and tells the people it's assigned to.
        @MainActor func add(to s: inout AppState, board: String, list: String) -> String {
            var followers = [s.userId]
            for a in assignees where !followers.contains(a) { followers.append(a) }
            let id = Engine.addTask(&s, board: board, list: list, title: title.trimmingCharacters(in: .whitespacesAndNewlines), extra: [
                "description": .string(description), "assigneeIds": .strings(assignees), "labelIds": .strings(labels), "priority": .string(priority),
                "dueDate": .from(due), "dueTime": .from(time), "followers": .strings(followers),
            ])
            if let t = s.tasks[id] { for a in assignees where a != s.userId { Engine.notify(&s, a, "assigned", t, "assigned you to") } }
            return id
        }
    }

    static func context(_ s: AppState, board b: Doc?) -> QuickAddContext {
        QuickAddContext(today: T.todayISO(),
                        members: (b.map { TaskOps.people(s, board: $0) } ?? []).map { QuickAddMember(id: $0.id, name: $0.string("name"), email: $0.str("email")) },
                        labels: (b?.docs("labels") ?? []).map { QuickAddLabel(id: $0.id, name: $0.string("name")) })
    }

    static func key(_ t: QuickAddToken) -> String { "\(t.start):\(t.kind.rawValue)" }

    /// Lines without their bullets, numbers or checkboxes.
    static func lines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.replacing(/^\s*(?:[-*•]|\d+[.)]|\[[ xX]\])\s*/, with: "").trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// `applyTokens`: the title without the words that became fields.
    static func fields(_ input: String, _ p: QuickAddResult, ignoring: Set<String>, due fallback: String? = nil) -> Fields {
        let keep = p.tokens.filter { !ignoring.contains(key($0)) }, ns = input as NSString
        var title = "", at = 0
        for t in keep.sorted(by: { $0.start < $1.start }) where t.start >= at && t.end <= ns.length {
            title += ns.substring(with: NSRange(location: at, length: t.start - at))
            at = t.end
        }
        title += ns.substring(from: at)
        title = title.replacing(/\s+/, with: " ").replacing(/\s+([,.;:!?])/) { String($0.1) }.trimmingCharacters(in: .whitespaces)
        var f = Fields(title: title.isEmpty ? input.trimmingCharacters(in: .whitespacesAndNewlines) : title)
        let has = { (k: QuickAddToken.Kind) in keep.contains { $0.kind == k } }
        f.assignees = keep.filter { $0.kind == .assignee }.map(\.value)
        f.labels = keep.filter { $0.kind == .label }.map(\.value)
        if has(.priority) { f.priority = p.priority.rawValue }
        f.due = (has(.date) || has(.repeat) || has(.time) ? p.dueDate : nil) ?? fallback
        f.time = has(.time) ? p.dueTime : nil
        f.repeats = has(.repeat) ? p.repeat : nil
        return f
    }
}
