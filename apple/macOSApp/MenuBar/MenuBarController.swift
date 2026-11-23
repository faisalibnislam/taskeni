import AppKit
import SwiftUI
import TaskeniKit

/// Placeholder: the menu bar item and its panel (rebuilt from the old StatusItemController).
@MainActor
final class MenuBarController: NSObject {
    let state: AppState
    init(state: AppState) {
        self.state = state
        super.init()
    }
}
