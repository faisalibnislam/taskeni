import QuickLook
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// A task in the window's trailing panel (how a task opens by default): one column of grouped
/// sections under a header with the title, key, done and the task menu; the comment box pinned
/// at the bottom.
struct TaskInspector: View {
    let key: String
    @State private var store: TaskStore

    init(key: String) {
        self.key = key
        _store = State(initialValue: TaskStore(key: key))
    }

    var body: some View {
        TaskScreen(store: store, layout: .panel)
    }
}

/// A task as a page in the content column (double-click, ⌘O): the work (description, checklists,
/// subtasks, files, conversation) in a wide column, its properties in a column beside it.
struct TaskView: View {
    let key: String
    @State private var store: TaskStore

    init(key: String) {
        self.key = key
        _store = State(initialValue: TaskStore(key: key))
    }

    var body: some View {
        TaskScreen(store: store, layout: .page)
    }
}

/// The task's screen, shaped for the panel or the page.
struct TaskScreen: View {
    enum Layout { case panel, page }
    @Bindable var store: TaskStore
    let layout: Layout
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openWindow) private var openWindow
    @FocusState private var rootFocused: Bool
    @State private var dropping = false
    /// The page puts the properties in a column beside the work when it's wide enough.
    @State private var twoColumns = false
    @State private var sideWidth: CGFloat = 340

    private var engine: TaskEngine { .shared }

    var body: some View {
        Group {
            if let t = store.task {
                content(t)
            } else if store.loaded {
                EmptyState(String(localized: "Couldn't Open \(store.key)"), icon: "triangle-alert",
                           message: engine.loadError ?? String(localized: "It may have been deleted, or moved to a board you can't see.")) {
                    Button("Try Again") { Task { await engine.refresh(); await store.load() } }
                        .buttonStyle(.prominent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Loading the task")
            }
        }
        .background(Palette.background)
        // The Task menu acts on this task while it holds keyboard focus; the page also while the
        // toolbar or sidebar has it (the panel then falls back to the window's selected task).
        .modifier(TaskMenuPublisher(target: store.task.map { TaskCommandTarget(task: $0, canEdit: store.canEdit, present: present) },
                                    windowWide: layout == .page))
        // Handoff: continue on another device (the iOS app, or Safari with the task's link).
        .userActivity(TaskHandoff.activityType, isActive: store.task != nil) { activity in
            guard let t = store.task else { return }
            TaskHandoff.describe(activity, task: t)
        }
        .task {
            await store.load()
            await applyFocus()
        }
        .onAppear {
            store.start()
            if layout == .page { rootFocused = true }
        }
        .onDisappear { store.stop() }
        .onChange(of: router.taskFocus[store.key]) { _, f in if f != nil { Task { await applyFocus() } } }
    }

    // MARK: - layout

    @ViewBuilder
    private func content(_ t: TaskDoc) -> some View {
        ScrollViewReader { proxy in
            // The main column keeps its place in both layouts, so crossing the width keeps its
            // scroll position, focus and the comment being written.
            HStack(spacing: 0) {
                mainColumn(t, properties: !twoColumns)
                if twoColumns {
                    Divider()
                    Form { sideSections(t) }
                        .formStyle(.grouped)
                        .scrollContentBackground(.hidden)
                        .frame(width: sideWidth)
                        .accessibilityIdentifier("task.side")
                }
            }
            .onChange(of: store.scrollTarget) { _, id in
                guard let id else { return }
                Motion.perform { proxy.scrollTo(id, anchor: .center) }
                store.scrollTarget = nil
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Only the layout decision (and a stepped side width) reach the view, not every resize frame.
        .onGeometryChange(for: TaskPageLayout.self) { [page = layout == .page, large = typeSize.isAccessibilitySize] geo in
            TaskPageLayout(width: geo.size.width, page: page, largeText: large)
        } action: { l in
            twoColumns = l.twoColumns
            sideWidth = l.sideWidth
        }
        .focusable()
        .focusEffectDisabled()
        .focused($rootFocused)
        .onKeyPress(phases: .down) { key(press: $0, t) }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            engine.upload(t, files: files)
            return true
        } isTargeted: { dropping = $0 }
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(Palette.accent.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        Label("Drop to Attach", lucide: "paperclip").font(.body.weight(.semibold)).padding(10)
                            .glassEffect(.regular, in: Capsule())
                            .glassEffectTransition(.materialize)
                    }
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        // The overlay's container animates, so the label's glass materializes instead of popping.
        .motion(Motion.snappy, value: dropping)
        .onPasteCommand(of: [.fileURL, .png, .tiff]) { providers in TaskPaste.attach(providers, to: t) }
        .quickLookPreview($store.preview)
        .sheet(isPresented: $store.editingSeries) { TaskSeriesEditor(task: t) }
        .sheet(item: $store.proof) { a in TaskProofSheet(task: t, attachment: a, store: store) }
        .sheet(isPresented: $store.movingToBoard) { TaskBoardPickerSheet(task: t, mode: .moveOrCopy) { store.movingToBoard = false } }
        .sheet(isPresented: $store.placing) { TaskBoardPickerSheet(task: t, mode: .place) { store.placing = false } }
        .sheet(isPresented: $store.snoozing) { TaskSnoozeSheet(task: t) { store.snoozing = false } }
        .sheet(isPresented: $store.pickingDue) { TaskDueSheet(task: t) { store.pickingDue = false } }
        .debugModal(delay: 1.5) { name in
            switch name {
            case "task.series", "task.seriesEnd": store.editingSeries = true
            case "task.proof": store.proof = t.attachments.first { $0.mime?.hasPrefix("image") == true }
            case "task.move": store.movingToBoard = true
            case "task.place": store.placing = true
            case "task.snooze": store.snoozing = true
            case "task.dueSheet": store.pickingDue = true
            case "task.presenter.move": TaskDialogPresenter.present(.moveOrCopy, task: t, router: AppState.shared.router)
            default:
                if name.hasPrefix("task.picker."), let p = TaskStore.Picker(rawValue: String(name.dropFirst(12))) { store.picker = p }
            }
        }
        .modifier(PageChrome(enabled: layout == .page, task: t, store: store, present: present))
    }

    private func mainColumn(_ t: TaskDoc, properties: Bool) -> some View {
        Form {
            Section {
                TaskHeader(store: store, task: t, showsMenu: layout == .panel, present: present)
            }
            if properties {
                // Inspector density in the panel (about 24 pt rows, as in Xcode's and Pages'
                // inspectors), so the description and checklist sit above the fold.
                TaskPropertiesSection(store: store, task: t)
                    .controlSize(layout == .panel ? .small : .regular)
            }
            TaskDescriptionSection(store: store, task: t)
            TaskChecklistsSection(store: store, task: t)
            TaskSubtasksSection(store: store, task: t)
            TaskDependenciesSection(store: store, task: t)
            if properties {
                TaskFieldsSection(store: store, task: t)
                TaskTimeSection(store: store, task: t)
            }
            TaskFilesSection(store: store, task: t)
            if properties { TaskWhereSection(store: store, task: t) }
            if store.keniOn { TaskKeniSection(store: store, task: t) }
            TaskCommentsSection(store: store, task: t)
            TaskHistorySection(store: store)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier(layout == .panel ? "task.panel" : "task.page")
        // A bar over the scrolling page: the system's scroll edge effect, no material.
            .safeAreaBar(edge: .bottom, spacing: 0) {
            if store.canEdit { TaskComposer(store: store, task: t) }
        }
    }

    @ViewBuilder
    private func sideSections(_ t: TaskDoc) -> some View {
        TaskPropertiesSection(store: store, task: t)
        TaskFieldsSection(store: store, task: t)
        TaskTimeSection(store: store, task: t)
        TaskWhereSection(store: store, task: t)
    }

    // MARK: - actions

    private func present(_ d: TaskDialog) {
        switch d {
        case .moveOrCopy: store.movingToBoard = true
        case .place: store.placing = true
        case .snooze: store.snoozing = true
        case .due: store.pickingDue = true
        // No confirmation: Trash keeps it for 30 days and Edit › Undo (or the toast) restores it.
        case .delete:
            guard let t = store.task else { return }
            engine.trash(t)
            close(t)
        }
    }

    private func close(_ t: TaskDoc) {
        if router.inspectedTask == store.key || router.inspectedTask == t.id { router.inspectedTask = nil }
        if layout == .page, router.currentPath.last == .task(store.key) { router.currentPath.removeLast() }
    }

    /// The web's task keys, when no text field has focus: D due, L labels, A assign to me, M move,
    /// E edit the title. ⌘↩ (done) is Task › Mark as Done in the menu bar (`TaskCommands`).
    private func key(press: KeyPress, _ t: TaskDoc) -> KeyPress.Result {
        guard store.canEdit else { return .ignored }
        // Never while typing: a text field or editor has the keys.
        if NSApp.keyWindow?.firstResponder is NSText { return .ignored }
        guard press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
        switch press.characters.lowercased() {
        case "d": store.picker = .due
        case "l": store.picker = .labels
        case "m": store.picker = .move
        case "a": engine.assignToMe(t)
        case "e": store.focusTitle = true
        default: return .ignored
        }
        return .handled
    }

    /// Scrolls to what the task was opened for ("c-<comment>", "a-<activity>", "tf-due",
    /// "tf-assignees") and washes it pale terracotta for about two seconds.
    private func applyFocus() async {
        guard let t = store.task else { return }
        let f = router.taskFocus[store.key] ?? router.taskFocus[t.id] ?? router.taskFocus[t.key]
        guard let f else { return }
        router.taskFocus[store.key] = nil
        router.taskFocus[t.id] = nil
        router.taskFocus[t.key] = nil
        try? await Task.sleep(for: .milliseconds(350))
        store.scrollTarget = f
        store.flash = f
        try? await Task.sleep(for: .milliseconds(700))
        Motion.perform(Motion.highlightFade) { if store.flash == f { store.flash = nil } }
    }
}

/// The panel's and page's width decision, compared so resizing only re-renders when it changes.
private struct TaskPageLayout: Equatable {
    var twoColumns: Bool
    var sideWidth: CGFloat

    init(width: CGFloat, page: Bool, largeText: Bool) {
        twoColumns = page && width >= 820 && !largeText
        // Between 320 and 380 pt, in 20 pt steps.
        sideWidth = (min(380, max(320, width * 0.32)) / 20).rounded(.down) * 20
    }
}

/// Publishes the task for the Task menu: to the focused view (the panel or page holding keyboard
/// focus wins), and for the page also window-wide.
private struct TaskMenuPublisher: ViewModifier {
    let target: TaskCommandTarget?
    let windowWide: Bool

    func body(content: Content) -> some View {
        if windowWide {
            content
                .focusedValue(\.focusedTaskActions, target)
                .focusedSceneValue(\.taskActions, target)
        } else {
            content.focusedValue(\.focusedTaskActions, target)
        }
    }
}

/// The open task as a Handoff activity: other devices continue it in the iOS app or, failing that,
/// in Safari at the task's link.
@MainActor
enum TaskHandoff {
    /// Declared by the app's NSUserActivityTypes (the iOS app continues the same type).
    static let activityType = "app.taskeni.task.view"

    static func describe(_ activity: NSUserActivity, task t: TaskDoc) {
        let engine = TaskEngine.shared
        activity.title = t.key.isEmpty ? t.title : "\(t.key) \(t.title)"
        activity.webpageURL = engine.url(t)
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = false
        activity.userInfo = ["taskId": t.id, "boardId": t.boardId, "key": t.key]
        activity.targetContentIdentifier = t.id
    }
}

/// The page's title and toolbar: the key, its board, done, and the task menu.
private struct PageChrome: ViewModifier {
    let enabled: Bool
    let task: TaskDoc
    let store: TaskStore
    let present: (TaskDialog) -> Void
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        if enabled {
            content
                .navigationTitle(task.key.isEmpty ? task.title : task.key)
                .navigationSubtitle(TaskEngine.shared.board(task.boardId)?.name ?? "")
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if TaskEngine.shared.pendingWrites > 0 {
                            ProgressView().controlSize(.small).accessibilityLabel("Saving")
                        }
                        Button {
                            TaskEngine.shared.setDone(task, !task.done)
                        } label: {
                            Label(task.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"), lucide: task.done ? "rotate-ccw" : "circle-check")
                        }
                        .help(task.done ? "Mark as Not Done (⌘↩)" : "Mark as Done (⌘↩)")
                        .disabled(!store.canEdit)
                        .accessibilityIdentifier("task.toolbar.done")
                        Menu {
                            TaskActionsMenu(task: task, present: present, showsOpen: false)
                            Divider()
                            Button { openWindow(id: "place", value: WindowPlace(task: task.ref)) } label: { Label("Open in New Window", lucide: "arrow-up-right") }
                        } label: {
                            Label("Task Actions", lucide: "ellipsis")
                        }
                        .help("Task Actions")
                        .accessibilityIdentifier("task.more")
                    }
                }
        } else {
            content
        }
    }
}

// MARK: - Header

/// Board › list › key (copyable), the parent task, done and the title (edited in place), who's
/// here, who made it, and notices (snoozed, repeats, a teammate's change).
struct TaskHeader: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    let showsMenu: Bool
    let present: (TaskDialog) -> Void
    @Environment(Router.self) private var router
    @State private var title = ""
    @FocusState private var titleFocused: Bool

    private var engine: TaskEngine { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                breadcrumb
                Spacer(minLength: 4)
                if showsMenu {
                    if engine.pendingWrites > 0 {
                        ProgressView().controlSize(.mini).accessibilityLabel("Saving")
                    }
                    Menu {
                        TaskActionsMenu(task: task, present: present)
                    } label: {
                        Image(lucide: "ellipsis", size: 15)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Task Actions")
                    .accessibilityLabel("Task Actions")
                    .accessibilityIdentifier("task.more")
                }
            }
            if let parentId = task.parentId, let parent = engine.task(parentId) {
                Button { router.openTask(parent.ref) } label: {
                    HStack(spacing: 4) {
                        Icon("arrow-left", size: 12, relativeTo: .subheadline)
                        Text(parent.title).lineLimit(1)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Palette.raised, in: Capsule())
                }
                .buttonStyle(.plain)
                .help(String(localized: "Back to \(parent.title)"))
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                CompletionButton(done: task.done, title: task.title, size: 20) { engine.setDone(task, !task.done) }
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                    .disabled(!store.canEdit)
                    .help(task.done ? "Mark as Not Done (⌘↩)" : "Mark as Done (⌘↩)")
                    .accessibilityIdentifier("task.check")
                TextField("Title", text: $title, axis: .vertical)
                    .labelsHidden()
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .font(.taskTitle)
                    .textFieldStyle(.plain)
                    .foregroundStyle(task.done ? Palette.secondary : Palette.ink)
                    .focused($titleFocused)
                    .disabled(!store.canEdit)
                    .onSubmit { titleFocused = false }
                    .accessibilityIdentifier("task.title")
            }
            meta
            notices
        }
        .padding(.vertical, 4)
        .onAppear { title = task.title }
        .onChange(of: task.title) { _, t in if !titleFocused { title = t } }
        .onChange(of: title) { _, t in
            if t.contains("\n") { title = t.replacingOccurrences(of: "\n", with: " "); titleFocused = false }
        }
        .onChange(of: titleFocused) { _, focused in
            if !focused {
                let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.isEmpty { title = task.title } else { engine.setTitle(task, clean) }
            }
        }
        .onChange(of: store.focusTitle) { _, on in if on { titleFocused = true; store.focusTitle = false } }
        .onExitCommand { if titleFocused { title = task.title; titleFocused = false } }
    }

    private var breadcrumb: some View {
        let board = engine.board(task.boardId)
        return HStack(spacing: 6) {
            Button { router.openBoard(task.boardId) } label: {
                HStack(spacing: 6) {
                    BoardTile(id: task.boardId, icon: board?.icon, color: board?.color, size: 16)
                    Text(board?.name ?? String(localized: "Private board")).lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .help(String(localized: "Open \(board?.name ?? "")"))
            Icon("chevron-right", size: 11, relativeTo: .subheadline).foregroundStyle(Palette.tertiary)
            Button { store.picker = .move } label: {
                Text(board?.lists.first { $0.id == task.listId }?.name ?? String(localized: "List")).lineLimit(1)
            }
            .buttonStyle(.plain)
            .help("Move to Another List (M)")
            if !task.key.isEmpty, task.parentId == nil {
                Icon("chevron-right", size: 11, relativeTo: .subheadline).foregroundStyle(Palette.tertiary)
                Button {
                    Clipboard.copy(task.key)
                    AppState.shared.toast = ToastMessage(text: String(localized: "Copied \(task.key)"), icon: "copy")
                } label: {
                    Text(task.key).monospacedDigit()
                }
                .buttonStyle(.plain)
                .help(String(localized: "Copy \(task.key) (mention it in a pull request to link it)"))
                .accessibilityIdentifier("task.key")
            }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Palette.secondary)
    }

    private var meta: some View {
        HStack(spacing: 8) {
            if !store.present.isEmpty {
                AvatarStack(names: store.present.map(engine.name), size: 18)
                    .help(String(localized: "Here now: \(store.present.map(engine.firstName).formatted(.list(type: .and)))"))
                    .accessibilityLabel(String(localized: "Here now: \(store.present.map(engine.name).formatted(.list(type: .and)))"))
            }
            Text(createdLine)
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
                .lineLimit(2)
        }
    }

    private var createdLine: String {
        let who = task.createdBy.map(engine.name) ?? String(localized: "Someone")
        let date = Date(ms: task.createdAt).formatted(.dateTime.month(.abbreviated).day().year())
        return String(localized: "\(who) created this on \(date) · updated \(RelTime.text(task.updatedAt))")
    }

    @ViewBuilder
    private var notices: some View {
        if let note = store.remoteNote {
            TaskNotice(icon: "info", tone: Palette.info, fill: Palette.infoFill, text: note) {
                Button("OK") { store.remoteNote = nil }.controlSize(.small)
            }
        }
        if task.isSnoozed(today: engine.today), let until = task.snoozedUntil {
            TaskNotice(icon: "moon", tone: Palette.warning, fill: Palette.warningFill, text: String(localized: "Snoozed until \(DueText.short(until)). It's out of your lists until then.")) {
                Button("Unsnooze") { engine.snooze(task, until: nil) }.controlSize(.small).disabled(!store.canEdit)
            }
        }
        if task.archived {
            TaskNotice(icon: "archive", tone: Palette.secondary, fill: Palette.raised, text: String(localized: "This task is archived.")) {
                Button("Restore") { engine.unarchive(task) }.controlSize(.small).disabled(!store.canEdit)
            }
        }
        if let (rule, paused) = engine.seriesRule(task) {
            TaskNotice(icon: "repeat", tone: Palette.secondary, fill: Palette.raised,
                       text: (paused ? String(localized: "Paused series · ") : "") + rule.summary + (task.occurrenceDate.map { String(localized: " · this occurrence is \(DueText.short($0))") } ?? "")
                        + String(localized: ". Completing, rescheduling or deleting this one doesn't change the rest.")) {
                Button("Edit…") { store.editingSeries = true }.controlSize(.small).disabled(!store.canEdit)
            }
        }
    }
}

/// A one-line notice in the header (snoozed, repeats, a teammate's change).
struct TaskNotice<Action: View>: View {
    let icon: String
    let tone: Color
    let fill: Color
    let text: String
    @ViewBuilder var action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Icon(icon, size: 13, relativeTo: .subheadline).foregroundStyle(tone)
            Text(text).font(.subheadline).foregroundStyle(Palette.ink).frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            action
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// Pasted files and screenshots attach to the task.
@MainActor
enum TaskPaste {
    static func attach(_ providers: [NSItemProvider], to t: TaskDoc) {
        for p in providers {
            if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in TaskEngine.shared.upload(t, files: [url]) }
                }
            } else if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data, let image = NSImage(data: data), let tiff = image.tiffRepresentation,
                          let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
                    let stamp = Date().formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) at \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)", timeZone: .current, calendar: .current))
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("Screenshot \(stamp).png")
                    try? png.write(to: url)
                    Task { @MainActor in
                        TaskEngine.shared.upload(t, files: [url])
                        AppState.shared.toast = ToastMessage(text: String(localized: "Attaching \(url.lastPathComponent)"), icon: "paperclip")
                    }
                }
            }
        }
    }
}
