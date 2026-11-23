import SwiftUI
import TaskeniKit

/// Placeholder until this screen is built (docs/MAC_NATIVE.md).
struct BoardView: View {
    let boardId: String
    var body: some View {
        EmptyState("Board", icon: "columns-3", message: "Coming soon.")
            .navigationTitle("Board")
    }
}
