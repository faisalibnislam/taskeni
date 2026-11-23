import SwiftUI
import TaskeniKit

/// View-menu items for the page in the key window: My Tasks' sort and filters, Home's Your Tasks
/// as cards or a list. Pages also show these in their toolbars and the ⌘K palette; the menu bar
/// carries every command (HIG, `the-menu-bar.md`). Stored in the same defaults as the pages.
struct SectionCommands: Commands {
    @FocusedValue(\.router) private var focused: Router?
    @AppStorage("myTasksSort") private var myTasksSort = "due"
    @AppStorage("myTasksPriority") private var myTasksPriority = ""
    @AppStorage("myTasksBoard") private var myTasksBoard = ""
    @AppStorage("homeDueView") private var homeDueView = "list"

    private var section: AppSection? { (focused ?? AppState.shared.router).section }

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            switch section {
            case .myTasks?:
                Divider()
                Picker("Sort By", selection: $myTasksSort) {
                    ForEach(MyTasksModel.Sort.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Priority", selection: $myTasksPriority) {
                    Text("Any Priority").tag("")
                    ForEach(Palette.priorities, id: \.self) { Text(Palette.priority($0).label).tag($0) }
                }
                Button("Clear Filters") { myTasksBoard = ""; myTasksPriority = "" }
                    .disabled(myTasksBoard.isEmpty && myTasksPriority.isEmpty)
            case .home?:
                Divider()
                Picker("Show Your Tasks As", selection: $homeDueView) {
                    Text("Cards").tag("focus")
                    Text("List").tag("list")
                }
            default:
                EmptyView()
            }
        }
    }
}
