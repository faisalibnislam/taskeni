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
    /// Team's tab (People, Today, Boards, Insights), for managers.
    var tab: Binding<String>?
    /// The page's filters, each a submenu of choices.
    var period: WorkspaceFilter?
    var show: WorkspaceFilter?
    var person: WorkspaceFilter?
    var board: WorkspaceFilter?
    var label: WorkspaceFilter?
    var clearFilters: (() -> Void)?
}

/// One of a page's filters in the Workspace menu: its choices and the one picked.
struct WorkspaceFilter {
    var options: [(id: String, title: String)]
    var selection: Binding<String>

    /// A filter whose "any" choice is `nil` in the page's store (shown as `anyTitle`).
    init(any anyTitle: String, _ options: [(id: String, title: String)], selection: Binding<String?>) {
        self.options = [(id: "", title: anyTitle)] + options
        self.selection = Binding(get: { selection.wrappedValue ?? "" }, set: { selection.wrappedValue = $0.isEmpty ? nil : $0 })
    }

    init(_ options: [(id: String, title: String)], selection: Binding<String>) {
        self.options = options
        self.selection = selection
    }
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

/// The Workspace menu: the same items on every page, disabled where they don't apply (HIG,
/// the-menu-bar.md: a menu's items don't come and go).
struct WorkspaceCommands: Commands {
    @FocusedValue(\.workspaceActions) private var actions

    var body: some Commands {
        CommandMenu("Workspace") {
            let a = actions
            ForEach(Array(TeamView.tabs.enumerated()), id: \.element.id) { i, t in
                Toggle(String(localized: "Show \(t.title)"), isOn: Binding(get: { a?.tab?.wrappedValue == t.id }, set: { if $0 { a?.tab?.wrappedValue = t.id } }))
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .option, .shift])
            }
            .disabled(a?.tab == nil)
            Divider()
            Button("Previous Week") { a?.previousWeek?() }
                .keyboardShortcut("[", modifiers: [.command, .option])
                .disabled(a?.previousWeek == nil)
            Button("Next Week") { a?.nextWeek?() }
                .keyboardShortcut("]", modifiers: [.command, .option])
                .disabled(a?.nextWeek == nil)
            Button("This Week") { a?.thisWeek?() }
                .disabled(a?.thisWeek == nil)
            Divider()
            filterMenu("Period", a?.period)
            filterMenu("Show", a?.show)
            filterMenu("Filter by Person", a?.person)
            filterMenu("Filter by Board", a?.board)
            filterMenu("Filter by Label", a?.label)
            Button("Clear Filters") { a?.clearFilters?() }
                .disabled(a?.clearFilters == nil)
            Button("Choose Boards…") { a?.boards?() }
                .disabled(a?.boards == nil)
            Divider()
            Button("Brief Me") { a?.brief?() }
                .disabled(a?.brief == nil)
            Button("Summarise with Keni AI") { a?.summarise?() }
                .disabled(a?.summarise == nil)
            Divider()
            Menu("Export CSV") {
                ForEach(Array((a?.exportCSV ?? []).enumerated()), id: \.offset) { _, e in
                    Button(e.title) { e.run() }
                }
            }
            .disabled(a?.exportCSV.isEmpty ?? true)
            Divider()
            // View › Reload (⌘R) also reloads the page; this reloads only the page.
            Button("Refresh") { a?.refresh?() }
                .disabled(a?.refresh == nil)
        }
    }

    private func filterMenu(_ title: LocalizedStringKey, _ filter: WorkspaceFilter?) -> some View {
        Menu(title) {
            if let filter {
                Picker(title, selection: filter.selection) {
                    ForEach(filter.options, id: \.id) { Text($0.title).tag($0.id) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        .disabled(filter == nil)
    }
}
