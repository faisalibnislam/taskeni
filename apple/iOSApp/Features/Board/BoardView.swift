import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Board).
struct BoardView: View {
    let boardId: String
    var body: some View {
        EmptyState("Board", icon: "columns-3", message: "Being rebuilt.")
            .navigationTitle("Board")

    }
}
