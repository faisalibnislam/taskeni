import SwiftUI
import TaskeniKit

/// Quick add (features/QuickAdd.jsx): type a task with "tomorrow 3pm @lena #email !high", see what
/// was understood as chips, pick the board and list, add.
struct QuickAddSheet: View {
    var boardId: String?
    var listId: String?
    var dueDate: String?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var board = ""
    @State private var list = ""
    @FocusState private var focused: Bool

    var body: some View {
        let s = engine.state
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let b = s.boards[board]
        let lists = (b?.strings("listOrder") ?? []).compactMap { s.lists[$0] }.filter { !$0.bool("archived") }
        let parsed = QuickAdd.parse(text, context: QuickAddContext(
            today: T.todayISO(),
            members: (b?.strings("memberIds") ?? Array(s.workspace?.strings("memberIds") ?? [])).compactMap { id in
                s.users[id].map { QuickAddMember(id: id, name: $0.string("name"), email: $0.str("email")) } },
            labels: b?.docs("labels").map { QuickAddLabel(id: $0.id, name: $0.string("name")) }))
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Task", text: $text, prompt: Text("Task name, e.g. Send the deck tomorrow 3pm @lena !high").foregroundStyle(TK.textPlaceholder), axis: .vertical)
                        .lineLimit(1...5)
                        .font(.custom("Geist-Regular", size: 17, relativeTo: .body))
                        .foregroundStyle(TK.textPrimary)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { add(parsed) }
                        .padding(12)
                        .background(TK.surfaceDefault, in: .rect(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? TK.accent : TK.borderDefault, lineWidth: 1))
                    if !parsed.tokens.isEmpty || dueDate != nil {
                        FlowRow(spacing: 8) {
                            if let d = dueDate, parsed.dueDate == nil { TKTag(text: T.fmtShort(d), tone: "blue", icon: "calendar") }
                            ForEach(parsed.tokens.indices, id: \.self) { i in
                                let tk = parsed.tokens[i]
                                TKTag(text: tk.display, tone: tone(tk.kind), icon: icon(tk.kind))
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Board").tkFont(.label).foregroundStyle(TK.textSecondary)
                        TKSelect(options: boards.map { ($0.id, $0.string("name")) }, selection: $board, placeholder: "Choose a board")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("List").tkFont(.label).foregroundStyle(TK.textSecondary)
                        TKSelect(options: lists.map { ($0.id, $0.string("name")) }, selection: $list, placeholder: "Choose a list")
                    }
                }
                .padding(20)
            }
            .background(TK.surfacePage)
            .navigationTitle("Add a Task").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add Task") { add(parsed) }.disabled(parsed.title.trimmingCharacters(in: .whitespaces).isEmpty || board.isEmpty || list.isEmpty)
                }
            }
            .onChange(of: board) { _, nb in
                let first = (s.boards[nb]?.strings("listOrder") ?? []).first { s.lists[$0].map { !$0.bool("archived") } ?? false }
                if s.lists[list]?.str("boardId") != nb { list = first ?? "" }
            }
        }
        .onAppear {
            let s = engine.state
            board = boardId ?? currentBoard(s) ?? T.visibleBoards(s, s.userId).first { !$0.bool("archived") }?.id ?? ""
            list = listId ?? (s.boards[board]?.strings("listOrder") ?? []).first { s.lists[$0].map { !$0.bool("archived") } ?? false } ?? ""
            focused = true
        }
        .presentationDetents([.medium, .large])
    }

    private func currentBoard(_ s: AppState) -> String? {
        for r in router.stack.reversed() {
            if case .board(let id, _) = r { return id }
            if case .task(let id) = r { return s.tasks[id]?.str("boardId") }
        }
        return nil
    }

    private func add(_ p: QuickAddResult) {
        let title = p.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty, !board.isEmpty, !list.isEmpty else { return }
        var extra: Doc = [:]
        if !p.assigneeIds.isEmpty { extra["assigneeIds"] = .strings(p.assigneeIds) }
        if !p.labelIds.isEmpty { extra["labelIds"] = .strings(p.labelIds) }
        if p.priority.rawValue != "none" { extra["priority"] = .string(p.priority.rawValue) }
        if let d = p.dueDate ?? dueDate { extra["dueDate"] = .string(d) }
        if let t = p.dueTime { extra["dueTime"] = .string(t) }
        let id = engine.addTask(board: board, list: list, title: title, extra: extra)
        if !p.assigneeIds.isEmpty {
            engine.edit { s in
                guard let t = s.tasks[id] else { return }
                for a in p.assigneeIds where a != s.userId { Engine.notify(&s, a, "assigned", t, "assigned you to") }
            }
        }
        toasts.push(Toast(tone: .success, title: "Task added to " + (engine.state.lists[list]?.string("name") ?? "the list"),
                          actionLabel: "Open") { router.go(.task(id)) })
        dismiss()
    }

    private func tone(_ k: QuickAddToken.Kind) -> String {
        switch k { case .assignee: "lavender"; case .label: "green"; case .priority: "red"; case .date, .time: "blue"; case .repeat: "yellow" }
    }

    private func icon(_ k: QuickAddToken.Kind) -> String {
        switch k { case .assignee: "user"; case .label: "tag"; case .priority: "flag"; case .date: "calendar"; case .time: "clock"; case .repeat: "repeat" }
    }
}
