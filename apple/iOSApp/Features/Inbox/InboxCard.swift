import SwiftUI
import TaskeniKit

/// One Inbox card: the task (board, title, key, due, people), its newest updates with comment
/// bubbles and likes, the reminder, an optional reply box, and the card's actions.
struct InboxCard: View, Equatable {
    @Environment(\.dynamicTypeSize) private var typeSize
    let group: InboxGroup
    let reminder: InboxReminder?
    let archiveTab: Bool
    let replying: Bool
    let expanded: Bool
    let actions: InboxCardActions

    nonisolated static func == (a: InboxCard, b: InboxCard) -> Bool {
        a.group == b.group && a.reminder == b.reminder && a.archiveTab == b.archiveTab && a.replying == b.replying && a.expanded == b.expanded
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            head
            let shown = expanded ? group.items : Array(group.items.prefix(3))
            VStack(alignment: .leading, spacing: 10) {
                ForEach(shown) { n in
                    InboxUpdateRow(item: n, open: { actions.open(n) })
                }
            }
            if group.items.count > 3 {
                Button(expanded ? String(localized: "Show Fewer")
                                : (group.items.count - 3 == 1 ? String(localized: "Show 1 Earlier Update") : String(localized: "Show \(group.items.count - 3) Earlier Updates"))) {
                    actions.toggleExpanded()
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
                .frame(minHeight: Metrics.touch)
            }
            if let reminder {
                InboxReminderPill(reminder: reminder) { actions.clearReminder() }
            }
            if replying, let task = group.task {
                InboxReplyBox(task: task, rows: group.items.map(\.id), close: actions.closeReply)
            }
            InboxActionBar(group: group, reminder: reminder, archiveTab: archiveTab, actions: actions)
        }
        .padding(.vertical, 6)
        .opacity(group.unread ? 1 : 0.85)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inbox.card")
    }

    private var head: some View {
        Button { actions.open(nil) } label: {
            HStack(alignment: .top, spacing: 10) {
                if let t = group.task {
                    BoardTile(id: t.boardId, icon: t.boardIcon, color: t.boardColorHex, size: 30)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.task?.title ?? InboxActions.line(group.newest))
                        .font(group.unread ? .taskNameEmphasized : .taskName)
                        .foregroundStyle(group.task?.done == true ? Palette.tertiary : Palette.ink)
                        .strikethrough(group.task?.done == true, color: Palette.tertiary)
                        .multilineTextAlignment(.leading)
                    if let t = group.task {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { meta(t) }
                            VStack(alignment: .leading, spacing: 3) { meta(t) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if group.unread {
                    Circle().fill(Palette.unread).frame(width: 9, height: 9).padding(.top, 6)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(group.unread ? Text("\(group.task?.title ?? InboxActions.line(group.newest)), unread") : Text(group.task?.title ?? InboxActions.line(group.newest)))
        .accessibilityHint("Opens the task")
    }

    @ViewBuilder private func meta(_ t: NotificationItem.TaskRef) -> some View {
        Text(MetaLine.join([t.key, t.board, t.list]))
            .font(.footnote)
            .foregroundStyle(Palette.secondary)
            .lineLimit(typeSize.isAccessibilitySize ? 6 : 2)
        if t.done {
            HomeTag(text: String(localized: "Done"), ink: Palette.success, fill: Palette.successFill)
        } else if t.dueDate != nil {
            DueBadge(status: DueStatus(due: t.dueDate, time: t.dueTime, today: AppState.shared.today))
        }
        if let people = t.assignees, !people.isEmpty {
            AvatarStack(names: people.map(\.name), size: 20)
        }
    }
}

/// What a card's controls do, given by the Inbox (so the card stays a plain value).
struct InboxCardActions {
    var open: (NotificationItem?) -> Void
    var reply: () -> Void
    var closeReply: () -> Void
    var toggleExpanded: () -> Void
    var remindCustom: () -> Void
    var clearReminder: () -> Void
}

/// An update: who did what, when, an unread dot, and the comment with its like.
private struct InboxUpdateRow: View {
    let item: NotificationItem
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let actor = item.actor {
                Avatar(name: actor.name, color: actor.color, image: actor.avatar, size: 26)
            } else {
                Icon(InboxModel.kind(of: item.kind)?.icon ?? "bell", size: 16)
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 26, height: 26)
                    .background(Palette.raised, in: Circle())
            }
            VStack(alignment: .leading, spacing: 6) {
                Button(action: open) {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
                    layout {
                        Text(InboxActions.line(item))
                            .font(.subheadline.weight(item.read ? .regular : .semibold))
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                        Text(RelTime.text(item.at))
                            .font(.footnote)
                            .foregroundStyle(Palette.secondary)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityValue(item.read ? Text("") : Text("Unread"))
                if let c = item.comment {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(MarkdownText.render(c.body))
                            .font(.subheadline)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(4)
                        Button {
                            AppState.shared.likeComment(c.id, liked: !c.liked)
                        } label: {
                            Label {
                                Text(c.likes > 0 ? "\(c.likes)" : String(localized: "Like")).monospacedDigit()
                            } icon: {
                                Icon("thumbs-up", size: 15, relativeTo: .footnote)
                            }
                            .font(.footnote.weight(c.liked ? .semibold : .regular))
                            .foregroundStyle(c.liked ? Palette.ink : Palette.secondary)
                            .frame(minHeight: Metrics.touch)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, -10)
                        .accessibilityLabel(c.liked ? "Unlike" : "Like")
                        .accessibilityValue(c.likes == 1 ? Text("1 like") : Text("\(c.likes) likes"))
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }
}

/// "Reminder Tue, Oct 14, 3:00 PM" with a button to cancel it.
private struct InboxReminderPill: View {
    let reminder: InboxReminder
    let clear: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Icon("alarm-clock", size: 15, relativeTo: .footnote, filled: true)
            Text("Reminder \(reminder.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))")
                .font(.footnote.weight(.medium))
            Button(action: clear) {
                Image(lucide: "x", size: 14)
                    .frame(minWidth: 32, minHeight: Metrics.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel Reminder")
        }
        .foregroundStyle(Palette.info)
        .padding(.leading, 10)
        .background(Palette.infoFill, in: Capsule())
        .frame(maxHeight: 32)
        .padding(.vertical, 6)
    }
}

/// The reply box: a comment on the task (type @ and a first name to mention someone).
private struct InboxReplyBox: View {
    let task: NotificationItem.TaskRef
    let rows: [String]
    let close: () -> Void
    @State private var text = ""
    @State private var sending = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            TextField("Reply on “\(task.title)”", text: $text, axis: .vertical)
                .lineLimit(2...6)
                .focused($focused)
                .padding(10)
                .background(Palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHint("Type @ and a first name to mention someone.")
                .accessibilityIdentifier("inbox.reply.field")
            HStack {
                Text("Type @ and a first name to mention someone.")
                    .font(.caption).foregroundStyle(Palette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Cancel", role: .cancel) { close() }
                    .buttonStyle(.bordered)
                Button {
                    let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    sending = true
                    Task {
                        let ok = await AppState.shared.reply(task: task.key, body: body, rows: rows)
                        sending = false
                        if ok { text = ""; close() }
                    }
                } label: {
                    Text(sending ? String(localized: "Posting…") : String(localized: "Post Reply"))
                }
                .buttonStyle(.prominent)
                .foregroundStyle(Palette.onAccent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                .accessibilityIdentifier("inbox.reply.post")
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(200))
            focused = true
        }
    }
}

/// Reply and Mark as Done, labelled, then a More menu with Bookmark, Remind Me, Mark as Read or
/// Unread, and Archive (all of which are also in the card's context menu, and Read and Archive in
/// its swipe actions). A bookmarked card shows a filled bookmark beside More, which removes it.
/// Labels where there's room, icons at the largest text sizes.
private struct InboxActionBar: View {
    let group: InboxGroup
    let reminder: InboxReminder?
    let archiveTab: Bool
    let actions: InboxCardActions

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(labels: true)
            bar(labels: false)
        }
    }

    private func bar(labels: Bool) -> some View {
        HStack(spacing: labels ? 8 : 0) {
            if group.task != nil {
                item(String(localized: "Reply"), icon: "message-square", labels: labels, id: "reply") { actions.reply() }
            }
            if let t = group.task, t.mine == true, !t.done {
                item(String(localized: "Mark as Done"), icon: "circle-check", labels: labels, id: "done") {
                    AppState.shared.markDone(taskKey: t.key, taskId: t.id)
                }
            }
            Spacer(minLength: 0)
            if group.bookmarked {
                Button { InboxActions.bookmark(group) } label: {
                    Icon("bookmark", size: 18, relativeTo: .footnote, filled: true)
                        .foregroundStyle(Palette.accent)
                        .frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Bookmarked")
                .accessibilityHint("Removes the bookmark")
                .accessibilityAddTraits(.isSelected)
                .accessibilityIdentifier("inbox.action.bookmarked")
            }
            more
        }
        .buttonStyle(.borderless)
        .labelStyle(.titleAndIcon)
    }

    private var more: some View {
        Menu {
            Button { InboxActions.bookmark(group) } label: {
                Label(group.bookmarked ? String(localized: "Remove Bookmark") : String(localized: "Bookmark"), lucide: "bookmark", filled: group.bookmarked)
            }
            .accessibilityIdentifier("inbox.action.bookmark")
            if let t = group.task {
                Menu {
                    InboxRemindMenuItems(taskId: t.id, hasReminder: reminder != nil, custom: actions.remindCustom)
                } label: {
                    Label(reminder == nil ? String(localized: "Remind Me") : String(localized: "Change Reminder"), lucide: "alarm-clock", filled: reminder != nil)
                }
                .accessibilityIdentifier("inbox.action.remind")
            }
            Button { InboxActions.toggleRead(group) } label: {
                Label(group.unread ? String(localized: "Mark as Read") : String(localized: "Mark as Unread"), lucide: group.unread ? "mail-open" : "mail")
            }
            .accessibilityIdentifier("inbox.action.read")
            Divider()
            Button { InboxActions.archive(group, back: archiveTab) } label: {
                Label(archiveTab ? String(localized: "Move to Inbox") : String(localized: "Archive"), lucide: archiveTab ? "archive-restore" : "archive")
            }
            .accessibilityIdentifier("inbox.action.archive")
        } label: {
            Icon("ellipsis", size: 19)
                .foregroundStyle(Palette.secondary)
                .frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("inbox.action.more")
    }

    private func item(_ title: String, icon: String, labels: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if labels {
                    Label { Text(title).lineLimit(1) } icon: { Icon(icon, size: 16, relativeTo: .footnote) }
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10)
                } else {
                    Icon(icon, size: 19)
                }
            }
            .foregroundStyle(Palette.secondary)
            .frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier("inbox.action.\(id)")
    }
}

/// Remind me: later today, tomorrow, next Monday, a chosen time, or cancel.
struct InboxRemindMenuItems: View {
    let taskId: String
    let hasReminder: Bool
    let custom: () -> Void

    var body: some View {
        ForEach(InboxModel.quickReminders(), id: \.id) { q in
            Button {
                AppState.shared.setReminder(task: taskId, at: q.at)
            } label: {
                Text("\(q.label), \(q.at.formatted(date: .omitted, time: .shortened))")
            }
        }
        Button { custom() } label: { Label("Pick a Date and Time…", lucide: "calendar") }
        if hasReminder {
            Divider()
            Button(role: .destructive) { AppState.shared.setReminder(task: taskId, at: nil) } label: {
                Label("Cancel Reminder", lucide: "x")
            }
        }
    }
}
