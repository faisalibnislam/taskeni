import Foundation
import TaskeniKit

/// Lists on a board (controller.jsx "lists"), and the swimlane choice.
extension Engine {
    func addList(board: String, name: String) {
        edit { s in
            guard let b = s.boards[board] else { return }
            let id = UID.make("l"), order = b.strings("listOrder")
            s.lists[id] = ["id": .string(id), "boardId": .string(board), "name": .string(name), "order": .num(order.count), "archived": false]
            s.boards[board]?["listOrder"] = .strings(order + [id])
        }
    }

    func renameList(_ id: String, _ name: String) { edit { s in s.lists[id]?["name"] = .string(name) } }

    func patchList(_ id: String, _ fields: Doc) { edit { s in for (k, v) in fields { s.lists[id]?[k] = v } } }

    /// One place left or right (`moveList`).
    func moveList(_ id: String, by delta: Int) {
        edit { s in
            guard let board = s.lists[id]?.str("boardId"), var order = s.boards[board]?.strings("listOrder"),
                  let i = order.firstIndex(of: id), order.indices.contains(i + delta) else { return }
            order.remove(at: i)
            order.insert(id, at: i + delta)
            s.boards[board]?["listOrder"] = .strings(order)
        }
    }

    /// A list dropped on another takes its place: before it when dragged left, after it when dragged
    /// right. (The web always puts it before, so there a list can't move one place right.)
    static func listOrder(_ order: [String], moving id: String, onto target: String) -> [String] {
        guard let from = order.firstIndex(of: id), let to = order.firstIndex(of: target), from != to else { return order }
        var out = order
        out.remove(at: from)
        out.insert(id, at: to)
        return out
    }

    /// `dropListBefore`.
    func dropList(_ id: String, before target: String, toasts: Toasts? = nil) {
        guard id != target, let board = state.lists[id]?.str("boardId") else { return }
        edit { s in
            let order = Engine.listOrder(s.boards[board]?.strings("listOrder") ?? [], moving: id, onto: target)
            s.boards[board]?["listOrder"] = .strings(order)
        }
        toasts?.push(Toast(tone: .success, title: (state.lists[id]?.string("name") ?? "List") + " moved"))
    }

    /// `archiveList`: the list and its tasks, with Undo.
    func archiveList(_ id: String, toasts: Toasts? = nil) {
        let place = state.lists[id]?.str("boardId").flatMap { state.boards[$0]?.strings("listOrder").firstIndex(of: id) }
        edit { s in
            guard let board = s.lists[id]?.str("boardId") else { return }
            s.lists[id]?["archived"] = true
            let order = (s.boards[board]?.strings("listOrder") ?? []).filter { $0 != id }
            s.boards[board]?["listOrder"] = .strings(order)
            for (tid, t) in s.tasks where t.str("listId") == id && !t.bool("archived") {
                s.tasks[tid]?["archived"] = true
                s.tasks[tid]?["archivedWithList"] = .string(id)
            }
        }
        toasts?.push(Toast(title: "List archived", actionLabel: "Undo") { [weak self] in
            self?.restoreList(id, at: place)
            toasts?.push(Toast(tone: .success, title: "List restored"))
        })
    }

    /// The list comes back at the end (or where Undo knows it was), with the tasks archived with it.
    func restoreList(_ id: String, at place: Int? = nil) {
        edit { s in
            guard let board = s.lists[id]?.str("boardId") else { return }
            s.lists[id]?["archived"] = false
            var order = (s.boards[board]?.strings("listOrder") ?? []).filter { $0 != id }
            order.insert(id, at: min(place ?? order.count, order.count))
            s.boards[board]?["listOrder"] = .strings(order)
            for (tid, t) in s.tasks where t.str("archivedWithList") == id {
                s.tasks[tid]?["archived"] = false
                s.tasks[tid]?["archivedWithList"] = .null
            }
        }
    }

    /// An archived task goes back to its list, or to the first one when its list is gone.
    func restoreArchivedTask(_ id: String) {
        edit { s in
            guard let t = s.tasks[id] else { return }
            s.tasks[id]?["archived"] = false
            s.tasks[id]?["archivedWithList"] = .null
            if let back = Engine.returnList(s, t) { s.tasks[id]?["listId"] = .string(back.id) }
            s.tasks[id]?["updatedAt"] = .nowMs
            Engine.logAct(&s, id, "restored this task")
        }
    }

    static func returnList(_ s: AppState, _ t: Doc) -> Doc? {
        let order = s.boards[t.string("boardId")]?.strings("listOrder") ?? []
        if let l = s.lists[t.string("listId")], !l.bool("archived"), order.contains(l.id) { return l }
        return order.first.flatMap { s.lists[$0] }
    }

    // MARK: swimlanes

    static func lanePref(_ s: AppState, _ board: String) -> Doc { s.prefs.doc("lanes").doc(board) }

    static func laneBy(_ s: AppState, _ board: Doc?) -> String {
        board.map { BoardLanes.clean(lanePref(s, $0.id).str("by"), $0) } ?? "none"
    }

    func setLanes(board: String, _ patch: Doc) {
        edit { s in
            var all = s.prefs.doc("lanes")
            all[board] = .object(all.doc(board).merging(patch) { $1 })
            s.prefs["lanes"] = .object(all)
        }
    }

    /// `moveTaskToLane`: a card dropped in a lane cell takes the lane's value, then moves.
    func moveTask(_ id: String, to listId: String, lane: String, cell: [String], at index: Int?, toasts: Toasts? = nil, changeList: ((String) -> Void)? = nil) {
        guard let t = state.tasks[id], let list = state.lists[listId], let board = state.boards[list.string("boardId")] else { return }
        let by = Engine.laneBy(state, board)
        let siblings = Engine.boardColumn(state, listId).map(\.id).filter { $0 != id }
        let at = BoardLanes.columnIndex(cell: cell, siblings: siblings, at: index)
        // Labels and fields belong to the task's home board, so a placed card keeps them here.
        let homeOwned = t.str("boardId") != board.id && (by == "label" || by.hasPrefix("field:"))
        if !homeOwned, let patch = BoardLanes.change(t, by: by, to: lane, board) {
            let name = BoardLanes.lanes(by: by, board, tasks: [t], users: state.users).first { $0.key == lane }?.name ?? "other"
            edit { s in
                for (k, v) in patch { s.tasks[id]?[k] = v }
                s.tasks[id]?["updatedAt"] = .nowMs
                Engine.logAct(&s, id, "moved this to the \(name) row")
            }
        }
        moveTask(id, to: listId, index: at, toasts: toasts, changeList: changeList)
    }
}
