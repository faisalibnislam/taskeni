import SwiftUI
import TaskeniKit

/// Settings › Shortcuts: every keyboard shortcut, grouped as the menus group them, with the global
/// quick-add shortcut first (changed in General).
struct ShortcutsSettingsPane: View {
    struct Shortcut: Identifiable, Hashable {
        let keys: String
        let title: String
        var id: String { title + keys }
    }

    struct Group: Identifiable {
        let title: String
        let items: [Shortcut]
        var id: String { title }
    }

    static func groups(globalKeys: String?) -> [Group] {
        [
            Group(title: String(localized: "Anywhere on Your Mac"), items: [
                Shortcut(keys: globalKeys ?? String(localized: "Off"), title: String(localized: "Quick Add")),
            ]),
            Group(title: String(localized: "File"), items: [
                Shortcut(keys: "⌘N", title: String(localized: "New Task")),
                Shortcut(keys: "⇧⌘N", title: String(localized: "New Window")),
                Shortcut(keys: "⌘T", title: String(localized: "New Tab")),
                Shortcut(keys: "⌘O", title: String(localized: "Open Task")),
                Shortcut(keys: "⌥⌘O", title: String(localized: "Open Task in New Window")),
                Shortcut(keys: "⌥⌘C", title: String(localized: "Copy Link to Page")),
                Shortcut(keys: "⌘W", title: String(localized: "Close Window")),
            ]),
            Group(title: String(localized: "View"), items: [
                Shortcut(keys: "⌘1 – ⌘5", title: String(localized: "Board, List, Table, Calendar, Timeline")),
                Shortcut(keys: "⌃⌘S", title: String(localized: "Show or Hide Sidebar")),
                Shortcut(keys: "⌃⌘I", title: String(localized: "Show or Hide Task Panel")),
                Shortcut(keys: "⌘J", title: String(localized: "Keni AI")),
                Shortcut(keys: "⌘K", title: String(localized: "Command Palette")),
                Shortcut(keys: "⌘R", title: String(localized: "Reload")),
            ]),
            Group(title: String(localized: "Go"), items: [
                Shortcut(keys: "⌘[", title: String(localized: "Back")),
                Shortcut(keys: "⇧⌘H", title: String(localized: "Home")),
                Shortcut(keys: "⇧⌘M", title: String(localized: "My Tasks")),
                Shortcut(keys: "⇧⌘I", title: String(localized: "Inbox")),
                Shortcut(keys: "⇧⌘B", title: String(localized: "Boards")),
                Shortcut(keys: "⌘F", title: String(localized: "Find on This Page")),
                Shortcut(keys: "⌥⌘F", title: String(localized: "Search Taskeni")),
                Shortcut(keys: "⌥⌘1 – ⌥⌘9", title: String(localized: "Your First Nine Boards")),
            ]),
            Group(title: String(localized: "Task"), items: [
                Shortcut(keys: "⌘↩", title: String(localized: "Mark as Done")),
                Shortcut(keys: "⌃T", title: String(localized: "Due Today")),
                Shortcut(keys: "⌃M", title: String(localized: "Due Tomorrow")),
                Shortcut(keys: "⌃W", title: String(localized: "Next Week")),
                Shortcut(keys: "⌘⌫", title: String(localized: "Move to Trash")),
                Shortcut(keys: "⌘Z", title: String(localized: "Undo")),
                Shortcut(keys: "⌘C  ⌘X  ⌘V", title: String(localized: "Copy, Cut and Paste Tasks")),
                Shortcut(keys: "⇧⌘A", title: String(localized: "Deselect All")),
                Shortcut(keys: "Space", title: String(localized: "Quick Look an Attachment")),
            ]),
            Group(title: String(localized: "Inbox"), items: [
                Shortcut(keys: "↑ ↓", title: String(localized: "Previous or Next")),
                Shortcut(keys: "E  ⌫", title: String(localized: "Archive")),
                Shortcut(keys: "U", title: String(localized: "Mark Read or Unread")),
                Shortcut(keys: "R", title: String(localized: "Reply")),
                Shortcut(keys: "B", title: String(localized: "Bookmark")),
            ]),
            Group(title: String(localized: "Menu Bar Panel"), items: [
                Shortcut(keys: "⌃⌘1 – ⌃⌘3", title: String(localized: "Today, Upcoming, Inbox")),
                Shortcut(keys: "⌘R", title: String(localized: "Refresh")),
                Shortcut(keys: "⌘O", title: String(localized: "Open Taskeni")),
            ]),
            Group(title: String(localized: "Settings"), items: [
                Shortcut(keys: "⌘,", title: String(localized: "Settings")),
                Shortcut(keys: "⌘/", title: String(localized: "Keyboard Shortcuts")),
            ]),
        ]
    }

    var body: some View {
        let prefs = AppState.shared.prefs
        let global = prefs.hotKeyEnabled ? KeyCombo.display(keyCode: prefs.hotKeyCode, modifiers: prefs.hotKeyModifiers) : nil
        Form {
            ForEach(Self.groups(globalKeys: global)) { group in
                Section(group.title) {
                    ForEach(group.items) { s in
                        LabeledContent(s.title) {
                            Text(s.keys)
                                .font(.body.monospaced())
                                .foregroundStyle(Palette.ink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Palette.raised, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Section {
                LabeledContent("Single-Key Shortcuts in Lists and Boards") {
                    Link("Keyboard Shortcuts Help", destination: URL(string: "https://taskeni.app/help/keyboard-shortcuts")!)
                }
            } footer: {
                Text("Change the Quick Add shortcut in General.").font(.subheadline).foregroundStyle(Palette.secondary)
            }
        }
        .settingsPane(height: 600)
    }
}
