import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Home).
struct HomeView: View {

    var body: some View {
        EmptyState("Home", icon: "house", message: "Being rebuilt.")
            .navigationTitle("Home")
            .rootToolbar()
    }
}
