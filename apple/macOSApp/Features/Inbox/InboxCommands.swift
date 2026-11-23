import SwiftUI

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

/// The Inbox menu (between View and Window): every card action, so each is in the menu bar with
/// its shortcut. The list's single keys (E, U, R, B) work only while the list has focus; these
/// carry Mail's shortcuts and work from anywhere in the window. Add to the scene with
/// `.commands { InboxCommands() }`.
struct InboxCommands: Commands {
    @FocusedValue(\.inboxActions) private var actions

    var body: some Commands {
        CommandMenu("Inbox") {
            let a = actions ?? InboxCommandActions()
            Button("Reply") { a.reply() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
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
            Button("Mark Done") { a.markDone() }
                .disabled(!a.canMarkDone)
            Button("Remind Me…") { a.remind() }
                .disabled(!a.hasTask)
            Button("Show Task in Panel") { a.showInPanel() }
                .disabled(!a.hasTask)
            Button("Open Task") { a.openTask() }
                .disabled(!a.hasSelection)
            Divider()
            Button("Mark All Read") { a.markAllRead() }
                .disabled(!a.hasUnread)
            Button(a.archiveTab ? "Move All to Inbox" : "Archive All") { a.archiveAll() }
                .disabled(!a.hasCards)
            Divider()
            Button("Refresh Inbox") { a.refresh() }
                .disabled(actions == nil)
        }
    }
}
