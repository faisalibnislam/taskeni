import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

extension UTType {
    /// A Taskeni task being dragged or copied. Declared in the Mac target's Info.plist
    /// (`UTExportedTypeDeclarations`, conforms to public.data); only Taskeni reads it.
    static let taskeniTask = UTType(exportedAs: "app.taskeni.task")
}

/// A task on the pasteboard or in a drag: Taskeni's own type for moves inside the app, then the
/// task's web link, then "KEY Title — link" as text, so a card dropped or pasted into Mail, Notes
/// or Messages arrives as something people can read and open.
///
/// In-app drop targets accept `TaskDragItem` only (never `String`), so a card dropped on the wrong
/// place can't turn into text.
struct TaskDragItem: Codable, Hashable, Transferable, Sendable {
    var id: String
    var key: String
    var title: String
    var boardId: String?
    var url: URL

    /// "TSK-12 Write the launch brief — https://taskeni.app/b/…/t/…"
    var plainText: String { "\(key) \(title) — \(url.absoluteString)" }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .taskeniTask)
        ProxyRepresentation(exporting: \.url)
        ProxyRepresentation(exporting: \.plainText)
    }
}

extension TaskDragItem {
    /// A board's task, with its link on the current server.
    @MainActor
    init(_ task: BoardTask, boardId: String) {
        self.init(id: task.id, key: task.key, title: task.title, boardId: boardId,
                  url: AppState.shared.taskURL(boardId, task.id))
    }

    /// Several tasks as one block of text (one per line), for ⌘C of a selection.
    static func text(_ items: [TaskDragItem]) -> String { items.map(\.plainText).joined(separator: "\n") }
}
