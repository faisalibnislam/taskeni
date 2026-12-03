import Foundation
import Observation
import TaskeniKit

/// A toast (controller.jsx `pushToast`, src/ds/overlays/Toast.jsx).
struct Toast: Identifiable, Equatable {
    enum Tone { case info, success, warning, error }
    let id = UUID()
    var tone: Tone = .info
    var title: String
    var description: String?
    var actionLabel: String?
    var action: (() -> Void)?

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

@MainActor
@Observable
final class Toasts {
    private(set) var items: [Toast] = []

    func push(_ t: Toast) {
        items.append(t)
        let id = t.id
        Task { try? await Task.sleep(for: .seconds(t.action == nil ? 4 : 7)); self.dismiss(id) }
    }

    func dismiss(_ id: UUID) { items.removeAll { $0.id == id } }
}

/// The web controller's task commands, ported (controller.jsx). Each changes the store like the
/// web does and goes through `Engine.edit`, so ops, history lines and toasts match.
extension Engine {
    /// `logAct`: a history line on the task, by me, now.
    static func logAct(_ s: inout AppState, _ taskId: String, _ text: String) {
        s.activity[taskId, default: []].append(["id": .string(UID.make("a")), "userId": .string(s.userId), "text": .string(text), "at": .nowMs])
    }

    /// Cards in a column, in order (`columnCards`).
    static func columnCards(_ s: AppState, _ listId: String) -> [Doc] {
        s.tasks.values.filter { $0.str("listId") == listId && !$0.bool("archived") }
            .sorted { ($0.num("order") ?? 0) < ($1.num("order") ?? 0) }
    }

    func toggleDone(_ id: String, toasts: Toasts? = nil) {
        var moved: String?
        edit { s in
            guard var t = s.tasks[id] else { return }
            let board = s.boards[t.string("boardId")] ?? [:]
            if !t.bool("done") {
                t["done"] = true
                t["completedAt"] = .nowMs
                s.tasks[id] = t
                Engine.logAct(&s, id, "marked this complete")
                if let to = board.str("completionListId"), let list = s.lists[to], t.str("listId") != to {
                    t["listId"] = .string(to)
                    t["order"] = .num(Engine.columnCards(s, to).count)
                    s.tasks[id] = t
                    Engine.logAct(&s, id, "moved this to " + list.string("name"))
                    moved = list.string("name")
                }
            } else {
                t["done"] = false
                t["completedAt"] = .null
                s.tasks[id] = t
                Engine.logAct(&s, id, "reopened this task")
            }
        }
        if let moved {
            toasts?.push(Toast(tone: .success, title: "Completed and moved to " + moved,
                               description: moved + " is this board’s completion list."))
        }
    }
}
