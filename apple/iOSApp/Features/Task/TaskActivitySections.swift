import SwiftUI
import TaskeniKit

// The bottom half of the task page: time, related tasks, files, comments, history and the
// comment box.

// MARK: - Time

/// Tracked against the estimate, the timer (it starts the Live Activity), Log Time and the
/// entries (swipe your own to delete).
struct TaskTimeSection: View {
    let model: TaskPageModel
    let detail: TaskDetail
    let entries: [TimerStore.Entry]
    let started: Date?
    let otherOwner: String?
    let log: () -> Void
    /// Deletes an entry (after the row asks).
    let remove: (TimerStore.Entry) -> Void
    @State private var removing: TimerStore.Entry?

    var body: some View {
        let tracked = detail.trackedMinutes.rounded().safeInt ?? 0
        let estimate = detail.estimateMinutes.flatMap { $0.rounded().safeInt }
        let over = estimate.map { $0 > 0 && tracked > $0 } ?? false
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(TimerStore.format(tracked)).font(.bigNumber(.title3)).monospacedDigit()
                        .foregroundStyle(over ? Palette.danger : Palette.ink)
                    Text(estimate.map { String(localized: "tracked of \(TimerStore.format($0))") } ?? String(localized: "tracked"))
                        .foregroundStyle(Palette.secondary)
                }
                if let estimate, estimate > 0 {
                    ProgressView(value: min(Double(tracked), Double(estimate)), total: Double(estimate))
                        .tint(over ? Palette.danger : Palette.success)
                }
            }
            .padding(.vertical, 4)
            .id("sec-time")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(estimate.map { String(localized: "\(TimerStore.format(tracked)) tracked of \(TimerStore.format($0)) estimated") }
                                ?? String(localized: "\(TimerStore.format(tracked)) tracked"))
            if let otherOwner {
                Label { Text("\(otherOwner) is tracking time") } icon: { Icon("timer", size: 20, relativeTo: .body) }
                    .foregroundStyle(Palette.secondary)
            }
            if detail.canEdit {
                Button { model.toggleTimer() } label: {
                    HStack {
                        if let started {
                            TaskLabel("Stop Timer", icon: "square-stop")
                            Spacer()
                            // The system ticks the elapsed time (no page update every second).
                            Text(timerInterval: min(started, .now)...Date.distantFuture, countsDown: false)
                                .monospacedDigit()
                                .foregroundStyle(Palette.highlight)
                        } else {
                            TaskLabel("Start Timer", icon: "play")
                            Spacer()
                        }
                        if model.timerBusy { ProgressView() }
                    }
                    .contentShape(Rectangle())
                }
                .disabled(model.timerBusy)
                .accessibilityLabel(started == nil ? Text("Start Timer") : Text("Stop timer and log the time"))
                .accessibilityIdentifier("task.timer")
                Button(action: log) {
                    TaskLabel("Log Time…", icon: "plus").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .accessibilityIdentifier("task.logTime")
            }
            ForEach(entries.prefix(6)) { e in
                entryRow(e)
            }
        } header: {
            Text("Time")
        } footer: {
            if entries.count > 6 {
                Text(entries.count - 6 == 1 ? String(localized: "1 earlier entry") : String(localized: "\(entries.count - 6) earlier entries"))
            }
        }
        .cellBackground()
    }

    private func entryRow(_ e: TimerStore.Entry) -> some View {
        let canRemove = e.mine && detail.canEdit
        return HStack(spacing: 12) {
            Text(TimerStore.format(e.minutes))
                .font(.body)
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
            Text("\(e.mine ? String(localized: "You") : e.userName) · \(e.at.formatted(.relative(presentation: .named)))")
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if canRemove {
                Button { removing = e } label: { Label("Delete", lucide: "trash") }.tint(Palette.swipeDestructive)
            }
        }
        .contextMenu {
            if canRemove {
                Button(role: .destructive) { removing = e } label: { Label("Delete Entry", lucide: "trash") }
            }
        }
        .confirmation(String(localized: "Delete this time entry?"), for: e, pending: $removing) { entry in
            Button("Delete Entry", role: .destructive) { remove(entry) }
        } message: { _ in
            Text("This can't be undone.")
        }
        .accessibilityAction(named: Text("Remove \(TimerStore.format(e.minutes)) entry")) { if canRemove { removing = e } }
    }
}

// MARK: - Related tasks

/// Blocked by, subtasks or the parent: rows that open the task. Read-only here, as on the web's
/// mobile layout.
struct TaskRefsSection: View {
    let title: String
    let icon: String
    let refs: [TaskDetail.Ref]
    var showsKeys = true
    var showsProgress = false

    var body: some View {
        if !refs.isEmpty {
            let done = refs.count(where: { $0.done == true })
            Section {
                ForEach(refs.uniquedByID()) { r in
                    NavigationLink(value: Route.task(r.key.isEmpty ? r.id : r.key)) {
                        HStack(spacing: 12) {
                            Icon(r.done == true ? "square-check" : "square", size: 20)
                                .foregroundStyle(r.done == true ? Palette.success : Palette.tertiary)
                            Text(r.title)
                                .font(.taskName)
                                .foregroundStyle(r.done == true ? Palette.secondary : Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if showsKeys {
                                Text(r.key).font(.footnote).monospacedDigit().foregroundStyle(Palette.secondary)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(r.done == true ? Text("Done") : Text("Not done"))
                }
            } header: {
                HStack {
                    Label { Text(title) } icon: { Icon(icon, size: 14, relativeTo: .footnote) }
                    Spacer()
                    if showsProgress {
                        Text("\(done) of \(refs.count) done").monospacedDigit()
                    } else if refs.count > 1 {
                        Text("\(refs.count)").monospacedDigit()
                    }
                }
            }
            .cellBackground()
        }
    }
}

// MARK: - Files

/// Attachments: tap to download and preview in Quick Look (share and save from there).
struct TaskFilesSection: View {
    let files: [TaskDetail.File]
    let opening: String?
    let open: (TaskDetail.File) -> Void

    var body: some View {
        if !files.isEmpty {
            Section {
                ForEach(files) { f in
                    Button { open(f) } label: {
                        HStack(spacing: 12) {
                            Icon(icon(f.mime), size: 18)
                                .foregroundStyle(Palette.secondary)
                                .frame(width: 36, height: 36)
                                .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.name).foregroundStyle(Palette.ink).lineLimit(2)
                                if let size = f.size {
                                    Text(Int64(size), format: .byteCount(style: .file)).font(.footnote).foregroundStyle(Palette.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if opening == f.id { ProgressView() }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(Text("Opens a preview"))
                }
            } header: {
                Text("Files")
            }
            .cellBackground()
        }
    }

    private func icon(_ mime: String?) -> String {
        guard let m = mime else { return "file-text" }
        if m.hasPrefix("image/") { return "eye" }
        if m.hasPrefix("video/") { return "monitor" }
        return "file-text"
    }
}

// MARK: - Comments

/// Comments, oldest first: who, when, the Markdown body. Ones just sent show until the next read.
struct TaskCommentsSection: View {
    let comments: [TaskDetail.Comment]
    let local: [TaskLocalComment]
    let me: HomeData.Me?
    let flash: String?

    var body: some View {
        Section {
            if comments.isEmpty && local.isEmpty {
                Text("No comments yet. Mention someone with @their name.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .padding(.vertical, 6)
            }
            ForEach(comments, id: \.taskFocusID) { c in
                TaskCommentRow(name: c.mine ? String(localized: "You") : c.author.name, avatarName: c.author.name, color: c.author.color,
                               avatar: c.author.avatar, date: c.date, edited: c.edited, text: c.body, sending: false)
                    .listRowBackground(flash == c.taskFocusID ? Palette.highlightFill : Palette.surface)
            }
            ForEach(local, id: \.focusID) { c in
                TaskCommentRow(name: String(localized: "You"), avatarName: me?.name ?? "", color: me?.color, avatar: me?.avatar,
                               date: c.at, edited: false, text: c.body, sending: !c.sent)
            }
        } header: {
            HStack {
                Text("Comments")
                Spacer()
                let n = comments.count + local.count
                if n > 0 { Text("\(n)").monospacedDigit() }
            }
        }
        .cellBackground()
    }
}

struct TaskCommentRow: View {
    let name: String
    let avatarName: String
    let color: String?
    let avatar: String?
    let date: Date
    let edited: Bool
    let text: String
    let sending: Bool
    @ScaledMetric(relativeTo: .body) private var avatarSize: CGFloat = 32

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Avatar(name: avatarName, color: color, image: avatar, size: min(avatarSize, 52))
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { nameText; meta }
                    VStack(alignment: .leading, spacing: 2) { nameText; meta }
                }
                MarkdownText(text)
            }
        }
        .padding(.vertical, 6)
        .opacity(sending ? 0.6 : 1)
        .accessibilityElement(children: .combine)
    }

    private var nameText: some View {
        Text(name).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
    }

    private var meta: some View {
        Group {
            if sending {
                Text("Sending…")
            } else {
                Text(edited ? String(localized: "\(RelTime.text(date.ms)) · edited") : RelTime.text(date.ms))
            }
        }
        .font(.footnote)
        .foregroundStyle(Palette.secondary)
    }
}

// MARK: - History

/// The task's activity, folded away until asked for (or opened to an entry).
struct TaskHistorySection: View {
    let activity: [TaskDetail.Activity]
    @Binding var expanded: Bool
    let flash: String?

    var body: some View {
        if !activity.isEmpty {
            Section {
                DisclosureGroup(isExpanded: $expanded.motion()) {
                    ForEach(activity, id: \.taskFocusID) { a in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Text(a.who).fontWeight(.medium)) \(a.text)")
                                .font(.subheadline)
                                .foregroundStyle(Palette.ink)
                            Text(RelTime.text(a.at)).font(.footnote).foregroundStyle(Palette.secondary)
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                        .listRowBackground(flash == a.taskFocusID ? Palette.highlightFill : Palette.surface)
                    }
                } label: {
                    TaskLabel("History", icon: "history")
                        .foregroundStyle(Palette.ink)
                }
                .accessibilityIdentifier("task.history")
            }
            .cellBackground()
        }
    }
}

extension TaskDetail.Activity {
    /// The entry's identity and focus target ("a-<id>"; without an id, when and who wrote it).
    var taskFocusID: String { "a-" + (id ?? "\(at)-\(who)-\(text)") }
}

extension TaskDetail.Comment {
    /// The comment's identity and focus target ("c-<id>").
    var taskFocusID: String { "c-\(id)" }
}

// MARK: - Composer

/// The comment box pinned to the bottom of the page (it rides above the keyboard): a glass field
/// and a send button, as in Messages.
struct TaskCommentComposer: View {
    let send: (String) async -> Bool
    @State private var text = ""
    @State private var sending = false
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var glass

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// The send button shows while there's text, and stays (with a spinner) while sending.
    private var showsSend: Bool { !empty || sending }

    var body: some View {
        // The send button grows out of the field's glass and melts back into it (it materializes
        // in place with Reduce Motion).
        GlassEffectContainer(spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField(typeSize.isAccessibilitySize ? "Comment" : "Add a comment…", text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($focused)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: Metrics.touch)
                    .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .glassEffectID("field", in: glass)
                    .accessibilityLabel("Comment")
                    .accessibilityIdentifier("task.composer")
                if showsSend {
                    Button(action: submit) {
                        Group {
                            if sending { ProgressView() } else { Image(lucide: "arrow-up", size: 20, weight: 2.25) }
                        }
                        .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.prominentGlass)
                    .buttonBorderShape(.circle)
                    .tint(Palette.accent)
                    .disabled(sending)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityLabel("Send Comment")
                    .accessibilityIdentifier("task.composer.send")
                    .glassEffectID("send", in: glass)
                    .glassEffectTransition(reduce ? .materialize : .matchedGeometry)
                }
            }
        }
        .motion(Motion.snappy, value: showsSend)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        // Capped like the app's other composers, so six lines still leave the page room.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func submit() {
        let body = text
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        sending = true
        text = ""
        Task {
            if await send(body) == false { text = body } else { focused = false }
            sending = false
        }
    }
}
