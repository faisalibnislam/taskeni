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
    @State private var saving = false
    @State private var comment = ""
    @State private var sendingComment = false
    @State private var sheet: Sheet?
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
    @State private var heldItem: String?
    @FocusState private var itemFocused: Bool
    @FocusState private var titleFocused: Bool
    @FocusState private var commentFocused: Bool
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
        case due, start, people, labels, description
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
    @State private var focusYs: [String: CGFloat] = [:]
    @State private var viewportH: CGFloat = 0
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
        .background(TK.page.ignoresSafeArea())
        .scrollContentBackground(.hidden)
        .navigationTitle(detail?.key ?? key)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if saving { ProgressView().controlSize(.small) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let d = detail {
                    Menu {
                        Button("Open on Board", systemImage: "square.grid.2x2") { router.openBoard(d.boardId) }
                        if multipleWindows {
                            Button("Open in New Window", systemImage: "macwindow.badge.plus") { openWindow(value: d.key) }
                        }
                        Divider()
                        Button("Copy Link", systemImage: "link") {
                            Clipboard.copy(state.taskURL(d.boardId, d.id))
                            state.toast = ToastMessage(text: "Link copied", icon: "link")
                        }
                        Button("Share…", systemImage: "square.and.arrow.up") { sharing = true }
                    } label: { Image(systemName: "ellipsis") }
                        .accessibilityLabel("More")
                        .accessibilityIdentifier("task.more")
                }
            }
        }
        .task { await load() }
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
        .tkSheet(isPresented: sheetBinding(.labels), title: "Labels") {
            if let d = detail {
                LabelPickerSheet(labels: board?.labels ?? [], selected: Set(d.labelTags.map(\.name))) { names in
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
    }

    private func sheetBinding(_ s: Sheet) -> Binding<Bool> {
        Binding(get: { sheet == s }, set: { if !$0, sheet == s { sheet = nil } else if $0 { sheet = s } })
    }

    /// The web's drawer head on a phone: back, the board › list crumb, and the task's menu.
    private var loading: some View {
        VStack(alignment: .leading, spacing: 14) {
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
            VStack(alignment: .leading, spacing: 16) {
                // The task itself: where it lives, its title, and finishing it.
                VStack(alignment: .leading, spacing: 10) {
                    breadcrumb(d)
                    titleField(d)
                    statusRow(d).padding(.top, 4)
                }
                .padding(.horizontal, 4)
                properties(d)
                // The work: description, checklists, time, links between tasks and files.
                VStack(alignment: .leading, spacing: 22) {
                    if !d.description.isEmpty || d.canEdit { descriptionCard(d) }
                    if restShown {
                        ForEach(d.checklists) { checklist($0, d) }
                        if d.checklists.isEmpty && d.canEdit { newChecklist(d) }
                        if d.canEdit || d.trackedMinutes > 0 || d.estimateMinutes != nil { timeCard(d) }
                        if !d.blockedBy.isEmpty { refs("Blocked by", icon: "circle-alert", d.blockedBy) }
                        if !d.subtasks.isEmpty { refs("Subtasks", icon: "list", d.subtasks) }
                        if let p = d.parent { refs("Part of", icon: "arrow-up-right", [p]) }
                        if !d.files.isEmpty { files(d) }
                    }
                }
                .padding(18)
                .background(TK.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .clampWidth()
                // The conversation, then the history (with who created the task) at the end.
                if restShown {
                    VStack(alignment: .leading, spacing: 22) {
                        comments(d)
                        if !d.activity.isEmpty { activity(d) }
                        if let by = d.createdBy, let at = d.createdAt {
                            Text("Created by \(by) on \(Date(timeIntervalSince1970: at / 1000).formatted(date: .abbreviated, time: .omitted))")
                                .font(TK.Font.footnote)
                                .foregroundStyle(TK.ink3)
                        }
                    }
                    .padding(18)
                    .background(TK.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .clampWidth()
                }
            }
            .coordinateSpace(name: "taskPage")
            .padding(.horizontal, 16)
            .containerRelativeFrame(.horizontal) { w, _ in min(w, 792) }
            .padding(.top, 4)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await load() }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer(d) }
        .scrollPosition($position)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportH = $0 }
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
            if focusYs[f] != nil { break }
        }
        try? await Task.sleep(for: .milliseconds(250))
        if let y = focusYs[f] {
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
            .padding(-6)
            .opacity(flashId == id && flashOn ? 1 : 0)
            .allowsHitTesting(false)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("taskPage")).midY } action: { y in
                focusYs[id] = y
            }
    }

    private var divider: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1) }

    /// "Board › List": both open the board (the web's breadcrumb links); moving lives in the List row.
    /// "Board › List", one button that opens the board (moving lives in the List property).
    private func breadcrumb(_ d: TaskDetail) -> some View {
        Button { router.openBoard(d.boardId) } label: {
            HStack(spacing: 6) {
                if let b = state.home?.boards.first(where: { $0.id == d.boardId }) {
                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 16)
                }
                Text(d.board).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(TK.ink3)
                Text(d.list.isEmpty ? "List" : d.list).lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(TK.Font.subheadline)
            .foregroundStyle(TK.ink2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(d.board), \(d.list.isEmpty ? "List" : d.list)")
        .accessibilityHint("Opens the board")
    }

    private func titleField(_ d: TaskDetail) -> some View {
        TextField("", text: $title, prompt: Text("Task title").foregroundStyle(TK.placeholder), axis: .vertical)
            .textFieldStyle(.plain)
            .font(TK.Font.title)
            .tracking(-0.4)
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
        // A flow on ordinary sizes; one item per line at accessibility sizes (a flow can't wrap a
        // single wide button).
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(FlowLayout(spacing: 8, lineSpacing: 8))) {
            if d.done {
                Label("Completed", systemImage: "checkmark.circle.fill")
                    .font(TK.Font.subheadlineMedium)
                    .foregroundStyle(TK.success)
                    .frame(minHeight: 44)
            }
            TKButton(d.done ? "Reopen" : "Mark Complete", icon: d.done ? "repeat" : "circle-check", variant: d.done ? .secondary : .primary) {
                Haptics.success()
                var e = TaskEdit()
                e.done = .set(!d.done)
                apply(e, success: d.done ? "Reopened \(d.key)" : "Completed \(d.key)")
            }
            .disabled(!d.canEdit || saving)
            .accessibilityIdentifier("task.complete")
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
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                    Button { toggleTimer(d, running: started != nil) } label: {
                        HStack(spacing: 6) {
                            if timerBusy { TKSpinner(size: 14) } else { TKIcon("clock", size: 14) }
                            if let started {
                                TimelineView(.periodic(from: started, by: 1)) { ctx in
                                    Text("Stop · " + Self.clock(ctx.date.timeIntervalSince(started))).monospacedDigit()
                                }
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
                        HStack(spacing: 6) { TKIcon("plus", size: 14); Text("Log") }.modifier(TimeButtonLabel())
                    }
                    .buttonStyle(TKButtonStyle(variant: .secondary, radius: TK.R.md))
                    .accessibilityLabel("Log time")
                    Button {
                        durationText = estimate.map(TimerStore.format) ?? ""
                        duration = .estimate
                    } label: {
                        HStack(spacing: 6) { TKIcon("flag", size: 14); Text(estimate.map { "Est. " + TimerStore.format($0) } ?? "Estimate") }.modifier(TimeButtonLabel())
                    }
                    .buttonStyle(TKButtonStyle(variant: .secondary, radius: TK.R.md))
                }
            }
            if !entries.isEmpty {
                VStack(spacing: 0) {
                    ForEach(entries.prefix(6)) { e in
                        HStack(spacing: 10) {
                            Text(TimerStore.format(e.minutes)).font(TK.Font.of(13, .medium, .subheadline)).monospacedDigit().foregroundStyle(TK.ink)
                                .frame(minWidth: 52, alignment: .leading)
                            Text("\(e.userName) · \(e.at.formatted(.relative(presentation: .named)))")
                                .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                            Spacer()
                            if e.mine && d.canEdit {
                                TKIconButton(icon: "x", label: "Remove \(TimerStore.format(e.minutes)) entry", variant: .subtle, size: .sm) { removeEntry(e, d) }
                                    .frame(minWidth: 32, minHeight: 32)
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
    private static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        let h = s / 3600, m = s % 3600 / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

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

    /// The properties in two quiet groups: what matters day to day (due, people, priority, list),
    /// then the rest (labels, start date, time). Small choices are menus; richer edits open sheets.
    private func properties(_ d: TaskDetail) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                propertyRow("Due", symbol: "calendar", action: { sheet = .due }) {
                    if let due = d.dueDate {
                        let w = DueWords(due, time: d.dueTime, today: state.today, done: d.done)
                        Text(w.text).foregroundStyle(w.tint)
                    } else { placeholder("Add") }
                }
                .background(flashed("tf-due"))
                .id("tf-due")
                rowDivider
                propertyRow("Assignees", symbol: "person.2", action: { sheet = .people }) {
                    if d.people.isEmpty { placeholder("Assign") } else {
                        HStack(spacing: 6) {
                            Text(d.people.count == 1 ? d.people[0].name : "\(d.people.count) people").lineLimit(1)
                            AvatarStack(names: d.people.map(\.name), people: d.people, size: 22)
                        }
                    }
                }
                .background(flashed("tf-assignees"))
                .id("tf-assignees")
                rowDivider
                Menu {
                    Picker("Priority", selection: Binding(get: { d.priority }, set: { p in
                        var e = TaskEdit()
                        e.priority = .set(p)
                        apply(e)
                    })) {
                        ForEach(Theme.priorities, id: \.value) { p in Text(p.label).tag(p.value) }
                    }
                } label: {
                    propertyLabel("Priority", symbol: "flag", menu: true) {
                        if d.priority == "none" { placeholder("None") } else {
                            HStack(spacing: 6) {
                                Circle().fill(TK.priority(d.priority).dot).frame(width: 8, height: 8)
                                Text(Theme.priorities.first { $0.value == d.priority }?.label ?? d.priority)
                            }
                        }
                    }
                }
                .buttonStyle(PropertyPressStyle())
                .accessibilityIdentifier("property.priority")
                rowDivider
                if let lists = board?.lists, !lists.isEmpty {
                    Menu {
                        ForEach(lists) { l in
                            Button { move(d, to: l) } label: {
                                if l.id == d.listId { Label(l.name, systemImage: "checkmark") } else { Text(l.name) }
                            }
                        }
                    } label: {
                        propertyLabel("List", symbol: "rectangle.split.3x1", menu: true) { Text(d.list.isEmpty ? "—" : d.list).lineLimit(1) }
                    }
                    .buttonStyle(PropertyPressStyle())
                    .accessibilityIdentifier("property.list")
                } else {
                    propertyRow("List", symbol: "rectangle.split.3x1") { Text(d.list.isEmpty ? "—" : d.list).lineLimit(1) }
                }
            }
            .background(TK.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(spacing: 0) {
                propertyRow("Labels", symbol: "tag", action: { sheet = .labels }) {
                    if d.labelTags.isEmpty { placeholder("Add") } else {
                        HStack(spacing: 4) {
                            ForEach(d.labelTags.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) }
                            if d.labelTags.count > 3 { Text("+\(d.labelTags.count - 3)").font(TK.Font.footnote).foregroundStyle(TK.ink3) }
                        }
                    }
                }
                rowDivider
                propertyRow("Start", symbol: "calendar.badge.clock", action: { sheet = .start }) {
                    if let start = d.startDate { Text(DueText.label(start, today: state.today)) } else { placeholder("Add") }
                }
                if d.estimateMinutes != nil || d.trackedMinutes > 0 {
                    rowDivider
                    propertyRow("Time", symbol: "clock") { Text(timeText(d)) }
                }
            }
            .background(TK.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .disabled(!d.canEdit)
    }

    private var rowDivider: some View { Divider().overlay(TK.borderSubtle).padding(.leading, 50) }

    /// One property: the symbol and name on the left, the value on the right; VoiceOver reads it as one.
    @ViewBuilder
    private func propertyRow<V: View>(_ label: String, symbol: String, action: (() -> Void)? = nil, @ViewBuilder value: () -> V) -> some View {
        if let action {
            Button(action: action) { propertyLabel(label, symbol: symbol, chevron: true, value: value) }
                .buttonStyle(PropertyPressStyle())
                .accessibilityIdentifier("property.\(label.lowercased())")
        } else {
            propertyLabel(label, symbol: symbol, value: value)
                .accessibilityIdentifier("property.\(label.lowercased())")
        }
    }

    private func propertyLabel<V: View>(_ label: String, symbol: String, chevron: Bool = false, menu: Bool = false, @ViewBuilder value: () -> V) -> some View {
        // At accessibility text sizes the value goes under the name instead of beside it.
        let ax = typeSize.isAccessibilitySize
        let row = ax ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        return HStack(spacing: 12) {
            row {
                HStack(spacing: 12) {
                    if !ax {
                        Image(systemName: symbol)
                            .font(.system(size: 15))
                            .foregroundStyle(TK.ink3)
                            .frame(width: 22)
                    }
                    Text(label).foregroundStyle(TK.ink2)
                }
                if !ax { Spacer(minLength: 12) }
                value()
                    .foregroundStyle(TK.ink)
                    .multilineTextAlignment(ax ? .leading : .trailing)
            }
            if ax { Spacer(minLength: 0) }
            if chevron || menu {
                Image(systemName: menu ? "chevron.up.chevron.down" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TK.ink3)
            }
        }
        .font(TK.Font.body)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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

    // MARK: sections

    private func descriptionCard(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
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
                        .background(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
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
                        if heldItem == item.id { heldItem = nil; return }
                        toggle(item, in: c, d)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            TKCheckbox(on: item.done).padding(.top, 1)
                            Text(item.text)
                                .font(TK.Font.bodySm)
                                .foregroundStyle(item.done ? TK.ink3 : TK.ink)
                                .strikethrough(item.done, color: TK.ink3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                    .disabled(!d.canEdit)
                    // Press and hold (or the accessibility action) to rename or delete the item.
                    .onMenuGesture {
                        guard d.canEdit else { return }
                        heldItem = item.id
                        editText = item.text
                        editingItem = item
                    }
                    .accessibilityAction(named: "Rename or delete") { editText = item.text; editingItem = item }
                    .accessibilityAddTraits(item.done ? .isSelected : [])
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
            HStack(spacing: 10) {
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
                    Text("Done").font(TK.Font.of(14, .medium, .subheadline)).foregroundStyle(TK.ink)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                        .tkHitArea(6)
                }
                .buttonStyle(TKPressStyle())
            }
            .padding(.leading, 10)
            .padding(.trailing, 6)
            .frame(minHeight: 44)
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.focus))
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
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Checklist")
            addItemRow(checklist: "", d)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func refs(_ title: String, icon: String, _ items: [TaskDetail.Ref]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                TKIcon(icon, size: 14).foregroundStyle(TK.ink3)
                sectionTitle(title, count: items.count > 1 ? items.count : nil)
            }
            VStack(spacing: 0) {
                ForEach(items) { r in
                    NavigationLink(value: Route.task(r.key)) {
                        HStack(spacing: 10) {
                            TKCheckbox(on: r.done == true)
                            Text(r.title).font(TK.Font.bodySm).foregroundStyle(r.done == true ? TK.ink3 : TK.ink)
                                .strikethrough(r.done == true, color: TK.ink3).lineLimit(2)
                            Spacer()
                            Text(r.key).font(TK.Font.meta).monospacedDigit().foregroundStyle(TK.ink3)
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
            VStack(spacing: 6) {
                ForEach(d.files) { f in
                    Button {
                        if let s = f.url, let url = URL(string: s) { open(url, name: f.name, id: f.id) }
                    } label: {
                        HStack(spacing: 10) {
                            TKIcon(icon(for: f.mime), size: 16)
                                .foregroundStyle(TK.ink2)
                                .frame(width: 34, height: 34)
                                .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(f.name).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
                                if let size = f.size {
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)).font(TK.Font.meta).foregroundStyle(TK.ink3)
                                }
                            }
                            Spacer()
                            if opening == f.id { TKSpinner(size: 14).foregroundStyle(TK.ink3) }
                        }
                        .padding(8)
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(TK.borderSubtle))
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
                HStack(alignment: .top, spacing: 10) {
                    Avatar(name: c.author.name, color: c.author.color, image: c.author.avatar, size: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(c.mine ? "You" : c.author.name).font(TK.Font.of(13, .medium, .subheadline)).foregroundStyle(TK.ink)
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
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.select()
                tkWithAnimation(TK.Motion.normal) { showHistory.toggle() }
            } label: {
                HStack(spacing: 8) {
                    TKIcon("chevron-right", size: 14).rotationEffect(.degrees(showHistory ? 90 : 0)).foregroundStyle(TK.ink3)
                    TKSectionTitle(text: "History")
                    Spacer()
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showHistory {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(d.activity.enumerated()), id: \.offset) { _, a in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(Text(a.who).fontWeight(.medium).foregroundColor(TK.ink)) \(a.text)").font(TK.Font.bodySm).foregroundStyle(TK.ink2)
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

    /// The web's comment composer, pinned above the keyboard: a field and an ink send button.
    private func composer(_ d: TaskDetail) -> some View {
        TKComposerField(placeholder: "Add a comment…", text: $comment, focus: $commentFocused,
                        busy: sendingComment, sendLabel: "Send comment") { send(d) }
            .tkComposerBar(wide: hSize == .regular)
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
            if !titleFocused { title = c.title }
            board = state.boardDetails[c.boardId]
        }
        do {
            let d = try await state.taskDetail(key)
            state.taskDetailCache[key] = d
            detail = d
            if !titleFocused { title = d.title }
            error = nil
            board = await state.boardDetail(d.boardId)
            entries = (try? await timers.entries(d.key.isEmpty ? d.id : d.key)) ?? entries
        } catch {
            if detail == nil { self.error = state.message(for: error) }
        }
    }

    private func apply(_ edit: TaskEdit, success: String? = nil) {
        guard !edit.isEmpty, let d = detail else { return }
        #if DEBUG
        // Debug sample data: the edit stays on the device (no server to send it to).
        if state.isDemoMode {
            var n = d
            if case .set(let v) = edit.title { n.title = v }
            if case .set(let v) = edit.description { n.description = v }
            if case .set(let v) = edit.priority { n.priority = v }
            if case .set(let v) = edit.dueDate { n.dueDate = v } else if case .clear = edit.dueDate { n.dueDate = nil }
            if case .set(let v) = edit.dueTime { n.dueTime = v } else if case .clear = edit.dueTime { n.dueTime = nil }
            if case .set(let v) = edit.startDate { n.startDate = v } else if case .clear = edit.startDate { n.startDate = nil }
            if case .set(let v) = edit.done { n.done = v }
            detail = n
            if let success { state.toast = ToastMessage(text: success) }
            return
        }
        #endif
        saving = true
        Task {
            defer { saving = false }
            do {
                try await state.session.requireAPI().editTask(d.key, edit)
                if let success { state.toast = ToastMessage(text: success) }
                await load()
                await state.refreshHome()
            } catch {
                Haptics.warning()
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
                await load()
            }
        }
    }

    private func saveTitle(_ d: TaskDetail) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { title = d.title; return }
        guard t != d.title else { return }
        var e = TaskEdit()
        e.title = .set(t)
        apply(e)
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

    private func send(_ d: TaskDetail) {
        let body = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        sendingComment = true
        Task {
            defer { sendingComment = false }
            do {
                _ = try await state.session.requireAPI().addComment(d.key, body: body)
                comment = ""
                commentFocused = false
                Haptics.success()
                await load()
            } catch {
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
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
                .background(configuration.isPressed || hovered ? TK.hover : .clear, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                .animation(TK.Motion.press(configuration.isPressed), value: configuration.isPressed)
        }
    }
}


/// The Time section's three buttons share one look: same font, same padding, equal widths.
private struct TimeButtonLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(TK.Font.of(14, .medium, .subheadline))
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("", text: $text, prompt: Text("Item").foregroundStyle(TK.placeholder), axis: .vertical)
                .lineLimit(1...4)
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(save)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border))
            HStack(spacing: 10) {
                TKButton("Delete", icon: "trash", variant: .destructiveSubtle) { delete() }
                Spacer()
                TKButton("Save", variant: .primary) { save() }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true } }
    }
}
