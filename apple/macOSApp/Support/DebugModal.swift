import SwiftUI

/// `--modal <name>` (Debug, with `--demo-data` and usually `--section …`): opens one sheet, popover
/// or dialog at launch, for `ModalTourUITests` and screenshots of modals no test can click to.
///
/// A view that owns modals adds `.debugModal { name in … }` and sets its own state for the names it
/// knows ("board.newList", "task.snooze", …). The names live next to the state they set; the tour's
/// list in `MacUITests/ModalTourUITests.swift` is the index. Release builds compile it away.
enum DebugModal {
    #if DEBUG
    static let name: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--modal"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()
    @MainActor private static var claimed = Set<String>()
    /// True the first time it's asked for a name: for modals that several instances of a view
    /// could open (the first card with an info button, the first comment…).
    @MainActor static func once(_ name: String) -> Bool { claimed.insert(name).inserted }
    #else
    static func once(_ name: String) -> Bool { false }
    #endif
}

extension View {
    /// Debug: calls `open` with the `--modal` name, a moment after the view appears (so demo
    /// data has loaded). No-op without the argument and in Release builds.
    @ViewBuilder
    func debugModal(delay: Double = 1.0, _ open: @escaping @MainActor (String) -> Void) -> some View {
        #if DEBUG
        if let name = DebugModal.name {
            task {
                try? await Task.sleep(for: .seconds(delay))
                open(name)
            }
        } else {
            self
        }
        #else
        self
        #endif
    }
}
