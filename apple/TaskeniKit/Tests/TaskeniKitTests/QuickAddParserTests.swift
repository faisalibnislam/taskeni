import Foundation
import Testing
@testable import TaskeniKit

// Ported from src/shared/quickAdd.test.ts — keep the two in step.
// 2026-10-14 is a Wednesday.
private let ctx = QuickAddContext(
    today: "2026-10-14",
    members: [
        QuickAddMember(id: "u_priya", name: "Priya Shah", email: "priya@airly.studio"),
        QuickAddMember(id: "u_lena", name: "Lena Park", email: "lena.park@airly.studio"),
        QuickAddMember(id: "u_marcus", name: "Marcus Lee", email: "mlee@airly.studio"),
        QuickAddMember(id: "u_sam", name: "Sam Ortiz"),
        QuickAddMember(id: "u_samantha", name: "Samantha Cole"),
    ],
    labels: [
        QuickAddLabel(id: "l_email", name: "Email"),
        QuickAddLabel(id: "l_bug", name: "Bug"),
        QuickAddLabel(id: "l_follow", name: "Follow up"),
        QuickAddLabel(id: "l_design", name: "Design"),
    ]
)

private func run(_ input: String) -> QuickAddResult { QuickAdd.parse(input, context: ctx) }

/// Expected fields; nil members of the struct mean "don't check".
struct Expect: Sendable, CustomTestStringConvertible {
    var input: String
    var title: String?
    var dueDate: String?? = .none
    var dueTime: String?? = .none
    var priority: QuickAddPriority?
    var assignees: [String]?
    var labels: [String]?
    var repeatRule: QuickAddRepeat?? = .none
    var testDescription: String { input }

    func check() {
        let r = run(input)
        if let title { #expect(r.title == title, "title for \(input)") }
        if case .some(let d) = dueDate { #expect(r.dueDate == d, "dueDate for \(input)") }
        if case .some(let t) = dueTime { #expect(r.dueTime == t, "dueTime for \(input)") }
        if let priority { #expect(r.priority == priority, "priority for \(input)") }
        if let assignees { #expect(r.assigneeIds == assignees, "assignees for \(input)") }
        if let labels { #expect(r.labelIds == labels, "labels for \(input)") }
        if case .some(let rr) = repeatRule {
            if let rr {
                #expect(r.repeat?.freq == rr.freq, "repeat freq for \(input)")
                if let w = rr.weekdays { #expect(r.repeat?.weekdays == w, "repeat weekdays for \(input)") }
                if let m = rr.monthDay { #expect(r.repeat?.monthDay == m, "repeat monthDay for \(input)") }
            } else {
                #expect(r.repeat == nil, "no repeat for \(input)")
            }
        }
    }
}

private func E(_ input: String, title: String? = nil, due: String?? = .none, time: String?? = .none, priority: QuickAddPriority? = nil,
               assignees: [String]? = nil, labels: [String]? = nil, repeats: QuickAddRepeat?? = .none) -> Expect {
    Expect(input: input, title: title, dueDate: due, dueTime: time, priority: priority, assignees: assignees, labels: labels, repeatRule: repeats)
}

@Suite("Quick add parser")
struct QuickAddParserTests {
    @Test("dates", arguments: [
        E("Pay invoice today", title: "Pay invoice", due: "2026-10-14", time: .some(nil)),
        E("Pay invoice tomorrow", title: "Pay invoice", due: "2026-10-15"),
        E("Pay invoice tmrw", title: "Pay invoice", due: "2026-10-15"),
        E("Call vendor tonight", title: "Call vendor", due: "2026-10-14", time: "18:00"),
        E("Call vendor tonight at 9pm", title: "Call vendor", due: "2026-10-14", time: "21:00"),
        E("Review what shipped yesterday", title: "Review what shipped yesterday", due: .some(nil)),
        E("Ship it friday", title: "Ship it", due: "2026-10-16"),
        E("Ship it fri", title: "Ship it", due: "2026-10-16"),
        E("Standup wednesday", title: "Standup", due: "2026-10-21"),
        E("Standup mon", title: "Standup", due: "2026-10-19"),
        E("Demo next friday", title: "Demo", due: "2026-10-23"),
        E("Demo next monday", title: "Demo", due: "2026-10-19"),
        E("Demo this friday", title: "Demo", due: "2026-10-16"),
        E("Demo this wednesday", title: "Demo", due: "2026-10-14"),
        E("Renew domain in 3 days", title: "Renew domain", due: "2026-10-17"),
        E("Renew domain in 2 weeks", title: "Renew domain", due: "2026-10-28"),
        E("Renew domain in a week", title: "Renew domain", due: "2026-10-21"),
        E("Renew domain in 1 month", title: "Renew domain", due: "2026-11-14"),
        E("Plan sprint next week", title: "Plan sprint", due: "2026-10-19"),
        E("Close books next month", title: "Close books", due: "2026-11-01"),
        E("Wrap up eow", title: "Wrap up", due: "2026-10-16"),
        E("Wrap up end of week", title: "Wrap up", due: "2026-10-16"),
        E("Invoice end of the month", title: "Invoice", due: "2026-10-31"),
        E("Invoice eom", title: "Invoice", due: "2026-10-31"),
        E("Launch oct 20", title: "Launch", due: "2026-10-20"),
        E("Launch October 20th", title: "Launch", due: "2026-10-20"),
        E("Launch 20 oct", title: "Launch", due: "2026-10-20"),
        E("Launch 10/20", title: "Launch", due: "2026-10-20"),
        E("Launch 2026-10-20", title: "Launch", due: "2026-10-20"),
        E("Launch oct 1", title: "Launch", due: "2027-10-01"),
        E("Launch 10/1", title: "Launch", due: "2027-10-01"),
        E("Launch jan 5 2028", title: "Launch", due: "2028-01-05"),
        E("Board review May 3", title: "Board review", due: "2027-05-03"),
        E("Plan march 5", title: "Plan", due: "2027-03-05"),
        E("Report due friday", title: "Report", due: "2026-10-16"),
        E("Report due by friday", title: "Report", due: "2026-10-16"),
        E("Send deck on oct 20", title: "Send deck", due: "2026-10-20"),
        E("Buy milk tomorrow.", title: "Buy milk.", due: "2026-10-15"),
    ])
    func dates(_ e: Expect) { e.check() }

    @Test("dates: never guess", arguments: [
        E("Email Lena about May", title: "Email Lena about May", due: .some(nil)),
        E("Join the march", title: "Join the march", due: .some(nil)),
        E("Wear sun hat to the offsite", title: "Wear sun hat to the offsite", due: .some(nil)),
        E("Call mom sun", title: "Call mom", due: "2026-10-18"),
        E("Call mom on sun about trip", title: "Call mom about trip", due: "2026-10-18"),
        E("Sat with design to review flows", title: "Sat with design to review flows", due: .some(nil)),
        E("Launch 2026-02-30", title: "Launch 2026-02-30", due: .some(nil)),
        E("Send report on time", title: "Send report on time", due: .some(nil), time: .some(nil)),
        E("Next steps doc", title: "Next steps doc", due: .some(nil)),
        E("Meet at 9 with Lena", title: "Meet at 9 with Lena", time: .some(nil)),
    ])
    func neverGuess(_ e: Expect) { e.check() }

    @Test("times", arguments: [
        E("Sync at 3pm", title: "Sync", due: .some(nil), time: "15:00"),
        E("Sync 3pm", title: "Sync", time: "15:00"),
        E("Sync 3:30 pm", title: "Sync", time: "15:30"),
        E("Sync at 9:05am", title: "Sync", time: "09:05"),
        E("Sync 15:00", title: "Sync", time: "15:00"),
        E("Lunch noon", title: "Lunch", time: "12:00"),
        E("Deploy at midnight", title: "Deploy", due: .some(nil), time: "00:00"),
        E("Deploy 12am", title: "Deploy", time: "00:00"),
        E("Deploy 12pm", title: "Deploy", time: "12:00"),
        E("Submit by 5pm", title: "Submit", time: "17:00"),
        E("Sync tomorrow at 3pm", title: "Sync", due: "2026-10-15", time: "15:00"),
    ])
    func times(_ e: Expect) { e.check() }

    @Test("priority", arguments: [
        E("Fix login !urgent", title: "Fix login", priority: .urgent),
        E("Fix login !high", title: "Fix login", priority: .high),
        E("Fix login !med", title: "Fix login", priority: .medium),
        E("Fix login !medium", title: "Fix login", priority: .medium),
        E("Fix login !low", title: "Fix login", priority: .low),
        E("Fix login !1", title: "Fix login", priority: .urgent),
        E("Fix login !4", title: "Fix login", priority: .low),
        E("Fix login p2", title: "Fix login", priority: .high),
        E("P3 tidy backlog", title: "tidy backlog", priority: .medium),
        E("Fix login !soon", title: "Fix login !soon", priority: QuickAddPriority.none),
        E("Convert mp3 files", title: "Convert mp3 files", priority: QuickAddPriority.none),
    ])
    func priority(_ e: Expect) { e.check() }

    @Test("assignees", arguments: [
        E("Draft brief @lena", title: "Draft brief", assignees: ["u_lena"]),
        E("Draft brief @LENA", title: "Draft brief", assignees: ["u_lena"]),
        E("Draft brief @pri", title: "Draft brief", assignees: ["u_priya"]),
        E("Draft brief @lenapark", title: "Draft brief", assignees: ["u_lena"]),
        E("Draft brief @mlee", title: "Draft brief", assignees: ["u_marcus"]),
        E("Draft brief @lena.park", title: "Draft brief", assignees: ["u_lena"]),
        E("Draft brief @sam", title: "Draft brief", assignees: ["u_sam"]),
        E("Draft brief @sa", title: "Draft brief @sa", assignees: []),
        E("Draft brief @nobody", title: "Draft brief @nobody", assignees: []),
        E("Pair @lena @marcus, then ship", title: "Pair, then ship", assignees: ["u_lena", "u_marcus"]),
        E("Email priya@airly.studio", title: "Email priya@airly.studio", assignees: []),
    ])
    func assignees(_ e: Expect) { e.check() }

    @Test("labels", arguments: [
        E("Triage crash #bug", title: "Triage crash", labels: ["l_bug"]),
        E("Triage crash #BUG #design", title: "Triage crash", labels: ["l_bug", "l_design"]),
        E("Ping client #\"Follow up\"", title: "Ping client", labels: ["l_follow"]),
        E("Ping client #follow-up", title: "Ping client", labels: ["l_follow"]),
        E("Ping client #follow_up today", title: "Ping client", due: "2026-10-14", labels: ["l_follow"]),
        E("Fix #42 crash", title: "Fix #42 crash", labels: []),
        E("Tweet #launchday", title: "Tweet #launchday", labels: []),
        E("Ping #\"Not a label\" now", title: "Ping #\"Not a label\" now", labels: []),
    ])
    func labels(_ e: Expect) { e.check() }

    @Test("repeat", arguments: [
        E("Water plants daily", title: "Water plants", due: "2026-10-14", repeats: .init(freq: .daily)),
        E("Water plants every day", title: "Water plants", due: "2026-10-14", repeats: .init(freq: .daily)),
        E("Check inbox every weekday", title: "Check inbox", due: "2026-10-14", repeats: .init(freq: .weekdays)),
        E("Check inbox weekdays", title: "Check inbox", repeats: .init(freq: .weekdays)),
        E("1:1 every monday", title: "1:1", due: "2026-10-19", repeats: .init(freq: .weekly, weekdays: [1])),
        E("every mon and thu at 9am standup", title: "standup", due: "2026-10-15", time: "09:00", repeats: .init(freq: .weekly, weekdays: [1, 4])),
        E("Gym every mon, wed, fri", title: "Gym", due: "2026-10-14", repeats: .init(freq: .weekly, weekdays: [1, 3, 5])),
        E("Family call every sun", title: "Family call", due: "2026-10-18", repeats: .init(freq: .weekly, weekdays: [0])),
        E("Retro weekly", title: "Retro", due: "2026-10-14", repeats: .init(freq: .weekly, weekdays: [3])),
        E("Retro weekly on friday", title: "Retro", due: "2026-10-16", repeats: .init(freq: .weekly, weekdays: [5])),
        E("Payroll monthly", title: "Payroll", due: "2026-10-14", repeats: .init(freq: .monthly, monthDay: 14)),
        E("Payroll every month", title: "Payroll", repeats: .init(freq: .monthly, monthDay: 14)),
        E("Rent every month on the 15th", title: "Rent", due: "2026-10-15", repeats: .init(freq: .monthly, monthDay: 15)),
        E("Rent every month on the 1st", title: "Rent", due: "2026-11-01", repeats: .init(freq: .monthly, monthDay: 1)),
        E("Close every month on the 31st", title: "Close", due: "2026-10-31", repeats: .init(freq: .monthly, monthDay: 31)),
        E("Write report daily starting oct 20", title: "Write report starting", due: "2026-10-20", repeats: .init(freq: .daily)),
        E("Do it every time", title: "Do it every time", repeats: .some(nil)),
    ])
    func repeats(_ e: Expect) { e.check() }

    @Test func allFourFields() {
        let r = run("Review launch email tomorrow @lena #email !high")
        #expect(r.title == "Review launch email")
        #expect(r.assigneeIds == ["u_lena"])
        #expect(r.labelIds == ["l_email"])
        #expect(r.priority == .high)
        #expect(r.dueDate == "2026-10-15")
        #expect(r.dueTime == nil)
        #expect(r.repeat == nil)
    }

    @Test func firstDateWins() {
        let r = run("Move sync from friday to monday")
        #expect(r.title == "Move sync from to monday")
        #expect(r.dueDate == "2026-10-16")
    }

    @Test func allTokenInputKeepsOriginal() {
        let r = run("  tomorrow !high  ")
        #expect(r.title == "tomorrow !high")
        #expect(r.dueDate == "2026-10-15")
        #expect(r.priority == .high)
    }

    @Test func punctuationSeams() {
        let a = run("Call Lena, at 3pm, re budget")
        #expect(a.title == "Call Lena, re budget")
        #expect(a.dueTime == "15:00")
        let b = run("Wait! check logs, tomorrow")
        #expect(b.title == "Wait! check logs")
        #expect(b.dueDate == "2026-10-15")
    }

    @Test func plainText() {
        let r = run("  Write   the   spec ")
        #expect(r.title == "Write the spec")
        #expect(r.dueDate == nil)
        #expect(r.priority == QuickAddPriority.none)
    }

    @Test func tokenRanges() {
        let input = "Review launch email tomorrow @lena #email !high"
        let tokens = run(input).tokens
        let ns = input as NSString
        #expect(tokens.map { $0.kind } == [.date, .assignee, .label, .priority])
        #expect(tokens.map { ns.substring(with: NSRange(location: $0.start, length: $0.end - $0.start)) } == ["tomorrow", "@lena", "#email", "!high"])
        #expect(tokens.map(\.value) == ["2026-10-15", "u_lena", "l_email", "high"])
        #expect(tokens.map(\.display) == ["Tomorrow", "Lena Park", "Email", "High"])
    }

    @Test func prefixWordsAbsorbed() {
        let input = "Report due by oct 20 at 3:30 pm"
        let tokens = run(input).tokens
        let ns = input as NSString
        #expect(tokens.map { ns.substring(with: NSRange(location: $0.start, length: $0.end - $0.start)) } == ["due by oct 20", "at 3:30 pm"])
        #expect(tokens.map(\.display) == ["Tue, Oct 20", "3:30 PM"])
    }

    @Test func quotedLabelsAndRepeatTokens() {
        let tokens = run("#\"Follow up\" every mon and thu").tokens
        #expect(tokens == [
            QuickAddToken(start: 0, end: 12, kind: .label, value: "l_follow", display: "Follow up"),
            QuickAddToken(start: 13, end: 30, kind: .repeat, value: "weekly:1,4", display: "Every Mon & Thu"),
        ])
    }

    @Test func tokensSorted() {
        #expect(run("Plan #\"Follow up\" daily").tokens.map(\.kind) == [.label, .repeat])
    }

    // MARK: native additions

    @Test func looseModePassesReferencesThrough() {
        let r = QuickAdd.parse("Write brief tomorrow !high #design @priya", context: QuickAddContext(today: "2026-10-14"))
        #expect(r.title == "Write brief")
        #expect(r.assigneeIds == ["priya"])
        #expect(r.labelIds == ["design"])
        #expect(r.priority == .high)
        #expect(r.dueDate == "2026-10-15")
    }

    @Test func looseModeKeepsIssueNumbersAndEmails() {
        let r = QuickAdd.parse("Fix #42 for priya@airly.studio", context: QuickAddContext(today: "2026-10-14"))
        #expect(r.title == "Fix #42 for priya@airly.studio")
        #expect(r.labelIds.isEmpty)
        #expect(r.assigneeIds.isEmpty)
    }

    @Test func dayMath() {
        #expect(DayMath.toDays("1970-01-01") == 0)
        #expect(DayMath.fromDays(DayMath.toDays("2028-02-29")) == "2028-02-29")
        #expect(DayMath.weekdayOf("2026-10-14") == 3)
        #expect(DayMath.addDays("2026-12-31", 1) == "2027-01-01")
        #expect(DayMath.addMonths("2026-01-31", 1) == "2026-02-28")
        #expect(DayMath.addMonths("2026-01-15", -2) == "2025-11-15")
    }

    @Test func newTaskFromParsed() throws {
        let parsed = QuickAdd.parse("Write brief tomorrow !high #design @priya", context: QuickAddContext(today: "2026-10-14"))
        let body = NewTask(parsed: parsed, board: "b_1")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        #expect(json?["title"] as? String == "Write brief")
        #expect(json?["board"] as? String == "b_1")
        #expect(json?["due_date"] as? String == "2026-10-15")
        #expect(json?["priority"] as? String == "high")
        #expect(json?["labels"] as? [String] == ["design"])
        #expect(json?["assignees"] as? [String] == ["priya"])
        #expect(json?["due_time"] == nil)
    }
}
