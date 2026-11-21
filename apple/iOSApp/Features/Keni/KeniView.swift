import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Keni AI).
struct KeniView: View {
    var question: String? = nil
    var body: some View {
        EmptyState("Keni AI", icon: "sparkles", message: "Being rebuilt.")
            .navigationTitle("Keni AI")

    }
}
