import SwiftUI
import TaskeniKit

/// The Inbox, Mail-style: the content column splits into the list of cards (one per task, newest
/// first) and a reading pane with the selected card's updates and a reply box. The tabs, search,
/// the Filter popover and the kind chips sit over the list; the card actions are in the toolbar,
/// the context menu and on keys: ↑↓ move, E archive, U read/unread, R reply, B bookmark, Return
/// (or a double-click) opens the task. The list selects several cards (⌘/⇧-click) for batch
/// actions. The window's trailing panel stays free for the whole task (Show Task in Panel) or
/// Keni AI.
struct InboxView: View {
    @Environment(Router.self) private var router
    @AppStorage("inboxTab") private var tab = "activity"
    @State private var filters = InboxFilters()
    @State private var query = ""
    @State private var words: [String] = []
    @State private var derived = InboxDerived()
    @State private var selection: Set<String> = []
    @State private var autoPages = 0
    @State private var showsFilters = false
    @State private var confirmsMarkAll = false
    @State private var confirmsArchiveAll = false
    @State private var replyRequest = 0
    @State private var picksReminder = false

    static let autoPageLimit = 3

    /// Unread only is applied here rather than in the model, so the selected card stays in the
    /// list after it's read (as Mail keeps the open message) until you move on.
    private var key: InboxModel.Key {
        InboxModel.Key(revision: AppState.shared.inboxRevision, tab: tab, unreadOnly: false, kinds: filters.kinds,
                       person: filters.person, board: filters.board, words: words)
    }

    private var isFiltered: Bool { key.isFiltered || filters.unreadOnly }

    var body: some View {
        let state = AppState.shared
        let list = derived.list(key) { InboxModel.list(state.inbox?.items ?? [], key, state: state) }
        let base = derived.base(state.inboxRevision) { InboxModel.base(state.inbox) }
        let groups = filters.unreadOnly ? list.groups.filter { $0.unread || selection.contains($0.id) } : list.groups
        let selected = groups.filter { selection.contains($0.id) }
        split(groups: groups, selected: selected, list: list, base: base)
        .debugModal(delay: 1.5) { name in
            switch name {
            case "inbox.markAll": confirmsMarkAll = true
            case "inbox.archiveAll": confirmsArchiveAll = true
            case "inbox.filter": showsFilters = true
            default: break
            }
        }
        .confirmationDialog(markAllTitle(list), isPresented: $confirmsMarkAll, titleVisibility: .visible) {
            Button("Mark All as Read") { MacInboxActions.markAllRead(groups, everything: marksEverything) }
        } message: {
            Text("You can undo this from the message that appears.")
        }
        .confirmationDialog(archiveAllTitle(groups), isPresented: $confirmsArchiveAll, titleVisibility: .visible) {
            Button(tab == "archive" ? String(localized: "Move All to Inbox") : String(localized: "Archive All")) {
                MacInboxActions.archive(groups, back: tab == "archive")
                selection = []
            }
        } message: {
            Text("You can undo this from the message that appears.")
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(150))
            let w = InboxModel.words(query)
            if w != words { words = w; autoPages = 0 }
        }
        .onChange(of: tab) { selection = []; autoPages = 0 }
        .onChange(of: filters) { autoPages = 0 }
        .onChange(of: selection) { _, ids in didSelect(ids, in: groups) }
        .onAppear {
            // The reading pane is this page's panel: an empty task panel beside it only takes room.
            if router.showInspector, !router.showAssistant, router.inspectedTask == nil { router.showInspector = false }
        }
        .task {
            #if DEBUG
            MacInboxDemo.enrich()
            // `--inbox-tab <tab>` (Debug): start on a tab, for tests and screenshots.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "--inbox-tab"), i + 1 < args.count { tab = args[i + 1] }
            // `--inbox-select` (Debug): open the first card, for screenshots of the reading pane.
            if ProcessInfo.processInfo.arguments.contains("--inbox-select"), selection.isEmpty {
                try? await Task.sleep(for: .milliseconds(100)) // after the tab change clears the selection
                let key = self.key
                selection = Set(InboxModel.list(state.inbox?.items ?? [], key, state: state).groups.prefix(1).map(\.id))
            }
            #endif
            if state.inbox == nil { await state.refreshInbox() }
        }
    }

    private func split(groups: [InboxGroup], selected: [InboxGroup], list: InboxModel.List, base: InboxModel.Base) -> some View {
        HSplitView {
            listColumn(groups: groups, list: list, base: base)
                .frame(minWidth: 360, idealWidth: 440, maxWidth: 620, maxHeight: .infinity)
            readingPane(selected, base: base)
                .frame(minWidth: 340, idealWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Inbox")
        .navigationSubtitle(subtitle(AppState.shared))
        .toolbar { toolbar(groups: groups, selected: selected, list: list, base: base) }
        .focusedSceneValue(\.inboxActions, commandActions(groups: groups, selected: selected, list: list))
    }

    // MARK: - List

    private func listColumn(groups: [InboxGroup], list: InboxModel.List, base: InboxModel.Base) -> some View {
        let state = AppState.shared
        let hasMore = state.inbox?.next != nil
        let archiveTab = tab == "archive"
        return VStack(spacing: 0) {
            InboxTabPicker(tab: $tab, counts: base.counts)
                .padding(.horizontal, 12)
                .padding(.top, 10)
            InboxFilterBar(query: $query, filters: $filters, showsFilters: $showsFilters, base: base, isFiltered: isFiltered)
            Divider()
            List(selection: $selection) {
                if !state.isOnline {
                    OfflineNotice(pending: state.pending.count).selectionDisabled()
                }
                if let error = state.inboxError, state.inbox != nil {
                    Label { Text(error).font(.subheadline) } icon: { Icon("triangle-alert", size: 14).foregroundStyle(Palette.danger) }
                        .selectionDisabled()
                }
                let day = DayClock.shared.day
                ForEach(groups) { g in
                    InboxRow(group: g, reminder: g.task.flatMap { base.reminders[$0.id] }, archiveTab: archiveTab,
                             act: { action, id in perform(action, ids: [id]) }, day: day)
                        .tag(g.id)
                        .accessibilityAction(named: Text("Open")) { MacInboxActions.openPage(g, router: router) }
                        .accessibilityAction(named: g.unread ? Text("Mark as Read") : Text("Mark as Unread")) { MacInboxActions.toggleRead([g]) }
                        .accessibilityAction(named: archiveTab ? Text("Move to Inbox") : Text("Archive")) { perform(.archive, on: [g], in: groups) }
                        .accessibilityAction(named: g.bookmarked ? Text("Remove Bookmark") : Text("Bookmark")) { MacInboxActions.bookmark([g]) }
                }
                if state.inbox != nil, hasMore {
                    footer.selectionDisabled()
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .background(Palette.surface)
            .contextMenu(forSelectionType: String.self) { ids in
                menu(groups.filter { ids.contains($0.id) }, all: groups, base: base)
            } primaryAction: { ids in
                if let g = groups.first(where: { ids.contains($0.id) }) { MacInboxActions.openPage(g, router: router) }
            }
            // Edit › Delete archives the selected cards, as Mail moves messages out of the Inbox.
            .onDeleteCommand { perform(.archive, ids: selection) }
            .onCopyCommand(perform: groups.contains { selection.contains($0.id) && $0.task != nil } ? {
                TaskCopy.providers(currentGroups().filter { selection.contains($0.id) }.compactMap(\.task).map(TaskDragItem.init))
            } : nil)
            .onKeyPress(phases: .down) { press in
                // Delete and ⌘⌫ archive, as in Mail.
                if press.key == .delete, press.modifiers.isEmpty || press.modifiers == .command {
                    guard !selection.isEmpty else { return .ignored }
                    perform(.archive, ids: selection)
                    return .handled
                }
                guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
                let picked = groups.filter { selection.contains($0.id) }
                guard !picked.isEmpty else { return .ignored }
                switch press.characters.lowercased() {
                case "e": perform(.archive, on: picked, in: groups)
                case "u": perform(.toggleRead, on: picked, in: groups)
                case "b": perform(.bookmark, on: picked, in: groups)
                case "r":
                    guard picked.count == 1, picked[0].task != nil else { return .ignored }
                    perform(.reply, on: picked, in: groups)
                default: return .ignored
                }
                return .handled
            }
            .overlay { overlay(groups: groups, hasMore: hasMore) }
            .accessibilityIdentifier("inbox.list")
        }
        .background(Palette.surface)
    }

    @ViewBuilder private var footer: some View {
        let state = AppState.shared
        HStack {
            Spacer()
            if let error = state.inboxMoreError {
                VStack(spacing: 4) {
                    Text("Couldn't load more. \(error)").font(.subheadline).foregroundStyle(Palette.danger)
                    Button("Try Again") { Task { await state.loadMoreInbox() } }
                }
            } else if state.isLoadingMoreInbox {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Loading more")
                    .accessibilityIdentifier("inbox.loadingMore")
            } else if autoPages < Self.autoPageLimit {
                // Loads the next page as the end of the list comes into view.
                ProgressView().controlSize(.small)
                    .onAppear {
                        autoPages += 1
                        Task { await state.loadMoreInbox() }
                    }
            } else {
                Button("Load More") { Task { await state.loadMoreInbox() } }
                    .accessibilityIdentifier("inbox.loadMore")
            }
            Spacer()
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private func overlay(groups: [InboxGroup], hasMore: Bool) -> some View {
        let state = AppState.shared
        if state.inbox == nil {
            if let error = state.inboxError {
                EmptyState(String(localized: "Couldn't Load Your Inbox"), icon: "cloud-off", message: error) {
                    Button("Try Again") { Task { await state.refreshInbox() } }
                }
            } else {
                ProgressView()
            }
        } else if groups.isEmpty, !hasMore {
            let copy = emptyCopy
            EmptyState(copy.title, icon: copy.icon, message: copy.message) {
                if isFiltered {
                    Button("Clear Filters") { filters = InboxFilters(); query = "" }
                }
            }
            .accessibilityIdentifier("inbox.empty")
        }
    }

    private var emptyCopy: (title: String, icon: String, message: String) {
        if isFiltered { return (String(localized: "Nothing Matches"), "search", String(localized: "Try fewer filters or another search.")) }
        switch tab {
        case "bookmarks": return (String(localized: "No Bookmarks Yet"), "bookmark", String(localized: "Bookmark a card to keep it here, whatever else you archive."))
        case "mentions": return (String(localized: "No Mentions"), "at-sign", String(localized: "When someone tags you with @, it shows here."))
        case "assigned": return (String(localized: "Nothing Newly Assigned"), "user-plus", String(localized: "Tasks people assign to you show here."))
        case "archive": return (String(localized: "Nothing Archived"), "archive", String(localized: "Archive cards you've dealt with. New updates bring them back."))
        default: return (String(localized: "You're All Caught Up"), "inbox", String(localized: "Assignments, mentions, comments on tasks you follow, and reminders land here."))
        }
    }

    // MARK: - Reading pane

    @ViewBuilder private func readingPane(_ selected: [InboxGroup], base: InboxModel.Base) -> some View {
        if selected.count == 1, let g = selected.first {
            InboxThreadPanel(group: g, reminder: g.task.flatMap { base.reminders[$0.id] }, archiveTab: tab == "archive",
                             replyRequest: replyRequest, picksReminder: $picksReminder)
                .id(g.id)
        } else if selected.count > 1 {
            EmptyState(String(localized: "\(selected.count) Cards Selected"), icon: "inbox") {
                HStack {
                    Button(selected.contains(where: \.unread) ? String(localized: "Mark as Read") : String(localized: "Mark as Unread")) {
                        MacInboxActions.toggleRead(selected)
                    }
                    Button(selected.allSatisfy(\.bookmarked) ? String(localized: "Remove Bookmarks") : String(localized: "Bookmark")) {
                        MacInboxActions.bookmark(selected)
                    }
                    Button(tab == "archive" ? String(localized: "Move to Inbox") : String(localized: "Archive")) {
                        perform(.archive, ids: Set(selected.map(\.id)))
                    }
                }
            }
            .background(Palette.surface)
        } else {
            EmptyState(String(localized: "No Card Selected"), icon: "mail-open",
                       message: String(localized: "Select a card to read its updates and reply."))
                .background(Palette.surface)
        }
    }

    // MARK: - Actions

    enum Action { case archive, toggleRead, bookmark, reply, remindCustom }

    /// The cards listed now. Read when an action runs, so a hover button or a key acts on the
    /// current list, never on the one a row was last drawn with.
    private func currentGroups() -> [InboxGroup] {
        let state = AppState.shared
        let key = self.key
        let list = derived.list(key) { InboxModel.list(state.inbox?.items ?? [], key, state: state) }
        return filters.unreadOnly ? list.groups.filter { $0.unread || selection.contains($0.id) } : list.groups
    }

    /// Runs an action on cards by id, against the current list.
    private func perform(_ action: Action, ids: Set<String>) {
        let groups = currentGroups()
        let picked = groups.filter { ids.contains($0.id) }
        guard !picked.isEmpty else { return }
        perform(action, on: picked, in: groups)
    }

    private func perform(_ action: Action, on picked: [InboxGroup], in groups: [InboxGroup]) {
        switch action {
        case .archive:
            // Mail moves to the next message when the selected one leaves the list.
            let ids = Set(picked.map(\.id))
            let next = nextSelection(after: ids, in: groups)
            MacInboxActions.archive(picked, back: tab == "archive")
            if !selection.isDisjoint(with: ids) { selection = next.map { [$0] } ?? [] }
        case .toggleRead: MacInboxActions.toggleRead(picked)
        case .bookmark: MacInboxActions.bookmark(picked)
        case .reply:
            selection = [picked[0].id]
            replyRequest += 1
        case .remindCustom:
            selection = [picked[0].id]
            picksReminder = true
        }
    }

    private func nextSelection(after ids: Set<String>, in groups: [InboxGroup]) -> String? {
        guard let last = groups.lastIndex(where: { ids.contains($0.id) }) else { return nil }
        if let after = groups[(last + 1)...].first(where: { !ids.contains($0.id) }) { return after.id }
        return groups[..<last].last(where: { !ids.contains($0.id) })?.id
    }

    /// Selecting one card reads it (as Mail does) and, while the panel shows a task, shows its task.
    private func didSelect(_ ids: Set<String>, in groups: [InboxGroup]) {
        picksReminder = false
        guard ids.count == 1, let g = groups.first(where: { ids.contains($0.id) }) else { return }
        MacInboxActions.markRead(g)
        if let t = g.task, router.showInspector, !router.showAssistant, router.inspectedTask != nil {
            router.inspectedTask = MacInboxActions.key(t)
        }
    }

    @ViewBuilder private func menu(_ picked: [InboxGroup], all groups: [InboxGroup], base: InboxModel.Base) -> some View {
        if !picked.isEmpty {
            let archiveTab = tab == "archive"
            let single = picked.count == 1 ? picked[0] : nil
            if let g = single {
                Button { MacInboxActions.openPage(g, router: router) } label: {
                    Label(g.task == nil ? String(localized: "Open") : String(localized: "Open Task"), lucide: "arrow-up-right")
                }
                if g.task != nil {
                    Button { MacInboxActions.showInPanel(g, router: router) } label: { Label("Show Task in Panel", lucide: "panel-right") }
                    Button { perform(.reply, on: [g], in: groups) } label: { Label("Reply", lucide: "reply") }
                }
                if let t = g.task, t.mine == true, !t.done {
                    Button { MacInboxEdits.markDone(t) } label: { Label("Mark as Done", lucide: "circle-check") }
                }
                Divider()
            }
            Button { MacInboxActions.toggleRead(picked) } label: {
                picked.contains(where: \.unread) ? Label("Mark as Read", lucide: "eye") : Label("Mark as Unread", lucide: "mail")
            }
            Button { MacInboxActions.bookmark(picked) } label: {
                Label(picked.allSatisfy(\.bookmarked) ? String(localized: "Remove Bookmark") : String(localized: "Bookmark"), lucide: "bookmark", filled: picked.allSatisfy(\.bookmarked))
            }
            if let g = single, let t = g.task {
                let reminder = base.reminders[t.id]
                Menu {
                    InboxRemindMenuItems(taskId: t.id, hasReminder: reminder != nil) { perform(.remindCustom, on: [g], in: groups) }
                } label: {
                    Label(reminder == nil ? String(localized: "Remind Me") : String(localized: "Change Reminder"), lucide: "alarm-clock", filled: reminder != nil)
                }
            }
            Button { perform(.archive, on: picked, in: groups) } label: {
                Label(archiveTab ? String(localized: "Move to Inbox") : String(localized: "Archive"), lucide: archiveTab ? "archive-restore" : "archive")
            }
            if let t = single?.task {
                Divider()
                Button { Clipboard.copy(t.key) } label: { Label("Copy Key", lucide: "copy") }
            }
        }
    }

    // MARK: - Toolbar and menu bar

    /// Small batches go at once (Undo is in the toast); big ones ask first.
    private func markAllRead(_ groups: [InboxGroup], list: InboxModel.List) {
        if groups.count > 20 || unreadCount(list) > 20 { confirmsMarkAll = true } else { MacInboxActions.markAllRead(groups, everything: marksEverything) }
    }

    private func archiveAll(_ groups: [InboxGroup]) {
        if groups.count > 20 { confirmsArchiveAll = true } else { MacInboxActions.archive(groups, back: tab == "archive"); selection = [] }
    }

    /// The Inbox menu's actions on the current cards and selection (`InboxCommands`).
    private func commandActions(groups: [InboxGroup], selected: [InboxGroup], list: InboxModel.List) -> InboxCommandActions {
        let one = selected.count == 1 ? selected[0] : nil
        return InboxCommandActions(
            hasSelection: !selected.isEmpty, canReply: one?.task != nil, unread: selected.contains(where: \.unread),
            bookmarked: !selected.isEmpty && selected.allSatisfy(\.bookmarked), archiveTab: tab == "archive",
            canMarkDone: one?.task.map { $0.mine == true && !$0.done } ?? false, hasTask: one?.task != nil,
            hasCards: !groups.isEmpty, hasUnread: unreadCount(list) > 0,
            reply: { if let one { perform(.reply, on: [one], in: groups) } },
            archive: { perform(.archive, on: selected, in: groups) },
            toggleRead: { MacInboxActions.toggleRead(selected) },
            bookmark: { MacInboxActions.bookmark(selected) },
            markDone: { if let t = one?.task { MacInboxEdits.markDone(t) } },
            remind: { if let one { perform(.remindCustom, on: [one], in: groups) } },
            showInPanel: { if let one { MacInboxActions.showInPanel(one, router: router) } },
            openTask: { if let g = selected.first { MacInboxActions.openPage(g, router: router) } },
            markAllRead: { markAllRead(groups, list: list) },
            archiveAll: { archiveAll(groups) },
            refresh: { Task { await AppState.shared.refreshInbox() } }
        )
    }

    /// Mark All Read reaches rows not loaded yet only on the All tab with nothing filtered.
    private var marksEverything: Bool { tab == "activity" && !isFiltered }

    private func unreadCount(_ list: InboxModel.List) -> Int {
        marksEverything ? max(list.loadedUnread, AppState.shared.inbox?.unread ?? 0) : list.loadedUnread
    }

    private func markAllTitle(_ list: InboxModel.List) -> String {
        String(localized: "Mark \(unreadCount(list)) updates as read?")
    }

    private func archiveAllTitle(_ groups: [InboxGroup]) -> String {
        tab == "archive" ? String(localized: "Move \(groups.count) cards back to your Inbox?") : String(localized: "Archive \(groups.count) cards?")
    }

    private func subtitle(_ state: AppState) -> String {
        let n = state.inbox?.unread ?? 0
        return n == 0 ? String(localized: "All read") : n == 1 ? String(localized: "1 unread") : String(localized: "\(n) unread")
    }

    static let tabLabels: [String: String] = [
        "activity": String(localized: "All"), "bookmarks": String(localized: "Bookmarks"), "mentions": String(localized: "@Mentioned"),
        "assigned": String(localized: "Assigned"), "archive": String(localized: "Archive"),
    ]

    @ToolbarContentBuilder
    private func toolbar(groups: [InboxGroup], selected: [InboxGroup], list: InboxModel.List, base: InboxModel.Base) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            let one = selected.count == 1 ? selected[0] : nil
            let archiveTab = tab == "archive"
            Button { if let one { perform(.reply, on: [one], in: groups) } } label: { Label("Reply", lucide: "reply") }
                .disabled(one?.task == nil)
                .help("Reply (R)")
                .accessibilityIdentifier("inbox.toolbar.reply")
            Button { perform(.archive, on: selected, in: groups) } label: {
                Label(archiveTab ? String(localized: "Move to Inbox") : String(localized: "Archive"), lucide: archiveTab ? "archive-restore" : "archive")
            }
            .disabled(selected.isEmpty)
            .help(archiveTab ? String(localized: "Move to Inbox (E)") : String(localized: "Archive (E)"))
            .accessibilityIdentifier("inbox.toolbar.archive")
            Button { MacInboxActions.toggleRead(selected) } label: {
                selected.contains(where: \.unread) || selected.isEmpty ? Label("Mark as Read", lucide: "eye") : Label("Mark as Unread", lucide: "mail")
            }
            .disabled(selected.isEmpty)
            .help(selected.contains(where: \.unread) ? String(localized: "Mark as Read (U)") : String(localized: "Mark as Unread (U)"))
            .accessibilityIdentifier("inbox.toolbar.read")
            Button { MacInboxActions.bookmark(selected) } label: {
                Label(!selected.isEmpty && selected.allSatisfy(\.bookmarked) ? String(localized: "Remove Bookmark") : String(localized: "Bookmark"), lucide: "bookmark", filled: !selected.isEmpty && selected.allSatisfy(\.bookmarked))
            }
            .disabled(selected.isEmpty)
            .help(!selected.isEmpty && selected.allSatisfy(\.bookmarked) ? String(localized: "Remove Bookmark (B)") : String(localized: "Bookmark (B)"))
            .accessibilityAddTraits(!selected.isEmpty && selected.allSatisfy(\.bookmarked) ? .isSelected : [])
            .accessibilityIdentifier("inbox.toolbar.bookmark")
            Menu {
                let unread = unreadCount(list)
                Button { markAllRead(groups, list: list) } label: { Label("Mark All as Read", lucide: "check") }
                .disabled(unread == 0)
                Button { archiveAll(groups) } label: {
                    archiveTab ? Label(String(localized: "Move All to Inbox (\(groups.count))"), lucide: "archive-restore")
                               : Label(String(localized: "Archive All (\(groups.count))"), lucide: "archive")
                }
                .disabled(groups.isEmpty)
                Divider()
                Button("Refresh Inbox") { Task { await AppState.shared.refreshInbox() } }
            } label: {
                Label("More", lucide: "ellipsis")
            }
            .help("More")
            .accessibilityIdentifier("inbox.more")
        }
    }
}

// MARK: - The bar over the list

/// The tabs over the list, each with its unread count: text tabs sized to their names (the
/// selected one filled), scrolling sideways when the column is narrow. At the largest text sizes
/// they become icons (names in tooltips and for VoiceOver). Not a `ViewThatFits`: a count
/// changing at the edge made it flip between the two on every layout.
private struct InboxTabPicker: View {
    @Binding var tab: String
    let counts: [String: Int]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView(.horizontal) {
            if typeSize >= .xxLarge { iconTabs } else { textTabs }
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
    }

    private func name(_ t: InboxModel.Tab) -> String { InboxView.tabLabels[t.value] ?? t.label }
    /// Unread cards; Bookmarks and Archive count every card, so they show no number.
    private func count(_ t: InboxModel.Tab) -> Int { t.value == "archive" || t.value == "bookmarks" ? 0 : counts[t.value] ?? 0 }

    private var textTabs: some View {
        HStack(spacing: 2) {
            ForEach(InboxModel.tabs) { t in
                let on = tab == t.value
                let n = count(t)
                Button { tab = t.value } label: {
                    HStack(spacing: 4) {
                        Text(name(t))
                        if n > 0 {
                            Text("\(n)").monospacedDigit().foregroundStyle(on ? Palette.onAccent.opacity(0.75) : Palette.secondary)
                                // Rolls when reading or archiving changes it (those run in Motion).
                                .contentTransition(.numericText(value: Double(n)))
                        }
                    }
                    .font(.subheadline.weight(on ? .semibold : .medium))
                    .foregroundStyle(on ? Palette.onAccent : Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(on ? Palette.accent : .clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(n > 0 ? "\(name(t)) (\(n) unread)" : name(t))
                .accessibilityLabel(name(t))
                .accessibilityValue(n > 0 ? Text("\(n) unread") : Text(verbatim: ""))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("inbox.tab.\(t.value)")
            }
        }
        .fixedSize()
    }

    private var iconTabs: some View {
        HStack(spacing: 2) {
            ForEach(InboxModel.tabs) { t in
                let on = tab == t.value
                let n = count(t)
                Button { tab = t.value } label: {
                    Image(lucide: t.icon, size: 15)
                        .foregroundStyle(on ? Palette.onAccent : Palette.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(on ? Palette.accent : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(n > 0 ? "\(name(t)) (\(n) unread)" : name(t))
                .accessibilityLabel(name(t))
                .accessibilityValue(n > 0 ? Text("\(n) unread") : Text(verbatim: ""))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("inbox.tab.\(t.value)")
            }
        }
        .fixedSize()
    }
}

/// Search, the Filter popover (Unread only, From, Board) and the kind chips.
private struct InboxFilterBar: View {
    @Binding var query: String
    @Binding var filters: InboxFilters
    @Binding var showsFilters: Bool
    let base: InboxModel.Base
    let isFiltered: Bool
    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Icon("search", size: 13, relativeTo: .body).foregroundStyle(Palette.secondary)
                    TextField("Search Inbox", text: $query)
                        .textFieldStyle(.plain)
                        .focused($searching)
                        // Edit › Find… (⌘F) puts the cursor here in the Inbox.
                        .focusedSceneValue(\.findInPage, WindowAction { searching = true })
                        .onKeyPress(.escape) { query = ""; searching = false; return .handled }
                        .accessibilityIdentifier("inbox.search")
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(lucide: "x", size: 12) }
                            .buttonStyle(.icon)
                            .foregroundStyle(Palette.secondary)
                            .accessibilityLabel("Clear Search")
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Palette.background, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(searching ? Palette.accent.opacity(0.5) : Palette.separator, lineWidth: searching ? 1 : 0.5)
                }
                Button { showsFilters.toggle() } label: {
                    Label(filters.popoverCount > 0 ? String(localized: "Filter · \(filters.popoverCount)") : String(localized: "Filter"),
                          lucide: filters.popoverCount > 0 ? "funnel" : "list-filter")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.bordered)
                .tint(filters.popoverCount > 0 ? Palette.accent : nil)
                .help("Filter by unread, person and board")
                .accessibilityValue(filters.popoverCount > 0 ? Text("\(filters.popoverCount) on") : Text("Off"))
                .accessibilityIdentifier("inbox.filter")
                .popover(isPresented: $showsFilters, arrowEdge: .bottom) {
                    InboxFilterPopover(filters: $filters, people: base.people, boards: base.boards)
                }
            }
            HStack(spacing: 8) {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        InboxChip(title: String(localized: "Unread"), icon: "eye", on: filters.unreadOnly) { filters.unreadOnly.toggle() }
                            .accessibilityIdentifier("inbox.chip.unread")
                        Divider().frame(height: 14)
                        ForEach(InboxModel.kinds) { k in
                            InboxChip(title: InboxNames.kind(k), icon: k.icon, on: filters.kinds.contains(k.value)) {
                                if filters.kinds.contains(k.value) { filters.kinds.remove(k.value) } else { filters.kinds.insert(k.value) }
                            }
                            .accessibilityIdentifier("inbox.chip.\(k.value)")
                        }
                    }
                    .padding(.vertical, 1)
                }
                .scrollIndicators(.never)
                // The row scrolls sideways; a short fade at the trailing edge shows there's more
                // instead of cutting a chip off mid-word.
                .mask {
                    HStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                if isFiltered {
                    Button("Clear") { filters = InboxFilters(); query = "" }
                        .buttonStyle(.borderless)
                        .font(.subheadline.weight(.medium))
                        .help("Clear the search and filters")
                        .accessibilityIdentifier("inbox.clearFilters")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

/// A kind of update to show (or Unread), as a capsule that's filled while on.
private struct InboxChip: View {
    let title: String
    let icon: String
    let on: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 4) {
                Icon(icon, size: 12, relativeTo: .subheadline)
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(on ? .semibold : .regular))
            .foregroundStyle(on ? Palette.onAccent : Palette.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(on ? Palette.accent : Palette.raised, in: Capsule())
            .overlay { Capsule().strokeBorder(on ? .clear : Palette.separator, lineWidth: 0.5) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Unread only, from a person, on a board.
private struct InboxFilterPopover: View {
    @Binding var filters: InboxFilters
    let people: [Person]
    let boards: [(id: String, name: String)]

    var body: some View {
        Form {
            Toggle("Unread Only", isOn: $filters.unreadOnly)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("inbox.filters.unread")
            Picker("From", selection: $filters.person) {
                Text("Anyone").tag("all")
                Divider()
                ForEach(people) { Text($0.name).tag($0.id) }
            }
            .accessibilityIdentifier("inbox.filters.person")
            Picker("Board", selection: $filters.board) {
                Text("All Boards").tag("all")
                Divider()
                ForEach(boards, id: \.id) { Text($0.name).tag($0.id) }
            }
            .accessibilityIdentifier("inbox.filters.board")
            HStack {
                Spacer()
                Button("Clear All") { Motion.perform { filters = InboxFilters() } }
                    .disabled(filters.isEmpty)
            }
        }
        .formStyle(.columns)
        .padding(16)
        .frame(width: 280)
    }
}
