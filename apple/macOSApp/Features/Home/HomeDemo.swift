import Foundation
import TaskeniKit

/// Home's cards about your own work, from the server or (Debug, `--demo-data`) sample data, which
/// the engine's demo mode doesn't provide.
@MainActor
enum HomeMine {
    static var data: MyHomeData? {
        if let d = MyHomeStore.shared.data { return d }
        #if DEBUG
        if AppState.shared.isDemo { return HomeDemo.myHome }
        #endif
        return nil
    }

    static var record: TeamScreen.Record? {
        if let r = MyHomeStore.shared.record { return r }
        #if DEBUG
        if AppState.shared.isDemo { return HomeDemo.record }
        #endif
        return nil
    }
}

#if DEBUG
/// Sample "my home" data for `--demo-data`, shaped like GET /home/mine.
@MainActor
enum HomeDemo {
    static let myHome: MyHomeData? = {
        let today = AppState.shared.today
        let day = { (n: Int) in DueText.add(n, to: today) }
        let now = Date().timeIntervalSince1970 * 1000
        func row(_ id: String, _ key: String, _ title: String, _ board: String, _ due: String?, done: Bool = false, completed: Double? = nil, who: [String] = ["u_priya"], list: String = "In progress", priority: String = "none") -> String {
            let b = board.lowercased()
            let color = ["marketing": "#FFCBAF", "website": "#C1D9FF", "operations": "#A8EABD"][b] ?? "#C1D9FF"
            let icon = ["marketing": "megaphone", "website": "code", "operations": "briefcase"][b] ?? "columns-3"
            return """
            {"id":"\(id)","key":"\(key)","title":"\(title)","board_id":"b_\(b)","board":"\(board)","list":"\(list)","due_date":\(due.map { "\"\($0)\"" } ?? "null"),"due_time":null,"done":\(done),"completed_at":\(completed.map { String($0) } ?? "null"),"updated_at":\(now - 3_600_000),"assignee_ids":\(who.map { "\"\($0)\"" }),"priority":"\(priority)","board_icon":"\(icon)","board_color_hex":"\(color)"}
            """
        }
        var week: [String] = []
        let counts = [3, 1, 0, 2, 1, 0, 1]
        let titles = ["Write the launch brief", "Review pricing page copy", "Approve homepage hero, round two", "Record the product tour", "Draft September product notes", "Book venue for team offsite", "Press kit screenshots"]
        for i in 0..<7 {
            let iso = day(i)
            let wd = Calendar(identifier: .gregorian).component(.weekday, from: DueText.date(iso) ?? .now)
            let tasks = (0..<counts[i]).map { j in row("w\(i)\(j)", "TSK-\(40 + i * 3 + j)", titles[(i + j) % titles.count], ["Marketing", "Website", "Operations"][(i + j) % 3], iso) }
            week.append(#"{"iso":"\#(iso)","weekend":\#(wd == 1 || wd == 7),"tasks":[\#(tasks.joined(separator: ","))]}"#)
        }
        let doneRows = [row("d1", "TSK-3", "Ship the onboarding emails", "Marketing", day(-3), done: true, completed: now - 20 * 3_600_000),
                        row("d2", "TSK-5", "Fix the footer links", "Website", day(-1), done: true, completed: now - 44 * 3_600_000),
                        row("d3", "TSK-7", "Renew the office lease", "Operations", day(-2), done: true, completed: now - 70 * 3_600_000)]
        let json = """
        {"week":[\(week.joined(separator: ","))],
         "overdue":[\(row("o1", "TSK-9", "Send October invoices", "Operations", day(-2), priority: "high")),\(row("o2", "TSK-11", "Reply to the venue about catering", "Operations", day(-1)))],
         "blocking":[{"task":\(row("b1", "TSK-12", "Write the launch brief", "Marketing", today, priority: "urgent")),"waiting":[\(row("b2", "TSK-20", "Record the product tour", "Marketing", day(1), who: ["u_amara"])),\(row("b3", "TSK-22", "Launch email", "Marketing", day(2), who: ["u_marco"]))]}],
         "review":[\(row("r1", "TSK-18", "Homepage hero copy", "Website", day(2), who: ["u_jun"], list: "Review"))],
         "done":{"weeks":[{"from":0,"n":4},{"from":0,"n":6},{"from":0,"n":3},{"from":0,"n":7},{"from":0,"n":5},{"from":0,"n":8},{"from":0,"n":4},{"from":0,"n":6}],"tasks":[\(doneRows.joined(separator: ","))],"count":6,"usual":5},
         "time":{"days":[\((0..<7).map { i in #"{"iso":"\#(day(i - 6))","min":\#([45, 120, 0, 90, 30, 0, 75][i])}"# }.joined(separator: ","))],"total":360,"boards":[{"id":"b_marketing","name":"Marketing","icon":"megaphone","color_hex":"#FFCBAF","min":200},{"id":"b_website","name":"Website","icon":"code","color_hex":"#C1D9FF","min":110},{"id":"b_operations","name":"Operations","icon":"briefcase","color_hex":"#A8EABD","min":50}],"est":600,"logged":540,"est_n":4},
         "boards":[{"id":"b_marketing","name":"Marketing","icon":"megaphone","color_hex":"#FFCBAF","status":"attention","open":12,"mine_open":5,"mine_overdue":0},{"id":"b_website","name":"Website","icon":"code","color_hex":"#C1D9FF","status":"good","open":8,"mine_open":3,"mine_overdue":0},{"id":"b_operations","name":"Operations","icon":"briefcase","color_hex":"#A8EABD","status":"risk","open":6,"mine_open":3,"mine_overdue":2}],
         "following":[{"id":"f1","focus":"","text":"moved it to Review","at":\(now - 40 * 60_000),"who":{"id":"u_jun","name":"Jun Wei","color":"amber"},"task":\(row("f1t", "TSK-18", "Homepage hero copy", "Website", day(2), who: ["u_jun"]))},{"id":"f2","focus":"","text":"commented","at":\(now - 5 * 3_600_000),"who":{"id":"u_marco","name":"Marco Ruiz","color":"blue"},"task":\(row("f2t", "TSK-22", "Launch email", "Marketing", day(2), who: ["u_marco"]))}]}
        """
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        return try? dec.decode(MyHomeData.self, from: Data(json.utf8))
    }()

    static let record: TeamScreen.Record? = {
        let json = #"{"user_id":"u_priya","band":"track","reason":"83% on time · 2 overdue now","rate":0.83,"due":18,"on_time":15,"late":1,"missed":0,"overdue_now":2,"open":11,"done":16,"estimated":600,"logged":540}"#
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        return try? dec.decode(TeamScreen.Record.self, from: Data(json.utf8))
    }()
}
#endif
