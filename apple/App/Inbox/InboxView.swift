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
    /// The search's words, 150 ms after the last keystroke (each change re-filters every row).
    @State private var searchWords: [String] = []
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
    /// Cards, counts and reminders, derived once per change of the Inbox, tab or filters.
    @State private var derived = InboxDerived()

    static let tabs: [(value: String, label: String)] = [
        ("activity", "All"), ("bookmarks", "Bookmarks"), ("mentions", "@Mentioned"), ("assigned", "Assigned to me"), ("archive", "Archive"),
    ]
    private static let tabValues = tabs.map(\.value)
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
    /// A row kind's filter chip ("team" → "alert"), looked up once per row while filtering.
    private static let kindValue: [String: String] = Dictionary(kindsList.flatMap { k in k.match.map { ($0, k.value) } }, uniquingKeysWith: { a, _ in a })

    /// One card: a task (or a lone update without one) and its updates, newest first.
    struct Group: Identifiable, Equatable {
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

    /// Older rows the server hasn't sent yet (the Inbox comes in pages).
    private var hasMore: Bool { state.inbox?.next != nil }
    /// Mark all read on the whole Inbox (All, no filters) reaches rows not loaded yet, on the server.
    private var marksEverything: Bool { tab == "activity" && !filtered }
    private static func words(_ query: String) -> [String] { query.lowercased().split(separator: " ").map(String.init) }
    private var filtered: Bool { unreadOnly || !kinds.isEmpty || person != "all" || board != "all" || !searchWords.isEmpty }

    /// What the cards depend on. The revision changes with every change to the loaded Inbox.
    private var listKey: InboxDerived.ListKey {
        .init(revision: state.inboxRevision, tab: tab, unreadOnly: unreadOnly, kinds: kinds, person: person, board: board, words: searchWords)
    }

    private static func pass(_ n: NotificationItem, _ key: InboxDerived.ListKey, state: AppState) -> Bool {
        guard inTab(key.tab, n) else { return false }
        if !key.kinds.isEmpty, !key.kinds.contains(kindValue[n.kind] ?? "") { return false }
        if key.person != "all", n.actor?.id != key.person { return false }
        if key.board != "all", (n.task?.boardId ?? n.boardId) != key.board { return false }
        if !key.words.isEmpty {
            let hay = state.inboxSearchText(n)
            if !key.words.allSatisfy({ hay.contains($0) }) { return false }
        }
        return true
    }

    /// The cards for the tab and filters, newest first, and their unread rows.
    private static func list(_ all: [NotificationItem], _ key: InboxDerived.ListKey, state: AppState) -> InboxDerived.List {
        var order: [String] = []
        var by: [String: Group] = [:]
        for n in all where pass(n, key, state: state) {
            let id = n.task?.id ?? n.id
            if by[id] == nil { order.append(id); by[id] = Group(id: id, task: n.task, items: []) }
            by[id]!.items.append(n)
        }
        var out = order.compactMap { by[$0] }
        for i in out.indices { out[i].items.sort { $0.at > $1.at } }
        if key.unreadOnly { out = out.filter(\.unread) }
        out.sort { $0.items[0].at > $1.items[0].at }
        return .init(groups: out, loadedUnread: out.reduce(0) { $0 + $1.items.count(where: { !$0.read }) })
    }

    /// Every tab's count in one pass over the inbox, each task's reminder, and the filter sheet's
    /// people and boards.
    private static func base(_ box: NotificationsResponse?) -> InboxDerived.Base {
        let all = box?.items ?? []
        var sets: [String: Set<String>] = [:]
        var seenPeople = Set<String>(), seenBoards = Set<String>()
        var people: [Person] = [], boards: [(id: String, name: String)] = []
        for n in all {
            for t in tabValues where inTab(t, n) && (t == "archive" || t == "bookmarks" || !n.read) {
                sets[t, default: []].insert(n.task?.id ?? n.id)
            }
            if let a = n.actor, seenPeople.insert(a.id).inserted { people.append(a) }
            if let t = n.task, seenBoards.insert(t.boardId).inserted { boards.append((t.boardId, t.board)) }
        }
        people.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return .init(counts: sets.mapValues(\.count),
                     reminders: Dictionary((box?.reminders ?? []).map { ($0.taskId, $0) }, uniquingKeysWith: { a, _ in a }),
                     people: people, boards: boards)
    }

    var body: some View {
        let base = derived.base(state.inboxRevision) { Self.base(state.inbox) }
        let key = listKey
        let list = derived.list(key) { Self.list(state.inbox?.items ?? [], key, state: state) }
        let gs = list.groups
        let loadedUnread = list.loadedUnread
        let unreadCount = marksEverything ? max(loadedUnread, state.inbox?.unread ?? 0) : loadedUnread
        let counts = base.counts
        let reminders = base.reminders
        // A system list: the actions, tabs and filters head it; each task's updates are one
        // web-style group (TKWebList), with native swipe actions.
        TKWebList(radius: TK.R.card) {
            Section {} header: {
                VStack(alignment: .leading, spacing: 0) {
                    header(gs, unreadCount: unreadCount)
                    TKTabs(items: Self.tabs.map { .init(value: $0.value, label: $0.label, count: counts[$0.value] ?? 0) }, selection: $tab)
                        .padding(.bottom, 16)
                    filters
                }
                .textCase(nil)
                .foregroundStyle(TK.ink)
                .padding(.horizontal, -16)
            }
            if state.inbox == nil && state.inboxError == nil {
                Section { skeleton }.tkListPlain().listRowInsets(EdgeInsets())
            } else if gs.isEmpty && !hasMore {
                Section { empty }.tkListPlain().listRowInsets(EdgeInsets())
            } else {
                ForEach(gs.prefix(limit)) { g in
                    Section {
                        InboxCard(state: state, group: g, tab: tab, reminder: g.task.flatMap { reminders[$0.id] }, isReplying: replying == g.id,
                                  setReplying: { on in replying = on ? g.id : nil }, remind: { picking = $0 }, archive: { archive([$0]) })
                            .equatable()
                            .listRowInsets(EdgeInsets())
                            .tkListRowFill(g.unread ? TK.surface : TK.surface.opacity(0.75))
                    }
                }
                if gs.count > limit {
                    Section {
                        TKButton("Show more", variant: .secondary, size: .sm) { limit += 40 }
                            .frame(maxWidth: .infinity)
                    }
                    .tkListPlain()
                } else if hasMore {
                    // The next page from the server, when this row comes into view near the end of
                    // the list, and again while it stays in view (a tab or filter that matches few
                    // rows keeps it there), up to 3 pages; then a Load more button.
                    Section { InboxMoreFooter(state: state, filters: key.filters) }
                        .tkListPlain()
                }
            }
            if let error = state.inboxError {
                Section {
                    HStack(spacing: 8) {
                        TKIcon("triangle-alert", size: 15)
                        Text(error).font(TK.Font.bodySm)
                    }
                    .foregroundStyle(TK.danger)
                }
                .tkListPlain()
            }
        }
        .listSectionSpacing(12)
        .environment(\.tkInList, true)
        // A readable width on iPad.
        .frame(maxWidth: 900)
        .frame(maxWidth: .infinity)
        .tkBarScroll()
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await state.refreshInbox() }
        .navigationTitle("Inbox")
        .tkPage()
        .tkRootToolbar()
        // Loaded at launch; the phone shell refreshes it each time the Inbox is opened again.
        .task { if state.inbox == nil { await state.refreshInbox() } }
        // Searching re-filters every row: once typing pauses, or at once when the field is cleared.
        .task(id: query) {
            let words = Self.words(query)
            guard words != searchWords else { return }
            if !words.isEmpty {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
            }
            searchWords = words
        }
        .onChange(of: tab) { _, _ in limit = 40 }
        .tkConfirm(isPresented: $confirmRead,
                   title: "Mark \(unreadCount) unread \(unreadCount == 1 ? "update" : "updates") as read?",
                   message: filtered || tab != "activity" ? "Only the ones in this tab and filter." : "Everything unread in your inbox.",
                   confirmTitle: "Mark all read") { markAll(gs, unreadCount: unreadCount) }
        .tkConfirm(isPresented: $confirmArchive,
                   title: tab == "archive" ? "Move \(gs.count) \(gs.count == 1 ? "task" : "tasks") back to your inbox?" : "Archive \(gs.count) \(gs.count == 1 ? "task" : "tasks")?",
                   message: (tab == "archive" ? "They return to Activity." : "New updates bring them back."),
                   confirmTitle: tab == "archive" ? "Move all to inbox" : "Archive all") { archive(gs) }
        .tkSheet(isPresented: $showFilters, title: "Filters") {
            PeopleBoardFilterSheet(unreadOnly: $unreadOnly, person: $person, board: $board, people: base.people, boards: base.boards)
        }
        .tkSheet(item: $picking, title: { _ in "Remind me" }) { g in
            RemindPicker { at in
                if let t = g.task { state.setReminder(task: t.id, at: at) }
            }
        }
    }

    /// The title, then Mark all read and Archive all (both ask first).
    private func header(_ gs: [Group], unreadCount: Int) -> some View {
        // The title is in the navigation bar. iPad: the actions at the trailing side; iPhone: both
        // sharing a row at full size.
        HStack(spacing: 8) {
            if router.wide { Spacer(minLength: 8) }
            actions(gs, unreadCount: unreadCount, fill: !router.wide)
        }
        .padding(.bottom, 16)
    }

    /// Both offer Undo, so they only ask first for a large batch (HIG: no alerts for common,
    /// undoable actions).
    @ViewBuilder private func actions(_ gs: [Group], unreadCount: Int, fill: Bool = false) -> some View {
        TKButton("Mark all read", icon: "check", variant: .secondary, size: .sm, fullWidth: fill) {
            if gs.count > Self.askAbove || unreadCount > Self.askAbove { confirmRead = true } else { markAll(gs, unreadCount: unreadCount) }
        }
            .disabled(unreadCount == 0)
        TKButton((tab == "archive" ? "Move all to inbox" : "Archive all") + (gs.isEmpty ? "" : " (\(gs.count))"),
                 icon: tab == "archive" ? "archive-restore" : "archive", variant: .secondary, size: .sm, fullWidth: fill) {
            if gs.count > Self.askAbove { confirmArchive = true } else { archive(gs) }
        }
            .disabled(gs.isEmpty)
    }
    private static let askAbove = 20

    /// Search with a Filter button (From and Board in a sheet), then one row of chips: Unread and the kinds.
    private var filters: some View {
        let sheetCount = (person != "all" ? 1 : 0) + (board != "all" ? 1 : 0)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TKSearchField(placeholder: "Search", text: $query)
                TKButton(sheetCount > 0 ? "Filter · \(sheetCount)" : "Filter", icon: "funnel", variant: .secondary,
                         size: router.wide ? .md : .lg) { showFilters = true }
                    .fixedSize()
                    .accessibilityValue(sheetCount > 0 ? "\(sheetCount) on" : "Off")
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    TKChip(label: "Unread", icon: "eye", on: unreadOnly) { unreadOnly.toggle(); limit = 40 }
                    Rectangle().fill(TK.borderSubtle).frame(width: 1, height: 20).padding(.horizontal, 2)
                    ForEach(Self.kindsList, id: \.value) { k in
                        TKChip(label: k.label, icon: k.icon, on: kinds.contains(k.value)) {
                            if kinds.contains(k.value) { kinds.remove(k.value) } else { kinds.insert(k.value) }
                            limit = 40
                        }
                    }
                    if filtered || !query.isEmpty {
                        TKButton("Clear", icon: "x", variant: .subtle, size: .sm) {
                            query = ""; unreadOnly = false; kinds = []; person = "all"; board = "all"
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .tkEdgeFade()
        }
        .padding(.bottom, 20)
    }

    private var skeleton: some View {
        VStack(spacing: 12) {
            ForEach(0..<4, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) { TKSkeleton(width: 24, height: 24, radius: 6); TKSkeleton(height: 12) }
                    HStack(alignment: .top, spacing: 12) {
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
            .overlay { RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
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

    /// On the whole Inbox this marks every unread row on the server (`all`), loaded or not; Undo
    /// brings them all back (the server returns the ids it changed).
    private func markAll(_ gs: [Group], unreadCount: Int) {
        let rows = gs.flatMap(\.items).filter { !$0.read }
        let everything = marksEverything
        Haptics.success()
        state.setInboxFlag(.read, ids: rows.map(\.id), all: everything, value: true)
        state.toast = ToastMessage(text: "\(everything ? unreadCount : rows.count) marked read", undoTitle: "Undo",
                                   undo: { [state] in state.restoreInbox(rows, unmarkAllRead: everything) })
    }
}

/// One Inbox card (the web's Card): the task, its updates, a reminder pill, the reply box, the actions.
///
/// Equatable on what it shows (the closures are the list's, the same each render), so opening Reply
/// on one card or a change to another redraws only the cards that changed.
struct InboxCard: View, Equatable {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    let group: InboxView.Group
    let tab: String
    /// The task's reminder, looked up by the list (reading the inbox here made every card depend
    /// on all of it).
    let reminder: InboxReminder?
    /// This card's reply box is open (one card's at a time, kept by the list).
    let isReplying: Bool
    let setReplying: (Bool) -> Void
    let remind: (InboxView.Group) -> Void
    let archive: (InboxView.Group) -> Void
    @State private var more = false
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var draft = ""
    @State private var posting = false
    @FocusState private var replyFocused: Bool

    @Environment(\.tkInList) private var inList

    nonisolated static func == (a: InboxCard, b: InboxCard) -> Bool {
        a.isReplying == b.isReplying && a.tab == b.tab && a.reminder == b.reminder && a.group == b.group
    }

    var body: some View {
        let unread = group.unread
        // A card on its own (not a list row): 8, as every card on the web.
        let shape = RoundedRectangle(cornerRadius: TK.R.card, style: .continuous)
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
                            .padding(.leading, 40)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let r = reminder { reminderPill(r) }
            if isReplying, let t = group.task { replyBox(t) }
            actions(unread: unread)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        // In the Inbox list the row is the card (white; read ones at 75% so the page shows through).
        // Elsewhere it draws its own.
        .modifier(InboxCardChrome(inList: inList, unread: unread, shape: shape))
        .contentShape(shape)
        .onTapGesture { open(group.items[0]) }
        .modifier(InboxCardSwipes(inList: inList, unread: unread, archived: tab == "archive", toggleRead: toggleRead, archive: { archive(group) }))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inbox.card")
        .accessibilityLabel((group.task?.title ?? "Update") + (unread ? ", unread" : ""))
        .accessibilityAction(named: "Open") { open(group.items[0]) }
        .accessibilityAction(named: unread ? "Mark read" : "Mark unread") { toggleRead() }
        .accessibilityAction(named: tab == "archive" ? "Move to inbox" : "Archive") { archive(group) }
    }

    private func head(_ t: NotificationItem.TaskRef, unread: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            BoardTile(id: t.boardId, icon: t.boardIcon, colorHex: t.boardColorHex, size: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(t.title)
                    .font(TK.Font.taskTitleMedium)
                    .foregroundStyle(t.done ? TK.ink3 : TK.ink)
                    .strikethrough(t.done, color: TK.ink3)
                    .lineLimit(2)
                Text([t.key, t.board, t.list ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(2)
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
        HStack(spacing: 8) {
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
                TKButton("Cancel", variant: .subtle, size: .sm) { setReplying(false) }
                TKButton(posting ? "Posting…" : "Post reply", variant: .primary, size: .sm) { post(t) }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || posting)
            }
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { replyFocused = true } }
    }

    @ViewBuilder private func actions(unread: Bool) -> some View {
        if hSize == .compact { toolbar(unread: unread) } else { labelled(unread: unread) }
    }

    /// iPhone: one row of icon buttons sharing the card's width under a hairline, like a mail
    /// toolbar. Each says what it does to VoiceOver; on ones (bookmarked, reminder set) are tinted.
    private func toolbar(unread: Bool) -> some View {
        let t = group.task
        return VStack(spacing: 4) {
            Rectangle().fill(TK.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                if t != nil {
                    InboxIcon(icon: "message-square", label: "Reply", on: isReplying) {
                        tkWithAnimation(TK.Motion.normal) { setReplying(!isReplying) }
                    }
                }
                if let t, t.mine == true, !t.done {
                    InboxIcon(icon: "circle-check", label: "Mark done") { Haptics.success(); state.markDone(taskKey: t.key, taskId: t.id) }
                }
                InboxIcon(icon: "bookmark", label: group.bookmarked ? "Remove bookmark" : "Bookmark", on: group.bookmarked) {
                    Haptics.tap()
                    state.setInboxFlag(.bookmarked, ids: group.items.map(\.id), value: !group.bookmarked)
                }
                if t != nil {
                    InboxIcon(icon: "alarm-clock", label: reminder != nil ? "Change reminder" : "Remind me", on: reminder != nil) { remind(group) }
                }
                InboxIcon(icon: unread ? "eye" : "circle", label: unread ? "Mark read" : "Mark unread") { toggleRead() }
                InboxIcon(icon: tab == "archive" ? "archive-restore" : "archive", label: tab == "archive" ? "Move to inbox" : "Archive") { archive(group) }
            }
            .padding(.horizontal, -8)
        }
        .padding(.bottom, -8)
    }

    /// iPad: always one row. Where the labels don't all fit (portrait beside the sidebar), Mark read
    /// and Archive drop to icons first, then the rest; a second row of right-aligned leftovers
    /// read as a different group of buttons.
    private func labelled(unread: Bool) -> some View {
        let t = group.task
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { primary(t, icons: false); Spacer(minLength: 4); secondary(unread: unread, icons: false) }
            HStack(spacing: 8) { primary(t, icons: false); Spacer(minLength: 4); secondary(unread: unread, icons: true) }
            HStack(spacing: 8) { primary(t, icons: true); Spacer(minLength: 4); secondary(unread: unread, icons: true) }
        }
    }

    @ViewBuilder private func primary(_ t: NotificationItem.TaskRef?, icons: Bool) -> some View {
        if t != nil {
            InboxAction(icon: "message-square", label: "Reply", on: isReplying, iconOnly: icons) {
                tkWithAnimation(TK.Motion.normal) { setReplying(!isReplying) }
            }
        }
        if let t, t.mine == true, !t.done {
            InboxAction(icon: "check", label: "Mark done", iconOnly: icons) { state.markDone(taskKey: t.key, taskId: t.id) }
        }
        InboxAction(icon: "bookmark", label: group.bookmarked ? "Bookmarked" : "Bookmark", on: group.bookmarked, iconOnly: icons) {
            Haptics.tap()
            state.setInboxFlag(.bookmarked, ids: group.items.map(\.id), value: !group.bookmarked)
        }
        if t != nil {
            InboxAction(icon: "alarm-clock", label: "Remind me", on: reminder != nil, iconOnly: icons) { remind(group) }
        }
    }

    @ViewBuilder private func secondary(unread: Bool, icons: Bool) -> some View {
        InboxAction(icon: unread ? "eye" : "circle", label: unread ? "Mark read" : "Mark unread", iconOnly: icons) { toggleRead() }
        InboxAction(icon: tab == "archive" ? "archive-restore" : "archive", label: tab == "archive" ? "Move to inbox" : "Archive", iconOnly: icons) { archive(group) }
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
                setReplying(false)
            }
            posting = false
        }
    }
}

/// The Inbox's derived values, kept between renders and made again only when what they depend on
/// changed: a search keystroke, Reply, Show more or a sheet no longer regroup every loaded row.
/// Not observed: it only remembers the last result for a key, so reading it in `body` is safe.
@MainActor
final class InboxDerived {
    /// The tab, filters and (debounced) search words, with the Inbox revision.
    struct ListKey: Hashable {
        let revision: Int
        let tab: String
        let unreadOnly: Bool
        let kinds: Set<String>
        let person: String
        let board: String
        let words: [String]
        /// The same, without the revision: what the paging footer starts its count again on.
        var filters: Filters { .init(tab: tab, unreadOnly: unreadOnly, kinds: kinds, person: person, board: board, words: words) }
    }
    struct Filters: Hashable {
        let tab: String
        let unreadOnly: Bool
        let kinds: Set<String>
        let person: String
        let board: String
        let words: [String]
    }
    struct List {
        var groups: [InboxView.Group] = []
        var loadedUnread = 0
    }
    struct Base {
        var counts: [String: Int] = [:]
        var reminders: [String: InboxReminder] = [:]
        var people: [Person] = []
        var boards: [(id: String, name: String)] = []
    }

    private var listKey: ListKey?
    private var listValue = List()
    private var baseRevision: Int?
    private var baseValue = Base()

    func list(_ key: ListKey, make: () -> List) -> List {
        if key != listKey { listValue = make(); listKey = key }
        return listValue
    }

    func base(_ revision: Int, make: () -> Base) -> Base {
        if revision != baseRevision { baseValue = make(); baseRevision = revision }
        return baseValue
    }
}

/// The end of the loaded Inbox: loads the next page while it's in view, at most 3 in a row each
/// time it appears (or the tab or filters change), then offers Load more. A tab or filter that
/// matches few rows would otherwise read page after page.
private struct InboxMoreFooter: View {
    @Bindable var state: AppState
    let filters: InboxDerived.Filters
    @State private var autoLoads = 0
    private static let autoPages = 3

    var body: some View {
        content
            .task(id: state.inbox?.next) {
                guard state.inboxMoreError == nil, autoLoads < Self.autoPages else { return }
                autoLoads += 1
                await state.loadMoreInbox()
            }
            .onChange(of: filters) { _, _ in autoLoads = 0 }
            .onDisappear { autoLoads = 0 }
    }

    @ViewBuilder private var content: some View {
        if let error = state.inboxMoreError {
            VStack(spacing: 8) {
                Text("Couldn't load more. \(error)")
                    .font(TK.Font.bodySm)
                    .foregroundStyle(TK.ink3)
                    .multilineTextAlignment(.center)
                TKButton("Try again", variant: .secondary, size: .sm) {
                    Task { await state.loadMoreInbox() }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        } else if autoLoads >= Self.autoPages && !state.isLoadingMoreInbox {
            TKButton("Load more", variant: .secondary, size: .sm) {
                autoLoads = 0
                Task { await state.loadMoreInbox() }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("inbox.loadMore")
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading more").font(TK.Font.bodySm).foregroundStyle(TK.ink3)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("inbox.loadingMore")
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

    private static let verb: [String: String] = ["comment": "commented", "mention": "mentioned you", "assigned": "assigned you", "nudge": "nudged you about this"]

    private var line: String {
        guard task != nil else { return (n.actor.map { $0.name + " " } ?? "") + n.text }
        if n.kind == "reminder" { return "Reminder for you" }
        if n.kind == "deadline" { return n.text.prefix(1).uppercased() + n.text.dropFirst() }
        return (n.actor?.name ?? "Someone") + " " + (Self.verb[n.kind] ?? n.text)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let a = n.actor {
                Avatar(name: a.name, color: a.color, image: a.avatar, size: 28)
            } else {
                TKIcon(InboxView.kindOf(n.kind)?.icon ?? "bell", size: 14)
                    .foregroundStyle(TK.ink2)
                    .frame(width: 28, height: 28)
                    .background(TK.muted, in: Circle())
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    // The time follows the line (as in a comment thread), not across the card: on a
                    // wide card it sat alone at the far edge.
                    Text("\(Text(line).font(n.read ? TK.Font.secondary : TK.Font.secondaryMedium).foregroundStyle(TK.ink))  \(Text(RelTime.text(n.at).replacingOccurrences(of: " ", with: "\u{00A0}")).font(TK.Font.meta).foregroundStyle(TK.ink3))")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if !n.read {
                        Circle().fill(TK.unreadDot).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                            .accessibilityLabel("Unread")
                    }
                }
                if let c = n.comment, compact {
                    Text(c.body)
                        .font(TK.Font.meta).foregroundStyle(TK.ink2)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(TK.page, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                } else if let c = n.comment {
                    HStack(alignment: .bottom, spacing: 8) {
                        Text(c.body)
                            .font(TK.Font.bodySm)
                            .foregroundStyle(TK.ink)
                            .lineLimit(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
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
    /// A square icon button (the label goes to VoiceOver and the pointer's tooltip).
    var iconOnly = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                TKIcon(icon, size: 13)
                if !iconOnly { Text(label).lineLimit(1).fixedSize() }
            }
            .font(TK.Font.labelSm)
            .foregroundStyle(TK.ink)
            .padding(.horizontal, iconOnly ? 0 : 8)
            .frame(minWidth: iconOnly ? 32 : nil)
            .tkControlHeight(30)
            .background(on ? TK.hero : TK.surface, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(TK.borderSubtle) }
            .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
        .accessibilityLabel(label)
        .help(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// An iPhone Inbox action: an icon in a 44pt slot that shares the row; on ones sit in a tinted chip.
struct InboxIcon: View {
    let icon: String
    let label: String
    var on = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            TKIcon(icon, size: 18)
                .foregroundStyle(on ? TK.ink : TK.ink2)
                .frame(width: 40, height: 32)
                .background(on ? TK.hero : .clear, in: RoundedRectangle(cornerRadius: TK.R.button(.md), style: .continuous))
                .frame(maxWidth: .infinity, minHeight: TK.Phone.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
        .accessibilityLabel(label)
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
    /// Unread only (Inbox); hidden when `showsUnread` is false (Activities).
    @Binding var unreadOnly: Bool
    var showsUnread = true
    @Binding var person: String
    @Binding var board: String
    let people: [Person]
    let boards: [(id: String, name: String)]
    var peopleTitle = "From"
    var anyone = "Anyone"
    @Environment(\.tkDismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if showsUnread {
                    group("Show") {
                        row("Unread only", icon: "eye", on: unreadOnly) { unreadOnly.toggle() }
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
                    TKButton("Clear all", icon: "x", variant: .subtle) { unreadOnly = false; person = "all"; board = "all" }
                        .disabled(!unreadOnly && person == "all" && board == "all")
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
            HStack(spacing: 12) {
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

/// An Inbox card's white and edge when it isn't a list row.
private struct InboxCardChrome<S: InsettableShape>: ViewModifier {
    let inList: Bool
    let unread: Bool
    let shape: S

    func body(content: Content) -> some View {
        if inList {
            content
        } else {
            content
                .overlay { shape.strokeBorder(TK.borderSubtle) }
                .tkShadow(.xs, fill: unread ? TK.surface : TK.surface.opacity(0.75), radius: TK.R.card)
        }
    }
}

/// Read / Unread on the leading edge, Archive (or back to the Inbox) on the trailing edge: native
/// swipe actions in the list, the kit's drawn swipes elsewhere.
private struct InboxCardSwipes: ViewModifier {
    let inList: Bool
    let unread: Bool
    let archived: Bool
    let toggleRead: () -> Void
    let archive: () -> Void

    func body(content: Content) -> some View {
        if inList {
            content
                .swipeActions(edge: .leading) {
                    Button(unread ? "Read" : "Unread", systemImage: unread ? "envelope.open" : "envelope.badge", action: toggleRead)
                        .tint(TK.swipeInfo)
                }
                .swipeActions(edge: .trailing) {
                    Button(archived ? "Inbox" : "Archive", systemImage: archived ? "tray.and.arrow.up" : "archivebox", action: archive)
                        .tint(TK.swipeDone)
                }
        } else {
            content
                .tkSwipe(leading: [TKSwipeAction(title: unread ? "Read" : "Unread", icon: unread ? "check" : "circle", fill: TK.stateInfo, ink: TK.inkFixed, run: toggleRead)],
                         trailing: [TKSwipeAction(title: archived ? "Inbox" : "Archive", icon: archived ? "archive-restore" : "archive", fill: TK.stateSuccess, ink: TK.inkFixed, run: archive)],
                         radius: TK.R.card)
        }
    }
}
