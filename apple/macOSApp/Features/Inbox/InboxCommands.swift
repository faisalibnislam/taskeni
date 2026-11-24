import SwiftUI
import TaskeniKit

/// What the Inbox menu acts on: the key window's Inbox publishes this (`focusedSceneValue`) while
/// it's on screen; elsewhere the menu's items stay listed but disabled.
struct InboxCommandActions {
    var hasSelection = false
    var canReply = false
    var unread = false
    var bookmarked = false
    var archiveTab = false
    var canMarkDone = false
    var hasTask = false
    var hasCards = false
    var hasUnread = false
    var reply: () -> Void = {}
    var archive: () -> Void = {}
    var toggleRead: () -> Void = {}
    var bookmark: () -> Void = {}
    var markDone: () -> Void = {}
    var remind: () -> Void = {}
    var showInPanel: () -> Void = {}
    var openTask: () -> Void = {}
    var markAllRead: () -> Void = {}
    var archiveAll: () -> Void = {}
    var refresh: () -> Void = {}
}

extension FocusedValues {
    @Entry var inboxActions: InboxCommandActions?
}

/// The Inbox menu (between Task and Workspace): the tabs and every card action, so each is in the
/// menu bar. The list's single keys (E, U, R, B) work only while the list has focus; the others
/// carry Mail's shortcuts and work from anywhere in the window. Reply keeps only the list's R.
/// The tabs take ⌃⌘1–5 (⌥⌘1–9 are Go's boards, ⌥⇧⌘1–4 Team's tabs). Part of `TaskeniCommands`.
struct InboxCommands: Commands {
    @FocusedValue(\.inboxActions) private var actions
    /// The Inbox's tab, stored as the page stores it.
    @AppStorage("inboxTab") private var tab = "activity"

    static let tabTitles: [String: String] = [
        "activity": String(localized: "Show All"), "bookmarks": String(localized: "Show Bookmarks"),
        "mentions": String(localized: "Show Mentions"), "assigned": String(localized: "Show Assigned to Me"),
        "archive": String(localized: "Show Archive"),
    ]

    var body: some Commands {
        CommandMenu("Inbox") {
            let a = actions ?? InboxCommandActions()
            ForEach(Array(InboxModel.tabs.enumerated()), id: \.element.id) { i, t in
                Toggle(Self.tabTitles[t.value] ?? t.label, isOn: Binding(get: { tab == t.value }, set: { if $0 { tab = t.value } }))
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .control])
            }
            .disabled(actions == nil)
            Divider()
            Button("Reply") { a.reply() }
                .disabled(!a.canReply)
            Button(a.archiveTab ? "Move to Inbox" : "Archive") { a.archive() }
                .keyboardShortcut("a", modifiers: [.command, .control])
                .disabled(!a.hasSelection)
            Button(a.unread || !a.hasSelection ? "Mark as Read" : "Mark as Unread") { a.toggleRead() }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .disabled(!a.hasSelection)
            Button(a.bookmarked ? "Remove Bookmark" : "Bookmark") { a.bookmark() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(!a.hasSelection)
            Divider()
            Button("Mark as Done") { a.markDone() }
                .disabled(!a.canMarkDone)
            Button("Remind Me…") { a.remind() }
                .disabled(!a.hasTask)
            Button("Show Task in Panel") { a.showInPanel() }
                .disabled(!a.hasTask)
            Button("Open Task") { a.openTask() }
                .disabled(!a.hasSelection)
            Divider()
            Button("Mark All as Read") { a.markAllRead() }
                .disabled(!a.hasUnread)
            Button(a.archiveTab ? "Move All to Inbox" : "Archive All") { a.archiveAll() }
                .disabled(!a.hasCards)
            Divider()
            Button("Refresh Inbox") { a.refresh() }
                .disabled(actions == nil)
        }
    }
}
