#if DEBUG
import Foundation
import TaskeniKit

/// The sample workspace's tasks and history for team analytics (`--demo-data`, Debug only).
/// Used only when `AppState.shared.isDemo`.
@MainActor
enum AnalyticsDemo {
    static func prepare(_ store: AnalyticsStore) {
        TeamDemo.seedPeople()
        let day = AClock.day
        let now = Date().timeIntervalSince1970 * 1000
        let today = AppState.shared.today
        let boards = TeamDemo.boards.map { b in
            AData.Board(id: b.id, name: b.name, icon: b.icon, color: b.color, archived: false,
                        listOrder: ["\(b.id)_todo", "\(b.id)_doing", "\(b.id)_review", "\(b.id)_done"], labels: ["Launch", "Design", "Copy"])
        }
        let lists = boards.flatMap { b in
            [("todo", "To do"), ("doing", "In progress"), ("review", "Review"), ("done", "Done")].enumerated().map { i, l in
                AData.List(id: "\(b.id)_\(l.0)", boardId: b.id, name: l.1, order: Double(i), archived: false)
            }
        }
        let people = TeamDemo.people.map(\.id)
        let words = ["Draft", "Review", "Plan", "Polish", "Schedule", "Approve", "Research", "Outline", "Test", "Ship", "Update", "Share"]
        let things = ["launch email", "pricing page", "webinar deck", "customer survey", "blog post", "press release", "onboarding guide",
                      "social calendar", "case study", "newsletter", "landing page", "product video", "partner brief", "FAQ", "release notes"]
        let priorities = ["none", "low", "medium", "high", "urgent", "medium", "none"]
        var tasks: [AData.Task] = []
        var activity: [AData.Activity] = []
        for i in 0..<64 {
            let board = boards[i % 3]
            let done = i % 5 < 3
            let created = now - Double(4 + (i * 7) % 60) * day
            let completed: Double? = done ? min(now - 3_600_000, created + Double(1 + (i * 3) % 12) * day) : nil
            let open = !done
            let list = done ? "done" : (i % 4 == 0 ? "todo" : i % 4 == 1 ? "review" : "doing")
            let dueOffset = (i * 5) % 30 - 12
            let due: String? = i % 6 == 5 ? nil : DueText.add(dueOffset, to: today)
            let who: [String] = i % 9 == 8 ? [] : [people[(i * 3) % people.count]] + (i % 7 == 0 ? [people[(i + 2) % people.count]] : [])
            let t = AData.Task(id: "at\(i)", key: "TSK-\(100 + i)", title: "\(words[i % words.count]) the \(things[(i / words.count + i) % things.count])",
                               boardId: board.id, listId: "\(board.id)_\(list)", assigneeIds: who, priority: priorities[i % priorities.count],
                               dueDate: due, done: done, completedAt: completed, createdAt: created, updatedAt: completed ?? (now - Double(i % 11) * day),
                               archived: false)
            tasks.append(t)
            let actor = who.first ?? "u_priya"
            activity.append(AData.Activity(taskId: t.id, userId: "u_priya", text: "created this task", at: created))
            if list != "todo" {
                let moved = open ? now - Double((i % 12) + 1) * day : created + day / 2
                activity.append(AData.Activity(taskId: t.id, userId: actor, text: "moved this from To do to In progress", at: moved))
            }
            if i % 8 == 3 { activity.append(AData.Activity(taskId: t.id, userId: actor, text: "reopened this task", at: now - Double(i % 20 + 1) * day)) }
            if i % 7 == 2, let due {
                activity.append(AData.Activity(taskId: t.id, userId: actor, text: "set the due date to \(due)", at: created + day))
                activity.append(AData.Activity(taskId: t.id, userId: actor, text: "moved the due date to \(due)", at: now - Double(i % 9 + 1) * day))
            }
        }
        let comments = [
            AData.Comment(taskId: "at1", authorId: "u_marco", body: "@Dana can you check the numbers before Friday?", createdAt: now - 4 * day),
            AData.Comment(taskId: "at6", authorId: "u_priya", body: "@Dana the venue needs an answer today.", createdAt: now - 3 * day),
            AData.Comment(taskId: "at11", authorId: "u_amara", body: "@Jun is the signup fix in staging yet?", createdAt: now - 6 * day),
            AData.Comment(taskId: "at16", authorId: "u_jun", body: "Looks good to me.", createdAt: now - 2 * day),
        ]
        store.demoLoad(boards: boards, lists: lists, tasks: tasks, activity: activity, comments: comments)
    }
}
#endif
