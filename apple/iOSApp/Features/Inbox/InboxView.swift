import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Inbox).
struct InboxView: View {

    var body: some View {
        EmptyState("Inbox", icon: "inbox", message: "Being rebuilt.")
            .navigationTitle("Inbox")
            .rootToolbar()
    }
}
