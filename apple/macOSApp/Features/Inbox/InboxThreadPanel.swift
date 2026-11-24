import SwiftUI
import TaskeniKit

/// The Inbox's reading pane (Mail's message view): the selected card's task, every update on it
/// oldest first with comment bubbles and likes, the reminder, and a reply box at the bottom
/// (⌘Return posts, @ completes a teammate's name).
struct InboxThreadPanel: View {
    let group: InboxGroup
    let reminder: InboxReminder?
    let archiveTab: Bool
    /// Bumped by R (and Reply in the toolbar and menus): focuses the reply box.
    let replyRequest: Int
    @Binding var picksReminder: Bool
    @Environment(Router.self) private var router

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(group.items.reversed()) { n in
                            InboxUpdateView(item: n) { MacInboxActions.openPage(group, at: n, router: router) }
                                .id(n.id)
                        }
                    }
                    .padding(20)
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: group.items.count) { proxy.scrollTo(group.newest.id, anchor: .bottom) }
            }
            if let task = group.task {
                Divider()
                InboxReplyBox(task: task, rows: group.items.map(\.id), focusRequest: replyRequest)
                    .id(group.id)
                    .padding(12)
            } else {
                Divider()
                HStack {
                    Spacer()
                    Button(group.newest.kind == "team" && group.newest.actor != nil ? String(localized: "Open Profile") : String(localized: "Open Team")) {
                        MacInboxActions.openPage(group, router: router)
                    }
                    .accessibilityIdentifier("inbox.thread.openPerson")
                }
                .padding(12)
            }
        }
        .background(Palette.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inbox.thread")
    }

    // MARK: header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                if let t = group.task {
                    BoardTile(id: t.boardId, icon: t.boardIcon, color: t.boardColorHex, size: 32)
                } else {
                    Icon(InboxModel.kind(of: group.newest.kind)?.icon ?? "bell", size: 16)
                        .foregroundStyle(Palette.secondary)
                        .frame(width: 32, height: 32)
                        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.task?.title ?? MacInboxActions.line(group.newest))
                        .font(.taskTitle)
                        .foregroundStyle(group.task?.done == true ? Palette.tertiary : Palette.ink)
                        .strikethrough(group.task?.done == true, color: Palette.tertiary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let t = group.task { meta(t) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if group.task != nil { headerButtons }
            }
            if let reminder, let t = group.task {
                InboxReminderPill(reminder: reminder) { MacInboxEdits.setReminder(task: t.id, at: nil) }
                    .padding(.leading, 44)
            }
        }
    }

    private func meta(_ t: NotificationItem.TaskRef) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { metaParts(t) }
            VStack(alignment: .leading, spacing: 4) { metaParts(t) }
        }
    }

    @ViewBuilder private func metaParts(_ t: NotificationItem.TaskRef) -> some View {
        Text([t.key, t.board, t.list].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.subheadline)
            .foregroundStyle(Palette.secondary)
            .textSelection(.enabled)
        if t.done {
            Text("Done")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Palette.success)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Palette.successFill, in: Capsule())
        } else if t.dueDate != nil {
            DueBadge(status: DueStatus(due: t.dueDate, time: t.dueTime, today: AppState.shared.today))
        }
        if let people = t.assignees, !people.isEmpty {
            AvatarStack(names: people.map(\.name), size: 20)
                .accessibilityLabel(String(localized: "Assigned to \(people.map(\.name).formatted(.list(type: .and)))"))
        }
    }

    private var headerButtons: some View {
        HStack(spacing: 8) {
            if let t = group.task, t.mine == true, !t.done {
                Button { MacInboxEdits.markDone(t) } label: { Label("Mark as Done", lucide: "circle-check") }
                    .help("Mark as Done")
                    .accessibilityIdentifier("inbox.thread.done")
            }
            Button { picksReminder = true } label: {
                Label(reminder == nil ? String(localized: "Remind Me") : String(localized: "Change Reminder"), lucide: "alarm-clock", filled: reminder != nil)
            }
            .help(reminder == nil ? String(localized: "Remind Me…") : String(localized: "Change Reminder…"))
            .accessibilityAddTraits(reminder != nil ? .isSelected : [])
            .accessibilityIdentifier("inbox.thread.remind")
            .debugModal(delay: 2) { if $0 == "inbox.remind" { picksReminder = true } }
            .popover(isPresented: $picksReminder, arrowEdge: .bottom) {
                if let t = group.task { InboxRemindPopover(taskId: t.id, current: reminder?.date) }
            }
            Button { MacInboxActions.showInPanel(group, router: router) } label: { Label("Show Task in Panel", lucide: "panel-right") }
                .help("Show Task in Panel")
                .accessibilityIdentifier("inbox.thread.panel")
            Button { MacInboxActions.openPage(group, router: router) } label: { Label("Open Task", lucide: "arrow-up-right") }
                .help("Open Task (Return)")
                .accessibilityIdentifier("inbox.thread.open")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .controlSize(.large)
        .foregroundStyle(Palette.secondary)
    }
}

// MARK: - An update

/// Who did what and when, with the comment (selectable, with its like).
private struct InboxUpdateView: View {
    let item: NotificationItem
    let open: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let actor = item.actor {
                Avatar(name: actor.name, color: actor.color, image: actor.avatar, size: 28)
            } else {
                Icon(InboxModel.kind(of: item.kind)?.icon ?? "bell", size: 14)
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 28, height: 28)
                    .background(Palette.raised, in: Circle())
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(MacInboxActions.line(item))
                        .font(.body.weight(item.read ? .regular : .semibold))
                        .foregroundStyle(Palette.ink)
                    if !item.read {
                        Circle().fill(Palette.unread).frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                    }
                    Spacer(minLength: 8)
                    Text(RelTime.text(item.at))
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondary)
                        .help(InboxTime.long(item.at))
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(item.read ? Text(verbatim: "") : Text("Unread"))
                if let c = item.comment {
                    VStack(alignment: .leading, spacing: 6) {
                        MarkdownText(c.body)
                        InboxLikeButton(comment: c)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contextMenu {
                        Button { Clipboard.copy(c.body) } label: { Label("Copy Comment", lucide: "copy") }
                        Button { MacInboxEdits.like(c) } label: { Label(c.liked ? String(localized: "Unlike") : String(localized: "Like"), lucide: "thumbs-up") }
                        Button(action: open) { Label("Open in Task", lucide: "arrow-up-right") }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct InboxLikeButton: View {
    let comment: NotificationItem.CommentRef

    var body: some View {
        Button { MacInboxEdits.like(comment) } label: {
            Label {
                Text(comment.likes > 0 ? "\(comment.likes)" : String(localized: "Like")).monospacedDigit()
            } icon: {
                Icon("thumbs-up", size: 13, relativeTo: .subheadline)
            }
            .font(.subheadline.weight(comment.liked ? .semibold : .regular))
            .foregroundStyle(comment.liked ? Palette.ink : Palette.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(comment.liked ? "Unlike" : "Like")
        .accessibilityLabel(comment.liked ? "Unlike" : "Like")
        .accessibilityValue(comment.likes == 1 ? Text("1 like") : Text("\(comment.likes) likes"))
        .accessibilityIdentifier("inbox.like")
    }
}

/// "Reminder Tue 14 Oct, 3:00 PM" with a button that cancels it.
struct InboxReminderPill: View {
    let reminder: InboxReminder
    let clear: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Icon("alarm-clock", size: 13, relativeTo: .subheadline, filled: true)
            Text("Reminder \(reminder.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))")
                .font(.subheadline.weight(.medium))
            Button(action: clear) { Image(lucide: "x", size: 12) }
                .buttonStyle(.borderless)
                .foregroundStyle(Palette.info)
                .help("Cancel Reminder")
                .accessibilityLabel("Cancel Reminder")
        }
        .foregroundStyle(Palette.info)
        .padding(.leading, 9)
        .padding(.trailing, 6)
        .padding(.vertical, 3)
        .background(Palette.infoFill, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("inbox.reminder")
    }
}

// MARK: - Reminders

/// Remind me: later today, tomorrow, next Monday, a chosen time, or cancel (menus).
struct InboxRemindMenuItems: View {
    let taskId: String
    let hasReminder: Bool
    let custom: () -> Void

    var body: some View {
        ForEach(InboxModel.quickReminders(), id: \.id) { q in
            Button("\(InboxNames.reminder(q.id, fallback: q.label)), \(q.at.formatted(date: .omitted, time: .shortened))") {
                MacInboxEdits.setReminder(task: taskId, at: q.at)
            }
        }
        Button { custom() } label: { Label("Pick a Date and Time…", lucide: "calendar") }
        if hasReminder {
            Divider()
            Button(role: .destructive) { MacInboxEdits.setReminder(task: taskId, at: nil) } label: { Label("Cancel Reminder", lucide: "x") }
        }
    }
}

/// The reading pane's Remind Me popover: the quick times, then a date and time (in the future).
struct InboxRemindPopover: View {
    let taskId: String
    let current: Date?
    @State private var date: Date
    @Environment(\.dismiss) private var dismiss

    init(taskId: String, current: Date?) {
        self.taskId = taskId
        self.current = current
        let next = InboxModel.quickReminders().first?.at ?? .now.addingTimeInterval(3600)
        _date = State(initialValue: current.flatMap { $0 > .now ? $0 : nil } ?? next)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Remind Me").font(.dialogHeading).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(InboxModel.quickReminders(), id: \.id) { q in
                    Button {
                        MacInboxEdits.setReminder(task: taskId, at: q.at)
                        dismiss()
                    } label: {
                        HStack {
                            Text(InboxNames.reminder(q.id, fallback: q.label))
                            Spacer()
                            Text(q.at.formatted(.dateTime.weekday(.abbreviated).hour().minute())).foregroundStyle(Palette.secondary)
                        }
                        .padding(.vertical, 4).padding(.horizontal, 6)
                        .contentShape(Rectangle())
                        .rowHighlight()
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider()
            DatePicker("Date", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.graphical)
                .labelsHidden()
            Text(date <= .now ? String(localized: "Pick a time in the future.") : String(localized: "The task comes back to the top of your Inbox then."))
                .font(.subheadline)
                .foregroundStyle(date <= .now ? Palette.danger : Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if current != nil {
                    Button("Cancel Reminder", role: .destructive) {
                        MacInboxEdits.setReminder(task: taskId, at: nil)
                        dismiss()
                    }
                }
                Spacer()
                Button("Set Reminder") {
                    MacInboxEdits.setReminder(task: taskId, at: date)
                    dismiss()
                }
                .buttonStyle(.prominent)
                .keyboardShortcut(.defaultAction)
                .disabled(date <= .now)
                .accessibilityIdentifier("inbox.remind.set")
            }
        }
        .padding(16)
        .frame(width: 300)
    }
}

// MARK: - Reply

/// A comment on the task. ⌘Return posts; type @ and a first name to mention someone (Tab or a
/// click completes it). Escape clears and leaves the box.
struct InboxReplyBox: View {
    let task: NotificationItem.TaskRef
    let rows: [String]
    let focusRequest: Int
    @State private var text = ""
    @State private var sending = false
    @FocusState private var focused: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var suggestions: [Person] { focused ? MentionCompletion.suggestions(for: text, people: AppState.shared.people) : [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let matches = suggestions
            if !matches.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { i, p in
                        Button { text = MentionCompletion.complete(text, with: p) } label: {
                            HStack(spacing: 5) {
                                Avatar(name: p.name, color: p.color, image: p.avatar, size: 16)
                                Text(p.name).font(.subheadline)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(i == 0 ? Palette.raised : .clear, in: Capsule())
                            .overlay { Capsule().strokeBorder(Palette.separator, lineWidth: 0.5) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Mention \(p.name)"))
                    }
                    if matches.count > 0 {
                        Text("Tab to complete").font(.subheadline).foregroundStyle(Palette.tertiary)
                    }
                }
                .accessibilityIdentifier("inbox.reply.mentions")
                .transition(.opacity)
            }
            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    .frame(height: 64)
                    .onKeyPress(.tab) {
                        guard let p = suggestions.first else { return .ignored }
                        text = MentionCompletion.complete(text, with: p)
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        text = ""
                        focused = false
                        return .handled
                    }
                    .accessibilityLabel(String(localized: "Reply on “\(task.title)”"))
                    .accessibilityHint("Type @ and a first name to mention someone. Command-Return posts.")
                    .accessibilityIdentifier("inbox.reply.field")
                if text.isEmpty {
                    Text("Reply on “\(task.title)”…")
                        .font(.body)
                        .foregroundStyle(Palette.placeholder)
                        .lineLimit(1)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(8)
            .background(Palette.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(focused ? Palette.accent.opacity(0.5) : Palette.separator, lineWidth: focused ? 1 : 0.5)
            }
            HStack {
                Text("Type @ and a first name to mention someone.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                // Prominent only when it can post: a disabled prominent button in an inactive
                // window draws its onAccent label on a pale fill and all but disappears.
                Group {
                    if trimmed.isEmpty || sending {
                        postButton.buttonStyle(.bordered).disabled(true)
                    } else {
                        postButton.buttonStyle(.prominent)
                    }
                }
                // Only while the reply box has focus, so ⌘↩ never posts from elsewhere.
                .keyboardShortcut(focused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                .help("Post Reply (⌘Return)")
                .accessibilityIdentifier("inbox.reply.post")
            }
        }
        .motion(Motion.snappy, value: suggestions.map(\.id))
        .onChange(of: focusRequest) { focused = true }
    }

    private var postButton: Button<Text> {
        Button(action: post) {
            Text(sending ? String(localized: "Posting…") : String(localized: "Post Reply"))
        }
    }

    private func post() {
        let body = trimmed
        guard !body.isEmpty, !sending else { return }
        sending = true
        Task {
            let ok = await MacInboxEdits.reply(task: task, body: body, rows: rows)
            sending = false
            if ok { text = "" }
        }
    }
}

/// @mention completion: the "@par" being typed at the end of the text, the teammates it matches,
/// and the text with it completed to "@Priya ".
@MainActor
enum MentionCompletion {
    static func query(in text: String) -> String? {
        guard let at = text.lastIndex(of: "@") else { return nil }
        if at > text.startIndex, !text[text.index(before: at)].isWhitespace { return nil }
        let q = text[text.index(after: at)...]
        guard q.count <= 20, !q.contains(where: \.isWhitespace) else { return nil }
        return String(q)
    }

    static func suggestions(for text: String, people: [Person], limit: Int = 4) -> [Person] {
        guard let q = query(in: text)?.lowercased() else { return [] }
        let me = AppState.shared.home?.me.id
        return Array(people.filter { p in
            p.id != me && (q.isEmpty || p.name.lowercased().hasPrefix(q) || p.name.lowercased().split(separator: " ").contains { $0.hasPrefix(q) })
        }.prefix(limit))
    }

    static func complete(_ text: String, with person: Person) -> String {
        guard let at = text.lastIndex(of: "@") else { return text }
        let first = person.name.split(separator: " ").first.map(String.init) ?? person.name
        return String(text[..<at]) + "@" + first + " "
    }
}

// MARK: - Edits (with `--demo-data` stand-ins)

/// The reading pane's edits. With `--demo-data` (Debug) they change the sample Inbox locally, as
/// there's no server to save them to.
@MainActor
enum MacInboxEdits {
    private static var state: AppState { AppState.shared }

    static func like(_ c: NotificationItem.CommentRef) {
        #if DEBUG
        if state.isDemo, var box = state.inbox {
            for i in box.items.indices where box.items[i].comment?.id == c.id {
                box.items[i].comment?.liked = !c.liked
                box.items[i].comment?.likes = max(0, c.likes + (c.liked ? -1 : 1))
            }
            state.inbox = box
            return
        }
        #endif
        state.likeComment(c.id, liked: !c.liked)
    }

    static func setReminder(task: String, at: Date?) {
        #if DEBUG
        if state.isDemo {
            var list = (state.inbox?.reminders ?? []).filter { $0.taskId != task }
            if let at { list.append(InboxReminder(id: "r-\(task)", taskId: task, at: at.ms)) }
            state.inbox?.reminders = list
            state.toast = ToastMessage(text: at.map { String(localized: "Reminder set for \($0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))") }
                                       ?? String(localized: "Reminder cancelled"), icon: "alarm-clock")
            return
        }
        #endif
        state.setReminder(task: task, at: at)
    }

    static func markDone(_ t: NotificationItem.TaskRef) {
        #if DEBUG
        if state.isDemo, var box = state.inbox {
            for i in box.items.indices where box.items[i].task?.id == t.id { box.items[i].task?.done = true }
            state.inbox = box
            state.toast = ToastMessage(text: String(localized: "Completed \(t.key)"))
            return
        }
        #endif
        state.markDone(taskKey: t.key, taskId: t.id)
    }

    static func reply(task: NotificationItem.TaskRef, body: String, rows: [String]) async -> Bool {
        #if DEBUG
        if state.isDemo, var box = state.inbox, let me = state.home?.me {
            let n = NotificationItem(id: "reply-\(UUID().uuidString.prefix(6))", kind: "comment", text: "commented on", at: Date().ms, read: true,
                                     actor: Person(id: me.id, name: me.name, color: me.color), task: box.items.first { $0.task?.id == task.id }?.task ?? task,
                                     comment: .init(id: "c-\(UUID().uuidString.prefix(6))", body: body))
            box.items.insert(n, at: 0)
            for i in box.items.indices where rows.contains(box.items[i].id) { box.items[i].read = true }
            state.inbox = box
            state.toast = ToastMessage(text: String(localized: "Reply posted"), icon: "reply")
            return true
        }
        #endif
        return await state.reply(task: task.key, body: body, rows: rows)
    }
}
