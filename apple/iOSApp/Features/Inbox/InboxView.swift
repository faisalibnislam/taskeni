import SwiftUI
import TaskeniKit

/// The Inbox: one card per task with its updates. Tabs (All, Bookmarks, Mentioned, Assigned to
/// Me, Archive) sit in a bar under the title; search, filters and Mark All Read in the toolbar.
/// Cards swipe (read, archive), have a context menu, and load more pages near the end.
struct InboxView: View {
    @AppStorage("inboxTab") private var tab = "activity"
    @State private var filters = InboxFilters()
    @State private var query = ""
    @State private var words: [String] = []
    @State private var derived = InboxDerived()
    @State private var limit = InboxView.pageGroups
    @State private var autoPages = 0
    @State private var showsFilters = false
    @State private var confirmsMarkAll = false
    @State private var confirmsArchiveAll = false
    @State private var replying: String?
    @State private var expanded: Set<String> = []
    @State private var remindTask: InboxRemindTarget?

    static let pageGroups = 40
    static let autoPageLimit = 3

    private var key: InboxModel.Key {
        InboxModel.Key(revision: AppState.shared.inboxRevision, tab: tab, unreadOnly: filters.unreadOnly, kinds: filters.kinds,
                       person: filters.person, board: filters.board, words: words)
    }

    var body: some View {
        let state = AppState.shared
        let key = self.key
        let list = derived.list(key) { InboxModel.list(state.inbox?.items ?? [], key, state: state) }
        let base = derived.base(state.inboxRevision) { InboxModel.base(state.inbox) }
        let shown = Array(list.groups.prefix(limit))
        let hasMore = state.inbox?.next != nil
        List {
            if !state.isOnline {
                Section { OfflineNotice(pending: state.pending.count) }.cellBackground()
            }
            if let error = state.inboxError, state.inbox != nil {
                Section {
                    Label { Text(error).font(.subheadline) } icon: { Icon("triangle-alert", size: 18).foregroundStyle(Palette.danger) }
                }
                .cellBackground()
            }
            ForEach(shown) { g in
                Section {
                    card(g, reminders: base.reminders)
                }
                .cellBackground()
            }
            if state.inbox != nil, !shown.isEmpty || hasMore {
                footer(total: list.groups.count, shown: shown.count, hasMore: hasMore)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .groupedPage()
        .overlay { overlay(list: list, hasMore: hasMore) }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: Text("Search Inbox"))
        .pageScopeBar(fullWidth: true) {
            InboxTabBar(tab: $tab, counts: base.counts)
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(150))
            let w = InboxModel.words(query)
            if w != words { words = w; resetPaging() }
        }
        .refreshable { await state.refreshInbox() }
        .navigationTitle("Inbox")
        .toolbar { toolbar(list: list, base: base) }
        .rootToolbar(.inbox)
        .sheet(item: $remindTask) { InboxRemindSheet(target: $0) }
        .onChange(of: tab) { resetPaging() }
        .onChange(of: filters) { resetPaging() }
        .task {
            #if DEBUG
            InboxDemo.enrich()
            #endif
            if state.inbox == nil { await state.refreshInbox() }
        }
    }

    // MARK: - Cards

    private func card(_ g: InboxGroup, reminders: [String: InboxReminder]) -> some View {
        let archiveTab = tab == "archive"
        let reminder = g.task.flatMap { reminders[$0.id] }
        return InboxCard(
            group: g, reminder: reminder, archiveTab: archiveTab, replying: replying == g.id, expanded: expanded.contains(g.id),
            actions: InboxCardActions(
                open: { InboxActions.open(g, at: $0) },
                reply: { Motion.perform { replying = g.id } },
                closeReply: { Motion.perform { replying = nil } },
                toggleExpanded: { Motion.perform { if expanded.contains(g.id) { expanded.remove(g.id) } else { expanded.insert(g.id) } } },
                remindCustom: { if let t = g.task { remindTask = InboxRemindTarget(taskId: t.id, title: t.title, current: reminder?.date) } },
                clearReminder: { if let t = g.task { AppState.shared.setReminder(task: t.id, at: nil) } }
            )
        )
        .equatable()
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { InboxActions.toggleRead(g) } label: {
                Label(g.unread ? String(localized: "Read") : String(localized: "Unread"), lucide: g.unread ? "mail-open" : "mail")
            }
            .tint(Palette.swipeInfo)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { InboxActions.archive(g, back: archiveTab) } label: {
                Label(archiveTab ? String(localized: "Inbox") : String(localized: "Archive"), lucide: archiveTab ? "archive-restore" : "archive")
            }
            .tint(Palette.swipeDone)
        }
        .contextMenu { menu(g, reminder: reminder, archiveTab: archiveTab) }
        .accessibilityAction(named: Text("Open")) { InboxActions.open(g) }
        .accessibilityAction(named: g.unread ? Text("Mark as Read") : Text("Mark as Unread")) { InboxActions.toggleRead(g) }
        .accessibilityAction(named: archiveTab ? Text("Move to Inbox") : Text("Archive")) { InboxActions.archive(g, back: archiveTab) }
        .accessibilityAction(named: g.bookmarked ? Text("Remove Bookmark") : Text("Bookmark")) { InboxActions.bookmark(g) }
    }

    @ViewBuilder private func menu(_ g: InboxGroup, reminder: InboxReminder?, archiveTab: Bool) -> some View {
        Button { InboxActions.open(g) } label: { Label("Open", lucide: "arrow-up-right") }
        if g.task != nil {
            Button { Motion.perform { replying = g.id } } label: { Label("Reply", lucide: "message-square") }
        }
        if let t = g.task, t.mine == true, !t.done {
            Button { AppState.shared.markDone(taskKey: t.key, taskId: t.id) } label: { Label("Mark as Done", lucide: "circle-check") }
        }
        Divider()
        Button { InboxActions.toggleRead(g) } label: {
            Label(g.unread ? String(localized: "Mark as Read") : String(localized: "Mark as Unread"), lucide: g.unread ? "mail-open" : "mail")
        }
        Button { InboxActions.bookmark(g) } label: {
            Label(g.bookmarked ? String(localized: "Remove Bookmark") : String(localized: "Bookmark"), lucide: "bookmark", filled: g.bookmarked)
        }
        if let t = g.task {
            Menu {
                InboxRemindMenuItems(taskId: t.id, hasReminder: reminder != nil) {
                    remindTask = InboxRemindTarget(taskId: t.id, title: t.title, current: reminder?.date)
                }
            } label: { Label(reminder == nil ? String(localized: "Remind Me") : String(localized: "Change Reminder"), lucide: "alarm-clock", filled: reminder != nil) }
        }
        Button { InboxActions.archive(g, back: archiveTab) } label: {
            Label(archiveTab ? String(localized: "Move to Inbox") : String(localized: "Archive"), lucide: archiveTab ? "archive-restore" : "archive")
        }
    }

    // MARK: - Paging

    @ViewBuilder private func footer(total: Int, shown: Int, hasMore: Bool) -> some View {
        let state = AppState.shared
        Section {
            if shown < total {
                Button(String(localized: "Show More")) { Motion.perform { limit += Self.pageGroups } }
                    .frame(maxWidth: .infinity, minHeight: Metrics.touch)
            } else if hasMore {
                if let error = state.inboxMoreError {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Couldn't load more. \(error)").font(.subheadline).foregroundStyle(Palette.danger)
                        Button("Try Again") { Task { await state.loadMoreInbox() } }
                            .frame(minHeight: Metrics.touch)
                    }
                } else if state.isLoadingMoreInbox {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: Metrics.touch)
                        .accessibilityLabel("Loading more")
                        .accessibilityIdentifier("inbox.loadingMore")
                } else if autoPages < Self.autoPageLimit {
                    // Loads the next page as the end of the list comes into view.
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: Metrics.touch)
                        .onAppear {
                            autoPages += 1
                            Task { await state.loadMoreInbox() }
                        }
                } else {
                    Button(String(localized: "Load More")) {
                        Task { await state.loadMoreInbox() }
                    }
                    .frame(maxWidth: .infinity, minHeight: Metrics.touch)
                    .accessibilityIdentifier("inbox.loadMore")
                }
            }
        }
        .listRowBackground(Color.clear)
    }

    private func resetPaging() {
        limit = Self.pageGroups
        autoPages = 0
    }

    // MARK: - Empty, loading, error

    @ViewBuilder private func overlay(list: InboxModel.List, hasMore: Bool) -> some View {
        let state = AppState.shared
        if state.inbox == nil {
            if let error = state.inboxError {
                EmptyState(String(localized: "Couldn't load your Inbox"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await state.refreshInbox() } }.buttonStyle(.prominent)
                .foregroundStyle(Palette.onAccent)
                }
            } else {
                ProgressView()
            }
        } else if list.groups.isEmpty, !hasMore {
            let copy = emptyCopy
            EmptyState(copy.title, icon: copy.icon, message: copy.message) {
                if key.isFiltered {
                    Button("Clear Filters") { filters = InboxFilters(); query = "" }.buttonStyle(.bordered)
                }
            }
        }
    }

    private var emptyCopy: (title: String, icon: String, message: String) {
        if key.isFiltered { return (String(localized: "Nothing matches"), "search", String(localized: "Try fewer filters or another search.")) }
        switch tab {
        case "bookmarks": return (String(localized: "No bookmarks yet"), "bookmark", String(localized: "Bookmark a card to keep it here, whatever else you archive."))
        case "mentions": return (String(localized: "No mentions"), "at-sign", String(localized: "When someone tags you with @, it shows here."))
        case "assigned": return (String(localized: "Nothing newly assigned"), "user-plus", String(localized: "Tasks people assign to you show here."))
        case "archive": return (String(localized: "Nothing archived"), "archive", String(localized: "Archive cards you've dealt with. New updates bring them back."))
        default: return (String(localized: "You're all caught up"), "inbox", String(localized: "Assignments, mentions, comments on tasks you follow, and reminders land here."))
        }
    }

    // MARK: - Toolbar

    /// Mark All Read reaches rows not loaded yet only on the All tab with nothing filtered.
    private var marksEverything: Bool { tab == "activity" && !key.isFiltered }

    private func unreadCount(_ list: InboxModel.List) -> Int {
        marksEverything ? max(list.loadedUnread, AppState.shared.inbox?.unread ?? 0) : list.loadedUnread
    }

    private func markAllTitle(_ list: InboxModel.List) -> String {
        String(localized: "Mark \(unreadCount(list)) updates as read?")
    }

    private func archiveAllTitle(_ list: InboxModel.List) -> String {
        tab == "archive" ? String(localized: "Move \(list.groups.count) cards back to your Inbox?") : String(localized: "Archive \(list.groups.count) cards?")
    }

    @ToolbarContentBuilder
    private func toolbar(list: InboxModel.List, base: InboxModel.Base) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button { showsFilters = true } label: {
                Label("Filter", lucide: filters.count > 0 ? "funnel" : "list-filter")
            }
            .badge(filters.count)
            .accessibilityValue(filters.count > 0 ? Text("\(filters.count) on") : Text("Off"))
            .accessibilityIdentifier("inbox.filter")
            // A popover from the button on iPad, a sheet on iPhone.
            .pickerPopover(isPresented: $showsFilters, size: CGSize(width: 380, height: 640)) {
                InboxFiltersSheet(filters: $filters, people: base.people, boards: base.boards)
            }
            Menu {
                let unread = unreadCount(list)
                Button {
                    // Small batches go at once (Undo is in the toast); big ones ask first.
                    if list.groups.count > 20 || unread > 20 { confirmsMarkAll = true } else { InboxActions.markAllRead(list.groups, everything: marksEverything) }
                } label: { Label("Mark All Read", lucide: "check") }
                .disabled(unread == 0)
                .accessibilityIdentifier("inbox.markAllRead")
                Button {
                    if list.groups.count > 20 { confirmsArchiveAll = true } else { InboxActions.archiveAll(list.groups, back: tab == "archive") }
                } label: {
                    tab == "archive" ? Label(String(localized: "Move All to Inbox (\(list.groups.count))"), lucide: "archive-restore")
                                     : Label(String(localized: "Archive All (\(list.groups.count))"), lucide: "archive")
                }
                .disabled(list.groups.isEmpty)
            } label: {
                Label("More", lucide: "ellipsis")
            }
            .accessibilityIdentifier("inbox.more")
            // Big batches ask first, from the menu that started them.
            .confirmationDialog(markAllTitle(list), isPresented: $confirmsMarkAll, titleVisibility: .visible) {
                Button("Mark All Read") { InboxActions.markAllRead(list.groups, everything: marksEverything) }
            }
            .confirmationDialog(archiveAllTitle(list), isPresented: $confirmsArchiveAll, titleVisibility: .visible) {
                Button(tab == "archive" ? String(localized: "Move All to Inbox") : String(localized: "Archive All")) {
                    InboxActions.archiveAll(list.groups, back: tab == "archive")
                }
            }
        }
    }
}

/// The Inbox's filters (besides the tab and search).
struct InboxFilters: Equatable {
    var unreadOnly = false
    var kinds: Set<String> = []
    var person = "all"
    var board = "all"
    var count: Int { (unreadOnly ? 1 : 0) + kinds.count + (person == "all" ? 0 : 1) + (board == "all" ? 0 : 1) }
}

/// The tabs, as capsule buttons in the page's scope bar under the title, each with its unread
/// count. They scroll sideways and bring their own page margins.
private struct InboxTabBar: View {
    @Binding var tab: String
    let counts: [String: Int]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(InboxModel.tabs) { t in
                    let selected = tab == t.value
                    let n = counts[t.value] ?? 0
                    Button {
                        Haptics.select()
                        Motion.perform(Motion.snappy) { tab = t.value }
                    } label: {
                        HStack(spacing: 6) {
                            Text(t.label)
                            if n > 0 {
                                Text("\(n)").monospacedDigit().foregroundStyle(selected ? Palette.onAccent.opacity(0.8) : Palette.secondary)
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 36)
                    }
                    .buttonStyle(InboxTabStyle(selected: selected))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityValue(n > 0 ? Text("\(n)") : Text(""))
                    .accessibilityIdentifier("inbox.tab.\(t.value)")
                }
            }
            .padding(.horizontal, Metrics.pageMargin)
        }
        .controlSize(.regular)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        // The tabs scroll sideways; past this size they'd show one at a time.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// A capsule chip, filled with the accent when selected and a neutral wash otherwise (the look of
/// the system's prominent and bordered buttons). One style for both states keeps the button's
/// identity, so the fill and ink animate across instead of one button swapping for another.
private struct InboxTabStyle: ButtonStyle {
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? Palette.onAccent : Palette.secondary)
            .padding(.horizontal, 14)
            .background(selected ? Palette.accent : Palette.track, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
            .contentShape(.hoverEffect, Capsule())
            .hoverEffect(.highlight)
            .frame(minHeight: Metrics.touch)
    }
}
