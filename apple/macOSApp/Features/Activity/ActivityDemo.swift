#if DEBUG
import Foundation
import TaskeniKit

/// The sample workspace's updates (`--demo-data`, Debug only): moves, finishes, comments, due
/// dates and a burst, over the last two weeks, and a Keni AI recap. Used only when
/// `AppState.shared.isDemo`.
@MainActor
enum ActivityDemo {
    static func prepare(_ store: ActivityStore) {
        TeamDemo.seedPeople()
        guard store.entries.isEmpty else { return }
        let now = Date().timeIntervalSince1970 * 1000
        let min = 60_000.0, hour = 3_600_000.0, day = 86_400_000.0
        func stub(_ id: String, _ key: String, _ title: String, _ board: String, _ who: [String], followers: [String] = ["u_priya"]) -> ActivityStore.TaskStub {
            ActivityStore.TaskStub(id: id, key: key, title: title, boardId: board, assigneeIds: who, followers: followers)
        }
        let brief = stub("t3", "TSK-12", "Write the launch brief", "b_marketing", ["u_priya", "u_marco"])
        let tour = stub("t6", "TSK-20", "Record the product tour", "b_marketing", ["u_dana"])
        let pricing = stub("t4", "TSK-15", "Review pricing page copy", "b_website", ["u_amara"], followers: [])
        let signup = stub("t15", "TSK-40", "Fix signup form validation", "b_website", ["u_jun"])
        let venue = stub("t2", "TSK-11", "Reply to the venue about catering", "b_operations", ["u_priya"])
        let hero = stub("t23", "TSK-38", "Homepage hero, round one", "b_website", ["u_jun"], followers: [])
        let invoices = stub("t1", "TSK-9", "Send October invoices", "b_operations", ["u_priya"])
        let notes = stub("t7", "TSK-21", "Draft September product notes", "b_marketing", ["u_amara"])
        let p = ActivityStore.parse
        var e: [ActivityStore.Entry] = [
            ActivityStore.Entry(id: "c1", at: now - 9 * min, userId: "u_marco", task: brief, kind: "comment", body: "I added the channel list. @Priya can you check the dates?"),
            p("a1", now - 40 * min, "u_jun", signup, "moved this from To do to In progress"),
            p("a2", now - 48 * min, "u_jun", signup, "moved the due date to Nov 24"),
            p("a3", now - 55 * min, "u_jun", signup, "assigned Jun Wei"),
            p("a4", now - 2 * hour, "u_amara", pricing, "moved this from In progress to Review"),
            p("a5", now - 3 * hour, "u_priya", invoices, "created this task"),
            p("a6", now - day - 2 * hour, "u_jun", hero, "completed this task by moving it to Done"),
            ActivityStore.Entry(id: "c2", at: now - day - 3 * hour, userId: "u_dana", task: tour, kind: "comment", body: "Waiting on the brief before I can script this. Should be quick once it's in."),
            p("a7", now - day - 5 * hour, "u_priya", venue, "moved the due date to Nov 20"),
            p("a8", now - 2 * day - hour, "u_marco", brief, "moved this from To do to In progress"),
            p("a9", now - 2 * day - 4 * hour, "u_amara", notes, "created this task"),
            p("a10", now - 3 * day, "u_priya", venue, "marked this complete"),
            p("a11", now - 3 * day - hour, "u_priya", venue, "reopened this task"),
            p("a12", now - 4 * day, "u_dana", tour, "assigned Dana Fisk"),
            ActivityStore.Entry(id: "c3", at: now - 5 * day, userId: "u_priya", task: pricing, kind: "comment", body: "Looks good to me. Ship it."),
            p("a13", now - 6 * day, "u_marco", brief, "moved the due date to Nov 21"),
            p("a14", now - 8 * day, "u_jun", hero, "moved this from To do to In progress"),
        ]
        e.removeAll { $0.at < Calendar.current.startOfDay(for: .now).timeIntervalSince1970 * 1000 - 40 * day }
        store.demoLoad(e, keniOn: true)
    }

    static func summarise(_ store: ActivityStore, scope: String) async {
        store.demoRecapBusy(true)
        try? await Task.sleep(for: .seconds(1.2))
        store.recap = ActivityStore.Recap(points: [
            .init(text: "Jun picked up the signup form fix and moved its due date to next week.", refs: ["t15"]),
            .init(text: "The launch brief is in progress; Marco asked you to check the dates, and the product tour is waiting on it.", refs: ["t3", "t6"]),
            .init(text: "Pricing page copy is ready for review.", refs: ["t4"]),
        ], scope: scope)
        store.demoRecapBusy(false)
        Haptics.success()
    }
}
#endif
