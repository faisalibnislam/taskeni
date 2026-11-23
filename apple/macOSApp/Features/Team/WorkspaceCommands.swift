import SwiftUI

/// The workspace pages' commands in the menu bar (HIG: every toolbar item is also a menu
/// command). A page publishes what it can do with `.workspaceActions(…)`; `WorkspaceCommands`
/// shows them in a Workspace menu, enabled only while that page is in the key window.
///
/// The shell adds it to the scene: `.commands { WorkspaceCommands() }`.
struct WorkspaceActions {
    var refresh: (() -> Void)?
    var exportCSV: [(title: String, run: () -> Void)] = []
    var previousWeek: (() -> Void)?
    var nextWeek: (() -> Void)?
    var thisWeek: (() -> Void)?
    var brief: (() -> Void)?
    var summarise: (() -> Void)?
    var boards: (() -> Void)?
    var tabs: [(title: String, run: () -> Void)] = []
}

extension FocusedValues {
    @Entry var workspaceActions: WorkspaceActions?
}

extension View {
    /// Publishes this page's commands to the menu bar while its window is key.
    func workspaceActions(_ actions: WorkspaceActions) -> some View {
        focusedSceneValue(\.workspaceActions, actions)
    }
}

struct WorkspaceCommands: Commands {
    @FocusedValue(\.workspaceActions) private var actions

    var body: some Commands {
        CommandMenu("Workspace") {
            if let tabs = actions?.tabs, !tabs.isEmpty {
                ForEach(Array(tabs.enumerated()), id: \.offset) { i, t in
                    Button(t.title) { t.run() }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .option, .shift])
                }
                Divider()
            }
            Button("Previous Week") { actions?.previousWeek?() }
                .keyboardShortcut("[", modifiers: [.command, .option])
                .disabled(actions?.previousWeek == nil)
            Button("Next Week") { actions?.nextWeek?() }
                .keyboardShortcut("]", modifiers: [.command, .option])
                .disabled(actions?.nextWeek == nil)
            Button("This Week") { actions?.thisWeek?() }
                .disabled(actions?.thisWeek == nil)
            Divider()
            Button("Choose Boards…") { actions?.boards?() }
                .disabled(actions?.boards == nil)
            Button("Brief Me") { actions?.brief?() }
                .disabled(actions?.brief == nil)
            Button("Summarise with Keni AI") { actions?.summarise?() }
                .disabled(actions?.summarise == nil)
            Divider()
            if let exports = actions?.exportCSV, !exports.isEmpty {
                Menu("Export CSV") {
                    ForEach(Array(exports.enumerated()), id: \.offset) { _, e in
                        Button(e.title) { e.run() }
                    }
                }
            } else {
                Button("Export CSV") {}.disabled(true)
            }
            Divider()
            // ⌘R (View › Reload) reloads everything; ⇧⌘R is the Inbox's Reply.
            Button("Refresh") { actions?.refresh?() }
                .disabled(actions?.refresh == nil)
        }
    }
}
