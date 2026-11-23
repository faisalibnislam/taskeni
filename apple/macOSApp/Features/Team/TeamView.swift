import SwiftUI
import TaskeniKit

/// Placeholder until this screen is built (docs/MAC_NATIVE.md).
struct TeamView: View {
    var body: some View {
        EmptyState("Team", icon: "users", message: "Coming soon.")
            .navigationTitle("Team")
    }
}

/// Placeholder until this screen is built (docs/MAC_NATIVE.md).
struct PersonView: View {
    let userId: String
    var body: some View {
        EmptyState("Person", icon: "user", message: "Coming soon.")
            .navigationTitle("Person")
    }
}
