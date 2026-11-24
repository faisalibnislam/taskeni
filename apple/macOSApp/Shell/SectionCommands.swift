import SwiftUI
import TaskeniKit

/// View-menu items for a page: My Tasks' sort and filters (board, priority), Home's Your Tasks as cards or a list.
/// Pages also show these in their toolbars and the ⌘K palette; the menu bar carries every command
/// and keeps the same items, disabled where they don't apply (HIG, `the-menu-bar.md`). Stored in
/// the same defaults as the pages.
struct SectionCommands: Commands {
    @FocusedValue(\.router) private var focused: Router?
    @AppStorage("myTasksSort") private var myTasksSort = "due"
    @AppStorage("myTasksPriority") private var myTasksPriority = ""
    @AppStorage("myTasksBoard") private var myTasksBoard = ""
    @AppStorage("homeDueView") private var homeDueView = "list"

    /// The key window's page; nil (everything disabled) while Settings or a panel is key.
    private var section: AppSection? { focused?.section }

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            let onMyTasks = section == .myTasks
            Divider()
            Picker("Sort My Tasks By", selection: $myTasksSort) {
                ForEach(MyTasksModel.Sort.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .disabled(!onMyTasks)
            Picker("Show My Tasks From Board", selection: $myTasksBoard) {
                Text("All Boards").tag("")
                let boards = AppState.shared.home?.boards ?? []
                if !boards.isEmpty {
                    Divider()
                    ForEach(boards) { b in Text(b.name).tag(b.id) }
                }
            }
            .disabled(!onMyTasks)
            Picker("Show My Tasks With Priority", selection: $myTasksPriority) {
                Text("Any Priority").tag("")
                ForEach(Palette.priorities, id: \.self) { Text(Palette.priority($0).label).tag($0) }
            }
            .disabled(!onMyTasks)
            Button("Clear My Tasks Filters") { myTasksBoard = ""; myTasksPriority = "" }
                .disabled(!onMyTasks || (myTasksBoard.isEmpty && myTasksPriority.isEmpty))
            Picker("Show Home Tasks As", selection: $homeDueView) {
                Text("Cards").tag("focus")
                Text("List").tag("list")
            }
            .disabled(section != .home)
        }
    }
}
