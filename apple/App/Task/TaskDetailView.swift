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

    var body: some View {
        Group {
            if let d = detail {
                content(d)
            } else if let error {
                EmptyState(icon: "exclamationmark.triangle", title: "Couldn't open \(key)", message: error, actionTitle: "Try again") {
                    Task { await load() }
                }
            } else {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.background)
        .navigationTitle(detail?.key ?? key)
        .inlineTitle()
        .toolbar { toolbar }
        .hidesTabBar()
        .task { await load() }
        .sheet(item: $sheet) { which in
            if let d = detail { sheetView(which, d) }
        }
        .quickLookPreview($preview)
        .alert(duration == .estimate ? "Estimate" : "Log time", isPresented: Binding(get: { duration != nil }, set: { if !$0 { duration = nil } })) {
            TextField("1h 30m", text: $durationText)
                .autocorrectionDisabled()
                .noAutocapitalization()
            Button("Cancel", role: .cancel) {}
            Button(duration == .estimate ? "Save estimate" : "Log time") { saveDuration() }
        } message: {
            Text(duration == .estimate ? "How long should this take? Leave it empty to clear the estimate." : "How long did you spend? For example 45m, 1h 30m or 2h.")
        }
    }

    // MARK: content

    private func content(_ d: TaskDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    breadcrumb(d)
                    titleField(d)
                    if let by = d.createdBy, let at = d.createdAt {
                        Text("\(by) created this on \(Date(timeIntervalSince1970: at / 1000).formatted(date: .abbreviated, time: .omitted))")
                            .font(.geist(size: 12, relativeTo: .caption))
                            .foregroundStyle(Theme.ink3)
                    }
                }
                properties(d)
                statusRow(d)
                if d.canEdit || d.trackedMinutes > 0 || d.estimateMinutes != nil { timeCard(d) }
                if !d.description.isEmpty || d.canEdit { descriptionCard(d) }
                ForEach(d.checklists) { checklist($0, d) }
                if d.checklists.isEmpty && d.canEdit { newChecklist(d) }
                if !d.blockedBy.isEmpty { refs("Blocked by", icon: "hand.raised", d.blockedBy) }
                if !d.subtasks.isEmpty { refs("Subtasks", icon: "list.bullet.indent", d.subtasks) }
                if let p = d.parent { refs("Part of", icon: "arrow.up.left", [p]) }
                if !d.files.isEmpty { files(d) }
                comments(d)
                if !d.activity.isEmpty { activity(d) }
            }
            .padding(hSize == .regular ? 24 : 16)
            .webPanel()
            .padding(.horizontal, hSize == .regular ? 32 : 12)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await load() }
        .safeAreaInset(edge: .bottom) { composer(d) }
    }

    private func breadcrumb(_ d: TaskDetail) -> some View {
        HStack(spacing: 6) {
            Button { router.openBoard(d.boardId) } label: {
                Label(d.board, systemImage: "square.grid.2x2").labelStyle(.titleAndIcon)
            }
            Image(systemName: "chevron.right").font(.geist(.caption2)).foregroundStyle(Theme.ink3)
            Menu {
                ForEach(board?.lists ?? []) { l in
                    Button {
                        move(d, to: l)
                    } label: {
                        if l.id == d.listId { Label(l.name, systemImage: "checkmark") } else { Text(l.name) }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Text(d.list.isEmpty ? "List" : d.list)
                    if d.canEdit { Image(systemName: "chevron.up.chevron.down").font(.geist(.caption2)) }
                }
            }
            .disabled(!d.canEdit || board == nil)
            Spacer()
        }
        .font(.geist(size: 12, relativeTo: .caption))
        .foregroundStyle(Theme.ink3)
        .buttonStyle(.plain)
    }

    private func titleField(_ d: TaskDetail) -> some View {
        TextField("Task title", text: $title, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.geist(size: 26, weight: .light, relativeTo: .title2))
            .tracking(-0.7)
            .foregroundStyle(Theme.ink)
            .focused($titleFocused)
            .submitLabel(.done)
            .disabled(!d.canEdit)
            .onSubmit { saveTitle(d) }
            .onChange(of: titleFocused) { _, focused in if !focused { saveTitle(d) } }
            .accessibilityLabel("Title")
    }

    /// The web's action row: Mark complete (ink) or Reopen, and Copy link.
    private func statusRow(_ d: TaskDetail) -> some View {
        HStack(spacing: 8) {
            Button {
                Haptics.success()
                var e = TaskEdit()
                e.done = .set(!d.done)
                apply(e, success: d.done ? "Reopened \(d.key)" : "Completed \(d.key)")
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: d.done ? "arrow.uturn.backward.circle" : "checkmark.circle").font(.system(size: 13))
                    Text(d.done ? "Reopen" : "Mark complete")
                }
            }
            .buttonStyle(WebButtonStyle(kind: d.done ? .outline : .ink))
            .disabled(!d.canEdit || saving)
            Button {
                if let url = d.url.flatMap(URL.init(string:)) { Clipboard.copy(url) }
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            } label: {
                HStack(spacing: 6) { Image(systemName: "link").font(.system(size: 12)); Text("Copy link") }
            }
            .buttonStyle(WebButtonStyle(kind: .outline))
            if let timer = d.timer, timer.startedAt != nil, !isMine(timer) {
                Label("\(timerOwner(timer)) is tracking time", systemImage: "timer")
                    .font(.geist(.caption).weight(.semibold))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer()
            if saving { ProgressView() }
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

    private func timeCard(_ d: TaskDetail) -> some View {
        let started = myStart(d)
        let tracked = Int(d.trackedMinutes.rounded())
        let estimate = d.estimateMinutes.map { Int($0.rounded()) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Time", systemImage: "timer").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
                Spacer()
                Text(TimerStore.format(tracked) + " tracked" + (estimate.map { " of " + TimerStore.format($0) } ?? ""))
                    .font(.geist(.footnote).monospacedDigit())
                    .foregroundStyle(Theme.ink2)
            }
            if let estimate, estimate > 0 {
                ProgressView(value: Double(min(tracked, estimate)), total: Double(estimate))
                    .tint(tracked > estimate ? Theme.danger : Theme.success)
                    .accessibilityLabel("\(TimerStore.format(tracked)) of \(TimerStore.format(estimate)) estimated")
            }
            if d.canEdit {
                // Wraps onto a second line on narrow screens rather than cutting the labels.
                FlowLayout(spacing: 10, lineSpacing: 10) {
                    Button { toggleTimer(d, running: started != nil) } label: {
                        HStack(spacing: 6) {
                            if timerBusy { ProgressView().controlSize(.small) } else {
                                Image(systemName: started == nil ? "play.fill" : "stop.fill").accessibilityHidden(true)
                            }
                            if let started {
                                TimelineView(.periodic(from: started, by: 1)) { ctx in
                                    Text("Stop · " + Self.clock(ctx.date.timeIntervalSince(started))).monospacedDigit()
                                }
                            } else {
                                Text("Start timer")
                            }
                        }
                        .font(.geist(.subheadline).weight(.semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(started == nil ? Theme.card : Theme.action, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(started == nil ? Web.border : .clear))
                        .foregroundStyle(started == nil ? Theme.ink : Theme.onAction)
                    }
                    .buttonStyle(.plain)
                    .disabled(timerBusy)
                    .accessibilityLabel(started == nil ? "Start timer" : "Stop timer and log the time")
                    Button("Log time") { durationText = ""; duration = .log }
                        .buttonStyle(WebButtonStyle(kind: .outline, height: 34))
                    Button(estimate == nil ? "Add estimate" : "Estimate \(TimerStore.format(estimate ?? 0))") {
                        durationText = estimate.map(TimerStore.format) ?? ""
                        duration = .estimate
                    }
                    .buttonStyle(WebButtonStyle(kind: .outline, height: 34))
                }
            }
            if !entries.isEmpty {
                VStack(spacing: 0) {
                    ForEach(entries.prefix(6)) { e in
                        HStack(spacing: 10) {
                            Text(TimerStore.format(e.minutes)).font(.geist(.subheadline).monospacedDigit().weight(.medium)).foregroundStyle(Theme.ink)
                                .frame(minWidth: 56, alignment: .leading)
                            Text("\(e.userName) · \(e.at.formatted(.relative(presentation: .named)))")
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3).lineLimit(1)
                            Spacer()
                            if e.mine && d.canEdit {
                                Button { removeEntry(e, d) } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.ink3)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(TimerStore.format(e.minutes)) entry")
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    if entries.count > 6 {
                        Text("\(entries.count - 6) earlier \(entries.count - 6 == 1 ? "entry" : "entries")").font(.geist(.caption)).foregroundStyle(Theme.ink3)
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
                    if let m = try await timers.stop() { state.toast = ToastMessage(text: "\(TimerStore.format(m)) logged", icon: "timer") }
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
                    state.toast = ToastMessage(text: "\(TimerStore.format(minutes)) logged", icon: "timer")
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

    private func properties(_ d: TaskDetail) -> some View {
        VStack(spacing: 0) {
            propertyRow("Due", icon: "calendar", action: { sheet = .due }) {
                if let due = d.dueDate { DueChip(due: due, time: d.dueTime, today: state.today, done: d.done) } else { placeholder("Add a date") }
            }
            propertyRow("Start", icon: "calendar.badge.clock", action: { sheet = .start }) {
                if let start = d.startDate { Text(DueText.label(start, today: state.today)).foregroundStyle(Theme.ink) } else { placeholder("Add a date") }
            }
            Menu {
                    ForEach(Theme.priorities, id: \.value) { p in
                        Button {
                            var e = TaskEdit()
                            e.priority = .set(p.value)
                            apply(e)
                        } label: {
                            if d.priority == p.value { Label(p.label, systemImage: "checkmark") } else { Text(p.label) }
                        }
                    }
                } label: {
                    rowContent("Priority", icon: "flag") {
                        HStack(spacing: 6) {
                            if d.priority != "none" { Circle().fill(Theme.priority(d.priority)).frame(width: 8, height: 8) }
                            Text(Theme.priorities.first { $0.value == d.priority }?.label ?? "No priority")
                                .foregroundStyle(d.priority == "none" ? Theme.ink3 : Theme.ink)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("property.priority")
            propertyRow("Assignees", icon: "person.2", action: { sheet = .people }) {
                if d.people.isEmpty { placeholder("Assign") } else {
                    HStack(spacing: 6) {
                        AvatarStack(names: d.people.map(\.name), people: d.people, size: 24)
                        Text(d.people.count == 1 ? d.people[0].firstName : "\(d.people.count) people").foregroundStyle(Theme.ink)
                    }
                }
            }
            propertyRow("Labels", icon: "tag", action: { sheet = .labels }) {
                if d.labelTags.isEmpty { placeholder("Add labels") } else {
                    HStack(spacing: 4) { ForEach(d.labelTags.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) } }
                }
            }
            if d.estimateMinutes != nil || d.trackedMinutes > 0 {
                    propertyRow("Time", icon: "clock") {
                    Text(timeText(d)).foregroundStyle(Theme.ink)
                }
            }
        }
        .disabled(!d.canEdit)
    }

    /// One property: the whole row is the tap target, and VoiceOver reads "Due, Oct 9" as one.
    @ViewBuilder
    private func propertyRow<V: View>(_ label: String, icon: String, action: (() -> Void)? = nil, @ViewBuilder value: () -> V) -> some View {
        Group {
            if let action {
                Button(action: action) { rowContent(label, icon: icon, value: value) }
                    .buttonStyle(.plain)
            } else {
                rowContent(label, icon: icon, value: value)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("property.\(label.lowercased())")
    }

    private func rowContent<V: View>(_ label: String, icon: String, @ViewBuilder value: () -> V) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 13)).frame(width: 16)
                Text(label)
            }
            .font(.geist(size: 13, relativeTo: .footnote))
            .foregroundStyle(Theme.ink2)
            .frame(width: 110, alignment: .leading)
            value()
                .font(.geist(size: 13, relativeTo: .footnote))
            Spacer(minLength: 0)
        }
        .frame(minHeight: 36)
        .contentShape(Rectangle())
    }

    private func placeholder(_ s: String) -> some View {
        Text(s).foregroundStyle(Theme.ink3)
    }

    private func descriptionCard(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Description").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
                Spacer()
                if d.canEdit { Button(d.description.isEmpty ? "Add" : "Edit") { sheet = .description }.font(.geist(.subheadline).weight(.medium)) }
            }
            if d.description.isEmpty {
                Text("No description yet.").font(.geist(.subheadline)).foregroundStyle(Theme.ink3)
            } else {
                MarkdownText(d.description)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func checklist(_ c: TaskDetail.Checklist, _ d: TaskDetail) -> some View {
        let done = c.items.filter(\.done).count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(c.title).font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
                Spacer()
                Text("\(done)/\(c.items.count)").font(.geist(.subheadline).monospacedDigit()).foregroundStyle(Theme.ink3)
            }
            ProgressView(value: Double(done), total: Double(max(1, c.items.count)))
                .tint(Theme.success)
            ForEach(c.items) { item in
                Button {
                    toggle(item, in: c, d)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: item.done ? "checkmark.square.fill" : "square")
                            .foregroundStyle(item.done ? Theme.success : Theme.ink3)
                            .font(.geist(.body))
                        Text(item.text)
                            .foregroundStyle(item.done ? Theme.ink3 : Theme.ink)
                            .strikethrough(item.done, color: Theme.ink3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!d.canEdit)
                .accessibilityAddTraits(item.done ? .isSelected : [])
            }
            if d.canEdit { addItemRow(checklist: c.id, d) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func addItemRow(checklist id: String, _ d: TaskDetail) -> some View {
        if addingItemTo == id {
            HStack(spacing: 10) {
                Image(systemName: "square").foregroundStyle(Theme.ink3)
                TextField("New item", text: $newItem)
                    .focused($itemFocused)
                    .submitLabel(.done)
                    .onSubmit { addItem(to: id.isEmpty ? nil : id, d) }
            }
        } else {
            Button {
                newItem = ""
                addingItemTo = id
                itemFocused = true
            } label: {
                Label("Add an item", systemImage: "plus").font(.geist(.subheadline).weight(.medium)).foregroundStyle(Theme.ink2)
            }
            .buttonStyle(.plain)
        }
    }

    /// A task without checklists: start one.
    private func newChecklist(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Checklist").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
            addItemRow(checklist: "", d)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addItem(to checklist: String?, _ d: TaskDetail) {
        let text = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { addingItemTo = nil; return }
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

    private func refs(_ title: String, icon: String, _ items: [TaskDetail.Ref]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
            ForEach(items) { r in
                NavigationLink(value: Route.task(r.key)) {
                    HStack(spacing: 10) {
                        Image(systemName: r.done == true ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(r.done == true ? Theme.success : Theme.ink3)
                        Text(r.title).foregroundStyle(Theme.ink).lineLimit(2)
                        Spacer()
                        Text(r.key).font(.geist(.caption).monospacedDigit()).foregroundStyle(Theme.ink3)
                        Image(systemName: "chevron.right").font(.geist(.caption)).foregroundStyle(Theme.ink3)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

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

    private func files(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Files", systemImage: "paperclip").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
            ForEach(d.files) { f in
                Button {
                    if let s = f.url, let url = URL(string: s) { open(url, name: f.name, id: f.id) }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: icon(for: f.mime)).foregroundStyle(Theme.ink2).frame(width: 22)
                        Text(f.name).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        if opening == f.id { ProgressView() }
                        else if let size = f.size { Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)).font(.geist(.caption)).foregroundStyle(Theme.ink3) }
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .disabled(f.url == nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func comments(_ d: TaskDetail) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Comments").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
                if !d.comments.isEmpty { Text("\(d.comments.count)").font(.geist(.subheadline)).foregroundStyle(Theme.ink3) }
            }
            if d.comments.isEmpty {
                Text("No comments yet. Mention someone with @their name.").font(.geist(.subheadline)).foregroundStyle(Theme.ink3)
            }
            ForEach(d.comments) { c in
                HStack(alignment: .top, spacing: 10) {
                    Avatar(name: c.author.name, color: c.author.color, image: c.author.avatar, size: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(c.mine ? "You" : c.author.name).font(.geist(.subheadline).weight(.semibold)).foregroundStyle(Theme.ink)
                            Text(c.date, format: .relative(presentation: .named)).font(.geist(.caption)).foregroundStyle(Theme.ink3)
                            if c.edited { Text("edited").font(.geist(.caption)).foregroundStyle(Theme.ink3) }
                        }
                        MarkdownText(c.body)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func activity(_ d: TaskDetail) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(d.activity.enumerated()), id: \.offset) { _, a in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(Text(a.who).fontWeight(.medium)) \(a.text)").font(.geist(.footnote)).foregroundStyle(Theme.ink2)
                        Spacer()
                        Text(a.date, format: .relative(presentation: .named)).font(.geist(.caption2)).foregroundStyle(Theme.ink3)
                    }
                }
                if let by = d.createdBy, let at = d.createdAt {
                    Text("Created by \(by), \(Date(timeIntervalSince1970: at / 1000).formatted(date: .abbreviated, time: .omitted))")
                        .font(.geist(.caption))
                        .foregroundStyle(Theme.ink3)
                }
            }
            .padding(.top, 8)
        } label: {
            Text("History").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
        }
        .tint(Theme.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func composer(_ d: TaskDetail) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Write a comment…", text: $comment, axis: .vertical)
                .lineLimit(1...6)
                .focused($commentFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line))
            Button {
                send(d)
            } label: {
                Group {
                    if sendingComment { ProgressView().tint(Theme.onAction) } else { Image(systemName: "arrow.up").font(.geist(.body).weight(.bold)) }
                }
                .frame(width: 40, height: 40)
                .background(Theme.action, in: Circle())
                .foregroundStyle(Theme.onAction)
            }
            .disabled(comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sendingComment)
            .accessibilityLabel("Send comment")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .trailingBar) {
            if let d = detail {
                Menu {
                    Button { router.openBoard(d.boardId) } label: { Label("Open on board", systemImage: "square.grid.2x2") }
                    if multipleWindows {
                        Button { openWindow(value: d.key) } label: { Label("Open in New Window", systemImage: "macwindow.badge.plus") }
                    }
                    Divider()
                    Button {
                        Clipboard.copy(state.taskURL(d.boardId, d.id))
                        state.toast = ToastMessage(text: "Link copied", icon: "link")
                    } label: { Label("Copy Link", systemImage: "link") }
                    ShareLink(item: state.taskURL(d.boardId, d.id), subject: Text(d.title)) { Label("Share", systemImage: "square.and.arrow.up") }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .menuIndicator(.hidden)
            }
        }
    }

    // MARK: sheets

    @ViewBuilder
    private func sheetView(_ which: Sheet, _ d: TaskDetail) -> some View {
        switch which {
        case .due:
            DueDateSheet(due: d.dueDate, time: d.dueTime, today: state.today) { date, time in
                var e = TaskEdit()
                e.dueDate = date.map { .set($0) } ?? .clear
                e.dueTime = time.map { .set($0) } ?? .clear
                apply(e)
            }
            .sheetDetents([.large])
        case .start:
            DueDateSheet(due: d.startDate, time: nil, today: state.today, showsTime: false, title: "Start date") { date, _ in
                var e = TaskEdit()
                e.startDate = date.map { .set($0) } ?? .clear
                apply(e)
            }
            .sheetDetents([.large])
        case .people:
            PeoplePickerSheet(people: board?.people ?? [], selected: Set(d.people.map(\.id))) { ids in
                var e = TaskEdit()
                e.assignees = .set(Array(ids))
                apply(e)
            }
            .sheetDetents([.medium, .large])
        case .labels:
            LabelPickerSheet(labels: board?.labels ?? [], selected: Set(d.labelTags.map(\.name))) { names in
                var e = TaskEdit()
                e.labels = .set(Array(names))
                apply(e)
            }
            .sheetDetents([.medium, .large])
        case .description:
            DescriptionEditorSheet(text: d.description) { text in
                var e = TaskEdit()
                e.description = .set(text)
                apply(e)
            }
        }
    }

    // MARK: actions

    private func load() async {
        do {
            let d = try await state.taskDetail(key)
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
        guard let m = mime else { return "doc" }
        if m.hasPrefix("image/") { return "photo" }
        if m == "application/pdf" { return "doc.richtext" }
        if m.hasPrefix("video/") { return "film" }
        return "doc"
    }
}

/// Markdown from Taskeni (comments, descriptions), rendered with the system's Markdown support.
struct MarkdownText: View {
    let source: String
    init(_ source: String) { self.source = source }
    var body: some View {
        Text(Self.render(source))
            .font(.geist(.subheadline))
            .foregroundStyle(Theme.ink)
            .tint(Theme.info)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    static func render(_ s: String) -> AttributedString {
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
