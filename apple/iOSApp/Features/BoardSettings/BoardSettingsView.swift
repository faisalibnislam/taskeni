import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Board Settings).
struct BoardSettingsView: View {
    let boardId: String
    var body: some View {
        EmptyState("Board Settings", icon: "settings", message: "Being rebuilt.")
            .navigationTitle("Board Settings")

    }
}
