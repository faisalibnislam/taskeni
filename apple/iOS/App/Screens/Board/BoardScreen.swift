import SwiftUI
import TaskeniKit

/// The board's filters (controller.jsx `ui.filters` + `boardQ`).
struct BoardFilters: Equatable {
    var q = ""
    var assignees: [String] = []
    var labels: [String] = []
    var priority: [String] = []
    var due = "any"
    var done = "any"

    var isEmpty: Bool { assignees.isEmpty && labels.isEmpty && priority.isEmpty && due == "any" && done == "any" }

    func pass(_ t: Doc, today: String) -> Bool {
        let q = q.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty && !(t.string("title").lowercased().contains(q) || t.string("description").lowercased().contains(q)
                            || t.string("key").lowercased().contains(q)) { return false }
        if !assignees.isEmpty && !assignees.contains(where: t.strings("assigneeIds").contains) { return false }
        if !labels.isEmpty && !labels.contains(where: t.strings("labelIds").contains) { return false }
        if !priority.isEmpty && !priority.contains(t.string("priority", "none")) { return false }
        if done == "open" && t.bool("done") { return false }
        if done == "done" && !t.bool("done") { return false }
        let d = t.str("dueDate")
        switch due {
        case "overdue": if !((d.map { $0 < today } ?? false) && !t.bool("done")) { return false }
        case "today": if d != today { return false }
        case "week": if !(d.map { $0 >= today && $0 <= T.addDays(today, 7) } ?? false) { return false }
        case "none": if d != nil && d != "" { return false }
        default: break
        }
        return true
    }
}

/// A board (generated/ScrBoard.jsx + controller.jsx `boardVM`): header, toolbar, and its six views.
struct BoardScreen: View {
    let boardId: String
    let initialView: String?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var view = "board"
    @State private var filters = BoardFilters()
    @State private var showFilters = false
    @State private var editingName = false
    @State private var nameDraft = ""
    @State private var editingDesc = false
    @State private var descDraft = ""
    @State private var newTaskList: String?
    @State private var addingList = false

    var body: some View {
        let s = engine.state
        if let b = s.boards[boardId], T.canSeeBoard(s, b, s.userId) {
            content(b, s)
                .onAppear { if let v = initialView { view = v } }
        } else {
            Page {
                TKEmptyState(icon: "lock", title: "You can’t see this board",
                             description: "It may be private, archived, or deleted. Ask a board member to add you.", big: true,
                             action: ("All boards", { router.go(.boards) }))
            }
        }
    }

    private func content(_ b: Doc, _ s: AppState) -> some View {
        let today = T.todayISO()
        let all = s.tasks.values.filter {
            $0.str("boardId") == boardId && !$0.bool("archived") && $0.str("parentId") == nil && ($0.str("snoozedUntil") ?? "") <= today
        }
        let shown = all.filter { filters.pass($0, today: today) }
        let lists = b.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }
        let pad = TKSpace.pagePadX(width: width)

        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                header(b, s).padding(.horizontal, pad)
                toolbar(b, s).padding(.horizontal, pad).padding(.top, 16).padding(.bottom, 12)
                switch view {
                case "list": BoardListView(board: b, lists: lists, tasks: shown).padding(.horizontal, pad)
                case "table": BoardTableView(board: b, tasks: shown).padding(.horizontal, pad)
                case "calendar": BoardCalendarView(board: b, tasks: shown).padding(.horizontal, pad)
                case "timeline": BoardTimelineView(board: b, tasks: shown).padding(.horizontal, pad)
                case "guide": BoardGuideView(board: b).padding(.horizontal, pad)
                default: columns(b, lists: lists, all: all, shown: shown, pad: pad)
                }
            }
            .padding(.top, 92)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showFilters) { BoardFilterSheet(board: b, filters: $filters).presentationDetents([.medium, .large]) }
        .sheet(item: Binding(get: { newTaskList.map(Ident.init) }, set: { newTaskList = $0?.id })) { l in
            QuickAddSheet(boardId: boardId, listId: l.id)
        }
    }

    // MARK: header

    private func header(_ b: Doc, _ s: AppState) -> some View {
        let starred = s.stars[b.id] != nil
        let members = b.strings("memberIds").compactMap { s.users[$0] }
        return VStack(alignment: .leading, spacing: 12) {
            if editingName {
                HStack(spacing: 8) {
                    TKInput(nil, placeholder: "Board name", text: $nameDraft, onSubmit: saveName)
                    TKButton("Save", variant: .primary, size: .sm, action: saveName)
                    TKButton("Cancel", variant: .subtle, size: .sm) { editingName = false }
                }
            } else {
                FlowRow(spacing: 12) {
                    HStack(spacing: 12) {
                        TKBoardIcon(board: b, size: .xl)
                        Button { nameDraft = b.string("name"); editingName = true } label: {
                            Text(b.string("name")).tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text("Rename board"))
                        Button { engine.toggleStar(b.id) } label: {
                            Image(systemName: starred ? "star.fill" : "star").font(.system(size: 17))
                                .foregroundStyle(starred ? Color(hex: 0xB08D1A) : TK.textTertiary)
                        }
                        .buttonStyle(.plain).tkHitSlop()
                        .accessibilityLabel(Text(starred ? "Remove from Starred" : "Add to Starred"))
                    }
                    visibilityMenu(b)
                }
            }
            if editingDesc {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Description", text: $descDraft, axis: .vertical).lineLimit(2...6).tkFont(.bodySm)
                        .padding(10).background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
                    HStack(spacing: 8) {
                        TKButton("Save", variant: .primary, size: .sm) {
                            engine.patchBoard(b.id, ["description": .string(descDraft.trimmingCharacters(in: .whitespacesAndNewlines))]); editingDesc = false
                        }
                        TKButton("Cancel", variant: .subtle, size: .sm) { editingDesc = false }
                    }
                }
            } else {
                Button { descDraft = b.string("description"); editingDesc = true } label: {
                    Text(b.string("description").isEmpty ? "Add a description" : b.string("description"))
                        .tkFont(.bodySm)
                        .foregroundStyle(b.string("description").isEmpty ? TK.textTertiary : TK.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                TKAvatarGroup(people: members.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 4, size: .md)
                TKButton("Invite", icon: "users", size: .sm) { router.go(.members) }
                BoardSettingsMenu(board: b)
                Spacer(minLength: 0)
                TKButton("New task", icon: "plus", variant: .primary, size: .sm) {
                    newTaskList = b.strings("listOrder").first { s.lists[$0].map { !$0.bool("archived") } ?? false }
                }
            }
            .frame(height: 44)
        }
    }

    private func visibilityMenu(_ b: Doc) -> some View {
        let priv = b.str("visibility") == "private"
        return Menu {
            Picker("Who can see it", selection: Binding(get: { priv ? "private" : "workspace" }, set: { engine.patchBoard(b.id, ["visibility": .string($0)]) })) {
                Label("Everyone in the workspace", systemImage: "person.3").tag("workspace")
                Label("Only added members", systemImage: "lock").tag("private")
            }
        } label: {
            HStack(spacing: 6) {
                TKIcon(priv ? "lock" : "users", size: 13)
                Text(priv ? "Private" : "Workspace visible")
            }
            .tkFont(.control(12))
            .foregroundStyle(priv ? TK.textSecondary : TK.textSuccess)
            .padding(.horizontal, 8).frame(height: 22)
            .background(priv ? TK.surfaceMuted : TK.surfaceSuccessSubtle, in: .rect(cornerRadius: 4))
        }
        .tkHitSlop()
    }

    private func saveName() {
        let n = nameDraft.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { engine.patchBoard(boardId, ["name": .string(n)]) }
        editingName = false
    }

    // MARK: toolbar

    private func toolbar(_ b: Doc, _ s: AppState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                TKSegmented(options: [("board", "Board", nil), ("list", "List", nil), ("table", "Table", nil), ("calendar", "Calendar", nil),
                                      ("timeline", "Timeline", nil), ("guide", "Guide", nil)], selection: $view)
            }
            .scrollIndicators(.hidden)
            HStack(spacing: 8) {
                TKSearchField(placeholder: "Search this board", text: $filters.q)
                Button { showFilters = true } label: {
                    HStack(spacing: 6) {
                        TKIcon("funnel", size: 14)
                        Text(filters.isEmpty ? "Filter" : "Filter · \(activeCount)")
                    }
                    .tkFont(.control(13)).foregroundStyle(TK.textPrimary)
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(filters.isEmpty ? TK.borderDefault : TK.textPrimary, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip("Mine", on: filters.assignees == [s.userId]) { filters.assignees = filters.assignees == [s.userId] ? [] : [s.userId] }
                    chip("Due this week", on: filters.due == "week") { filters.due = filters.due == "week" ? "any" : "week" }
                    chip("Hide done", on: filters.done == "open") { filters.done = filters.done == "open" ? "any" : "open" }
                    if !filters.isEmpty { TKButton("Clear all", variant: .subtle, size: .sm) { filters = BoardFilters(q: filters.q) } }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var activeCount: Int {
        filters.assignees.count + filters.labels.count + filters.priority.count + (filters.due == "any" ? 0 : 1) + (filters.done == "any" ? 0 : 1)
    }

    private func chip(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).tkFont(.control(13))
                .foregroundStyle(on ? TK.textInverse : TK.textPrimary)
                .padding(.horizontal, 12).frame(height: 30)
                .background(on ? TK.textPrimary : TK.surfaceDefault, in: .capsule)
                .overlay(Capsule().strokeBorder(on ? TK.textPrimary : TK.borderDefault, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    // MARK: Board view: columns that page sideways on phones

    private func columns(_ b: Doc, lists: [Doc], all: [Doc], shown: [Doc], pad: CGFloat) -> some View {
        let phone = width < TKSize.compactMax
        let colWidth = phone ? width - 2 * pad - 24 : TKSize.boardColumn
        return ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: TKSpace.gapBoardColumn) {
                ForEach(lists, id: \.id) { l in
                    BoardColumn(board: b, list: l,
                                cards: shown.filter { $0.str("listId") == l.id }.sorted { ($0.num("order") ?? 0) < ($1.num("order") ?? 0) },
                                totalIn: all.filter { $0.str("listId") == l.id }.count,
                                filtered: !filters.isEmpty || !filters.q.isEmpty)
                        .frame(width: colWidth)
                }
                addListTile(b).frame(width: phone ? colWidth : 260)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, pad, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.top, 4)
    }

    @State private var newListName = ""

    private func addListTile(_ b: Doc) -> some View {
        Group {
            if addingList {
                VStack(alignment: .leading, spacing: 8) {
                    TKInput(nil, placeholder: "List name", text: $newListName, size: .md) { saveList(b) }
                    HStack(spacing: 8) {
                        TKButton("Add list", variant: .primary, size: .sm) { saveList(b) }
                        TKButton("Cancel", variant: .subtle, size: .sm) { addingList = false }
                    }
                }
                .padding(12)
                .background(TK.surfaceSunken, in: .rect(cornerRadius: 7))
            } else {
                Button { addingList = true; newListName = "" } label: {
                    HStack(spacing: 8) { TKIcon("plus", size: 15); Text("Add another list") }
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12).padding(.horizontal, 16)
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func saveList(_ b: Doc) {
        let n = newListName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { addingList = false; return }
        engine.addList(board: b.id, name: n)
        newListName = ""
    }
}

struct Ident: Identifiable { let id: String }

/// One column of the Board view (`DS.BoardColumn`, ScrBoard.jsx `lists`): header with count, the
/// cards (drag to move or reorder), the composer, and Add task.
struct BoardColumn: View {
    let board: Doc
    let list: Doc
    let cards: [Doc]
    let totalIn: Int
    let filtered: Bool
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var composing = false
    @State private var draft = ""
    @State private var renaming = false
    @State private var nameDraft = ""
    @State private var targeted = false
    @FocusState private var composerFocused: Bool

    var body: some View {
        let s = engine.state
        let wip = list.int("wipLimit")
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(TK.accent).frame(width: 7, height: 7)
                if renaming {
                    TKInput(nil, placeholder: "List name", text: $nameDraft, size: .md) { saveName() }
                    TKIconButton("check", label: "Save list name", variant: .primary, size: .sm, action: saveName)
                } else {
                    Text(list.string("name")).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary).lineLimit(1)
                    Text(wip.map { "\(totalIn) / \($0)" } ?? "\(totalIn)").tkFont(.labelSm)
                        .foregroundStyle(wip.map { totalIn > $0 } ?? false ? TK.textDanger : TK.textTertiary)
                    if board.str("completionListId") == list.id { TKTag(text: "", tone: "teal", size: .sm, icon: "circle-check").accessibilityLabel(Text("Completes tasks moved here")) }
                    Spacer(minLength: 0)
                    TKIconButton("plus", label: "Add task to \(list.string("name"))", size: .sm) { composing = true; composerFocused = true }
                    Menu {
                        Button("Rename", systemImage: "pencil") { nameDraft = list.string("name"); renaming = true }
                        Button("Add task", systemImage: "plus") { composing = true }
                        Button("Set as completion list", systemImage: "checkmark.circle") { engine.patchBoard(board.id, ["completionListId": .string(list.id)]) }
                        Divider()
                        Button("Archive list", systemImage: "archivebox", role: .destructive) {
                            engine.archiveList(list.id)
                            toasts.push(Toast(title: "List archived"))
                        }
                    } label: {
                        TKIcon("ellipsis", size: 14).foregroundStyle(TK.textTertiary).frame(width: 28, height: 28)
                    }
                    .tkHitSlop()
                    .accessibilityLabel(Text("List actions for \(list.string("name"))"))
                }
            }
            .padding(.top, 4).padding(.horizontal, 8).padding(.bottom, 12)

            VStack(spacing: TKSpace.gapBoardCard) {
                if cards.isEmpty && !composing {
                    Text(totalIn == 0 ? "No tasks in this list yet. Drag a card over, or create one to get the list started." : "No tasks match the current filters.")
                        .tkFont(.bodySm).foregroundStyle(TK.textTertiary)
                        .padding(.vertical, 16).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
                ForEach(Array(cards.enumerated()), id: \.element.id) { i, t in
                    let vm = TaskVM(t, in: s)
                    TKTaskCard(task: vm, onToggle: { engine.toggleDone(t.id, toasts: toasts) }, onOpen: { router.go(.task(t.id)) },
                               menu: AnyView(TaskMenu(task: t)))
                        .draggable(t.id) { TKTaskCard(task: vm, onToggle: {}, onOpen: {}).frame(width: 260).tkShadow(.drag) }
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first, id != t.id else { return false }
                            engine.moveTask(id, to: list.id, index: i, toasts: toasts)
                            return true
                        }
                }
                if composing {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Task title", text: $draft, prompt: Text("Task title, then press Enter").foregroundStyle(TK.textPlaceholder), axis: .vertical)
                            .lineLimit(1...4).tkFont(.bodySm).focused($composerFocused)
                            .onSubmit(addTask)
                            .submitLabel(.done)
                        HStack(spacing: 8) {
                            TKButton("Add task", variant: .primary, size: .sm, action: addTask)
                            TKButton("Cancel", variant: .subtle, size: .sm) { composing = false; draft = "" }
                        }
                    }
                    .padding(12)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.accent, lineWidth: 1))
                    .tkShadow(.sm)
                }
            }
            Button { composing = true; composerFocused = true } label: {
                HStack(spacing: 8) { TKIcon("plus", size: 15); Text("Add task") }
                    .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
        .padding(12)
        .background(targeted ? TK.sage150 : TK.surfaceSunken, in: .rect(cornerRadius: 7))
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first else { return false }
            engine.moveTask(id, to: list.id, index: nil, toasts: toasts)
            return true
        } isTargeted: { targeted = $0 }
    }

    private func addTask() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { composing = false; return }
        engine.addTask(board: board.id, list: list.id, title: title, toasts: toasts)
        draft = ""
        composerFocused = true
    }

    private func saveName() {
        let n = nameDraft.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { engine.renameList(list.id, n) }
        renaming = false
    }
}

/// A card's "…" menu (controller.jsx `taskMenu`, the common actions).
struct TaskMenu: View {
    let task: Doc
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        Menu {
            Button("Open", systemImage: "arrow.up.right") { router.go(.task(task.id)) }
            Button(task.bool("done") ? "Reopen" : "Mark complete", systemImage: "checkmark.circle") { engine.toggleDone(task.id, toasts: toasts) }
            Menu("Move to list", systemImage: "arrow.right") {
                let b = engine.state.boards[task.string("boardId")] ?? [:]
                ForEach(b.strings("listOrder").compactMap { engine.state.lists[$0] }.filter { !$0.bool("archived") }, id: \.id) { l in
                    Button(l.string("name")) { engine.moveTask(task.id, to: l.id, index: nil, toasts: toasts) }
                }
            }
            Button("Copy link", systemImage: "link") {
                UIPasteboard.general.string = engine.http.cloudURL.absoluteString.isEmpty ? "" : TaskLinks.url(for: task).absoluteString
                toasts.push(Toast(title: "Link copied"))
            }
            Divider()
            Button("Archive", systemImage: "archivebox", role: .destructive) {
                engine.patchTask(task.id, ["archived": true], log: "archived this task")
                toasts.push(Toast(title: "Task archived", actionLabel: "Undo") { engine.patchTask(task.id, ["archived": false]) })
            }
        } label: {
            TKIcon("ellipsis", size: 14).foregroundStyle(TK.textSecondary)
                .frame(width: 28, height: 28)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderDefault, lineWidth: 1))
        }
        .tkHitSlop()
        .accessibilityLabel(Text("Task actions for \(task.string("title"))"))
    }
}

enum TaskLinks {
    static func url(for t: Doc) -> URL {
        ServerConfig.production.appURL(path: "/b/\(t.string("boardId"))/t/\(t.id)")
    }
}

/// The board's settings menu (controller.jsx board settings, the ones that work on a phone).
struct BoardSettingsMenu: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var look = false

    var body: some View {
        let starred = engine.state.stars[board.id] != nil
        Menu {
            Button(starred ? "Remove from Starred" : "Add to Starred", systemImage: "star") { engine.toggleStar(board.id) }
            Button("Icon and colour", systemImage: "paintpalette") { look = true }
            Button("Board members", systemImage: "person.2") { router.go(.members) }
            Divider()
            Button("Archive board", systemImage: "archivebox", role: .destructive) {
                engine.setBoardArchived(board.id, true)
                router.go(.boards)
                toasts.push(Toast(title: "Board archived", actionLabel: "Undo") { engine.setBoardArchived(board.id, false) })
            }
        } label: {
            TKIcon("sliders-horizontal", size: 14).foregroundStyle(TK.textSecondary)
                .frame(width: 28, height: 28)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderDefault, lineWidth: 1))
        }
        .tkHitSlop()
        .accessibilityLabel(Text("Board settings"))
        .sheet(isPresented: $look) { BoardLookSheet(board: board) }
    }
}

struct BoardLookSheet: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var icon = ""
    @State private var color = ""

    var body: some View {
        NavigationStack {
            ScrollView { BoardLookPicker(icon: $icon, color: $color).padding(20) }
                .navigationTitle("Icon and colour").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { engine.patchBoard(board.id, ["icon": .string(icon), "color": .string(color)]); dismiss() }
                    }
                }
        }
        .onAppear {
            icon = board.str("icon") ?? "columns-3"
            color = board.str("color") ?? TKBoardColor.palette[Int(TKBoardColor.fnv1a(board.id) % UInt32(TKBoardColor.palette.count))].0
        }
        .presentationDetents([.medium, .large])
    }
}

/// The board's filter popover, as a sheet.
struct BoardFilterSheet: View {
    let board: Doc
    @Binding var filters: BoardFilters
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let s = engine.state
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    field("Assignees") {
                        TKMultiSelect(placeholder: "Anyone", options: board.strings("memberIds").compactMap { id in s.users[id].map { (id, $0.string("name")) } },
                                      selection: $filters.assignees)
                    }
                    field("Labels") {
                        TKMultiSelect(placeholder: "Any label", options: board.docs("labels").map { ($0.id, $0.string("name")) }, selection: $filters.labels)
                    }
                    field("Priority") {
                        TKMultiSelect(placeholder: "Any priority", options: TKPriority.allCases.map { ($0.rawValue, $0.label) }, selection: $filters.priority)
                    }
                    field("Due date") {
                        TKSelect(options: [("any", "Any due date"), ("overdue", "Overdue"), ("today", "Due today"), ("week", "Due in 7 days"), ("none", "No due date")],
                                 selection: $filters.due)
                    }
                    field("Completion") {
                        TKSelect(options: [("any", "All tasks"), ("open", "Open only"), ("done", "Completed only")], selection: $filters.done)
                    }
                    TKButton("Clear all", icon: "x", variant: .subtle, size: .sm) { filters = BoardFilters(q: filters.q) }
                }
                .padding(20)
            }
            .navigationTitle("Filters").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).tkFont(.label).foregroundStyle(TK.textSecondary)
            content()
        }
    }
}

/// List view: one section per list, task rows.
struct BoardListView: View {
    let board: Doc
    let lists: [Doc]
    let tasks: [Doc]
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state
        VStack(alignment: .leading, spacing: 24) {
            ForEach(lists, id: \.id) { l in
                let rows = tasks.filter { $0.str("listId") == l.id }.sorted { ($0.num("order") ?? 0) < ($1.num("order") ?? 0) }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Text(l.string("name")).tkFont(.label).foregroundStyle(TK.textSecondary)
                        Text("\(rows.count)").tkFont(.labelSm).foregroundStyle(TK.textTertiary)
                    }
                    VStack(spacing: 0) {
                        if rows.isEmpty {
                            Text("No tasks in this list.").tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, t in
                            TKTaskRow(task: TaskVM(t, in: s)) { engine.toggleDone(t.id, toasts: toasts) } onOpen: { router.go(.task(t.id)) }
                            if i < rows.count - 1 { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                        }
                    }
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
                    .clipShape(.rect(cornerRadius: 7))
                    .tkShadow(.xs)
                }
            }
        }
    }
}
