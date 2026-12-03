import SwiftUI
import TaskeniKit

/// A task (generated/TaskOpen.jsx + controller.jsx `taskVM`): full screen on phones, like the web's
/// compact drawer. Breadcrumb, title, Complete, the property rows, then Overview / Activity / Files.
struct TaskScreen: View {
    let taskId: String
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var tab = "overview"
    @State private var title = ""
    @State private var editingDesc = false
    @State private var desc = ""
    @State private var comment = ""
    @State private var newItem: [String: String] = [:]
    @FocusState private var titleFocused: Bool

    var body: some View {
        let s = engine.state
        if let t = s.tasks[taskId] {
            content(t, s)
        } else {
            Page {
                TKEmptyState(icon: "file-text", title: "This task isn’t here", description: "It was deleted, or it’s on a board you can’t see.", big: true,
                             action: ("Back", { router.back() }))
            }
        }
    }

    private func content(_ t: Doc, _ s: AppState) -> some View {
        let board = s.boards[t.string("boardId")] ?? [:]
        let list = s.lists[t.string("listId")]
        let comments = s.comments[taskId] ?? []
        let history = s.activity[taskId] ?? []
        return Page {
            VStack(alignment: .leading, spacing: 0) {
                // Breadcrumb
                HStack(spacing: 6) {
                    TKBoardIcon(board: board, size: .xs)
                    Button(board.string("name")) { router.go(.board(board.id, view: nil)) }.buttonStyle(.plain)
                    TKIcon("chevron-right", size: 12)
                    Text(list?.string("name") ?? "")
                    if !t.string("key").isEmpty { Text("· " + t.string("key")) }
                    Spacer(minLength: 0)
                    TaskMenu(task: t)
                }
                .tkFont(.meta).foregroundStyle(TK.textTertiary)
                .padding(.bottom, 12)

                TextField("Task title", text: $title, axis: .vertical)
                    .font(.custom("Geist-Light", size: 24, relativeTo: .title2))
                    .tracking(-0.48)
                    .foregroundStyle(t.bool("done") ? TK.textTertiary : TK.textPrimary)
                    .focused($titleFocused)
                    .onSubmit { saveTitle(t) }
                    .onChange(of: titleFocused) { _, f in if !f { saveTitle(t) } }
                    .onAppear { title = t.string("title") }
                    .onChange(of: t.string("title")) { _, v in if !titleFocused { title = v } }

                TKButton(t.bool("done") ? "Completed" : "Mark complete", icon: "check", variant: t.bool("done") ? .primary : .secondary, size: .sm) {
                    engine.toggleDone(taskId, toasts: toasts)
                }
                .padding(.top, 12).padding(.bottom, 16)

                properties(t, board: board, s)

                TKTabs(items: [("overview", "Overview", nil), ("activity", "Activity", history.count + comments.count),
                               ("files", "Files", t.docs("attachments").isEmpty ? nil : t.docs("attachments").count)],
                       selection: $tab)
                    .padding(.top, 20).padding(.bottom, 16)

                switch tab {
                case "activity": activity(history, comments, s)
                case "files": files(t)
                default: overview(t, comments, s)
                }
            }
        }
    }

    private func saveTitle(_ t: Doc) {
        let v = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !v.isEmpty, v != t.string("title") { engine.patchTask(taskId, ["title": .string(v)], log: "renamed this task") }
    }

    // MARK: properties

    private func properties(_ t: Doc, board: Doc, _ s: AppState) -> some View {
        let lists = board.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }
        let members = board.strings("memberIds").compactMap { id in s.users[id].map { (id, $0) } }
        let assignees = t.strings("assigneeIds")
        let labels = board.docs("labels")
        let labelIds = t.strings("labelIds")
        return VStack(alignment: .leading, spacing: 0) {
            row("list", "List") {
                Menu {
                    ForEach(lists, id: \.id) { l in Button(l.string("name")) { engine.moveTask(taskId, to: l.id, index: nil, toasts: toasts) } }
                } label: { Text(s.lists[t.string("listId")]?.string("name") ?? "—").tkFont(.bodySm).foregroundStyle(TK.textPrimary) }
            }
            row("users", "Assignees") {
                Menu {
                    ForEach(members, id: \.0) { id, u in
                        Button {
                            engine.setAssignees(taskId, assignees.contains(id) ? assignees.filter { $0 != id } : assignees + [id])
                        } label: {
                            if assignees.contains(id) { Label(u.string("name"), systemImage: "checkmark") } else { Text(u.string("name")) }
                        }
                    }
                } label: {
                    if assignees.isEmpty { Text("No one").tkFont(.bodySm).foregroundStyle(TK.textTertiary) } else {
                        FlowRow(spacing: 8) {
                            ForEach(assignees, id: \.self) { id in
                                if let u = s.users[id] {
                                    HStack(spacing: 6) { TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .xs); Text(u.string("name")).tkFont(.bodySm).foregroundStyle(TK.textPrimary) }
                                }
                            }
                        }
                    }
                }
                .menuActionDismissBehavior(.disabled)
            }
            row("tag", "Labels") {
                Menu {
                    ForEach(labels, id: \.id) { l in
                        Button {
                            engine.patchTask(taskId, ["labelIds": .strings(labelIds.contains(l.id) ? labelIds.filter { $0 != l.id } : labelIds + [l.id])])
                        } label: {
                            if labelIds.contains(l.id) { Label(l.string("name"), systemImage: "checkmark") } else { Text(l.string("name")) }
                        }
                    }
                } label: {
                    if labelIds.isEmpty { Text("None").tkFont(.bodySm).foregroundStyle(TK.textTertiary) } else {
                        FlowRow(spacing: 4) {
                            ForEach(labels.filter { labelIds.contains($0.id) }, id: \.id) { TKTag(text: $0.string("name"), tone: $0.str("tone"), size: .sm) }
                        }
                    }
                }
                .menuActionDismissBehavior(.disabled)
            }
            row("flag", "Priority") {
                Menu {
                    ForEach(TKPriority.allCases, id: \.self) { p in
                        Button(p.label) { engine.patchTask(taskId, ["priority": .string(p.rawValue)], log: "set the priority to " + p.label.lowercased()) }
                    }
                } label: {
                    let p = TKPriority(t.str("priority"))
                    if p == .none { Text("None").tkFont(.bodySm).foregroundStyle(TK.textTertiary) } else { TKPriorityBadge(level: p, size: .sm) }
                }
            }
            dateRow("calendar", "Start date", t.str("startDate")) { iso in
                engine.patchTask(taskId, ["startDate": iso.map(JSONValue.string) ?? .null], log: iso.map { "set the start date to " + T.fmtShort($0) } ?? "cleared the start date")
            }
            dateRow("calendar-days", "Due date", t.str("dueDate")) { iso in engine.setDue(taskId, iso) }
            if let series = t.str("seriesId").flatMap({ s.series[$0] }) {
                row("repeat", "Repeats") { Text(series.doc("rule").str("freq")?.capitalized ?? "Repeats").tkFont(.bodySm) }
            }
        }
    }

    private func row<C: View>(_ icon: String, _ label: String, @ViewBuilder _ value: () -> C) -> some View {
        HStack(alignment: .top, spacing: 12) {
            HStack(spacing: 8) { TKIcon(icon, size: 14); Text(label) }
                .tkFont(.label).foregroundStyle(TK.textTertiary)
                .frame(width: 116, alignment: .leading)
                .padding(.top, 8)
            value()
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .padding(.vertical, 4)
        }
        .frame(minHeight: 34)
    }

    private func dateRow(_ icon: String, _ label: String, _ iso: String?, set: @escaping (String?) -> Void) -> some View {
        row(icon, label) { TKDateButton(label: label, iso: iso, set: set) }
    }

    // MARK: overview

    private func overview(_ t: Doc, _ comments: [Doc], _ s: AppState) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            section("Description") {
                if editingDesc {
                    VStack(alignment: .trailing, spacing: 8) {
                        TextEditor(text: $desc).font(.custom("Geist-Regular", size: 14, relativeTo: .body))
                            .frame(minHeight: 140).padding(6)
                            .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
                        HStack(spacing: 8) {
                            TKButton("Cancel", variant: .subtle, size: .sm) { editingDesc = false }
                            TKButton("Save", variant: .primary, size: .sm) {
                                engine.patchTask(taskId, ["description": .string(desc)], log: "edited the description"); editingDesc = false
                            }
                        }
                    }
                } else {
                    Button { desc = t.string("description"); editingDesc = true } label: {
                        Group {
                            if t.string("description").isEmpty {
                                Text("Add a description…").foregroundStyle(TK.textTertiary)
                            } else {
                                Text((try? AttributedString(markdown: t.string("description"), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(t.string("description")))
                                    .foregroundStyle(TK.textPrimary)
                            }
                        }
                        .tkFont(.body)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            let subtasks = s.tasks.values.filter { $0.str("parentId") == taskId && !$0.bool("archived") }
            if !subtasks.isEmpty {
                section("Subtasks \(subtasks.filter { $0.bool("done") }.count)/\(subtasks.count)") {
                    VStack(spacing: 0) {
                        ForEach(subtasks, id: \.id) { st in
                            TKTaskRow(task: TaskVM(st, in: s), showGrip: false) { engine.toggleDone(st.id, toasts: toasts) } onOpen: { router.go(.task(st.id)) }
                        }
                    }
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
                }
            }
            ForEach(t.docs("checklists"), id: \.id) { cl in checklist(t, cl) }
            Button { addChecklist(t) } label: {
                HStack(spacing: 8) { TKIcon("plus", size: 14); Text("Add a checklist") }.tkFont(.bodySm).foregroundStyle(TK.textSecondary)
            }
            .buttonStyle(.plain)
            section("Comments") {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(comments, id: \.id) { c in commentView(c, s) }
                    if comments.isEmpty { Text("No comments yet.").tkFont(.bodySm).foregroundStyle(TK.textTertiary) }
                    VStack(alignment: .trailing, spacing: 8) {
                        TextField("Comment", text: $comment, prompt: Text("Write a comment. Type @ and a first name to mention someone.").foregroundStyle(TK.textPlaceholder), axis: .vertical)
                            .lineLimit(2...6).tkFont(.bodySm)
                            .padding(10)
                            .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
                        TKButton("Comment", variant: .primary, size: .sm) {
                            let b = comment.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !b.isEmpty else { return }
                            engine.addComment(taskId, b, toasts: toasts)
                            comment = ""
                        }
                        .disabled(comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased()).tkFont(.section).foregroundStyle(TK.textPrimary)
            content()
        }
    }

    private func checklist(_ t: Doc, _ cl: Doc) -> some View {
        let items = cl.docs("items")
        let done = items.filter { $0.bool("done") }.count
        return section("\(cl.string("title", "Checklist")) \(done)/\(items.count)") {
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: items.isEmpty ? 0 : Double(done) / Double(items.count)).tint(TK.textPrimary)
                ForEach(items, id: \.id) { it in
                    HStack(spacing: 10) {
                        TKCheckbox(checked: it.bool("done"), size: 18, label: it.string("text")) { toggleItem(t, cl.id, it.id) }
                        Text(it.string("text")).tkFont(.bodySm).foregroundStyle(it.bool("done") ? TK.textTertiary : TK.textPrimary).strikethrough(it.bool("done"))
                        Spacer(minLength: 0)
                        Button { removeItem(t, cl.id, it.id) } label: { TKIcon("x", size: 12).foregroundStyle(TK.textTertiary) }
                            .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Delete item"))
                    }
                }
                HStack(spacing: 8) {
                    TextField("Add an item", text: Binding(get: { newItem[cl.id] ?? "" }, set: { newItem[cl.id] = $0 }))
                        .tkFont(.bodySm).onSubmit { addItem(t, cl.id) }.submitLabel(.done)
                    TKButton("Add", size: .sm) { addItem(t, cl.id) }
                }
            }
        }
    }

    private func mutateChecklists(_ t: Doc, _ change: (inout [Doc]) -> Void) {
        var lists = t.docs("checklists")
        change(&lists)
        engine.patchTask(taskId, ["checklists": .docs(lists)])
    }

    private func toggleItem(_ t: Doc, _ cl: String, _ item: String) {
        mutateChecklists(t) { lists in
            guard let i = lists.firstIndex(where: { $0.id == cl }) else { return }
            var items = lists[i].docs("items")
            if let j = items.firstIndex(where: { $0.id == item }) { items[j]["done"] = .bool(!items[j].bool("done")) }
            lists[i]["items"] = .docs(items)
        }
    }

    private func removeItem(_ t: Doc, _ cl: String, _ item: String) {
        mutateChecklists(t) { lists in
            guard let i = lists.firstIndex(where: { $0.id == cl }) else { return }
            lists[i]["items"] = .docs(lists[i].docs("items").filter { $0.id != item })
        }
    }

    private func addItem(_ t: Doc, _ cl: String) {
        let text = (newItem[cl] ?? "").trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        mutateChecklists(t) { lists in
            guard let i = lists.firstIndex(where: { $0.id == cl }) else { return }
            lists[i]["items"] = .docs(lists[i].docs("items") + [["id": .string(UID.make("ci")), "text": .string(text), "done": false]])
        }
        newItem[cl] = ""
    }

    private func addChecklist(_ t: Doc) {
        mutateChecklists(t) { $0.append(["id": .string(UID.make("cl")), "title": "Checklist", "items": .array([])]) }
    }

    private func commentView(_ c: Doc, _ s: AppState) -> some View {
        let u = s.users[c.string("authorId")]
        return HStack(alignment: .top, spacing: 12) {
            TKAvatar(name: u?.string("name") ?? "Someone", src: u?.str("avatar"), color: u?.str("color"), size: .md)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(u?.string("name") ?? "Someone").font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary)
                    Text(T.relTime(c.num("createdAt") ?? Clock.nowMs)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
                Text((try? AttributedString(markdown: c.string("body"), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(c.string("body")))
                    .tkFont(.bodySm).foregroundStyle(TK.textPrimary).textSelection(.enabled)
            }
        }
        .contextMenu {
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = c.string("body") }
            if c.str("authorId") == s.userId {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    engine.edit { st in st.comments[taskId]?.removeAll { $0.id == c.id } }
                }
            }
        }
    }

    // MARK: activity and files

    private func activity(_ history: [Doc], _ comments: [Doc], _ s: AppState) -> some View {
        let items = (history.map { ($0.num("at") ?? 0, $0.string("userId"), $0.string("text")) }
                     + comments.map { ($0.num("createdAt") ?? 0, $0.string("authorId"), "commented: " + $0.string("body")) })
            .sorted { $0.0 > $1.0 }
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, x in
                let u = s.users[x.1]
                HStack(alignment: .top, spacing: 10) {
                    TKAvatar(name: u?.string("name") ?? "Someone", src: u?.str("avatar"), color: u?.str("color"), size: .xs)
                    VStack(alignment: .leading, spacing: 2) {
                        (Text(u?.string("name") ?? "Someone").font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline))
                         + Text(" " + x.2).font(.custom("Geist-Regular", size: 13, relativeTo: .subheadline)))
                            .foregroundStyle(TK.textPrimary)
                        Text(T.relTime(x.0)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                }
            }
            if items.isEmpty { Text("No activity yet.").tkFont(.bodySm).foregroundStyle(TK.textTertiary) }
        }
    }

    private func files(_ t: Doc) -> some View {
        let atts = t.docs("attachments")
        return VStack(alignment: .leading, spacing: 8) {
            if atts.isEmpty { TKEmptyState(icon: "paperclip", title: "No files", description: "Files attached on the web or the Mac app show here.") }
            ForEach(atts, id: \.id) { a in
                Button {
                    if let u = a.str("url").flatMap(URL.init(string:)) { UIApplication.shared.open(u) }
                } label: {
                    HStack(spacing: 12) {
                        TKIcon("file-text", size: 18).foregroundStyle(TK.textSecondary)
                            .frame(width: 36, height: 36).background(TK.surfaceMuted, in: .rect(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.string("name")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                            Text(ByteCountFormatter.string(fromByteCount: Int64(a.num("size") ?? 0), countStyle: .file)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
