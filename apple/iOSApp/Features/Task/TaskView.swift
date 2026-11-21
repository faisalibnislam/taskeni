import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Task).
struct TaskView: View {
    let key: String
    var body: some View {
        EmptyState("Task", icon: "file-text", message: "Being rebuilt.")
            .navigationTitle("Task")

    }
}
