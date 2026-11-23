import Observation
import SwiftUI

/// Which page the Settings window (personal preferences) opens at.
@MainActor
@Observable
final class MacSettingsRouter {
    static let shared = MacSettingsRouter()
    var page: SettingsPage = .root
}

/// Which page Workspace Settings (in the main window) opens at.
@MainActor
@Observable
final class WorkspaceSettingsRouter {
    static let shared = WorkspaceSettingsRouter()
    var page: SettingsPage = .workspace
}
