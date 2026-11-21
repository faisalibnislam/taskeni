import SwiftUI
import TaskeniKit

/// Placeholder for the rebuild (Settings).
struct SettingsView: View {
    var start: SettingsPage = .root
    var body: some View {
        EmptyState("Settings", icon: "settings", message: "Being rebuilt.")
            .navigationTitle("Settings")

    }
}
