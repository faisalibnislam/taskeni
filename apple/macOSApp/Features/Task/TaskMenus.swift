import AppKit
import SwiftUI
import TaskeniKit

/// A step of the task menu that needs a window (a sheet), or Move to Trash, which closes the task.
enum TaskDialog {
    case moveOrCopy, place, snooze, due, delete
}

/// The web's task menu (src/app-view/controller.jsx taskMenu): move within the board, move or
/// copy to another board, also show on, done, snooze, duplicate, template, copy, archive, delete.
/// Used by the task's ⋯ menu and, through `TaskMenuItems`, every task row's context menu.
struct TaskActionsMenu: View {
    let task: TaskDoc
    /// Shows a sheet or confirmation for the step.
    let present: (TaskDialog) -> Void
    var showsOpen = true
    /// In a row's context menu, which already has Done, Copy Link, Copy Key and Share.
    var forRow = false
    @Environment(Router.self) private var router
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let engine = TaskEngine.shared
        let board = engine.board(task.boardId)
        if showsOpen {
            Section {
                Button { router.openTaskPage(task.ref) } label: { Label("Open as Page", lucide: "maximize-2") }
                Button { openWindow(id: "place", value: WindowPlace(task: task.ref)) } label: { Label("Open in New Window", lucide: "arrow-up-right") }
                Button {
                    WindowTabs.host = NSApp.keyWindow
                    openWindow(id: "place", value: WindowPlace(task: task.ref, asTab: true))
                } label: { Label("Open in New Tab", lucide: "copy-plus") }
            }
        }
        Section {
            if !forRow {
                Button { engine.setDone(task, !task.done) } label: {
                    Label(task.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"), lucide: task.done ? "rotate-ccw" : "circle-check")
                }
                Button { engine.assignToMe(task) } label: {
                    Label(task.assigneeIds.contains(engine.me ?? "") ? String(localized: "Unassign Me") : String(localized: "Assign to Me"), lucide: "user")
                }
            }
            if let board, !board.lists.isEmpty {
                Menu {
                    ForEach(board.lists) { l in
                        Button { engine.move(task, toList: l.id) } label: {
                            if l.id == task.listId { Label(l.name, lucide: "check") } else { Text(l.name) }
                        }
                        .disabled(l.id == task.listId)
                    }
                } label: { Label("Move To", lucide: "arrow-right") }
            }
            if !task.homeHidden {
                Button { present(.moveOrCopy) } label: { Label("Move or Copy to Another Board…", lucide: "columns-3") }
            }
            if engine.canPlace, task.parentId == nil, !task.homeHidden {
                Button { present(.place) } label: { Label("Also Show On…", lucide: "copy-plus") }
            }
        }
        Section {
            if task.isSnoozed(today: engine.today), let until = task.snoozedUntil {
                Button { engine.snooze(task, until: nil) } label: { Label(String(localized: "Unsnooze (Until \(DueText.short(until)))"), lucide: "moon") }
            } else {
                Menu {
                    ForEach(SnoozePicks.picks(today: engine.today), id: \.date) { p in
                        Button("\(p.label) (\(DueText.short(p.date)))") { engine.snooze(task, until: p.date) }
                    }
                    Divider()
                    Button("Pick a Date…") { present(.snooze) }
                } label: { Label("Snooze Until", lucide: "moon") }
            }
            Button { engine.duplicate(task) } label: { Label("Duplicate", lucide: "copy") }
            Button { engine.saveTemplate(task) } label: { Label("Save as Template", lucide: "layout-grid") }
        }
        Section {
            if !forRow {
                Button {
                    Clipboard.copy(engine.url(task))
                    AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
                } label: { Label("Copy Link", lucide: "link") }
                Button {
                    Clipboard.copy(task.key)
                    AppState.shared.toast = ToastMessage(text: String(localized: "Copied \(task.key)"), icon: "copy")
                } label: { Label("Copy Key", lucide: "copy") }
            }
            Button { engine.copyBrief(task) } label: { Label("Copy as Brief", lucide: "file-text") }
            if !forRow {
                ShareLink(item: engine.url(task), subject: Text(task.title)) { Label("Share…", lucide: "share-2") }
            }
        }
        if !task.homeHidden {
            Section {
                Button { engine.archive(task); close() } label: { Label("Archive", lucide: "archive") }
                Button(role: .destructive) { present(.delete) } label: { Label("Move to Trash", lucide: "trash") }
            }
        }
    }

    private func close() {
        if router.inspectedTask == task.ref || router.inspectedTask == task.id { router.inspectedTask = nil }
    }
}

/// Presents a task dialog as a sheet on the key window (for menus outside a task view).
@MainActor
enum TaskDialogPresenter {
    static func present(_ dialog: TaskDialog, task: TaskDoc, router: Router) {
        if dialog == .delete {
            // No confirmation: Trash keeps it for 30 days, and Edit › Undo (or the toast) restores it
            // (HIG, alerts.md: no alerts for common, undoable actions).
            TaskEngine.shared.trash(task)
            if router.inspectedTask == task.ref || router.inspectedTask == task.id { router.inspectedTask = nil }
            if router.currentPath.last == .task(task.ref) || router.currentPath.last == .task(task.key) { router.currentPath.removeLast() }
            return
        }
        guard let host = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        let dismiss = { [weak host, weak sheet] in
            guard let sheet else { return }
            host?.endSheet(sheet)
        }
        let content = TaskDialogView(dialog: dialog, task: task, dismiss: dismiss)
            .environment(router)
            .tint(Palette.accent)
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = .preferredContentSize
        sheet.contentViewController = controller
        host.beginSheet(sheet)
    }

}

/// The sheet for a dialog (Move or Copy, Also Show On, Snooze, Due Date).
struct TaskDialogView: View {
    let dialog: TaskDialog
    let task: TaskDoc
    let dismiss: () -> Void

    var body: some View {
        switch dialog {
        case .moveOrCopy: TaskBoardPickerSheet(task: task, mode: .moveOrCopy, dismiss: dismiss)
        case .place: TaskBoardPickerSheet(task: task, mode: .place, dismiss: dismiss)
        case .snooze: TaskSnoozeSheet(task: task, dismiss: dismiss)
        case .due: TaskDueSheet(task: task, dismiss: dismiss)
        case .delete: EmptyView()
        }
    }
}

/// Task › Due Date › Pick a Date…: the due-date picker (quick picks, calendar, time) as a sheet.
struct TaskDueSheet: View {
    let task: TaskDoc
    let dismiss: () -> Void

    var body: some View {
        let engine = TaskEngine.shared
        TaskDatePopover(title: String(localized: "Due Date"), day: task.dueDate, time: task.dueTime, allowsTime: true, today: engine.today) { day, time in
            if let now = engine.task(task.id) { engine.setDue(now, day: day, time: time) }
        } close: { dismiss() }
            .padding(6)
            .accessibilityIdentifier("task.dueSheet")
    }
}

/// Picks a board and a list: to move or copy the task there, or to also show it there.
struct TaskBoardPickerSheet: View {
    enum Mode { case moveOrCopy, place }
    let task: TaskDoc
    let mode: Mode
    let dismiss: () -> Void
    @State private var boardId: String = ""
    @State private var listId: String = ""
    @State private var copy = false

    private var engine: TaskEngine { .shared }

    private var boards: [TaskBoardInfo] {
        let placed = Set(engine.placements(of: task.id).map(\.boardId))
        return engine.activeBoards.filter { b in
            switch mode {
            case .moveOrCopy: return copy || b.id != task.boardId
            case .place: return b.id != task.boardId && !placed.contains(b.id)
            }
        }
    }

    var body: some View {
        let board = engine.board(boardId)
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    if mode == .moveOrCopy {
                        Picker("Action", selection: $copy) {
                            Text("Move").tag(false)
                            Text("Copy").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    Picker("Board", selection: $boardId) {
                        ForEach(boards, id: \.id) { b in Text(b.name).tag(b.id) }
                    }
                    Picker("List", selection: $listId) {
                        ForEach(board?.lists ?? []) { l in Text(l.name).tag(l.id) }
                    }
                    .disabled(board == nil)
                } footer: {
                    Text(footer).font(.subheadline).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss).keyboardShortcut(.cancelAction)
                Button(actionTitle) { run() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.prominent)
                    .disabled(boardId.isEmpty || listId.isEmpty)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 420)
        .navigationTitle(title)
        .onAppear { if boardId.isEmpty, let first = boards.first { boardId = first.id } }
        .onChange(of: boardId) { _, id in listId = engine.board(id)?.lists.first?.id ?? "" }
        .onChange(of: copy) { _, _ in if !boards.contains(where: { $0.id == boardId }) { boardId = boards.first?.id ?? "" } }
        .accessibilityIdentifier("task.boardPicker")
    }

    private var title: String {
        mode == .place ? String(localized: "Also Show “\(task.title)” On") : String(localized: "Move or Copy “\(task.title)”")
    }

    private var actionTitle: String {
        mode == .place ? String(localized: "Show Here") : copy ? String(localized: "Copy") : String(localized: "Move")
    }

    private var footer: String {
        switch mode {
        case .place: String(localized: "It's the same task, so changes show on both boards. Its home stays \(engine.board(task.boardId)?.name ?? "")." )
        case .moveOrCopy: copy ? String(localized: "A new task with a new key. Comments and history stay with this one.")
                                : String(localized: "Comments, files, history and the key move with it. Labels follow by name.")
        }
    }

    private func run() {
        switch mode {
        case .place: engine.place(task, board: boardId, list: listId)
        case .moveOrCopy:
            if copy { engine.copyToBoard(task, board: boardId, list: listId) } else { engine.moveToBoard(task, board: boardId, list: listId) }
        }
        dismiss()
    }
}

/// Snooze until a date: the quick picks or a date on the calendar.
struct TaskSnoozeSheet: View {
    let task: TaskDoc
    let dismiss: () -> Void
    @State private var date = Date().addingTimeInterval(86_400)

    var body: some View {
        let engine = TaskEngine.shared
        VStack(alignment: .leading, spacing: 16) {
            Text("Snooze “\(task.title)”").font(.headline)
            Text("It leaves your lists and boards until then, and comes back with a note in your Inbox.")
                .font(.callout).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                ForEach(SnoozePicks.picks(today: engine.today), id: \.date) { p in
                    Button(p.label) { engine.snooze(task, until: p.date); dismiss() }
                }
            }
            DatePicker("Until", selection: $date, in: Date().addingTimeInterval(86_400)..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss).keyboardShortcut(.cancelAction)
                Button("Snooze") { engine.snooze(task, until: DueText.day(fromPicker: date)); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.prominent)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}

/// The task menu's items for a row that only knows a `TaskSummary`. Before the workspace copy has
/// loaded, the actions wait for it, then act.
struct TaskMenuExtras: View {
    let summary: TaskSummary
    @Environment(Router.self) private var router

    init(summary: TaskSummary) {
        self.summary = summary
        TaskEngine.shared.warmUp()
    }

    var body: some View {
        if let t = TaskEngine.shared.task(summary.id) ?? TaskEngine.shared.task(summary.key) {
            TaskActionsMenu(task: t, present: { TaskDialogPresenter.present($0, task: t, router: router) }, showsOpen: false, forRow: true)
        } else {
            let engine = TaskEngine.shared
            Section {
                Button { later { TaskDialogPresenter.present(.moveOrCopy, task: $0, router: router) } } label: { Label("Move or Copy to Another Board…", lucide: "columns-3") }
                Menu {
                    ForEach(SnoozePicks.picks(today: engine.today), id: \.date) { p in
                        Button("\(p.label) (\(DueText.short(p.date)))") { later { engine.snooze($0, until: p.date) } }
                    }
                } label: { Label("Snooze Until", lucide: "moon") }
                Button { later { engine.duplicate($0) } } label: { Label("Duplicate", lucide: "copy") }
                Button { later { engine.saveTemplate($0) } } label: { Label("Save as Template", lucide: "layout-grid") }
                Button { later { engine.copyBrief($0) } } label: { Label("Copy as Brief", lucide: "file-text") }
            }
            Section {
                Button { later { engine.archive($0) } } label: { Label("Archive", lucide: "archive") }
                Button(role: .destructive) { later { TaskDialogPresenter.present(.delete, task: $0, router: router) } } label: { Label("Move to Trash", lucide: "trash") }
            }
        }
    }

    private func later(_ action: @escaping (TaskDoc) -> Void) {
        let s = summary
        Task {
            await TaskEngine.shared.ensureLoaded(maxAge: 60)
            if let t = TaskEngine.shared.task(s.id) ?? TaskEngine.shared.task(s.key) { action(t) }
        }
    }
}
