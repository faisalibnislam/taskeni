import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Person).
struct PersonView: View {
    let userId: String
    var body: some View {
        EmptyState("Person", icon: "user", message: "Being rebuilt.")
            .navigationTitle("Person")

    }
}
