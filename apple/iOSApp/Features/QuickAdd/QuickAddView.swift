import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (New Task).
struct QuickAddView: View {

    var body: some View {
        EmptyState("New Task", icon: "plus", message: "Being rebuilt.")
            .navigationTitle("New Task")

    }
}
