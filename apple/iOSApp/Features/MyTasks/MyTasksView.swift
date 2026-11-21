import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (My Tasks).
struct MyTasksView: View {

    var body: some View {
        EmptyState("My Tasks", icon: "circle-check", message: "Being rebuilt.")
            .navigationTitle("My Tasks")
            .rootToolbar()
    }
}
