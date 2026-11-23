import AppKit
import SwiftUI
import TaskeniKit

/// Placeholder: the floating quick-add bar (a non-activating glass panel mid-screen).
@MainActor
final class QuickAddPanelController: NSObject {
    let state: AppState
    init(state: AppState) {
        self.state = state
        super.init()
    }
    func toggle() {}
}
