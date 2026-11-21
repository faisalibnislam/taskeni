import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Boards).
struct BoardsView: View {

    var body: some View {
        EmptyState("Boards", icon: "columns-3", message: "Being rebuilt.")
            .navigationTitle("Boards")
            .rootToolbar()
    }
}
