import Foundation
import TaskeniKit

/// What Team monitoring changes (controller.jsx `nudge`, `setPref('teamWatch')`, PersonPage `reassign`).
extension Engine {
    /// "Nudge": a notification to everyone on the task but me.
    func teamNudge(_ taskId: String, toasts: Toasts) {
        guard let t = state.tasks[taskId] else { return }
        let to = t.strings("assigneeIds").filter { $0 != state.userId }
        guard !to.isEmpty else { return }
        edit { s in for id in to { Engine.notify(&s, id, "nudge", t, "nudged you about") } }
        let names = to.map { id in state.users[id]?.string("name").split(separator: " ").first.map(String.init) ?? "Someone" }
        toasts.push(Toast(tone: .success, title: "Nudged " + names.joined(separator: ", ")))
    }

    /// Hands a task from one person to another, keeping anyone else on it.
    func teamReassign(_ taskId: String, from: String, to: String) {
        guard let t = state.tasks[taskId] else { return }
        setAssignees(taskId, t.strings("assigneeIds").filter { $0 != from && $0 != to } + [to])
    }

    /// The people and boards I pinned (a personal preference).
    var teamWatch: (people: [String], boards: [String]) {
        let w = state.prefs.doc("teamWatch")
        return (w.strings("people"), w.strings("boards"))
    }

    func toggleTeamWatch(person id: String) {
        var w = teamWatch
        if w.people.contains(id) { w.people.removeAll { $0 == id } } else { w.people.append(id) }
        saveTeamWatch(w)
    }

    func toggleTeamWatch(board id: String) {
        var w = teamWatch
        if w.boards.contains(id) { w.boards.removeAll { $0 == id } } else { w.boards.append(id) }
        saveTeamWatch(w)
    }

    private func saveTeamWatch(_ w: (people: [String], boards: [String])) {
        edit { $0.prefs["teamWatch"] = .object(["people": .strings(w.people), "boards": .strings(w.boards)]) }
    }
}
