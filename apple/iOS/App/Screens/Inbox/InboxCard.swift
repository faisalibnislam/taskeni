import SwiftUI

/// One Inbox card (InboxPage.jsx `Card`): the task, its updates, and what you can do from here.
/// Tapping it opens the task at its newest update; tapping an update opens it there. Swiping left
/// archives, swiping right marks read. With a hardware keyboard, E archives and U marks read.
struct InboxCard: View {
    let g: InboxModel.Group
    let archived: Bool
    let reminder: InboxReminder?
    let archive: () -> Void
    let pickTime: () -> Void
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var more = false
    @State private var replying = false
    @State private var draft = ""
    @FocusState private var writing: Bool

    var body: some View {
        let t = g.task
        VStack(alignment: .leading, spacing: 12) {
            if let t { head(t) }
            updates(t)
            if let reminder { reminderChip(reminder) }
            if replying, let t { reply(t) }
            actions(t)
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Read cards let the page show through a little; the text stays solid.
        .background(TK.surfaceDefault.opacity(g.unread ? 1 : 0.75), in: .rect(cornerRadius: 8))
        .background(TK.surfacePage, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(t.map { router.current == .task($0.id) } == true ? TK.textPrimary : TK.borderSubtle, lineWidth: 1))
        .tkShadow(.xs)
        .contentShape(.rect(cornerRadius: 8))
        .onTapGesture { open(g.items[0]) }
        .modifier(OptionalTaskMenu(id: t?.id))
        .modifier(SwipeCard(leading: (g.unread ? "check" : "circle", g.unread ? "Mark read" : "Mark unread", toggleRead),
                            trailing: (archived ? "archive-restore" : "archive", archived ? "Move to inbox" : "Archive", archive)))
        .focusable(interactions: .activate)
        .onKeyPress(.return) { key { open(g.items[0]) } }
        .onKeyPress("e") { key(archive) }
        .onKeyPress("u") { key(toggleRead) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text((t?.string("title") ?? "Update") + (g.unread ? ", unread" : "")))
        .accessibilityAction(named: Text("Open")) { open(g.items[0]) }
    }

    private func open(_ n: Doc) { InboxModel.open(g, at: n, engine: engine, router: router) }

    /// The card's keys rest while a reply is being written on it.
    private func key(_ run: () -> Void) -> KeyPress.Result {
        if replying { return .ignored }
        run()
        return .handled
    }

    private func toggleRead() { engine.inboxMarkRead(g, g.unread) }

    // MARK: parts

    private func head(_ t: Doc) -> some View {
        let s = engine.state
        let board = s.boards[t.string("boardId")], done = t.bool("done")
        let people = t.strings("assigneeIds").compactMap { s.users[$0] }
        return HStack(alignment: .top, spacing: 12) {
            if let board { TKBoardIcon(board: board, size: .sm) }
            VStack(alignment: .leading, spacing: 3) {
                Text(t.string("title")).workFont(.control(14, g.unread ? .semibold : .medium), line: 1.3)
                    .foregroundStyle(done ? TK.textTertiary : TK.textPrimary).strikethrough(done)
                    .opensForVoiceOver { open(g.items[0]) }
                Text(WorkText.join([WorkText.keyOrParent(s, t), board?.string("name"), s.lists[t.string("listId")]?.string("name")]))
                    .workFont(.meta).foregroundStyle(TK.textTertiary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if done {
                    Text("Done").workFont(.labelSm).foregroundStyle(TK.textSuccess).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(TK.surfaceSuccessSubtle, in: .rect(cornerRadius: 4))
                } else if let due = dueInfo(t) { TKDueBadge(date: due.label, status: due.status, size: .sm) }
                if !people.isEmpty { TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 3, size: .xs) }
            }
            .fixedSize()
        }
    }

    private func updates(_ t: Doc?) -> some View {
        let rest = g.items.count - 3
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(more ? g.items : Array(g.items.prefix(3)), id: \.id) { n in
                InboxUpdate(n: n, task: t, compact: false).contentShape(.rect).onTapGesture { open(n) }
            }
            if rest > 0 {
                Button(more ? "Show fewer" : "Show \(rest) earlier \(rest == 1 ? "update" : "updates")") { more.toggle() }
                    .buttonStyle(.plain).workFont(.meta).foregroundStyle(TK.textSecondary).padding(.leading, 40).tkHitSlop()
            }
        }
    }

    private func reminderChip(_ r: InboxReminder) -> some View {
        HStack(spacing: 8) {
            TKIcon("alarm-clock", size: 13)
            Text("Reminder " + InboxModel.fmtWhen(r.at))
            Button { Task { await engine.inboxClearReminder(r, toasts: toasts) } } label: { TKIcon("x", size: 14).foregroundStyle(TK.textTertiary).frame(width: 20, height: 20) }
                .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Cancel the reminder"))
        }
        .workControl(.labelSm).foregroundStyle(TK.textWarning)
        .padding(.vertical, 3).padding(.leading, 8).padding(.trailing, 4)
        .background(TK.surfaceWarningSubtle, in: .rect(cornerRadius: 4))
    }

    private func reply(_ t: Doc) -> some View {
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .trailing, spacing: 8) {
            TKTextArea(placeholder: "Reply on “\(t.string("title"))”. Type @ and a first name to mention someone.", text: $draft, rows: 3)
                .focused($writing)
                .onAppear { writing = true }
            HStack(spacing: 8) {
                TKButton("Cancel", variant: .subtle, size: .sm) { replying = false }
                TKButton("Post reply", variant: .primary, size: .sm) { post(t) }.disabled(empty).keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    private func post(_ t: Doc) {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        engine.addComment(t.id, body, toasts: toasts)
        engine.inboxMarkRead(g, true)
        draft = ""
        replying = false
    }

    private func actions(_ t: Doc?) -> some View {
        FlexWrap(spacing: 8) {
            if let t {
                InboxAction(icon: "message-square", label: "Reply", on: replying) { replying.toggle() }
                if t.strings("assigneeIds").contains(engine.state.userId), !t.bool("done") {
                    InboxAction(icon: "check", label: "Mark done") { engine.toggleDone(t.id, toasts: toasts) }
                }
            }
            InboxAction(icon: "bookmark", label: g.bookmarked ? "Bookmarked" : "Bookmark", on: g.bookmarked) { engine.inboxBookmark(g) }
            if let t {
                Menu {
                    ForEach(InboxModel.remindTimes(), id: \.label) { x in
                        Button(x.label + ", " + InboxModel.fmtTime(x.at), systemImage: "clock") {
                            Task { await engine.inboxSetReminder(t.id, at: x.at, toasts: toasts) }
                        }
                    }
                    Divider()
                    Button("Pick a date and time…", systemImage: "calendar", action: pickTime)
                } label: { InboxActionLabel(icon: "alarm-clock", label: "Remind me", on: reminder != nil) }
                    .tkHitSlop()
            }
            FlexSpace()
            InboxAction(icon: g.unread ? "check" : "circle", label: g.unread ? "Mark read" : "Mark unread", run: toggleRead)
            InboxAction(icon: archived ? "archive-restore" : "archive", label: archived ? "Move to inbox" : "Archive", run: archive)
        }
    }
}

private struct OptionalTaskMenu: ViewModifier {
    let id: String?
    func body(content: Content) -> some View { if let id { content.workTaskMenu(id) } else { content } }
}

/// "Remind me" with a chosen date and time (`PickTime`).
struct RemindDialog: View {
    let set: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date().addingTimeInterval(86_400)

    var body: some View {
        let ok = date > Date()
        TKDialog("Remind me") {
            Text("Date and time").workFont(.label).foregroundStyle(TK.textPrimary).padding(.bottom, 8)
            HStack(spacing: 8) {
                Text(WorkText.plain(date.formatted(date: .numeric, time: .shortened))).workFont(.control(16, .regular)).foregroundStyle(TK.textPrimary)
                Spacer(minLength: 0)
                TKIcon("calendar", size: 16).foregroundStyle(TK.textTertiary)
            }
            .modifier(TKFieldBox(invalid: !ok, padX: 12))
            .accessibilityHidden(true)
            DatePicker("Date and time", selection: $date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.graphical).labelsHidden().tint(TK.textPrimary)
                .padding(.top, 8)
            if !ok { TKFieldMessage("Pick a time in the future.", tone: .error) }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Set reminder", variant: .primary, fullWidth: true) { dismiss(); set(date.timeIntervalSince1970 * 1000) }.disabled(!ok)
        }
    }
}
