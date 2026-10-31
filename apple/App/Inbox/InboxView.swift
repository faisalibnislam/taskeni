import SwiftUI
import TaskeniKit

/// The Inbox (web: features/inbox/InboxPage.jsx), like Asana's: one card per task with its updates,
/// newest first, each with the person's photo and, for comments and mentions, the comment itself.
///
///   - Tabs: Activity (not archived), Bookmarks, @Mentioned, Assigned to me, Archive, with counts.
///   - Filters: unread only, kind, person, board, search.
///   - On a card: reply (with @mentions), like the comment, mark done, bookmark, remind me, mark read
///     or unread (unread marks only the newest), archive or move back. Opening a card marks it read
///     and opens the task at what the update is about.
///   - Archive all and Mark all read ask first, then offer Undo.
///
/// Read, archived and bookmarked live on the notifications on the server (the web shows the same).
struct InboxView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @AppStorage("inboxTab") private var tab = "activity"
    @State private var query = ""
    @State private var unreadOnly = false
    @State private var kinds: Set<String> = []
    @State private var person = "all"
    @State private var board = "all"
    @State private var showFilters = false
    @State private var limit = 40
    @State private var confirmRead = false
    @State private var confirmArchive = false
    @State private var picking: Group?
    @State private var replying: String?

    static let tabs: [(value: String, label: String)] = [
        ("activity", "Activity"), ("bookmarks", "Bookmarks"), ("mentions", "@Mentioned"), ("assigned", "Assigned to me"), ("archive", "Archive"),
    ]
    static let kindsList: [(value: String, label: String, icon: String, match: [String])] = [
        ("comment", "Comments", "message-square", ["comment"]),
        ("mention", "Mentions", "at-sign", ["mention"]),
        ("assigned", "Assigned", "user-plus", ["assigned"]),
        ("deadline", "Due dates", "clock", ["deadline"]),
        ("nudge", "Nudges", "bell", ["nudge"]),
        ("reminder", "Reminders", "alarm-clock", ["reminder"]),
        ("alert", "Alerts", "triangle-alert", ["team", "system", "automation", "form"]),
    ]
    static func kindOf(_ k: String) -> (value: String, label: String, icon: String, match: [String])? {
        kindsList.first { $0.match.contains(k) }
    }

    /// One card: a task (or a lone update without one) and its updates, newest first.
    struct Group: Identifiable {
        let id: String
        let task: NotificationItem.TaskRef?
        var items: [NotificationItem]
        var unread: Bool { items.contains { !$0.read } }
        var bookmarked: Bool { items.contains { $0.isBookmarked } }
    }

    private static func inTab(_ tab: String, _ n: NotificationItem) -> Bool {
        switch tab {
        case "bookmarks": return n.isBookmarked
        case "mentions": return !n.isArchived && n.kind == "mention"
        case "assigned": return !n.isArchived && n.kind == "assigned"
        case "archive": return n.isArchived
        default: return !n.isArchived
        }
    }

    private var all: [NotificationItem] { state.inbox?.items ?? [] }
    private var words: [String] { query.lowercased().split(separator: " ").map(String.init) }
    private var filtered: Bool { unreadOnly || !kinds.isEmpty || person != "all" || board != "all" || !words.isEmpty }

    private func pass(_ n: NotificationItem) -> Bool {
        guard Self.inTab(tab, n) else { return false }
        if !kinds.isEmpty, !kinds.contains(Self.kindOf(n.kind)?.value ?? "") { return false }
        if person != "all", n.actor?.id != person { return false }
        if board != "all", (n.task?.boardId ?? n.boardId) != board { return false }
        if !words.isEmpty {
            let hay = [n.task?.title, n.task?.key, n.task?.board, n.actor?.name, n.text, n.comment?.body].compactMap { $0 }.joined(separator: " ").lowercased()
            if !words.allSatisfy({ hay.contains($0) }) { return false }
        }
        return true
    }

    private var groups: [Group] {
        var order: [String] = []
        var by: [String: Group] = [:]
        for n in all where pass(n) {
            let key = n.task?.id ?? n.id
            if by[key] == nil { order.append(key); by[key] = Group(id: key, task: n.task, items: []) }
            by[key]!.items.append(n)
        }
        var out = order.compactMap { by[$0] }
        for i in out.indices { out[i].items.sort { $0.at > $1.at } }
        if unreadOnly { out = out.filter(\.unread) }
        return out.sorted { $0.items[0].at > $1.items[0].at }
    }

    private func tabCount(_ t: String) -> Int {
        let rows = all.filter { Self.inTab(t, $0) }
        return Set(rows.filter { t == "archive" || t == "bookmarks" || !$0.read }.map { $0.task?.id ?? $0.id }).count
    }

    var body: some View {
        let gs = groups
        let unreadCount = gs.reduce(0) { $0 + $1.items.filter { !$0.read }.count }
        ScrollView {
            // Lazy at the top too: a lazy stack inside a plain one builds every card up front.
            LazyVStack(alignment: .leading, spacing: 0) {
                TKTabs(items: Self.tabs.map { .init(value: $0.value, label: $0.label, count: tabCount($0.value)) }, selection: $tab)
                    .padding(.bottom, filtered ? 8 : 14)
                if filtered { filterSummary.padding(.bottom, 12) }
                if state.inbox == nil && state.inboxError == nil {
                    skeleton
                } else if gs.isEmpty {
                    empty
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(gs.prefix(limit)) { g in
                            InboxCard(state: state, group: g, tab: tab, replying: $replying, remind: { picking = $0 }, archive: { archive([$0]) })
                        }
                        if gs.count > limit {
                            TKButton("Show more", variant: .secondary, size: .sm) { limit += 40 }.padding(.top, 8)
                        }
                    }
                }
                if let error = state.inboxError {
                    HStack(spacing: 8) {
                        TKIcon("triangle-alert", size: 15)
                        Text(error).font(TK.Font.bodySm)
                    }
                    .foregroundStyle(TK.danger)
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, router.usesSidebar ? 32 : TK.pagePad)
            .padding(.top, router.usesSidebar ? 20 : 4)
            .padding(.bottom, 120)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await state.refreshInbox() }
        .searchable(text: $query, prompt: "Search Inbox")
        .tkSubtitle(unreadCount == 0 ? "All caught up" : "\(unreadCount) unread")
        .tkRootPage("Inbox", search: false)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Button("Mark All Read", systemImage: "envelope.open") { confirmRead = true }
                        .disabled(unreadCount == 0)
                    Button(tab == "archive" ? "Move All to Inbox" : "Archive All", systemImage: tab == "archive" ? "tray.and.arrow.up" : "archivebox") { confirmArchive = true }
                        .disabled(gs.isEmpty)
                } label: {
                    Label("Inbox Actions", systemImage: "checkmark.circle")
                }
                .accessibilityIdentifier("inbox.actions")
            }
            ToolbarItem(placement: .topBarTrailing) { filterMenu }
        }
        // Loaded at launch; the phone shell refreshes it each time the Inbox is opened again.
        .task { if state.inbox == nil { await state.refreshInbox() } }
        .onChange(of: tab) { _, _ in limit = 40 }
        .tkConfirm(isPresented: $confirmRead,
                   title: "Mark \(unreadCount) unread \(unreadCount == 1 ? "update" : "updates") as read?",
                   message: filtered || tab != "activity" ? "Only the ones in this tab and filter." : "Everything unread in your inbox.",
                   confirmTitle: "Mark all read") { markAll(gs) }
        .tkConfirm(isPresented: $confirmArchive,
                   title: tab == "archive" ? "Move \(gs.count) \(gs.count == 1 ? "task" : "tasks") back to your inbox?" : "Archive \(gs.count) \(gs.count == 1 ? "task" : "tasks")?",
                   message: (tab == "archive" ? "They return to Activity." : "New updates bring them back."),
                   confirmTitle: tab == "archive" ? "Move all to inbox" : "Archive all") { archive(gs) }
        .tkSheet(isPresented: $showFilters, title: "Filters") {
            PeopleBoardFilterSheet(unreadOnly: $unreadOnly, person: $person, board: $board, people: people, boards: boards)
        }
        .tkSheet(item: $picking, title: { _ in "Remind me" }) { g in
            RemindPicker { at in
                if let t = g.task { state.setReminder(task: t.id, at: at) }
            }
        }
    }

    /// Unread, the kinds, and From / Board (in a sheet) in one native menu; filled while on.
    private var filterMenu: some View {
        Menu {
            Toggle("Unread Only", systemImage: "envelope.badge", isOn: Binding(get: { unreadOnly }, set: { unreadOnly = $0; limit = 40 }))
            Section("Show") {
                ForEach(Self.kindsList, id: \.value) { k in
                    Toggle(k.label, isOn: Binding(get: { kinds.contains(k.value) }, set: { on in
                        if on { kinds.insert(k.value) } else { kinds.remove(k.value) }
                        limit = 40
                    }))
                }
            }
            Button("From and Board…", systemImage: "person.crop.rectangle.stack") { showFilters = true }
            if filtered {
                Divider()
                Button("Clear Filters", systemImage: "xmark.circle", role: .destructive, action: clearFilters)
            }
        } label: {
            Label("Filter", systemImage: filtered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityIdentifier("inbox.filter")
    }

    /// What the list is narrowed to, in words, with Clear.
    private var filterSummary: some View {
        var parts: [String] = []
        if unreadOnly { parts.append("Unread") }
        parts += Self.kindsList.filter { kinds.contains($0.value) }.map(\.label)
        if let p = people.first(where: { $0.id == person }) { parts.append("From \(p.name)") }
        if let b = boards.first(where: { $0.id == board }) { parts.append(b.name) }
        if !words.isEmpty { parts.append("“\(query)”") }
        return HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease").foregroundStyle(TK.ink3)
            Text(parts.joined(separator: " · ")).foregroundStyle(TK.ink2).lineLimit(2)
            Spacer(minLength: 8)
            Button("Clear", action: clearFilters).font(TK.Font.subheadlineMedium).foregroundStyle(TK.ink)
        }
        .font(TK.Font.subheadline)
    }

    private func clearFilters() {
        query = ""; unreadOnly = false; kinds = []; person = "all"; board = "all"; limit = 40
    }

    private var people: [Person] {
        var seen = Set<String>()
        return all.compactMap(\.actor).filter { seen.insert($0.id).inserted }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var boards: [(id: String, name: String)] {
        var seen = Set<String>()
        return all.compactMap(\.task).filter { seen.insert($0.boardId).inserted }.map { ($0.boardId, $0.board) }
    }

    private var skeleton: some View {
        VStack(spacing: 10) {
            ForEach(0..<4, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) { TKSkeleton(width: 24, height: 24, radius: 6); TKSkeleton(height: 12) }
                    HStack(alignment: .top, spacing: 10) {
                        TKSkeleton(width: 28, height: 28, radius: 14)
                        VStack(alignment: .leading, spacing: 8) { TKSkeleton(height: 11); TKSkeleton(width: 160, height: 10) }
                    }
                }
                .padding(16)
                .tkCard(padding: 0)
            }
        }
    }

    private var empty: some View {
        let copy: [String: (String, String)] = [
            "activity": ("You're all caught up", "Assignments, mentions, comments on tasks you follow, and reminders land here."),
            "bookmarks": ("No bookmarks yet", "Bookmark a card to keep it here, whatever else you archive."),
            "mentions": ("No mentions", "When someone tags you with @, it shows here."),
            "assigned": ("Nothing newly assigned", "Tasks people assign to you show here."),
            "archive": ("Nothing archived", "Archive cards you've dealt with. New updates bring them back."),
        ]
        let c = copy[tab] ?? copy["activity"]!
        return TKEmptyState(icon: "inbox", title: filtered ? "Nothing matches" : c.0, message: filtered ? "Try fewer filters or another search." : c.1)
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }

    // MARK: actions

    private func archive(_ gs: [Group]) {
        let back = tab == "archive"
        let rows = gs.flatMap(\.items)
        Haptics.success()
        state.setInboxFlag(.archived, ids: rows.map(\.id), value: !back)
        let n = gs.count
        state.toast = ToastMessage(text: back ? (n == 1 ? "Moved back to your inbox" : "\(n) moved back to your inbox") : (n == 1 ? "Archived" : "\(n) archived"),
                                   undoTitle: "Undo", undo: { [state] in state.restoreInbox(rows) })
    }

    private func markAll(_ gs: [Group]) {
        let rows = gs.flatMap(\.items).filter { !$0.read }
        Haptics.success()
        state.setInboxFlag(.read, ids: rows.map(\.id), value: true)
        state.toast = ToastMessage(text: "\(rows.count) marked read", undoTitle: "Undo", undo: { [state] in state.restoreInbox(rows) })
    }
}

/// One Inbox card (the web's Card): the task, its updates, a reminder pill, the reply box, the actions.
struct InboxCard: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    let group: InboxView.Group
    let tab: String
    @Binding var replying: String?
    let remind: (InboxView.Group) -> Void
    let archive: (InboxView.Group) -> Void
    @State private var more = false
    @State private var draft = ""
    @State private var posting = false
    @FocusState private var replyFocused: Bool

    private var reminder: InboxReminder? {
        guard let t = group.task else { return nil }
        return state.inbox?.reminders?.first { $0.taskId == t.id }
    }

    var body: some View {
        let unread = group.unread
        let shape = RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            if let t = group.task { head(t, unread: unread) }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(more ? group.items : Array(group.items.prefix(3))) { n in
                    InboxUpdate(state: state, n: n, task: group.task) { open(n) }
                }
                if group.items.count > 3 {
                    let rest = group.items.count - 3
                    Button { tkWithAnimation(TK.Motion.normal) { more.toggle() } } label: {
                        Text(more ? "Show fewer" : "Show \(rest) earlier \(rest == 1 ? "update" : "updates")")
                            .font(TK.Font.meta).foregroundStyle(TK.ink2)
                            .padding(.leading, 38)
                            .frame(minHeight: 28)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let r = reminder { reminderPill(r) }
            if replying == group.id, let t = group.task { replyBox(t) }
            actions(unread: unread)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        // Read cards: the same white at 75% opacity, so the page shows through a little (text stays solid).
        .overlay(shape.strokeBorder(TK.borderSubtle))
        .tkShadow(.xs, fill: unread ? TK.surface : TK.surface.opacity(0.75), radius: TK.R.xxl)
        .contentShape(shape)
        .onTapGesture { open(group.items[0]) }
        .contextMenu { menuItems(unread: unread) }
        .tkSwipe(leading: [TKSwipeAction(title: unread ? "Read" : "Unread", icon: unread ? "check" : "circle", fill: TK.stateInfo, ink: TK.inkFixed) { toggleRead() }],
                 trailing: [TKSwipeAction(title: tab == "archive" ? "Inbox" : "Archive", icon: tab == "archive" ? "archive-restore" : "archive", fill: TK.stateSuccess, ink: TK.inkFixed) { archive(group) }],
                 radius: TK.R.xxl)
        .accessibilityElement(children: .contain)
        .accessibilityLabel((group.task?.title ?? "Update") + (unread ? ", unread" : ""))
        .accessibilityAction(named: "Open") { open(group.items[0]) }
        .accessibilityAction(named: unread ? "Mark read" : "Mark unread") { toggleRead() }
        .accessibilityAction(named: tab == "archive" ? "Move to inbox" : "Archive") { archive(group) }
    }

    private func head(_ t: NotificationItem.TaskRef, unread: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            BoardTile(id: t.boardId, icon: t.boardIcon, colorHex: t.boardColorHex, size: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(t.title)
                    .font(TK.Font.of(15, unread ? .semibold : .medium, .subheadline))
                    .foregroundStyle(t.done ? TK.ink3 : TK.ink)
                    .strikethrough(t.done, color: TK.ink3)
                    .lineLimit(2)
                Text([t.key, t.board, t.list ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(2)
                    .accessibilityRespondsToUserInteraction(false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if t.done {
                    TKTag(text: "Done", fill: TK.successSubtle, ink: TK.success)
                } else if let due = t.dueDate {
                    TKDueBadge(due: due, today: state.today)
                }
                if let people = t.assignees, !people.isEmpty {
                    AvatarStack(names: people.map(\.name), people: people, size: 20)
                }
            }
        }
    }

    private func reminderPill(_ r: InboxReminder) -> some View {
        HStack(spacing: 6) {
            TKIcon("alarm-clock", size: 13)
            Text("Reminder \(r.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))")
            Button { state.setReminder(task: r.taskId, at: nil) } label: { TKIcon("x", size: 12).frame(width: 22, height: 22).tkHitArea(11) }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel the reminder")
        }
        .font(TK.Font.labelSm)
        .foregroundStyle(TK.warning)
        .padding(.leading, 8)
        .padding(.trailing, 2)
        .frame(minHeight: 24)
        .background(TK.warningSubtle, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
    }

    private func replyBox(_ t: NotificationItem.TaskRef) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            TKTextArea(placeholder: "Reply on “\(t.title)”. Type @ and a first name to mention someone.", text: $draft)
                .focused($replyFocused)
            HStack(spacing: 8) {
                TKButton("Cancel", variant: .subtle, size: .sm) { replying = nil }
                TKButton(posting ? "Posting…" : "Post reply", variant: .primary, size: .sm) { post(t) }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || posting)
            }
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { replyFocused = true } }
    }

    /// Reply (and Mark done on my tasks) stay on the card; the rest is in its menu, which is also
    /// the card's context menu.
    private func actions(unread: Bool) -> some View {
        let t = group.task
        return HStack(spacing: 6) {
            if t != nil {
                InboxAction(icon: "message-square", label: "Reply", on: replying == group.id) {
                    tkWithAnimation(TK.Motion.normal) { replying = replying == group.id ? nil : group.id }
                }
            }
            if let t, t.mine == true, !t.done {
                InboxAction(icon: "check", label: "Mark done") { state.markDone(taskKey: t.key, taskId: t.id) }
            }
            Spacer(minLength: 4)
            if group.bookmarked {
                Image(systemName: "bookmark.fill").font(.footnote).foregroundStyle(TK.ink2).accessibilityLabel("Bookmarked")
            }
            Menu { menuItems(unread: unread) } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(TK.ink2)
                    .frame(width: 44, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More actions")
        }
    }

    @ViewBuilder private func menuItems(unread: Bool) -> some View {
        Button(unread ? "Mark Read" : "Mark Unread", systemImage: unread ? "envelope.open" : "envelope.badge") { toggleRead() }
        Button(group.bookmarked ? "Remove Bookmark" : "Bookmark", systemImage: group.bookmarked ? "bookmark.slash" : "bookmark") {
            Haptics.tap()
            state.setInboxFlag(.bookmarked, ids: group.items.map(\.id), value: !group.bookmarked)
        }
        if group.task != nil {
            Button(reminder == nil ? "Remind Me…" : "Change Reminder…", systemImage: "alarm") { remind(group) }
        }
        Divider()
        Button(tab == "archive" ? "Move to Inbox" : "Archive", systemImage: tab == "archive" ? "tray.and.arrow.up" : "archivebox") { archive(group) }
    }

    /// Read marks every update on the card read; unread marks only the newest, as Asana does.
    private func toggleRead() {
        Haptics.tap()
        if group.unread {
            state.setInboxFlag(.read, ids: group.items.map(\.id), value: true)
        } else {
            state.setInboxFlag(.read, ids: [group.items[0].id], value: false)
        }
    }

    /// Opens the task at what the update is about; the card reads.
    private func open(_ n: NotificationItem) {
        let unreadIds = group.items.filter { !$0.read }.map(\.id)
        if !unreadIds.isEmpty { state.setInboxFlag(.read, ids: unreadIds, value: true) }
        if let t = n.task ?? group.task {
            router.openTask(t.key, focus: InboxView.focus(n))
        } else if n.kind == "team" {
            if let a = n.actor { router.openPerson(a.id) } else { router.go(.team) }
        } else {
            router.go(.members)
        }
    }

    private func post(_ t: NotificationItem.TaskRef) {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        posting = true
        Task {
            if await state.reply(task: t.key, body: body, rows: group.items.map(\.id)) {
                draft = ""
                replying = nil
            }
            posting = false
        }
    }
}

extension InboxView {
    /// Where in the task an update points: its comment, Assignees, or Due date.
    static func focus(_ n: NotificationItem) -> String? {
        if let c = n.comment { return "c-" + c.id }
        if n.kind == "assigned" { return "tf-assignees" }
        if n.kind == "deadline" { return "tf-due" }
        return nil
    }
}

/// One update on a card: photo (or the kind's glyph), the line, time, the unread dot, the comment.
struct InboxUpdate: View {
    @Bindable var state: AppState
    let n: NotificationItem
    let task: NotificationItem.TaskRef?
    /// Home's Inbox card: the comment as two quiet lines, no Like.
    var compact = false
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let verb: [String: String] = ["comment": "commented", "mention": "mentioned you", "assigned": "assigned you", "nudge": "nudged you about this"]

    private var line: String {
        guard task != nil else { return (n.actor.map { $0.name + " " } ?? "") + n.text }
        if n.kind == "reminder" { return "Reminder for you" }
        if n.kind == "deadline" { return n.text.prefix(1).uppercased() + n.text.dropFirst() }
        return (n.actor?.name ?? "Someone") + " " + (Self.verb[n.kind] ?? n.text)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let a = n.actor {
                Avatar(name: a.name, color: a.color, image: a.avatar, size: 28)
            } else {
                TKIcon(InboxView.kindOf(n.kind)?.icon ?? "bell", size: 14)
                    .foregroundStyle(TK.ink2)
                    .frame(width: 28, height: 28)
                    .background(TK.muted, in: Circle())
            }
            VStack(alignment: .leading, spacing: 5) {
                // At accessibility text sizes the time goes under the line instead of beside it.
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))) {
                    Text(line)
                        .font(TK.Font.of(13, n.read ? .regular : .medium, .subheadline))
                        .foregroundStyle(TK.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(RelTime.text(n.at)).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1).fixedSize()
                    if !n.read {
                        Circle().fill(TK.unread).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                            .accessibilityHidden(true)
                    }
                }
                // Read as one line: who did what, when, and whether it's unread. The card is what
                // you tap; the line itself isn't a separate target.
                .accessibilityElement(children: .combine)
                .accessibilityValue(n.read ? "" : "Unread")
                .accessibilityRespondsToUserInteraction(false)
                if let c = n.comment, compact {
                    Text(c.body)
                        .font(TK.Font.meta).foregroundStyle(TK.ink2)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(TK.page, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                } else if let c = n.comment {
                    HStack(alignment: .bottom, spacing: 8) {
                        Text(c.body)
                            .font(TK.Font.bodySm)
                            .foregroundStyle(TK.ink)
                            .lineLimit(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(TK.page, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                        InboxAction(icon: "thumbs-up", label: c.likes > 0 ? "\(c.likes)" : "Like", on: c.liked) {
                            state.likeComment(c.id, liked: !c.liked)
                        }
                        .accessibilityLabel(c.liked ? "Unlike this comment" : "Like this comment")
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }
}

/// The card's small buttons (the web's ActionButton): hairline, white, pressed = hero tint.
struct InboxAction: View {
    let icon: String
    let label: String
    var on = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                TKIcon(icon, size: 13)
                Text(label).lineLimit(1)
            }
            .font(TK.Font.labelSm)
            .foregroundStyle(TK.ink)
            .padding(.horizontal, 9)
            .tkControlHeight(30)
            .background(on ? TK.hero : TK.surface, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(TK.borderSubtle))
            .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Remind me: Later today (+3h, to the quarter hour), Tomorrow 9:00, Next Monday 9:00, or a date
/// and time (custom, the web's PickTime).
struct RemindPicker: View {
    let pick: (Date) -> Void
    @Environment(\.tkDismiss) private var dismiss
    @State private var custom = false
    @State private var day = DueText.local(Date().addingTimeInterval(86400))
    @State private var minutes = 9 * 60

    static func quick(_ now: Date = .now) -> [(id: String, label: String, at: Date)] {
        let cal = Calendar.current
        let later = Date(timeIntervalSince1970: (ceil((now.timeIntervalSince1970 + 3 * 3600) / 900) * 900))
        let at9 = { (d: Date) in cal.date(bySettingHour: 9, minute: 0, second: 0, of: d)! }
        let tomorrow = at9(cal.date(byAdding: .day, value: 1, to: now)!)
        let wd = cal.component(.weekday, from: now) // 1 = Sunday
        let ahead = ((9 - wd) % 7 == 0) ? 7 : (9 - wd) % 7
        let monday = at9(cal.date(byAdding: .day, value: ahead, to: now)!)
        var out: [(String, String, Date)] = []
        if cal.isDate(later, inSameDayAs: now) { out.append(("later", "Later today", later)) }
        out.append(("tomorrow", "Tomorrow", tomorrow))
        out.append(("monday", "Next Monday", monday))
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !custom {
                VStack(spacing: 0) {
                    ForEach(Self.quick(), id: \.id) { q in
                        TKMenuRow(icon: "clock", title: q.label + ", " + q.at.formatted(date: .omitted, time: .shortened), detail: q.at.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) {
                            dismiss()
                            pick(q.at)
                        }
                    }
                    Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.vertical, 4)
                    TKMenuRow(icon: "calendar", title: "Pick a date and time…") { tkWithAnimation(TK.Motion.normal) { custom = true } }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            } else {
                Text("Pick when this task should come back to the top of your inbox.")
                    .font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                    .padding(.horizontal, 20).padding(.top, 4)
                DueTimePanel(today: DueText.local(.now), value: day, time: String(format: "%02d:%02d", minutes / 60, minutes % 60), shortcuts: false,
                             onSelect: { day = $0 },
                             onTime: { t in if let t, let h = Int(t.prefix(2)), let m = Int(t.suffix(2)) { minutes = h * 60 + m } })
                let at = when
                HStack(spacing: 8) {
                    if at <= .now { Text("Pick a time in the future.").font(TK.Font.meta).foregroundStyle(TK.danger) }
                    Spacer()
                    TKButton("Cancel", variant: .subtle, size: .sm) { dismiss() }
                    TKButton("Set reminder", variant: .primary, size: .sm) { dismiss(); pick(at) }.disabled(at <= .now)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }

    private var when: Date {
        let d = DueText.date(day).map { Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: $0) }
        var c = DateComponents()
        c.year = d?.year; c.month = d?.month; c.day = d?.day
        c.hour = minutes / 60; c.minute = minutes % 60
        return Calendar.current.date(from: c) ?? .distantPast
    }
}

/// The web's relTime: "just now", "5 minutes ago", "yesterday", then the date.
enum RelTime {
    static func text(_ ms: Double, now: Date = .now) -> String {
        let s = max(1, Int(((now.timeIntervalSince1970 * 1000 - ms) / 1000).rounded()))
        if s < 60 { return "just now" }
        let m = Int((Double(s) / 60).rounded())
        if m < 60 { return m == 1 ? "1 minute ago" : "\(m) minutes ago" }
        let h = Int((Double(m) / 60).rounded())
        if h < 24 { return h == 1 ? "1 hour ago" : "\(h) hours ago" }
        let d = Int((Double(h) / 24).rounded())
        if d < 7 { return d == 1 ? "yesterday" : "\(d) days ago" }
        return Date(timeIntervalSince1970: ms / 1000).formatted(.dateTime.month(.abbreviated).day().year())
    }
}


/// Filters in a sheet (Inbox, Activities): who and which board, one of each, plus Unread only
/// where the page has it.
struct PeopleBoardFilterSheet: View {
    var unreadOnly: Binding<Bool>? = nil
    @Binding var person: String
    @Binding var board: String
    let people: [Person]
    let boards: [(id: String, name: String)]
    var peopleTitle = "From"
    var anyone = "Anyone"
    @Environment(\.tkDismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let unreadOnly {
                    group("Show") {
                        row("Unread only", icon: "eye", on: unreadOnly.wrappedValue) { unreadOnly.wrappedValue.toggle() }
                    }
                }
                group(peopleTitle) {
                    row(anyone, icon: "users", on: person == "all") { person = "all" }
                    ForEach(people, id: \.id) { p in
                        row(p.name, avatar: p, on: person == p.id) { person = person == p.id ? "all" : p.id }
                    }
                }
                group("Board") {
                    row("All boards", icon: "columns-3", on: board == "all") { board = "all" }
                    ForEach(boards, id: \.id) { b in
                        row(b.name, icon: "columns-3", on: board == b.id) { board = board == b.id ? "all" : b.id }
                    }
                }
                HStack {
                    TKButton("Clear all", icon: "x", variant: .subtle) { unreadOnly?.wrappedValue = false; person = "all"; board = "all" }
                        .disabled(unreadOnly?.wrappedValue != true && person == "all" && board == "all")
                    Spacer()
                    TKButton("Done", variant: .primary) { dismiss() }
                }
                .padding(.horizontal, 12)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: 560)
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(TK.Font.label).foregroundStyle(TK.ink2).padding(.horizontal, 12).padding(.bottom, 4)
            rows()
        }
    }

    private func row(_ title: String, icon: String? = nil, avatar: Person? = nil, on: Bool, _ pick: @escaping () -> Void) -> some View {
        Button {
            pick()
        } label: {
            HStack(spacing: 10) {
                if let icon { TKIcon(icon, size: 16).foregroundStyle(TK.ink2).frame(width: 22) }
                if let avatar { Avatar(name: avatar.name, color: avatar.color, image: avatar.avatar, size: 22) }
                Text(title).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(1)
                Spacer(minLength: 8)
                if on { TKIcon("check", size: 16, weight: 2).foregroundStyle(TK.ink) }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
