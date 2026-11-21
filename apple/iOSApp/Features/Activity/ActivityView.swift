import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Activity).
struct ActivityView: View {

    var body: some View {
        EmptyState("Activity", icon: "activity", message: "Being rebuilt.")
            .navigationTitle("Activity")

    }
}
