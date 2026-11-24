import Observation
import SwiftUI

/// Which page the Settings window (personal preferences) opens at.
@MainActor
@Observable
final class MacSettingsRouter {
    static let shared = MacSettingsRouter()
    var page: SettingsPage = .root
    /// A pane to show next (Help › Keyboard Shortcuts asks for Shortcuts); cleared once shown.
    var tab: MacSettingsTab?
}

/// Which page Workspace Settings (in the main window) opens at.
@MainActor
@Observable
final class WorkspaceSettingsRouter {
    static let shared = WorkspaceSettingsRouter()
    var page: SettingsPage = .workspace
}
