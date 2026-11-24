import AppKit
import SwiftUI
import TaskeniKit

/// What a paste or a window drop can bring: a Taskeni task (its own type, tried first, so a card
/// never arrives as its text), a link, or plain text.
enum TaskClip: Transferable, Sendable {
    case task(TaskDragItem)
    case url(URL)
    case text(String)

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (t: TaskDragItem) in TaskClip.task(t) })
        ProxyRepresentation(importing: { (u: URL) in TaskClip.url(u) })
        ProxyRepresentation(importing: { (s: String) in TaskClip.text(s) })
    }

    var task: TaskDragItem? { if case .task(let t) = self { t } else { nil } }
}

/// Tasks moving between boards: the boards open in any window (so a card dragged onto a sidebar
/// board leaves its column at once and Undo can put it back), ⌘X's cut tasks, and the moves.
@MainActor
enum BoardTransfer {
    private final class Entry {
        weak var model: BoardModel?
        init(_ model: BoardModel) { self.model = model }
    }

    private static var open: [Entry] = []

    /// A board on screen (`BoardView` registers its model when it appears).
    static func register(_ model: BoardModel) {
        open.removeAll { $0.model == nil || $0.model === model }
        open.append(Entry(model))
    }

    /// The open board that shows these tasks, if any.
    static func model(for boardId: String) -> BoardModel? {
        open.last { $0.model?.boardId == boardId }?.model
    }

    /// Tasks cut with ⌘X: the next ⌘V on any board moves them there.
    static var cut: Set<String> = []

    static func boardName(_ id: String) -> String {
        AppState.shared.home?.boards.first { $0.id == id }?.name ?? String(localized: "the Board")
    }

    /// Moves tasks to another board: to `list`, else to that board's first list. Tasks of an open
    /// board leave it at once, with Undo; others move on the server and their board reloads.
    static func move(_ items: [TaskDragItem], toBoard target: String, list: String? = nil) {
        let items = items.filter { $0.boardId != target }
        guard !items.isEmpty else { return }
        let state = AppState.shared
        Task {
            var listId = list
            if listId == nil { listId = await state.boardDetail(target)?.lists.first?.id }
            guard let listId else {
                state.toast = ToastMessage(text: String(localized: "Couldn't move. \(boardName(target)) has no lists."), isError: true)
                return
            }
            let name = boardName(target)
            var rest: [TaskDragItem] = []
            for (source, group) in Dictionary(grouping: items, by: { $0.boardId ?? "" }) {
                if let m = model(for: source) {
                    let ids = group.map(\.id).filter { m.task($0) != nil }
                    if !ids.isEmpty { m.moveToBoard(ids, list: listId, boardName: name, targetBoard: target) }
                    rest += group.filter { !ids.contains($0.id) }
                } else {
                    rest += group
                }
            }
            guard !rest.isEmpty else { return }
            // Not on screen anywhere: move on the server (no local copy to put back, so no Undo).
            do {
                guard let api = BoardDemoAPI.make() ?? state.session.api() else { throw APIError.missingToken }
                for t in rest { _ = try await api.moveTask(t.key.isEmpty ? t.id : t.key, list: listId, index: nil) }
                state.toast = ToastMessage(text: rest.count == 1 ? String(localized: "Moved to \(name)") : String(localized: "Moved \(rest.count) tasks to \(name)"), icon: "arrow-right")
                for b in Set(rest.compactMap(\.boardId) + [target]) { NotificationCenter.default.post(name: .taskeniBoardChanged, object: b) }
                await state.refreshHome()
            } catch {
                state.toast = ToastMessage(text: "\(String(localized: "Couldn't move")). \(state.message(for: error))", isError: true)
            }
        }
    }

    /// ⌥-drop on a sidebar board: the tasks also show there (in its first list), with Undo.
    static func alsoShow(_ items: [TaskDragItem], onBoard target: String) {
        let items = items.filter { $0.boardId != target }
        guard !items.isEmpty else { return }
        let state = AppState.shared
        Task {
            guard let listId = await state.boardDetail(target)?.lists.first?.id else { return }
            let name = boardName(target)
            for (source, group) in Dictionary(grouping: items, by: { $0.boardId ?? "" }) {
                let ids = group.map(\.id)
                if let m = model(for: source) {
                    m.alsoShow(ids, onBoard: target, list: listId, boardName: name)
                } else {
                    do {
                        try await BoardExtras(boardId: source, state: state).place(ids, onBoard: target, list: listId)
                        state.toast = ToastMessage(text: String(localized: "Also showing on \(name)"), icon: "layout-grid")
                        NotificationCenter.default.post(name: .taskeniBoardChanged, object: target)
                    } catch {
                        state.toast = ToastMessage(text: "\(String(localized: "Couldn't show it there")). \(state.message(for: error))", isError: true)
                    }
                }
            }
        }
    }
}

// MARK: - Copy, cut and paste on a board

extension BoardModel {
    /// The tasks ⌘C and ⌘X take: the selection, else the focused card.
    var clipboardItems: [TaskDragItem] {
        targets.compactMap(task).filter { !$0.id.hasPrefix("pending-") }.map { TaskDragItem($0, boardId: boardId) }
    }

    /// The list a paste lands in: the focused card's, else the open composer's, else the first.
    var pasteList: String? {
        focused.flatMap { task($0)?.listId } ?? composerList ?? lists.first?.id
    }

    /// ⌘V: text lines become new tasks in the focused list; cut tasks move here; copied tasks are
    /// duplicated here (a copy of this board's task keeps its people, dates and labels).
    func paste(_ clips: [TaskClip]) {
        guard let list = pasteList else { return }
        var lines: [String] = []
        var tasks: [TaskDragItem] = []
        for clip in clips {
            switch clip {
            case .task(let t): tasks.append(t)
            case .url(let u): if !u.isFileURL { lines.append(u.absoluteString) }
            case .text(let s): lines += s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            }
        }
        let cut = tasks.filter { BoardTransfer.cut.contains($0.id) }
        BoardTransfer.cut.subtract(cut.map(\.id))
        let here = cut.filter { $0.boardId == boardId || $0.boardId == nil }.map(\.id).filter { task($0) != nil }
        if !here.isEmpty { move(here, to: list, reveal: true) }
        let away = cut.filter { $0.boardId != nil && $0.boardId != boardId }
        if !away.isEmpty { BoardTransfer.move(away, toBoard: boardId, list: list) }
        for t in tasks where !cut.contains(t) {
            let source = t.boardId == boardId ? task(t.id) : nil
            duplicate(title: (source?.title ?? t.title) + String(localized: " (copy)"), list: list, from: source)
        }
        for line in lines.prefix(100) { add(String(line.prefix(500)), list: list) }
    }
}

extension View {
    /// ⌘C copies the selected cards (Taskeni's own type, a link and "KEY Title — link" text);
    /// ⌘X marks them for moving; ⌘V pastes tasks or text lines into the focused list.
    func boardClipboard(_ model: BoardModel) -> some View {
        copyable(model.clipboardItems)
            .cuttable(for: TaskDragItem.self) {
                let items = model.clipboardItems
                BoardTransfer.cut = Set(items.map(\.id))
                return items
            }
            .pasteDestination(for: TaskClip.self) { model.paste($0) }
    }
}
