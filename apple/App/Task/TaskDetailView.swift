import QuickLook
import SwiftUI
import TaskeniKit

/// A task, natively: edit title, status, list, due date, priority, people, labels, description,
/// tick checklist items, track time (timer, entries, estimate), read and write comments.
struct TaskDetailView: View {
    @Environment(Router.self) private var router
    let key: String
    @Bindable var state: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var multipleWindows
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var detail: TaskDetail?
    @State private var board: BoardDetail?
    @State private var error: String?
    @State private var title = ""
    @State private var pendingRemoval: PendingRemoval?
    @State private var saving = false
    @State private var savedTitle = ""
    @State private var pendingTitle: String?
    @State private var editTask: Task<Void, Never>?
    @State private var editCount = 0
    @State private var sheet: Sheet?
    @State private var managingLabels = false
    /// A downloaded file shown in Quick Look.
    @State private var preview: URL?
    @State private var opening: String?
    /// The checklist an item is being typed into ("" = a new first checklist).
    @State private var addingItemTo: String?
    @State private var newItem = ""
    /// A checklist item being renamed or deleted (press and hold an item).
    @State private var editingItem: TaskDetail.Checklist.Item?
    @State private var editText = ""
    /// Set by a press-and-hold, so the tap that ends it doesn't also tick the item.
    @FocusState private var itemFocused: Bool
    @FocusState private var titleFocused: Bool
    /// Time entries on this task, newest first.
    @State private var entries: [TimerStore.Entry] = []
    @State private var timerBusy = false
    /// "Log time" or "Estimate", with the typed duration.
    @State private var duration: DurationAsk?
    @State private var durationText = ""
    private var timers: TimerStore { TimerStore.shared }

    enum DurationAsk: String, Identifiable {
        case log, estimate
        var id: String { rawValue }
    }

    enum Sheet: String, Identifiable {
        case due, start, people, labels, description, priority, list, more
        var id: String { rawValue }
    }
    @State private var sharing = false
    @State private var showHistory = false
    /// What this task was opened for ("c-<comment>", "a-<activity>", "tf-assignees", "tf-due"): scrolled
    /// to once drawn, washed pale amber and fading over about 2s (the web's tk-target).
    @State private var flashId: String?
    @State private var flashOn = false
    /// The pending focus, and where each focusable part sits in the page (recorded as it lays out).
    @State private var pendingFocus: String?
    /// Positions and the viewport height, read only in `focus`: kept out of observation so layout
    /// (keyboard, interactive dismissal, rows settling) doesn't re-run the page body.
    @State private var geometry = FocusGeometry()
    @State private var position = ScrollPosition()
    /// The page below the description is built a moment after the top (measured: building the
    /// whole page at once held the push back by ~70ms). The slide runs on its own once it starts.
    @State private var restShown = false


    var body: some View {
        Group {
            if let d = detail {
                content(d)
            } else if let error {
                EmptyState(icon: "triangle-alert", title: "Couldn't open \(key)", message: error, actionTitle: "Try again") {
                    Task { await load() }
                }
            } else {
                loading
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tkPage()
        .navigationTitle(detail?.key ?? key)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if saving { ToolbarItem(placement: .topBarTrailing) { ProgressView() } }
            if detail != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis") { if let d = detail { moreMenu(d) } }
                }
            }
        }
        .hidesTabBar()
        .task { await load() }
        .onDisappear { if let detail { saveTitle(detail) } }
        // Edits made here are what the task opens on next time.
        .onChange(of: detail) { _, d in if let d { state.taskDetailCache[key] = d } }
        .quickLookPreview($preview)
        .tkSheet(isPresented: sheetBinding(.due), title: "Due date") {
            if let d = detail {
                DueDateSheet(due: d.dueDate, time: d.dueTime, today: state.today) { date, time in
                    var e = TaskEdit()
                    e.dueDate = date.map { .set($0) } ?? .clear
                    e.dueTime = time.map { .set($0) } ?? .clear
                    apply(e)
                }
            }
        }
        .tkSheet(isPresented: sheetBinding(.start), title: "Start date") {
            if let d = detail {
                DueDateSheet(due: d.startDate, time: nil, today: state.today, showsTime: false, title: "Start date") { date, _ in
                    var e = TaskEdit()
                    e.startDate = date.map { .set($0) } ?? .clear
                    apply(e)
                }
            }
        }
        .tkSheet(isPresented: sheetBinding(.people), title: "Assignees") {
            if let d = detail {
                PeoplePickerSheet(people: board?.people ?? [], selected: Set(d.people.map(\.id))) { ids in
                    var e = TaskEdit()
                    e.assignees = .set(Array(ids))
                    apply(e)
                }
            }
        }
        // Manage labels (from the picker): the board's labels, then the task sees the changes.
        .tkPageCover(isPresented: $managingLabels) {
            if let d = detail {
                NavigationStack { BoardLabelsView(boardId: d.boardId) }
                    .onDisappear { Task { board = await state.boardDetail(d.boardId, refresh: true) } }
            }
        }
        .tkSheet(isPresented: sheetBinding(.labels), title: "Labels") {
            if let d = detail {
                LabelPickerSheet(labels: board?.labels ?? [], boardId: d.canEdit ? d.boardId : nil, selected: Set(d.labelTags.map(\.name)),
                                 manage: d.canEdit ? { sheet = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { managingLabels = true } } : nil) { names in
                    var e = TaskEdit()
                    e.labels = .set(Array(names))
                    apply(e)
                }
            }
        }
        .tkSheet(isPresented: sheetBinding(.description), title: "Description") {
            if let d = detail {
                DescriptionEditorSheet(text: d.description) { text in
                    var e = TaskEdit()
                    e.description = .set(text)
                    apply(e)
                }
            }
        }
        .tkSheet(isPresented: sheetBinding(.priority), title: "Priority") {
            if let d = detail { priorityMenu(d) }
        }
        .tkSheet(isPresented: sheetBinding(.list), title: "Move to list") {
            if let d = detail { listMenu(d) }
        }
        .tkSheet(isPresented: Binding(get: { duration != nil }, set: { if !$0 { duration = nil } }),
                 title: duration == .estimate ? "Estimate" : "Log time") {
            DurationSheet(estimate: duration == .estimate, text: $durationText) { saveDuration() }
        }
        .sheet(isPresented: $sharing) {
            if let d = detail { ShareSheet(items: [state.taskURL(d.boardId, d.id)]).presentationDetents([.medium, .large]) }
        }
        .tkSheet(isPresented: Binding(get: { editingItem != nil }, set: { if !$0 { editingItem = nil } }), title: "Checklist item") {
            ChecklistItemSheet(text: $editText,
                               save: { if let i = editingItem { editItem(i, text: editText) } },
                               delete: { if let i = editingItem { editItem(i, remove: true) } })
        }
        // Deletes that can't be undone ask first.
        .tkConfirm(isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                   title: pendingRemoval?.title ?? "", message: "This can't be undone.",
                   confirmTitle: "Delete", destructive: true) { pendingRemoval?.run() }
    }

    private struct PendingRemoval {
        let title: String
        let run: () -> Void
    }

    private func sheetBinding(_ s: Sheet) -> Binding<Bool> {
        Binding(get: { sheet == s }, set: { if !$0, sheet == s { sheet = nil } else if $0 { sheet = s } })
    }

    private var loading: some View {
        VStack(alignment: .leading, spacing: 16) {
            TKSkeleton(width: 160, height: 11)
            TKSkeleton(width: 280, height: 22)
            TKSkeleton(width: 200, height: 22)
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: 12) {
                    TKSkeleton(width: 100, height: 12)
                    TKSkeleton(width: 120, height: 12)
                }
                .frame(minHeight: 30)
            }
        }
        .padding(TK.cardPad)
        .tkCard()
        .padding(.horizontal, TK.pagePad)
        .padding(.top, 8)
    }

    // MARK: content

    private func content(_ d: TaskDetail) -> some View {
        ScrollView {
            // Grouped sections in the system's inset-grouped look (white, large corners, on the sage
            // page), as in Reminders' details: the title, the details, then each part of the task.
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 0) {
                    breadcrumb(d)
                    titleField(d).padding(.top, 8)
                    if let by = d.createdBy, let at = d.createdAt {
                        HStack(spacing: 8) {
                            if let p = d.people.first(where: { $0.name == by }) {
                                Avatar(name: p.name, color: p.color, image: p.avatar, size: 18)
                            }
                            Text("\(by) created this on \(Date(timeIntervalSince1970: at / 1000).formatted(date: .abbreviated, time: .omitted))")
                        }
                        .font(.footnote)
                        .foregroundStyle(TK.ink3)
                        .padding(.top, 12)
                    }
                }
                .taskSection()
                VStack(alignment: .leading, spacing: 16) {
                    properties(d)
                    statusRow(d)
                }
                .taskSection()
                if !d.description.isEmpty || d.canEdit { descriptionCard(d).taskSection() }
                if restShown {
                    ForEach(d.checklists) { checklist($0, d).taskSection() }
                    if d.checklists.isEmpty && d.canEdit { newChecklist(d).taskSection() }
                    if d.canEdit || d.trackedMinutes > 0 || d.estimateMinutes != nil { timeCard(d).taskSection() }
                    if !d.blockedBy.isEmpty { refs("Blocked by", icon: "circle-alert", d.blockedBy).taskSection() }
                    if !d.subtasks.isEmpty { refs("Subtasks", icon: "list", d.subtasks, keys: false, progress: true).taskSection() }
                    if let p = d.parent { refs("Part of", icon: "arrow-up-right", [p], keys: false).taskSection() }
                    if !d.files.isEmpty { files(d).taskSection() }
                    comments(d).taskSection()
                    if !d.activity.isEmpty { activity(d).taskSection() }
                }
            }
            .coordinateSpace(.named("taskPage"))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("task.card")
            .padding(.horizontal, hSize == .regular ? 32 : 12)
            .padding(.top, 2)
            .padding(.bottom, 24)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await load() }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer(d) }
        .scrollPosition($position)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [geometry] in geometry.viewportH = $0 }
        .task(id: d.id) { await focus(d) }
        .onAppear { if !restShown { DispatchQueue.main.async { restShown = true } } }
    }

    /// Scrolls to what the task was opened for and flashes it; read once from the router.
    private func focus(_ d: TaskDetail) async {
        guard let f = router.taskFocus[key] ?? router.taskFocus[d.id] ?? router.taskFocus[d.key] else { return }
        router.taskFocus[key] = nil
        router.taskFocus[d.id] = nil
        router.taskFocus[d.key] = nil
        if f.hasPrefix("a-") { showHistory = true }
        pendingFocus = f
        // Wait for the push to settle and the target to lay out, then bring it to the middle.
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(100))
            if geometry.ys[f] != nil { break }
        }
        try? await Task.sleep(for: .milliseconds(250))
        if let y = geometry.ys[f] {
            let viewportH = geometry.viewportH
            tkWithAnimation(TK.Motion.normal) { position.scrollTo(y: max(0, y - viewportH / 2 + 60)) }
        }
        flashId = f
        flashOn = true
        try? await Task.sleep(for: .milliseconds(300))
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeOut(duration: 2)) { flashOn = false }
        try? await Task.sleep(for: .milliseconds(2100))
        if flashId == f { flashId = nil }
        pendingFocus = nil
    }

    /// The pale amber wash on the focused part (see `focus`); it also reports where the pending
    /// focus sits in the page.
    private func flashed(_ id: String) -> some View {
        RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous)
            .fill(TK.flash)
            .padding(-8)
            .opacity(flashId == id && flashOn ? 1 : 0)
            .allowsHitTesting(false)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("taskPage")).midY } action: { [geometry] y in
                geometry.ys[id] = y
            }
    }

    private var divider: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1) }

    /// "Board › List": both open the board (the web's breadcrumb links); moving lives in the List row.
    private func breadcrumb(_ d: TaskDetail) -> some View {
        HStack(spacing: 8) {
            Button { router.openBoard(d.boardId) } label: {
                HStack(spacing: 8) {
                    if let b = state.home?.boards.first(where: { $0.id == d.boardId }) {
                        BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 16)
                    }
                    Text(d.board).lineLimit(1).underline(true, color: TK.ink3.opacity(0.35))
                }
                // A 44pt-tall target without changing the line's height (and no overlap sideways).
                .padding(.vertical, 14).contentShape(Rectangle()).padding(.vertical, -14)
            }
            .accessibilityLabel("Open \(d.board)")
            TKIcon("chevron-right", size: 12).foregroundStyle(TK.ink3)
            Button { router.openBoard(d.boardId) } label: {
                Text(d.list.isEmpty ? "List" : d.list).lineLimit(1).underline(true, color: TK.ink3.opacity(0.35))
                    .padding(.vertical, 14).contentShape(Rectangle()).padding(.vertical, -14)
            }
            .accessibilityLabel("\(d.list), open \(d.board)")
            Spacer(minLength: 0)
            // A subtask has no number of its own on screen; "Part of" links its parent.
            if d.parent == nil { Text(d.key).monospacedDigit().fixedSize() }
        }
        .font(TK.Font.meta)
        .foregroundStyle(TK.ink3)
        .buttonStyle(.plain)
        .frame(minHeight: 28)
    }

    private func titleField(_ d: TaskDetail) -> some View {
        TextField("", text: $title, prompt: Text("Task title").foregroundStyle(TK.placeholder), axis: .vertical)
            .accessibilityIdentifier("task.title")
            .textFieldStyle(.plain)
            .font(hSize == .regular ? TK.Font.h2 : TK.Font.titleLg)
            .tracking(-0.6)
            .foregroundStyle(TK.ink)
            .focused($titleFocused)
            .submitLabel(.done)
            .disabled(!d.canEdit)
            .onSubmit { saveTitle(d) }
            .onChange(of: titleFocused) { _, focused in if !focused { saveTitle(d) } }
            .accessibilityLabel("Title")
    }

    /// The web's action row: Mark complete (ink) or Reopen, and Copy link.
    private func statusRow(_ d: TaskDetail) -> some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            TKButton(d.done ? "Mark not done" : "Mark done", icon: d.done ? "repeat" : "circle-check", variant: d.done ? .secondary : .primary) {
                Haptics.success()
                var e = TaskEdit()
                e.done = .set(!d.done)
                apply(e, success: d.done ? "Reopened \(d.key)" : "Completed \(d.key)")
            }
            .disabled(!d.canEdit || saving)
            TKButton("Copy link", icon: "link", variant: .secondary) {
                if let url = d.url.flatMap(URL.init(string:)) { Clipboard.copy(url) }
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            }
            if let timer = d.timer, timer.startedAt != nil, !isMine(timer) {
                TKTag(text: "\(timerOwner(timer)) is tracking time", fill: TK.infoSubtle, ink: TK.info, icon: "clock")
                    .frame(minHeight: 36)
            }
        }
    }

    // MARK: time

    private func isMine(_ timer: TaskDetail.Timer) -> Bool {
        let me = AccountStore.shared.me?.id ?? state.home?.me.id
        return timer.userId != nil && timer.userId == me
    }

    private func timerOwner(_ timer: TaskDetail.Timer) -> String {
        detail?.people.first { $0.id == timer.userId }?.name.split(separator: " ").first.map(String.init) ?? "Someone"
    }

    /// When this person's timer started on this task (nil when it isn't running here).
    private func myStart(_ d: TaskDetail) -> Date? {
        guard let t = d.timer, isMine(t), let ms = t.startedAt else { return nil }
        return Date(ms: ms)
    }

    /// The web's Time section: tracked of estimate, a bar, Estimate / Log time / Start timer, entries.
    private func timeCard(_ d: TaskDetail) -> some View {
        let started = myStart(d)
        let tracked = Int(d.trackedMinutes.rounded())
        let estimate = d.estimateMinutes.map { Int($0.rounded()) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                sectionTitle("Time")
                Spacer(minLength: 8)
                Text(TimerStore.format(tracked) + " tracked" + (estimate.map { " of " + TimerStore.format($0) } ?? ""))
                    .font(TK.Font.meta).monospacedDigit()
                    .foregroundStyle(estimate.map { tracked > $0 } == true ? TK.danger : TK.ink2)
                    .lineLimit(1)
                    .fixedSize()
            }
            if let estimate, estimate > 0 {
                TKBar(fraction: Double(tracked) / Double(estimate), color: tracked > estimate ? TK.stateDanger : TK.stateSuccess)
                    .accessibilityLabel("\(TimerStore.format(tracked)) of \(TimerStore.format(estimate)) estimated")
            }
            if d.canEdit {
                // Three equal, outlined buttons of one height, so the row lines up.
                HStack(spacing: 8) {
                    Button { toggleTimer(d, running: started != nil) } label: {
                        HStack(spacing: 8) {
                            if timerBusy { TKSpinner(size: 14) } else { TKIcon("clock", size: 14) }
                            if let started {
                                // The system ticks the elapsed time (no SwiftUI update every second).
                                Text("Stop · \(Text(timerInterval: started...Date.distantFuture, countsDown: false))").monospacedDigit()
                            } else {
                                Text("Timer")
                            }
                        }
                        .modifier(TimeButtonLabel())
                    }
                    .buttonStyle(TKButtonStyle(variant: started == nil ? .secondary : .primary, radius: TK.R.md))
                    .disabled(timerBusy)
                    .accessibilityLabel(started == nil ? "Start timer" : "Stop timer and log the time")
                    Button { durationText = ""; duration = .log } label: {
                        HStack(spacing: 8) { TKIcon("plus", size: 14); Text("Log") }.modifier(TimeButtonLabel())
                    }
                    .buttonStyle(TKButtonStyle(variant: .secondary, radius: TK.R.md))
                    .accessibilityLabel("Log time")
                    Button {
                        durationText = estimate.map(TimerStore.format) ?? ""
                        duration = .estimate
                    } label: {
                        HStack(spacing: 8) { TKIcon("flag", size: 14); Text(estimate.map { "Est. " + TimerStore.format($0) } ?? "Estimate") }.modifier(TimeButtonLabel())
                    }
                    .buttonStyle(TKButtonStyle(variant: .secondary, radius: TK.R.md))
                }
            }
            if !entries.isEmpty {
                VStack(spacing: 0) {
                    ForEach(entries.prefix(6)) { e in
                        HStack(spacing: 12) {
                            Text(TimerStore.format(e.minutes)).font(TK.Font.secondaryMedium).monospacedDigit().foregroundStyle(TK.ink)
                                .frame(minWidth: 52, alignment: .leading)
                            Text("\(e.userName) · \(e.at.formatted(.relative(presentation: .named)))")
                                .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                            Spacer()
                            if e.mine && d.canEdit {
                                TKIconButton(icon: "x", label: "Remove \(TimerStore.format(e.minutes)) entry", variant: .subtle, size: .sm) {
                                    pendingRemoval = PendingRemoval(title: "Delete this time entry?") { removeEntry(e, d) }
                                }
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                        }
                        .frame(minHeight: 34)
                    }
                    if entries.count > 6 {
                        Text("\(entries.count - 6) earlier \(entries.count - 6 == 1 ? "entry" : "entries")").font(TK.Font.meta).foregroundStyle(TK.ink3)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 0:42, 12:05, 1:03:20.

    private func toggleTimer(_ d: TaskDetail, running: Bool) {
        timerBusy = true
        Task {
            defer { timerBusy = false }
            do {
                if running {
                    if let m = try await timers.stop() { state.toast = ToastMessage(text: "\(TimerStore.format(m)) logged", icon: "clock") }
                } else {
                    try await timers.start(taskId: d.id, key: d.key, title: d.title, board: d.board)
                    Haptics.tap()
                }
                await load()
            } catch {
                Haptics.warning()
                state.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }

    private func saveDuration() {
        guard let ask = duration, let d = detail else { return }
        let minutes = TimerStore.parse(durationText)
        Task {
            do {
                switch ask {
                case .log:
                    guard minutes > 0 else { state.toast = ToastMessage(text: "Enter a duration such as 45m or 1h 30m", isError: true); return }
                    try await timers.log(minutes: minutes, taskId: d.id, key: d.key)
                    state.toast = ToastMessage(text: "\(TimerStore.format(minutes)) logged", icon: "clock")
                case .estimate:
                    try await timers.setEstimate(minutes > 0 ? minutes : nil, taskId: d.id)
                }
                await load()
            } catch {
                state.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }

    private func removeEntry(_ e: TimerStore.Entry, _ d: TaskDetail) {
        Task {
            do {
                try await timers.remove(e, taskId: d.id, key: d.key)
                await load()
            } catch {
                state.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }

    // MARK: properties

    /// DS.PropertyRow list, in the web's order: assignees, priority, labels, start, due, list, time.
    private func properties(_ d: TaskDetail) -> some View {
        VStack(spacing: 2) {
            propertyRow("Assignees", icon: "users", action: { sheet = .people }) {
                if d.people.isEmpty { placeholder("Assign") } else {
                    HStack(spacing: 8) {
                        AvatarStack(names: d.people.map(\.name), people: d.people, size: 22)
                        Text(d.people.count == 1 ? d.people[0].name : "\(d.people.count) people").lineLimit(1)
                    }
                }
            }
            .background(flashed("tf-assignees"))
            .id("tf-assignees")
            propertyRow("Priority", icon: "flag", action: { sheet = .priority }) {
                if d.priority == "none" { placeholder("No priority") } else {
                    HStack(spacing: 8) {
                        Circle().fill(TK.priority(d.priority).dot).frame(width: 7, height: 7)
                        Text(Theme.priorities.first { $0.value == d.priority }?.label ?? d.priority)
                    }
                }
            }
            propertyRow("Labels", icon: "tag", action: { sheet = .labels }) {
                if d.labelTags.isEmpty { placeholder("Add labels") } else {
                    FlowLayout(spacing: 4, lineSpacing: 4) { ForEach(d.labelTags) { LabelChip(name: $0.name, tone: $0.tone) } }
                }
            }
            propertyRow("Start date", icon: "calendar", action: { sheet = .start }) {
                if let start = d.startDate { Text(DueText.label(start, today: state.today)) } else { placeholder("Add a date") }
            }
            propertyRow("Due date", icon: "calendar-days", action: { sheet = .due }) {
                if let due = d.dueDate { DueChip(due: due, time: d.dueTime, today: state.today, done: d.done) } else { placeholder("Add a date") }
            }
            .background(flashed("tf-due"))
            .id("tf-due")
            propertyRow("List", icon: "columns-3", action: board == nil ? nil : { sheet = .list }) {
                Text(d.list.isEmpty ? "—" : d.list).lineLimit(1)
            }
            if d.estimateMinutes != nil || d.trackedMinutes > 0 {
                propertyRow("Time", icon: "clock") { Text(timeText(d)) }
            }
        }
        .disabled(!d.canEdit)
    }

    /// One property: the label on the left, the value a pressable pill; VoiceOver reads it as one.
    @ViewBuilder
    private func propertyRow<V: View>(_ label: String, icon: String, action: (() -> Void)? = nil, @ViewBuilder value: () -> V) -> some View {
        // At accessibility text sizes the label sits above its value: in its fixed column it broke
        // mid-word ("Assig / nees", "Priorit / y").
        let stacked = typeSize.isAccessibilitySize
        let row = (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))) {
            HStack(spacing: 8) {
                TKIcon(icon, size: 14)
                Text(label).lineLimit(1)
            }
            .font(TK.Font.label)
            .foregroundStyle(TK.ink3)
            .frame(width: stacked ? nil : (hSize == .regular ? 116 : 104), alignment: .leading)
            value()
                .font(TK.Font.bodySm)
                .foregroundStyle(TK.ink)
                .padding(.horizontal, stacked ? 0 : 8)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .contentShape(Rectangle())
        }
        if let action {
            Button(action: action) { row }
                .buttonStyle(PropertyPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("property.\(label.lowercased())")
        } else {
            row
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("property.\(label.lowercased())")
        }
    }

    private func placeholder(_ s: String) -> some View {
        Text(s).foregroundStyle(TK.ink3)
    }

    private func sectionTitle(_ s: String, count: Int? = nil) -> some View {
        HStack(spacing: 8) {
            TKSectionTitle(text: s)
            if let count { Text("\(count)").font(TK.Font.labelSm).monospacedDigit().foregroundStyle(TK.ink3) }
        }
    }

    // MARK: menus

    private func priorityMenu(_ d: TaskDetail) -> some View {
        VStack(spacing: 0) {
            ForEach(Theme.priorities, id: \.value) { p in
                Button {
                    sheet = nil
                    var e = TaskEdit()
                    e.priority = .set(p.value)
                    apply(e)
                } label: {
                    HStack(spacing: 12) {
                        Circle().fill(TK.priority(p.value).dot).frame(width: 8, height: 8).frame(width: 20)
                        Text(p.label).font(TK.Font.body).foregroundStyle(TK.ink)
                        Spacer()
                        if d.priority == p.value { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TKRowPressStyle())
                .accessibilityAddTraits(d.priority == p.value ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }

    private func listMenu(_ d: TaskDetail) -> some View {
        VStack(spacing: 0) {
            ForEach(board?.lists ?? []) { l in
                TKMenuRow(icon: l.id == board?.completionListId ? "circle-check" : "columns-3", title: l.name, checked: l.id == d.listId) {
                    sheet = nil
                    move(d, to: l)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }

    /// The task's More menu (a system menu from the bar).
    @ViewBuilder private func moreMenu(_ d: TaskDetail) -> some View {
        Button("Open on board", systemImage: "rectangle.split.3x1") { router.openBoard(d.boardId) }
        if multipleWindows {
            Button("Open in new window", systemImage: "macwindow.badge.plus") { openWindow(value: d.key) }
        }
        Section {
            Button("Copy link", systemImage: "link") {
                Clipboard.copy(state.taskURL(d.boardId, d.id))
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            }
            Button("Share…", systemImage: "square.and.arrow.up") { sharing = true }
        }
    }

    // MARK: sections

    private func descriptionCard(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("Description")
                Spacer()
                if d.canEdit {
                    TKButton(d.description.isEmpty ? "Add" : "Edit", icon: d.description.isEmpty ? "plus" : "pencil", variant: .subtle, size: .sm) { sheet = .description }
                }
            }
            if d.description.isEmpty {
                Button { if d.canEdit { sheet = .description } } label: {
                    Text("Add a description. What does done look like? Markdown works.")
                        .font(TK.Font.bodySm).foregroundStyle(TK.ink3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
                }
                .buttonStyle(TKPressStyle())
            } else {
                MarkdownText(d.description)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func checklist(_ c: TaskDetail.Checklist, _ d: TaskDetail) -> some View {
        let done = c.items.filter(\.done).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionTitle(c.title)
                Spacer()
                if !c.items.isEmpty {
                    Text("\(done)/\(c.items.count)").font(TK.Font.meta).monospacedDigit().foregroundStyle(TK.ink3)
                }
            }
            // No count or bar for an empty checklist.
            if !c.items.isEmpty {
                TKBar(fraction: Double(done) / Double(c.items.count), color: TK.stateSuccess)
                    .frame(height: 6)
                    .padding(.bottom, 2)
            }
            VStack(spacing: 0) {
                ForEach(c.items) { item in
                    Button {
                        toggle(item, in: c, d)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            TKCheckbox(on: item.done).padding(.top, 1)
                            Text(item.text)
                                .font(TK.Font.bodySm)
                                .foregroundStyle(item.done ? TK.ink3 : TK.ink)
                                .strikethrough(item.done, color: TK.ink3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                    .disabled(!d.canEdit)
                    // Press and hold to rename or delete the item.
                    .contextMenu {
                        if d.canEdit {
                            Button("Rename", systemImage: "pencil") {
                                editText = item.text
                                editingItem = item
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                pendingRemoval = PendingRemoval(title: "Delete this checklist item?") { editItem(item, remove: true) }
                            }
                        }
                    }
                    // A checklist item reads as a checkbox: checked or not.
                    .accessibilityValue(item.done ? "Checked" : "Unchecked")
                }
            }
            .padding(.horizontal, -8)
            if d.canEdit { addItemRow(checklist: c.id, d) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func addItemRow(checklist id: String, _ d: TaskDetail) -> some View {
        if addingItemTo == id {
            HStack(spacing: 12) {
                TKCheckbox(on: false)
                TextField("", text: $newItem, prompt: Text("New item").foregroundStyle(TK.placeholder))
                    .font(TK.Font.bodySm)
                    .foregroundStyle(TK.ink)
                    .focused($itemFocused)
                    .submitLabel(.done)
                    .onSubmit { addItem(to: id.isEmpty ? nil : id, d) }
                // Finish adding: saves what's typed (if anything) and puts the keyboard away.
                Button {
                    let text = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { addItem(to: id.isEmpty ? nil : id, d) }
                    addingItemTo = nil
                    itemFocused = false
                } label: {
                    Text("Done").font(TK.Font.bodyMedium).foregroundStyle(TK.ink)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                        .tkHitArea(6)
                }
                .buttonStyle(TKPressStyle())
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(minHeight: 44)
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.focus) }
        } else {
            TKButton("Add an item", icon: "plus", variant: .secondary, size: .sm) {
                newItem = ""
                addingItemTo = id
                itemFocused = true
            }
            .fixedSize()
        }
    }

    /// A task without checklists: start one.
    private func newChecklist(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Checklist")
            addItemRow(checklist: "", d)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Linked tasks. Subtasks (and a subtask's parent) show no key, as in Asana; Subtasks has a
    /// progress bar on top ("3 of 6 done").
    private func refs(_ title: String, icon: String, _ items: [TaskDetail.Ref], keys: Bool = true, progress: Bool = false) -> some View {
        let done = items.filter { $0.done == true }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TKIcon(icon, size: 14).foregroundStyle(TK.ink3)
                sectionTitle(title, count: items.count > 1 && !progress ? items.count : nil)
                if progress {
                    Spacer(minLength: 8)
                    Text("\(done) of \(items.count) done").font(TK.Font.meta).monospacedDigit().foregroundStyle(TK.ink2)
                }
            }
            if progress {
                TKBar(fraction: Double(done) / Double(max(items.count, 1)), color: TK.stateSuccess)
                    .tkAnimation(TK.Motion.normal, value: done)
                    .accessibilityElement()
                    .accessibilityLabel("Subtasks")
                    .accessibilityValue("\(done) of \(items.count) done")
            }
            VStack(spacing: 0) {
                ForEach(items) { r in
                    NavigationLink(value: Route.task(r.key)) {
                        HStack(spacing: 12) {
                            TKCheckbox(on: r.done == true)
                            Text(r.title).font(TK.Font.taskTitleSm).foregroundStyle(r.done == true ? TK.ink3 : TK.ink)
                                .strikethrough(r.done == true, color: TK.ink3).lineLimit(2)
                            Spacer()
                            if keys { Text(r.key).font(TK.Font.meta).monospacedDigit().foregroundStyle(TK.ink3) }
                            TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKRowPressStyle(radius: 0))
                    if r.id != items.last?.id { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                }
            }
            .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// DS.AttachmentTile rows: kind icon, name, size; tap opens it in Quick Look.
    private func files(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Files", count: d.files.count)
            VStack(spacing: 8) {
                ForEach(d.files) { f in
                    Button {
                        if let s = f.url, let url = URL(string: s) { open(url, name: f.name, id: f.id) }
                    } label: {
                        HStack(spacing: 12) {
                            TKIcon(icon(for: f.mime), size: 16)
                                .foregroundStyle(TK.ink2)
                                .frame(width: 34, height: 34)
                                .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(f.name).font(TK.Font.secondaryMedium).foregroundStyle(TK.ink).lineLimit(1)
                                if let size = f.size {
                                    Text(Int64(size), format: .byteCount(style: .file)).font(TK.Font.meta).foregroundStyle(TK.ink3)
                                }
                            }
                            Spacer()
                            if opening == f.id { TKSpinner(size: 14).foregroundStyle(TK.ink3) }
                        }
                        .padding(8)
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.borderSubtle) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKPressStyle())
                    .disabled(f.url == nil)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// DS.Comment: avatar, name and time, then the text.
    private func comments(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Comments", count: d.comments.isEmpty ? nil : d.comments.count)
            if d.comments.isEmpty {
                Text("No comments yet. Mention someone with @their name.").font(TK.Font.bodySm).foregroundStyle(TK.ink3)
            }
            ForEach(d.comments) { c in
                HStack(alignment: .top, spacing: 12) {
                    Avatar(name: c.author.name, color: c.author.color, image: c.author.avatar, size: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(c.mine ? "You" : c.author.name).font(TK.Font.secondaryMedium).foregroundStyle(TK.ink)
                            Text(c.date, format: .relative(presentation: .named)).font(TK.Font.meta).foregroundStyle(TK.ink3)
                            if c.edited { Text("· edited").font(TK.Font.meta).foregroundStyle(TK.ink3) }
                        }
                        MarkdownText(c.body)
                    }
                }
                .background(flashed("c-" + c.id))
                .id("c-" + c.id)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func activity(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Haptics.select()
                tkWithAnimation(TK.Motion.normal) { showHistory.toggle() }
            } label: {
                HStack(spacing: 8) {
                    TKIcon("chevron-right", size: 14).rotationEffect(.degrees(showHistory ? 90 : 0)).foregroundStyle(TK.ink3)
                    TKSectionTitle(text: "History")
                    Spacer()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showHistory ? "Expanded" : "Collapsed")
            if showHistory {
                VStack(alignment: .leading, spacing: 8) {
                    // Keyed by each entry, not its position: new activity is added at the top.
                    ForEach(d.activity, id: \.stableID) { a in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(Text(a.who).fontWeight(.medium).foregroundStyle(TK.ink)) \(a.text)").font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                            Spacer()
                            Text(a.date, format: .relative(presentation: .named)).font(TK.Font.meta).foregroundStyle(TK.ink3)
                        }
                        .background(flashed("a-" + (a.id ?? "")))
                        .id("a-" + (a.id ?? "\(a.at)"))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The web's comment composer, pinned above the keyboard: a field and an ink send button. Its
    /// own view, so typing a comment redraws only the composer, not the whole task page.
    private func composer(_ d: TaskDetail) -> some View {
        TaskCommentComposer(state: state, taskKey: d.key, wide: hSize == .regular) { await load() }
    }

    private func addItem(to checklist: String?, _ d: TaskDetail) {
        let text = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { addingItemTo = nil; itemFocused = false; return }
        newItem = ""
        // Show it at once; the reload brings its real id.
        if var dd = detail {
            let temp = TaskDetail.Checklist.Item(id: "pending-\(UUID().uuidString)", text: text, done: false)
            if let checklist, let i = dd.checklists.firstIndex(where: { $0.id == checklist }) { dd.checklists[i].items.append(temp) }
            else if dd.checklists.isEmpty { dd.checklists.append(TaskDetail.Checklist(id: "pending", title: "Checklist", items: [temp])) }
            else { dd.checklists[0].items.append(temp) }
            detail = dd
        }
        Haptics.tap()
        itemFocused = true
        Task {
            do {
                try await state.session.requireAPI().addChecklistItem(d.key, text: text, checklist: checklist)
                if checklist == nil { addingItemTo = nil }
                await load()
            } catch {
                Haptics.warning()
                state.toast = ToastMessage(text: "Couldn't add the item. \(state.message(for: error))", isError: true)
                await load()
            }
        }
    }

    /// Downloads a file under its own name and shows it in Quick Look (share, save, markup from there).
    /// Downloads a file under its own name and shows it in Quick Look (share, save, markup from there).
    private func open(_ url: URL, name: String, id: String) {
        opening = id
        Task {
            defer { opening = nil }
            do {
                let (tmp, _) = try await URLSession.shared.download(from: url)
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Files/\(id)", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let safe = name.replacingOccurrences(of: "/", with: "-")
                let dest = dir.appendingPathComponent(safe.isEmpty ? "file" : safe)
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: tmp, to: dest)
                preview = dest
            } catch {
                state.toast = ToastMessage(text: "Couldn't open \(name). Check your connection and try again.", isError: true)
            }
        }
    }

    // MARK: actions

    private func load() async {
        if detail == nil, let c = state.taskDetailCache[key] {
            detail = c
            savedTitle = c.title
            if !titleFocused { title = c.title }
            board = state.boardDetails[c.boardId]
        }
        do {
            let d = try await state.taskDetail(key)
            state.taskDetailCache[key] = d
            RecentTasks.add(key: d.key, title: d.title, detail: d.parent.map { "in \($0.title)" } ?? "\(d.key) · \(d.board)")
            detail = d
            if !titleFocused && (title.isEmpty || title == savedTitle) { title = d.title }
            savedTitle = d.title
            error = nil
            board = await state.boardDetail(d.boardId)
            entries = (try? await timers.entries(d.key.isEmpty ? d.id : d.key)) ?? entries
        } catch {
            if detail == nil { self.error = state.message(for: error) }
        }
    }

    private func apply(_ edit: TaskEdit, success: String? = nil) {
        guard !edit.isEmpty, let d = detail, let api = state.session.api() else { return }
        let revision = state.webRevision
        saving = true
        editCount += 1
        let previous = editTask
        editTask = Task {
            await previous?.value
            defer { editCount -= 1; saving = editCount > 0 }
            guard revision == state.webRevision else { return }
            do {
                try await api.editTask(d.key, edit)
                guard revision == state.webRevision else { return }
                if let success { state.toast = ToastMessage(text: success) }
                await load()
                await state.refreshHome()
            } catch {
                guard revision == state.webRevision else { return }
                Haptics.warning()
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
                await load()
            }
        }
    }

    private func saveTitle(_ d: TaskDetail) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { title = d.title; return }
        guard t != savedTitle, t != pendingTitle else { return }
        pendingTitle = t
        var e = TaskEdit()
        e.title = .set(t)
        apply(e)
        let submitted = editTask
        Task {
            await submitted?.value
            if pendingTitle == t { pendingTitle = nil }
        }
    }

    private func move(_ d: TaskDetail, to list: BoardDetail.List) {
        guard list.id != d.listId else { return }
        Haptics.select()
        var e = TaskEdit()
        e.list = .set(list.id)
        apply(e, success: "Moved to \(list.name)")
    }

    private func toggle(_ item: TaskDetail.Checklist.Item, in c: TaskDetail.Checklist, _ d: TaskDetail) {
        Haptics.select()
        // Optimistic: flip it now, then confirm.
        if var dd = detail, let ci = dd.checklists.firstIndex(where: { $0.id == c.id }), let ii = dd.checklists[ci].items.firstIndex(where: { $0.id == item.id }) {
            dd.checklists[ci].items[ii].done.toggle()
            detail = dd
        }
        Task {
            do {
                try await state.session.requireAPI().setChecklistItem(d.key, item: item.id, done: !item.done)
            } catch {
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
                await load()
            }
        }
    }

    /// Rename or delete a checklist item: shown at once, then saved (reloaded if that fails).
    private func editItem(_ item: TaskDetail.Checklist.Item, text: String? = nil, remove: Bool = false) {
        guard let d = detail else { return }
        let clean = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remove, (clean ?? "").isEmpty { return }
        editingItem = nil
        var dd = d
        for ci in dd.checklists.indices {
            if remove { dd.checklists[ci].items.removeAll { $0.id == item.id } }
            else if let ii = dd.checklists[ci].items.firstIndex(where: { $0.id == item.id }) { dd.checklists[ci].items[ii].text = clean ?? item.text }
        }
        detail = dd
        Task {
            do {
                try await state.session.requireAPI().setChecklistItem(d.key, item: item.id, text: remove ? nil : clean, remove: remove ? true : nil)
            } catch {
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
                await load()
            }
        }
    }


    private func timeText(_ d: TaskDetail) -> String {
        func fmt(_ m: Double) -> String {
            let m = Int(m.rounded())
            return m >= 60 ? "\(m / 60)h" + (m % 60 > 0 ? " \(m % 60)m" : "") : "\(m)m"
        }
        let tracked = fmt(d.trackedMinutes)
        if let est = d.estimateMinutes { return "\(tracked) of \(fmt(est))" }
        return "\(tracked) tracked"
    }

    private func icon(for mime: String?) -> String {
        guard let m = mime else { return "file-text" }
        if m.hasPrefix("image/") { return "eye" }
        if m.hasPrefix("video/") { return "monitor" }
        return "file-text"
    }
}

/// Where the task page's focusable parts sit and how tall its viewport is. A plain class, not
/// observable: written from geometry readers every layout pass, read only by `focus`, so writing it
/// never invalidates a body.
@MainActor
private final class FocusGeometry {
    var viewportH: CGFloat = 0
    var ys: [String: CGFloat] = [:]
}

/// Markdown from Taskeni (comments, descriptions), rendered with the system's Markdown support.
struct MarkdownText: View {
    let source: String
    init(_ source: String) { self.source = source }
    var body: some View {
        Text(Self.render(source))
            .font(TK.Font.bodySm)
            .lineSpacing(2)
            .foregroundStyle(TK.ink)
            .tint(TK.info)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// Rendered once per text: the task page redraws on every keystroke in the comment box, and
    /// re-parsing the description and every comment each time made typing lag.
    static func render(_ s: String) -> AttributedString {
        if let hit = cache[s] { return hit }
        let out = parse(s)
        if cache.count > 400 { cache.removeAll() }
        cache[s] = out
        return out
    }
    nonisolated(unsafe) private static var cache: [String: AttributedString] = [:]

    private static func parse(_ s: String) -> AttributedString {
        // Bullets: the inline parser keeps line breaks, so show "- item" as "• item".
        let lines = s.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("- [ ] ") { return "☐ " + t.dropFirst(6) }
            if t.lowercased().hasPrefix("- [x] ") { return "☑ " + t.dropFirst(6) }
            if t.hasPrefix("- ") || t.hasPrefix("* ") { return "• " + t.dropFirst(2) }
            if t.hasPrefix("#") { return "**" + t.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces) + "**" }
            return String(line)
        }
        let joined = lines.joined(separator: "\n")
        return (try? AttributedString(markdown: joined, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(joined)
    }
}
/// DS.PropertyRow's value: the hover fill, shown while pressed.
struct PropertyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in
            configuration.label
                .animation(TK.Motion.highlight(configuration.isPressed)) {
                    $0.background(configuration.isPressed || hovered ? TK.hover : .clear, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                }
        }
    }
}


/// The Time section's three buttons share one look: same font, same padding, equal widths.
private struct TimeButtonLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(TK.Font.bodyMedium)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .tkControlHeight(28)
            .contentShape(Rectangle())
    }
}


/// Rename a checklist item, or delete it.
private struct ChecklistItemSheet: View {
    @Binding var text: String
    let save: () -> Void
    let delete: () -> Void
    @Environment(\.tkDismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var original: String?
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("", text: $text, prompt: Text("Item").foregroundStyle(TK.placeholder), axis: .vertical)
                .lineLimit(1...4)
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(save)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border) }
            TKButton("Delete", icon: "trash", variant: .destructiveSubtle) { confirmDelete = true }
                .confirmationDialog("Delete this checklist item?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive, action: delete)
                    Button("Cancel", role: .cancel) {}
                } message: { Text("This can't be undone.") }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .onAppear { original = text; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true } }
        .tkSheetDirty(original != nil && text != original)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .tint(TK.accent)
                    .foregroundStyle(TK.onAccent)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

private extension View {
    /// One section of the task page: white, with the web's card corner (8).
    func taskSection() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
    }
}

extension TaskDetail.Activity {
    /// A stable identity for the entry: its id, or when and who wrote it.
    var stableID: String { id ?? "\(at)-\(who)-\(text)" }
}

/// The task page's comment box (see `composer`).
private struct TaskCommentComposer: View {
    let state: AppState
    let taskKey: String
    let wide: Bool
    let sent: () async -> Void
    @State private var comment = ""
    @State private var sending = false
    @FocusState private var focused: Bool

    var body: some View {
        TKComposerField(placeholder: "Add a comment…", text: $comment, focus: $focused,
                        busy: sending, sendLabel: "Send comment", fill: wide ? TK.surface : TK.page) { send() }
            .tkComposerBar(wide: wide)
            .accessibilityIdentifier("task.composer")
    }

    private func send() {
        let body = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        sending = true
        Task {
            defer { sending = false }
            do {
                _ = try await state.session.requireAPI().addComment(taskKey, body: body)
                comment = ""
                focused = false
                Haptics.success()
                await sent()
            } catch {
                // Kept until dismissed: an error that vanishes on a timer is easy to miss.
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
            }
        }
    }
}
