import Foundation

/// What a task row or card shows (controller.jsx `cardVM`): names resolved, due label and status,
/// counts. Built from the store on demand.
struct TaskVM: Identifiable, Equatable {
    struct Person: Equatable { let id: String; let name: String; let avatar: String?; let color: String? }
    struct Label: Equatable { let id: String; let name: String; let tone: String? }

    let id: String
    let key: String
    let title: String
    let done: Bool
    let boardId: String
    let boardName: String
    let listId: String
    let listName: String
    let labels: [Label]
    let assignees: [Person]
    let priority: TKPriority?
    let dueDate: String?
    let due: String?
    let dueStatus: String
    let comments: Int
    let attachments: Int
    let checklist: String?
    let chips: [(icon: String, text: String)]

    static func == (a: TaskVM, b: TaskVM) -> Bool {
        a.id == b.id && a.title == b.title && a.done == b.done && a.due == b.due && a.dueStatus == b.dueStatus
            && a.labels == b.labels && a.assignees == b.assignees && a.priority == b.priority && a.comments == b.comments
            && a.attachments == b.attachments && a.checklist == b.checklist && a.listName == b.listName && a.boardName == b.boardName
    }

    init(_ t: Doc, in s: AppState, today: String = T.todayISO()) {
        id = t.id
        key = t.string("key")
        title = t.string("title")
        done = t.bool("done")
        boardId = t.string("boardId")
        let board = s.boards[boardId] ?? [:]
        boardName = board.string("name")
        listId = t.string("listId")
        listName = s.lists[listId]?.string("name") ?? ""
        let boardLabels = Dictionary(board.docs("labels").map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        labels = t.strings("labelIds").compactMap { id in
            boardLabels[id].map { Label(id: id, name: $0.string("name"), tone: $0.str("tone")) }
        }
        assignees = t.strings("assigneeIds").compactMap { id in
            s.users[id].map { Person(id: id, name: $0.string("name"), avatar: $0.str("avatar"), color: $0.str("color")) }
        }
        let p = TKPriority(t.str("priority"))
        priority = p == .none ? nil : p
        dueDate = t.str("dueDate")
        due = dueDate.map { T.dueLabel($0, today: today) }
        dueStatus = T.dueStatus(dueDate, today: today, done: done)
        comments = s.comments[id]?.count ?? 0
        attachments = t.docs("attachments").count
        let items = t.docs("checklists").flatMap { $0.docs("items") }
        checklist = items.isEmpty ? nil : "\(items.filter { $0.bool("done") }.count)/\(items.count)"
        var chips: [(String, String)] = []
        if let until = t.str("snoozedUntil"), until > today { chips.append(("moon", "Until " + T.fmtShort(until))) }
        let also = s.placements.values.filter { $0.string("taskId") == t.id }.compactMap { s.boards[$0.string("boardId")] }
            .filter { !$0.bool("archived") }
        if also.count == 1 { chips.append(("columns-3", "Also on " + also[0].string("name"))) }
        else if also.count > 1 { chips.append(("columns-3", "Also on \(also.count) boards")) }
        self.chips = chips
    }

    /// The web path that opens the task (its board under it).
    var path: String { "/b/\(boardId)/t/\(id)" }
}
