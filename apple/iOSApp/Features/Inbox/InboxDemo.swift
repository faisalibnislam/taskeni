import Foundation
import TaskeniKit

#if DEBUG
/// `--demo-data` only: gives the sample Inbox a comment to like, a reminder, a bookmark and an
/// archived card, so every part of a card shows in screenshots and tests.
@MainActor
enum InboxDemo {
    private static var done = false

    static func enrich() {
        let state = AppState.shared
        guard state.isDemo, !done, var box = state.inbox else { return }
        done = true
        let now = Date().timeIntervalSince1970 * 1000
        let today = state.today
        for i in box.items.indices {
            switch box.items[i].task?.id {
            case "t6":
                box.items[i].task?.mine = true
                box.items[i].task?.list = "To do"
                box.items[i].task?.dueDate = DueText.add(1, to: today)
                box.items[i].task?.assignees = [Person(id: "u_priya", name: "Priya Shah", color: "teal"), Person(id: "u_amara", name: "Amara Cole", color: "lavender")]
            case "t3":
                box.items[i].task?.mine = true
                box.items[i].task?.list = "In progress"
                box.items[i].task?.dueDate = today
                box.items[i].task?.dueTime = "15:00"
                box.items[i].task?.assignees = [Person(id: "u_priya", name: "Priya Shah", color: "teal"), Person(id: "u_marco", name: "Marco Ruiz", color: "blue")]
            case "t5":
                box.items[i].task?.list = "Review"
            default: break
            }
            let boardId = box.items[i].task?.boardId ?? ""
            box.items[i].task?.boardIcon = ["b_marketing": "megaphone", "b_website": "code", "b_operations": "briefcase"][boardId]
            box.items[i].task?.boardColorHex = ["b_marketing": "#FFCBAF", "b_website": "#C1D9FF", "b_operations": "#A8EABD"][boardId]
            switch box.items[i].id {
            case "n1": box.items[i].comment = .init(id: "c1", body: "@Priya can you add the pricing tiers before Thursday's review?", likes: 0)
            case "n3":
                box.items[i].comment = .init(id: "c3", body: "Love the new hero. Could we try the **darker** headline next to the photo?", likes: 2)
                box.items[i].bookmarked = true
            default: break
            }
        }
        box.items.append(NotificationItem(id: "n5", kind: "comment", text: "commented on", at: now - 50 * 3_600_000, read: true,
                                          actor: Person(id: "u_amara", name: "Amara Cole", color: "lavender"),
                                          task: .init(id: "t8", key: "TSK-24", title: "Book venue for team offsite", boardId: "b_operations", board: "Operations", done: false),
                                          archived: true, comment: .init(id: "c5", body: "Booked the loft for the 14th.")))
        box.reminders = [InboxReminder(id: "r1", taskId: "t6", at: now + 20 * 3_600_000)]
        state.inbox = box
    }
}
#endif
