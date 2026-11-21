import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Welcome).
struct WelcomeView: View {
    var state: AppState
    var body: some View {
        EmptyState("Welcome", icon: "user", message: "Being rebuilt.")
            .navigationTitle("Welcome")

    }
}
