import AppKit
import SwiftUI

/// Edit › Undo and Redo named for the edit ("Undo Mark as Done", "Redo Move"), as in Mail and
/// Finder. SwiftUI's built-in items always read plain "Undo"/"Redo".
///
/// The items send `undo:` / `redo:` down the responder chain, exactly as the system's do, so a text
/// field's typing undo still comes first while it's editing.
struct UndoCommands: Commands {
    @State private var menu = UndoMenuState.shared

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button(menu.undoTitle) { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!menu.canUndo)
            Button(menu.redoTitle) { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!menu.canRedo)
        }
    }
}

/// The key window's undo stack as the Edit menu shows it, refreshed when the stack or the key
/// window changes.
@MainActor
@Observable
final class UndoMenuState {
    static let shared = UndoMenuState()

    private(set) var undoTitle = String(localized: "Undo")
    private(set) var redoTitle = String(localized: "Redo")
    private(set) var canUndo = false
    private(set) var canRedo = false

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        let names: [Notification.Name] = [
            .NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange,
            .NSUndoManagerWillCloseUndoGroup, .NSUndoManagerCheckpoint,
            NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        refresh()
    }

    /// The undo manager the system's Undo would use: the key window's first responder's (a text
    /// field's editor while typing), else the window's.
    private var manager: UndoManager? {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return nil }
        return window.firstResponder?.undoManager ?? window.undoManager
    }

    func refresh() {
        let m = manager
        let undo = m?.canUndo == true ? m!.undoMenuItemTitle : String(localized: "Undo")
        let redo = m?.canRedo == true ? m!.redoMenuItemTitle : String(localized: "Redo")
        // Only write changes: the menu bar rebuilds when these do.
        if undo != undoTitle { undoTitle = undo }
        if redo != redoTitle { redoTitle = redo }
        if (m?.canUndo ?? false) != canUndo { canUndo = m?.canUndo ?? false }
        if (m?.canRedo ?? false) != canRedo { canRedo = m?.canRedo ?? false }
    }
}
