import SwiftUI
import TaskeniKit

/// The command palette (⌘K): one field that searches actions, boards, people and tasks, with
/// Keni AI search and "Ask Keni AI about …" last. Before typing it shows recent searches, recent
/// tasks and boards, then every action. ↑↓ move, Return runs the highlighted row, Esc closes.
struct CommandPalette: View {
    @State private var query = ""
    @State private var active = 0
    /// The results' laid-out height, so the sheet hugs them.
    @State private var listHeight: CGFloat = 0
    @State private var engine = SearchEngine()
    @AppStorage(RecentSearches.key) private var recentRaw = ""
    @FocusState private var fieldFocused: Bool
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow

    private var state: AppState { AppState.shared }
    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let items = self.items
        let current = min(active, max(0, items.count - 1))
        VStack(spacing: 0) {
            field(items: items, current: current)
            Divider()
            list(items: items, current: current)
            Divider()
            footer
        }
        .frame(width: 640)
        // No painted background: the system's sheet material shows through, as in other sheets.
        .task(id: trimmed) { await engine.run(trimmed, debounce: .milliseconds(200), limit: 8) }
        .onAppear {
            fieldFocused = true
            #if DEBUG
            // Screenshots and tests: `--palette-query <text>` (with `--demo-data`) starts typed.
            let args = ProcessInfo.processInfo.arguments
            if state.isDemo, query.isEmpty, let i = args.firstIndex(of: "--palette-query"), i + 1 < args.count { query = args[i + 1] }
            #endif
            if case .board(let id) = router.section { RecentBoards.add(id) }
        }
        .homeCardID("palette")
    }

    // MARK: - Parts

    private func field(items: [PaletteItem], current: Int) -> some View {
        HStack(spacing: 10) {
            Icon("search", size: 19, relativeTo: .title2).foregroundStyle(Palette.tertiary)
            TextField("Search or type a command", text: $query)
                .textFieldStyle(.plain)
                .font(.title2)
                .focused($fieldFocused)
                .onSubmit { run(items, at: current) }
                .onChange(of: query) { _, _ in active = 0 }
                .onKeyPress(.downArrow) { active = PaletteModel.move(current, by: 1, in: items); return .handled }
                .onKeyPress(.upArrow) { active = PaletteModel.move(current, by: -1, in: items); return .handled }
                .onKeyPress(.escape) { dismiss(); return .handled }
                .accessibilityLabel("Search boards, people, tasks and commands")
                .accessibilityIdentifier("palette.field")
            // Esc also closes when the field isn't focused.
            Button("Close") { dismiss() }
                .keyboardShortcut(.cancelAction)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }

    private func list(items: [PaletteItem], current: Int) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                if items.isEmpty {
                    Text("Nothing matches “\(trimmed)”.")
                        .font(.callout)
                        .foregroundStyle(Palette.tertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                            if i == 0 || items[i - 1].group != item.group {
                                Text(item.group.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Palette.secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.top, i == 0 ? 4 : 12)
                                    .padding(.bottom, 4)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            PaletteRow(item: item, active: i == current)
                                .id(item.id)
                                .onHover { if $0, active != i { active = i } }
                                .onTapGesture { run(items, at: i) }
                                .accessibilityAction { run(items, at: i) }
                        }
                    }
                    .padding(8)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                }
            }
            // Hugs its results (up to 420 pt) as you type, instead of a tall sheet that's mostly blank.
            .frame(height: items.isEmpty ? 120 : min(420, max(listHeight, 44)))
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: current) { _, i in
                guard items.indices.contains(i) else { return }
                proxy.scrollTo(items[i].id)
            }
        }
        .homeCardID("palette.list")
    }

    private var footer: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) { PaletteKey("↑"); PaletteKey("↓"); Text("to move") }
            HStack(spacing: 4) { PaletteKey("↩"); Text("to run") }
            if engine.smartLoading {
                HStack(spacing: 4) {
                    KeniMark(size: 12)
                    Text("Keni AI is searching by meaning…")
                }
                .accessibilityElement(children: .combine)
            }
            Spacer()
            HStack(spacing: 4) { PaletteKey("esc"); Text("to close") }
        }
        .font(.subheadline)
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Palette.raised.opacity(0.5))
    }

    // MARK: - Running

    private func run(_ items: [PaletteItem], at i: Int) {
        guard items.indices.contains(i), !items[i].disabled else { return }
        let item = items[i]
        if item.mode == .keepOpen { item.run(); return }
        if !trimmed.isEmpty { recentRaw = RecentSearches.adding(trimmed, to: recentRaw) }
        dismiss()
        // After the sheet leaves, so a sheet the action opens (Quick add) can present.
        let delay: Duration = item.mode == .opensSheet ? .milliseconds(350) : .milliseconds(50)
        Task { @MainActor in
            try? await Task.sleep(for: delay)
            item.run()
        }
    }

    // MARK: - Items

    private var items: [PaletteItem] {
        let text = PaletteModel.normalized(query)
        let boards = BoardSection.glances(state)
        let r = engine.results
        let boardItems = text.isEmpty ? [] : boards.map(boardItem)
        let people = text.isEmpty ? [] : r.people.map { p in
            PaletteItem(id: "p:\(p.id)", group: .people, title: p.name, hint: p.title ?? p.email, person: p) { [router] in router.openPerson(p.id) }
        }
        var tasks: [PaletteItem] = text.isEmpty ? [] : r.tasks.prefix(8).map { taskItem($0, group: .tasks) }
        if !text.isEmpty {
            tasks += r.deep.map { h in
                let where_ = h.match == .comment ? String(localized: "comment: ") : ""
                return taskItem(h.task, group: .tasks, icon: "message-square", hint: "\(h.task.key) · \(where_)\(h.snippet.isEmpty ? h.task.board : h.snippet)", focus: h.focus)
            }
        }
        let smart = text.isEmpty ? [] : r.smart.map { h in
            taskItem(h.task, group: .keniSearch, icon: "keni-ai", hint: "\(h.task.key) · \(h.commentId != nil ? String(localized: "comment: ") + h.snippet : h.task.board)", focus: h.focus)
        }
        let ask: PaletteItem? = text.isEmpty ? nil : PaletteItem(id: "ask", group: .keni, title: String(localized: "Ask Keni AI about “\(trimmed)”"), icon: "keni-ai") { [router, trimmed] in
            router.assistantQuestion = trimmed
            router.showAssistant = true
            router.showInspector = true
        }
        return PaletteModel.items(query: query, actions: actions(text: text), recentSearches: text.isEmpty ? recentSearchItems : [],
                                  recent: text.isEmpty ? recentItems(boards) : [], boards: boardItems, people: people,
                                  tasks: tasks, smart: smart, ask: ask)
    }

    private var recentSearchItems: [PaletteItem] {
        let list = RecentSearches.list(recentRaw)
        guard !list.isEmpty else { return [] }
        return list.map { q in
            PaletteItem(id: "rq:\(q)", group: .recentSearches, title: q, icon: "history", mode: .keepOpen) { query = q }
        } + [PaletteItem(id: "rq-clear", group: .recentSearches, title: String(localized: "Clear Recent Searches"), icon: "x", mode: .keepOpen) { recentRaw = "" }]
    }

    private func recentItems(_ boards: [HomeData.BoardGlance]) -> [PaletteItem] {
        let tasks = RecentTasks.list.prefix(4).map { t in
            PaletteItem(id: "rt:\(t.key)", group: .recent, title: t.title, hint: t.detail, icon: "clock") { [router] in router.openTask(t.key) }
        }
        let recentBoards = RecentBoards.ids.compactMap { id in boards.first { $0.id == id } }.prefix(3).map { b in
            var item = boardItem(b)
            item.group = .recent
            return item
        }
        return Array(tasks) + Array(recentBoards)
    }

    private func boardItem(_ b: HomeData.BoardGlance) -> PaletteItem {
        PaletteItem(id: "b:\(b.id)", group: .boards, title: b.name, hint: String(localized: "Board"), board: b) { [router] in
            RecentBoards.add(b.id)
            router.openBoard(b.id)
        }
    }

    private func taskItem(_ t: TaskSummary, group: PaletteItem.Group, icon: String? = nil, hint: String? = nil, focus: String? = nil) -> PaletteItem {
        let key = t.ref
        let detail = t.parent.map { String(localized: "in \($0.title)") } ?? t.key
        return PaletteItem(id: "t:\(t.id)\(focus ?? "")", group: group, title: t.title, hint: hint ?? "\(detail) · \(t.board)",
                           icon: icon ?? (t.done ? "circle-check" : "circle")) { [router] in
            RecentTasks.add(key: t.key, title: t.title, detail: "\(detail) · \(t.board)")
            router.openTask(key, focus: focus)
        }
    }

    /// The task the palette's task actions act on: the one in the window's panel.
    private var target: TaskSummary? {
        guard let key = router.inspectedTask else { return nil }
        if let h = state.home {
            for t in h.overdue + h.dueToday + h.upcoming + h.later where t.ref == key || t.id == key { return t }
        }
        return engine.results.tasks.first { $0.ref == key }
    }

    private func actions(text: String) -> [PaletteItem] {
        let router = router
        let state = state
        var out: [PaletteItem] = []
        func add(_ id: String, _ title: String, _ icon: String, shortcut: String? = nil, keywords: String = "",
                 disabled: Bool = false, mode: PaletteItem.Mode = .close, _ run: @escaping @MainActor () -> Void) {
            out.append(PaletteItem(id: "a:\(id)", group: .actions, title: title, icon: icon, shortcut: shortcut,
                                   keywords: keywords, disabled: disabled, mode: mode, run: run))
        }

        if !text.isEmpty {
            let q = trimmed
            add("search", String(localized: "Search Taskeni for “\(q)”"), "search", shortcut: "⌘F") { router.searchText = q; router.go(.search) }
        }

        // The task in the panel.
        if let t = target {
            add("done", t.done ? String(localized: "Mark “\(t.title)” as Not Done") : String(localized: "Mark “\(t.title)” as Done"),
                t.done ? "rotate-ccw" : "circle-check", keywords: "complete finish done reopen") { state.toggleDone(t) }
            add("open", String(localized: "Open Task Page"), "arrow-up-right", shortcut: "⌘O", keywords: "task page") { router.openTaskPage(t.ref) }
            add("dueToday", String(localized: "Set Due Date: Today"), "calendar", shortcut: "⌃T", keywords: "due date schedule") { state.reschedule(t, to: state.today) }
            add("dueTomorrow", String(localized: "Set Due Date: Tomorrow"), "calendar", shortcut: "⌃M", keywords: "due date schedule") { state.reschedule(t, to: DueText.add(1, to: state.today)) }
            add("dueNextWeek", String(localized: "Set Due Date: Next Week"), "calendar", shortcut: "⌃W", keywords: "due date schedule") { state.reschedule(t, to: DueText.nextWeek(from: state.today)) }
            if t.dueDate != nil {
                add("dueNone", String(localized: "Remove Due Date"), "calendar", keywords: "due date clear") { state.reschedule(t, to: nil) }
            }
            for p in Palette.priorities where p != t.priority {
                add("priority.\(p)", String(localized: "Set Priority: \(Palette.priority(p).label)"), "flag", keywords: "priority urgent high medium low") { state.setPriority(t, p) }
            }
            add("copyLink", String(localized: "Copy Link to Task"), "link", keywords: "url share") { Clipboard.copy(state.taskURL(t.boardId, t.id)) }
            add("copyKey", String(localized: "Copy Task Key"), "copy", keywords: "key id") { Clipboard.copy(t.key) }
        }

        add("new", String(localized: "Create Task…"), "plus", shortcut: "⌘N", keywords: "new add quick", mode: .opensSheet) { router.openQuickAdd() }
        add("myTasks", String(localized: "Open My Tasks"), "circle-check", shortcut: "⇧⌘M", keywords: "go assigned mine") { router.openMyTasks() }
        add("home", String(localized: "Go to Home"), "house", shortcut: "⇧⌘H", keywords: "go dashboard") { router.go(.home) }
        add("inbox", String(localized: "Open Inbox"), "inbox", shortcut: "⇧⌘I", keywords: "go notifications updates") { router.go(.inbox) }
        add("boards", String(localized: "Go to Boards"), "layout-grid", shortcut: "⇧⌘B", keywords: "go board all") { router.go(.boards) }
        add("keni", String(localized: "Keni AI"), "keni-ai", shortcut: "⌘J", keywords: "assistant ai ask chat") {
            router.showAssistant = true
            router.showInspector = true
        }
        add("catchUp", String(localized: "Catch Me Up"), "keni-ai", keywords: "keni ai summary changes") {
            router.assistantQuestion = String(localized: "Catch me up: what changed on my boards since I last looked?")
            router.showAssistant = true
            router.showInspector = true
        }
        add("team", String(localized: "Open Team"), "users", keywords: "go people members") { router.go(.team) }
        add("reports", String(localized: "Open Reports"), "chart-column", keywords: "go charts") { router.go(.reports) }
        add("activity", String(localized: "Open Activity"), "activity", keywords: "go history feed") { router.go(.activity) }
        add("analytics", String(localized: "Open Analytics"), "gauge", keywords: "go insights") { router.go(.analytics) }
        add("timesheet", String(localized: "Open Timesheet"), "clock", keywords: "go time hours") { router.go(.timesheet) }
        add("workload", String(localized: "Open Workload"), "users", keywords: "go capacity") { router.go(.workload) }
        add("settings", String(localized: "Open Settings"), "settings", shortcut: "⌘,", keywords: "preferences account") { router.openSettings() }
        add("workspaceSettings", String(localized: "Open Workspace Settings"), "settings", keywords: "admin members billing") { router.go(.workspaceSettings) }
        add("newWindow", String(localized: "New Window"), "app-window", shortcut: "⇧⌘N", keywords: "open") { [openWindow] in openWindow(id: "main") }
        add("shortcuts", String(localized: "Keyboard Shortcuts"), "keyboard", shortcut: "⌘/", keywords: "help keys") {
            MacSettingsRouter.shared.tab = .shortcuts
            router.openSettings()
        }

        // Other workspaces.
        let account = AccountStore.shared
        for ws in account.memberWorkspaces where ws.id != account.wsId {
            add("ws.\(ws.id)", String(localized: "Switch to \(ws.name)"), "repeat", keywords: "workspace change") {
                Task {
                    do {
                        try await account.switchWorkspace(to: ws.id, name: ws.name)
                        state.toast = ToastMessage(text: String(localized: "Now in \(ws.name)"), icon: "repeat")
                    } catch {
                        state.toast = ToastMessage(text: state.message(for: error), isError: true)
                    }
                }
            }
        }

        // On My Tasks: its sort and filters (also in the page's toolbar).
        if router.section == .myTasks {
            let d = UserDefaults.standard
            for s in MyTasksModel.Sort.allCases {
                add("sort.\(s.rawValue)", String(localized: "Sort My Tasks by \(s.title)"), "arrow-up-down", keywords: "order my tasks") {
                    d.set(s.rawValue, forKey: "myTasksSort")
                }
            }
            if !(d.string(forKey: "myTasksBoard") ?? "").isEmpty || !(d.string(forKey: "myTasksPriority") ?? "").isEmpty {
                add("clearFilters", String(localized: "Clear My Tasks Filters"), "x", keywords: "filter board priority") {
                    d.set("", forKey: "myTasksBoard")
                    d.set("", forKey: "myTasksPriority")
                }
            }
        }

        // On a board: its views.
        if case .board(let id) = router.section {
            let views: [(String, String, String, String)] = [
                ("board", String(localized: "View as Board"), "columns-3", "⌘1"), ("list", String(localized: "View as List"), "list", "⌘2"),
                ("table", String(localized: "View as Table"), "table-2", "⌘3"), ("calendar", String(localized: "View as Calendar"), "calendar", "⌘4"),
                ("timeline", String(localized: "View as Timeline"), "calendar-range", "⌘5"),
            ]
            for (value, title, icon, key) in views {
                add("view.\(value)", title, icon, shortcut: key, keywords: "view layout kanban") {
                    UserDefaults.standard.set(value, forKey: "boardView.\(id)")
                    NotificationCenter.default.post(name: .taskeniSetBoardView, object: value)
                }
            }
        }

        // Last: Undo, greyed out when there's nothing to undo.
        let undo = state.toast?.undo
        add("undo", state.toast?.undo != nil ? String(localized: "Undo: \(state.toast?.text ?? "")") : String(localized: "Undo"),
            "undo-2", shortcut: "⌘Z", keywords: "revert", disabled: undo == nil) {
            undo?()
            state.toast = nil
        }
        return out
    }
}

// MARK: - Rows

private struct PaletteRow: View {
    let item: PaletteItem
    let active: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let b = item.board {
                    BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 20)
                } else if let p = item.person {
                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 20)
                } else if item.icon == "keni-ai" {
                    KeniMark(size: 15)
                } else {
                    Icon(item.icon, size: 15).foregroundStyle(active ? Palette.ink : Palette.tertiary)
                }
            }
            .frame(width: 20, height: 20)
            Text(item.title)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 8)
            if let hint = item.hint, !hint.isEmpty {
                Text(hint)
                    .font(.subheadline)
                    .foregroundStyle(Palette.tertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 260, alignment: .trailing)
            }
            if let shortcut = item.shortcut { PaletteKey(shortcut) }
        }
        .font(.body)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 36)
        .background(active ? Palette.ink.opacity(contrast == .increased ? 0.20 : 0.10) : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .opacity(item.disabled ? 0.45 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("palette.item.\(item.id)")
    }
}

/// A key cap ("esc", "⌘K").
private struct PaletteKey: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Palette.raised, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}
