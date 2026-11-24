import SwiftUI
import TaskeniKit

extension FocusedValues {
    /// The board in the key window, for the Board menu.
    @Entry var boardModel: BoardModel?
}

/// The Board menu: every board action from the toolbar, its ⋯ menu, the header bar, the column
/// and task menus and the bulk bar, enabled while a board is in the key window; Print Board in the
/// File menu. Part of `TaskeniCommands`.
struct BoardCommands: Commands {
    @FocusedValue(\.boardModel) private var model: BoardModel?
    /// The key window's router: Board Settings opens in the window you're in.
    @FocusedValue(\.router) private var focusedRouter: Router?

    var body: some Commands {
        CommandMenu("Board") {
            let on = model != nil
            ForEach(Array(BoardViewKind.webOrder.enumerated()), id: \.element) { i, kind in
                Toggle(String(localized: "View as \(kind.label)"), isOn: Binding(get: { model?.view == kind }, set: { if $0 { model?.view = kind } }))
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command)
            }
            .disabled(!on)
            Divider()
            Toggle("Only My Tasks", isOn: Binding(get: { model?.mine ?? false }, set: { model?.mine = $0 })).disabled(!on)
            Toggle("Due This Week", isOn: Binding(get: { model?.dueThisWeek ?? false }, set: { model?.dueThisWeek = $0 })).disabled(!on)
            Toggle("Hide Done Tasks", isOn: Binding(get: { model?.hideDone ?? false }, set: { model?.hideDone = $0 })).disabled(!on)
            Toggle("Show Snoozed Tasks", isOn: Binding(get: { model?.showSnoozed ?? false }, set: { model?.showSnoozed = $0 })).disabled(!on)
            Toggle("Show Older Completed Tasks", isOn: Binding(get: { model?.showOlder ?? false }, set: { model?.showOlder = $0 })).disabled(!on)
            Button("Clear Filters") { model?.clearFilters() }.disabled(!(model?.filtersActive ?? false))
            Menu("Saved Filters") {
                if let model {
                    ForEach(model.extras.savedFilters) { f in Button(f.name) { model.apply(f) } }
                }
            }
            .disabled(model?.extras.savedFilters.isEmpty ?? true)
            Button("Save Current Filter…") { model?.sheet = .saveFilter }.disabled(!on)
            Menu("Sort By") {
                ForEach(BoardOrder.allCases.filter { $0 != .votes || (model?.extras.votesOn ?? false) }) { o in
                    Toggle(o.label, isOn: Binding(get: { model?.sort == o }, set: { if $0 { model?.sort = o } }))
                }
            }
            .disabled(!on)
            Menu("Rows") {
                if let model {
                    ForEach(Lanes.choices(model.laneBoard), id: \.0) { choice in
                        Toggle(choice.1, isOn: Binding(get: { model.effectiveLaneBy == choice.0 }, set: { if $0 { model.laneBy = choice.0 } }))
                    }
                }
            }
            .disabled(!on)
            Divider()
            Button("Select All Tasks") { model?.selectAll() }.disabled(!on)
            let targets = model?.targets ?? []
            let allDone = !targets.isEmpty && targets.allSatisfy { model?.task($0)?.done == true }
            Group {
                // ⌘↩ is Task › Mark as Done (the task in the panel); this one acts on every selected task.
                Button(allDone ? "Mark as Not Done" : "Mark as Done") { model?.setDone(targets, !allDone) }
                Menu("Priority") {
                    ForEach(Palette.priorities, id: \.self) { p in
                        Button(Palette.priority(p).label) { model?.setPriority(targets, p) }
                    }
                }
                Button("Assign to Me") { model?.assignToMe(targets) }
                Button("Set Due Date…") { model?.sheet = .due(targets) }
                Button("Labels…") { model?.sheet = .labels(targets) }
                Button("Assign…") { model?.sheet = .assign(targets) }
                Button("Move To…") { model?.sheet = .move(targets) }
                Button("Also Show On…") { model?.sheet = .alsoShow(targets) }
                Button("Archive") { model?.archive(targets) }
                Button(targets.count >= BoardModel.confirmDeleteAt ? "Move to Trash…" : "Move to Trash") { model?.requestDelete(targets) }
            }
            .disabled(targets.isEmpty)
            Divider()
            Button("New List…") { model?.sheet = .newList }.disabled(!on)
            Button("Board Guide") { model?.sheet = .guide }.disabled(!on)
            Button("Legend") { model?.sheet = .legend }.disabled(!on)
            Button("Archived Items") { model?.sheet = .archived }.disabled(!on)
            Divider()
            Button("Export as CSV…") { if let model { BoardFiles.exportCSV(model) } }.disabled(!on)
            Button("Export as JSON…") { if let model { BoardFiles.exportJSON(model) } }.disabled(!on)
            Button("Import CSV…") { if let model { BoardFiles.importCSV(model) } }.disabled(!on)
            Divider()
            let starred = model.map { BoardsStars.shared.isStarred($0.boardId, default: $0.glance?.starred ?? false) } ?? false
            Button(starred ? "Unstar Board" : "Star Board") {
                if let model { BoardsStars.shared.set(model.boardId, !starred) }
            }
            .disabled(!on)
            Button("Board Settings") {
                guard let model else { return }
                let router = focusedRouter ?? model.state.router
                if router.currentPath.last != .boardSettings(model.boardId) { router.currentPath.append(.boardSettings(model.boardId)) }
            }
            .disabled(!on)
        }
        // Edit › Deselect All (⇧⌘A), after Select All: clears the board's selection.
        CommandGroup(after: .pasteboard) {
            Button("Deselect All") { model?.clearSelection() }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(model?.selection.isEmpty ?? true)
        }
        // File › Print (the standard place for ⌘P).
        CommandGroup(replacing: .printItem) {
            Button("Print Board…") { if let model { BoardFiles.print(model) } }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(model == nil)
        }
    }
}
