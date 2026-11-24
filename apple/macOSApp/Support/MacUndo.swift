import AppKit

/// Edits on the window's undo stack, so Edit › Undo (⌘Z) and Redo (⇧⌘Z) reach them, named for
/// the edit ("Undo Mark as Done").
///
/// Call `register` right after an optimistic edit with the closure that reverses it and the one
/// that does it again. Redo is registered automatically when the undo runs, and so on back and
/// forth. A toast's Undo button calls `undo(_:)` with the returned token, which runs the reversal
/// and takes the entry off the stack so ⌘Z can't reverse it a second time.
///
/// The undo manager is the key window's (falling back to the main window's): the Taskeni window
/// the person is working in. Text fields keep their own typing undo on the same stack, as in any
/// Mac app.
@MainActor
enum MacUndo {
    /// What an entry is registered under. The undo manager doesn't retain targets, so recent ones
    /// are kept here.
    final class Token {
        let name: String
        let undoAction: @MainActor () -> Void
        weak var manager: UndoManager?
        init(name: String, undo: @escaping @MainActor () -> Void, manager: UndoManager?) {
            self.name = name
            self.undoAction = undo
            self.manager = manager
        }
    }

    private static var recent: [Token] = []

    /// The undo manager of the window in front, if it's a Taskeni window.
    static var manager: UndoManager? {
        (NSApp.keyWindow ?? NSApp.mainWindow)?.undoManager
    }

    /// Puts an edit on the undo stack. `name` is the edit's menu name ("Mark as Done", "Move",
    /// "Archive"); `undo` reverses it, `redo` does it again (nil: no Redo after undoing it).
    @discardableResult
    static func register(_ name: String, undo: @escaping @MainActor () -> Void, redo: (@MainActor () -> Void)?,
                         in manager: UndoManager? = MacUndo.manager) -> Token {
        let token = Token(name: name, undo: undo, manager: manager)
        guard let manager else { return token }
        keep(token)
        manager.registerUndo(withTarget: token) { _ in
            MainActor.assumeIsolated {
                undo()
                // Undoing registers the redo (the manager files it under Redo while undoing).
                if let redo { register(name, undo: redo, redo: undo, in: manager) }
            }
        }
        manager.setActionName(name)
        return token
    }

    /// Groups several registrations into one Undo step ("Move 5 Tasks").
    static func group(_ name: String, in manager: UndoManager? = MacUndo.manager, _ body: () -> Void) {
        guard let manager else { body(); return }
        manager.beginUndoGrouping()
        body()
        manager.setActionName(name)
        manager.endUndoGrouping()
    }

    /// A toast's Undo button: reverses the edit and takes it off the stack.
    static func undo(_ token: Token) {
        token.manager?.removeAllActions(withTarget: token)
        recent.removeAll { $0 === token }
        token.undoAction()
    }

    private static func keep(_ token: Token) {
        recent.append(token)
        if recent.count > 200 { recent.removeFirst(recent.count - 200) }
    }
}
