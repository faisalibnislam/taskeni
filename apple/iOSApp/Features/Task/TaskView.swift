import QuickLook
import SwiftUI
import TaskeniKit

/// A task: a grouped page like Reminders' details. Title, board and list at the top; then its
/// properties (each edited with a system picker or the shared pickers), description, checklists,
/// time, related tasks, files, comments and history, with a comment box pinned above the keyboard.
/// On a wide iPad window the properties and time move into a column beside the content.
struct TaskView: View {
    let key: String
    @State private var model: TaskPageModel
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var multipleWindows

    @State private var sheet: TaskSheet?
    @State private var confirm: TaskConfirm?
    @State private var newLabel = ""
    @State private var askingLabel = false
    /// The board's settings (its labels), pushed from the Labels row.
    @State private var managingLabels = false
    /// What this task was opened for: scrolled to, then washed in terracotta's pale fill.
    @State private var flash: String?
    @State private var scrollTarget: String?
    @State private var showHistory = false
    /// A downloaded file shown in Quick Look.
    @State private var preview: URL?
    @State private var opening: String?

    init(key: String) {
        self.key = key
        _model = State(initialValue: TaskPageModel(key: key))
    }

    var body: some View {
        Group {
            if let d = model.detail {
                page(d)
            } else if let error = model.error {
                EmptyState(String(localized: "Couldn't Open \(key)"), icon: "triangle-alert", message: error) {
                    Button("Try Again") { Task { await model.load() } }
                        .buttonStyle(.prominent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.background)
            } else {
                TaskLoadingList()
            }
        }
        .navigationTitle(model.detail?.key ?? key)
        .navigationBarTitleDisplayMode(.inline)
        // Handoff: continue this task on the Mac or another iPhone or iPad.
        .userActivity(Handoff.taskType, isActive: model.detail != nil) { a in
            guard let d = model.detail else { return }
            Handoff.describeTask(a, id: d.id, key: d.key, title: d.title, boardId: d.boardId,
                                 url: AppState.shared.taskURL(d.boardId, d.id))
        }
        .toolbar { toolbar }
        // The comment box takes the bottom of the screen on iPhone, as in Messages.
        .toolbarVisibility(hSize == .compact ? .hidden : .automatic, for: .tabBar)
        .task {
            await model.load()
            await applyFocus()
        }
        .onChange(of: router.taskFocus[key]) { _, f in
            if f != nil { Task { await applyFocus() } }
        }
        .onChange(of: model.localComments.count) { old, new in
            // A comment just sent: bring it into view, as Messages does.
            if new > old, let last = model.localComments.last { scrollTarget = last.focusID }
        }
        .quickLookPreview($preview)
        .sheet(item: $sheet) { s in sheetContent(s) }
        .confirmationDialog(confirm?.title ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible, presenting: confirm) { c in
            Button(c.button, role: .destructive) { c.action() }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This can't be undone.")
        }
        .alert("New Label", isPresented: $askingLabel) {
            TextField("Name", text: $newLabel)
            Button("Cancel", role: .cancel) { newLabel = "" }
            Button("Add") {
                let name = newLabel
                newLabel = ""
                Task { await model.createLabel(name) }
            }
        } message: {
            Text("The label is added to this board and to this task.")
        }
        .navigationDestination(isPresented: $managingLabels) {
            if let d = model.detail { BoardSettingsView(boardId: d.boardId).toastHost() }
        }
        .onChange(of: managingLabels) { _, open in
            // Back from the board's settings: its labels may have changed.
            if !open { Task { await model.load() } }
        }
        #if DEBUG
        .task { await openDebugSheet() }
        #endif
    }

    // MARK: layout

    private func page(_ d: TaskDetail) -> some View {
        GeometryReader { geo in
            let columns = hSize == .regular && geo.size.width >= 760 && !typeSize.isAccessibilitySize
            ScrollViewReader { proxy in
                Group {
                    if columns {
                        HStack(spacing: 0) {
                            content(d, properties: false)
                            sideColumn(d)
                                .frame(width: min(400, geo.size.width * 0.4))
                        }
                    } else {
                        content(d, properties: true)
                    }
                }
                .onChange(of: scrollTarget) { _, id in
                    guard let id else { return }
                    Motion.perform { proxy.scrollTo(id, anchor: .center) }
                    scrollTarget = nil
                }
            }
        }
    }

    /// The page's main list: everything on iPhone; without properties and time beside them on iPad.
    private func content(_ d: TaskDetail, properties: Bool) -> some View {
        List {
            TaskHeaderSection(model: model, detail: d, boardLook: boardLook(d)) { router.openBoard(d.boardId) }
            if properties {
                propertiesSection(d)
            }
            TaskDescriptionSection(detail: d) { sheet = .description }
            checklists(d)
            if properties { timeSection(d) }
            TaskRefsSection(title: String(localized: "Blocked by"), icon: "circle-alert", refs: d.blockedBy)
            TaskRefsSection(title: String(localized: "Subtasks"), icon: "git-branch", refs: d.subtasks, showsKeys: false, showsProgress: true)
            if let parent = d.parent {
                TaskRefsSection(title: String(localized: "Part of"), icon: "git-branch", refs: [parent])
            }
            TaskFilesSection(files: d.files, opening: opening) { open($0) }
            TaskCommentsSection(comments: d.comments, local: model.localComments, me: AppState.shared.home?.me, flash: flash)
            TaskHistorySection(activity: d.activity, expanded: $showHistory, flash: flash)
        }
        .accessibilityIdentifier("task.page")
        .listStyle(.insetGrouped)
        .groupedPage()
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
        // A bar, so the list's scroll edge effect runs under the composer's glass.
        .safeAreaBar(edge: .bottom, spacing: 0) {
            TaskCommentComposer { await model.addComment($0) }
        }
    }

    private func sideColumn(_ d: TaskDetail) -> some View {
        List {
            propertiesSection(d)
            timeSection(d)
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .refreshable { await model.load() }
    }

    private func propertiesSection(_ d: TaskDetail) -> some View {
        TaskPropertiesSection(model: model, detail: d, board: model.board, today: AppState.shared.today, flash: flash,
                              open: { sheet = $0 },
                              newLabel: { askingLabel = true },
                              manageLabels: { managingLabels = true })
    }

    @ViewBuilder private func checklists(_ d: TaskDetail) -> some View {
        if d.checklists.isEmpty {
            if d.canEdit { TaskChecklistSection(model: model, checklist: nil, canEdit: true, rename: { sheet = .item($0) }, delete: deleteItem) }
        } else {
            ForEach(d.checklists) { c in
                TaskChecklistSection(model: model, checklist: c, canEdit: d.canEdit, rename: { sheet = .item($0) }, delete: deleteItem)
            }
        }
    }

    private func deleteItem(_ item: TaskDetail.Checklist.Item) {
        confirm = TaskConfirm(title: String(localized: "Delete this checklist item?"), button: String(localized: "Delete Item")) { model.edit(item, remove: true) }
    }

    @ViewBuilder private func timeSection(_ d: TaskDetail) -> some View {
        if d.canEdit || d.trackedMinutes > 0 || d.estimateMinutes != nil {
            TaskTimeSection(model: model, detail: d, entries: model.entries, started: model.myTimerStart, otherOwner: model.otherTimerOwner,
                            log: { sheet = .log }) { e in
                confirm = TaskConfirm(title: String(localized: "Delete this time entry?"), button: String(localized: "Delete Entry")) { model.remove(e) }
            }
        }
    }

    private func boardLook(_ d: TaskDetail) -> (icon: String?, color: String?) {
        if let g = AppState.shared.home?.boards.first(where: { $0.id == d.boardId }) { return (g.icon, g.colorHex) }
        if let b = AppState.shared.boards.first(where: { $0.id == d.boardId }) { return (b.icon, b.colorHex) }
        return (model.board?.icon, model.board?.colorHex)
    }

    // MARK: toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if model.saving {
            ToolbarItem(placement: .topBarTrailing) {
                ProgressView().accessibilityLabel("Saving")
            }
        }
        if let d = model.detail {
            if let url = model.url {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: url, subject: Text(d.title)) {
                        Label("Share", lucide: "share-2")
                    }
                    .accessibilityIdentifier("task.share")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    moreMenu(d)
                } label: {
                    Label("More", lucide: "ellipsis")
                }
                .accessibilityIdentifier("task.more")
            }
        }
    }

    @ViewBuilder private func moreMenu(_ d: TaskDetail) -> some View {
        Section {
            Button {
                model.setDone(!d.done)
            } label: {
                if d.done { Label("Mark as Not Done", lucide: "circle") } else { Label("Mark as Done", lucide: "circle-check") }
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .disabled(!d.canEdit)
            Button { model.toggleTimer() } label: {
                if model.myTimerStart != nil { Label("Stop Timer", lucide: "square-stop") } else { Label("Start Timer", lucide: "play") }
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            .disabled(!d.canEdit)
        }
        Section {
            if let url = model.url {
                Button {
                    Clipboard.copy(url)
                    AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
                } label: { Label("Copy Link", lucide: "link") }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            Button { router.openBoard(d.boardId) } label: {
                Label { Text("Open \(d.board)") } icon: { Image(lucide: "columns-3") }
            }
            if multipleWindows {
                Button { openWindow(value: key) } label: { Label("Open in New Window", lucide: "maximize-2") }
                    .keyboardShortcut("o", modifiers: [.command, .option])
            }
        }
    }

    // MARK: sheets

    @ViewBuilder private func sheetContent(_ s: TaskSheet) -> some View {
        if let d = model.detail {
            switch s {
            case .due:
                DatePickerSheet(title: String(localized: "Due Date"), day: d.dueDate, time: d.dueTime, today: AppState.shared.today) { day, time in
                    model.setDue(day, time: time)
                }
            case .start:
                DatePickerSheet(title: String(localized: "Start Date"), day: d.startDate, today: AppState.shared.today, allowsTime: false,
                                removeTitle: String(localized: "Remove Start Date")) { day, _ in
                    model.setStart(day)
                }
            case .assignees:
                PeoplePickerSheet(people: pickPeople(d), selected: Set(d.people.map(\.id))) { model.setAssignees($0) }
            case .labels:
                LabelPickerSheet(labels: pickLabels(d), selected: Set(d.labels)) { model.setLabels($0) }
            case .description:
                TaskDescriptionEditor(original: d.description) { model.setDescription($0) }
            case .log:
                TaskDurationSheet(kind: .log, initial: "") { model.logTime($0) }
            case .estimate:
                TaskDurationSheet(kind: .estimate, initial: d.estimateMinutes.flatMap { $0.rounded().safeInt }.map { TimerStore.format($0) } ?? "") { model.setEstimate($0) }
            case .item(let item):
                TaskChecklistItemEditor(item: item, save: { model.edit(item, text: $0) }, delete: { model.edit(item, remove: true) })
            }
        }
    }

    /// The board's people (who can be assigned), plus anyone assigned who isn't on it any more.
    private func pickPeople(_ d: TaskDetail) -> [TKPickPerson] {
        var pool = model.board?.people ?? []
        for p in d.people where !pool.contains(where: { $0.id == p.id }) { pool.append(p) }
        return pool.map { TKPickPerson(id: $0.id, name: $0.name, color: $0.color, avatar: $0.avatar, detail: $0.id == model.myId ? String(localized: "You") : nil) }
    }

    /// Labels by name (a task's labels are names), the board's first.
    private func pickLabels(_ d: TaskDetail) -> [PickLabel] {
        var tags = model.board?.labels ?? []
        for t in d.labelTags where !tags.contains(where: { $0.name == t.name }) { tags.append(t) }
        for n in d.labels where !tags.contains(where: { $0.name == n }) { tags.append(LabelTag(id: n, name: n, tone: "gray")) }
        return tags.map { PickLabel(id: $0.name, name: $0.name, tone: $0.tone) }
    }

    // MARK: focus (from the Inbox, Activity, a link)

    /// Scrolls to what the task was opened for ("c-<comment>", "a-<activity>", "tf-assignees",
    /// "tf-due") and washes it pale terracotta for about two seconds.
    private func applyFocus() async {
        guard let d = model.detail else { return }
        #if DEBUG
        // `--task-scroll <row id>` (screenshots): scroll there without the highlight.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--task-scroll"), i + 1 < args.count {
            try? await Task.sleep(for: .milliseconds(450))
            scrollTarget = args[i + 1]
            return
        }
        #endif
        var target = router.taskFocus[key] ?? router.taskFocus[d.id] ?? router.taskFocus[d.key]
        #if DEBUG
        if target == nil, let i = ProcessInfo.processInfo.arguments.firstIndex(of: "--task-focus"), i + 1 < ProcessInfo.processInfo.arguments.count {
            target = ProcessInfo.processInfo.arguments[i + 1]
        }
        #endif
        guard let f = target else { return }
        router.taskFocus[key] = nil
        router.taskFocus[d.id] = nil
        router.taskFocus[d.key] = nil
        if f.hasPrefix("a-") { showHistory = true }
        // Let the push settle and the rows lay out.
        try? await Task.sleep(for: .milliseconds(450))
        scrollTarget = f
        flash = f
        try? await Task.sleep(for: .milliseconds(700))
        // A colour fading, not movement: it runs the same with Reduce Motion (plain `withAnimation`,
        // not `Motion.perform`, which would shorten it).
        withAnimation(Motion.highlightFade) { if flash == f { flash = nil } }
    }

    #if DEBUG
    /// `--task-sheet due|start|assignees|labels|description|log|estimate` opens that sheet, for
    /// screenshots.
    private func openDebugSheet() async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--task-sheet"), i + 1 < args.count else { return }
        try? await Task.sleep(for: .milliseconds(900))
        sheet = TaskSheet(debugName: args[i + 1])
    }
    #endif

    // MARK: files

    /// Downloads a file under its own name and shows it in Quick Look (share, save, markup there).
    private func open(_ file: TaskDetail.File) {
        guard let s = file.url, let url = URL(string: s) else {
            AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't open \(file.name). Check your connection and try again."), isError: true)
            return
        }
        opening = file.id
        Task {
            defer { opening = nil }
            do {
                let (tmp, _) = try await URLSession.shared.download(from: url)
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Files/\(file.id)", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let safe = file.name.replacingOccurrences(of: "/", with: "-")
                let dest = dir.appendingPathComponent(safe.isEmpty ? "file" : safe)
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: tmp, to: dest)
                preview = dest
            } catch {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't open \(file.name). Check your connection and try again."), isError: true)
            }
        }
    }
}

/// A sheet the task page shows.
enum TaskSheet: Identifiable {
    case due, start, assignees, labels, description, log, estimate
    case item(TaskDetail.Checklist.Item)

    var id: String {
        switch self {
        case .due: "due"
        case .start: "start"
        case .assignees: "assignees"
        case .labels: "labels"
        case .description: "description"
        case .log: "log"
        case .estimate: "estimate"
        case .item(let i): "item-\(i.id)"
        }
    }

    init?(debugName: String) {
        switch debugName {
        case "due": self = .due
        case "start": self = .start
        case "assignees": self = .assignees
        case "labels": self = .labels
        case "description": self = .description
        case "log": self = .log
        case "estimate": self = .estimate
        default: return nil
        }
    }
}

/// A destructive step to confirm.
struct TaskConfirm {
    let title: String
    let button: String
    let action: () -> Void
}

/// The page while a task opens for the first time: its rows, redacted.
private struct TaskLoadingList: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Marketing › In progress").font(.footnote)
                    Text("Write the launch brief for the team").font(.taskTitle)
                }
                .padding(.vertical, 6)
            }
            Section {
                ForEach(0..<5, id: \.self) { _ in
                    LabeledContent("Property", value: "Value")
                }
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .redacted(reason: .placeholder)
        .accessibilityLabel("Loading")
    }
}
