import SwiftUI
import TaskeniKit

/// Placeholder until this screen is built (docs/MAC_NATIVE.md).
struct WelcomeView: View {
    @Bindable var state: AppState
    var body: some View {
        EmptyState("Welcome to Taskeni", icon: "log-in", message: "Coming soon.")
            .navigationTitle("Welcome to Taskeni")
    }
}
