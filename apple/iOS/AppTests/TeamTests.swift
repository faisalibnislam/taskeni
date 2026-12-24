import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// Team monitoring's numbers against the web's own, read from the web demo with its clock set to
/// the moment the sample workspace was captured (Oct 19, 2026, 9:16 AM in Dhaka). The web works in
/// the reader's time zone, so those checks only run in the zone they were read in.
@MainActor
struct TeamTests {
    nonisolated static let dhaka = TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: 1_792_400_199)) == 6 * 3600

    /// The sample workspace as captured, not moved to today.
    private func demo(scope: [String] = [], change: (inout AppState) -> Void = { _ in }) throws -> TeamIndex {
        let url = try #require(Bundle.main.url(forResource: "snapshot", withExtension: "json"))
        let snap = try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url))
        let threads = snap["threads"]
        var s = Sync.buildState(ServerParts(boot: snap["boot"], prefs: snap["boot"]["prefs"], core: snap["core"], tasks: snap["tasks"], comments: threads["comments"],
                                            activity: threads["activity"], notes: snap["notes"], votes: .array([]), placements: .array([]), wsId: snap["wsId"].string))
        change(&s)
        return TeamIndex(s, scope: scope, today: "2026-10-19", now: try #require(snap["capturedAt"].double))
    }

    @Test(.enabled(if: dhaka)) func todayMatchesTheWeb() throws {
        let x = try demo()
        #expect(x.standups.since == "Since Friday")
        let dana = try #require(x.standups.rows.first { $0.person.name == "Dana Fisk" })
        #expect(dana.done.count == 8)
        #expect(dana.done.first?.title == "October changelog")
        #expect((dana.dueToday + dana.overdue).count == 3)
        #expect(dana.blocked.map(\.title) == ["Pricing page FAQ"])
        #expect(x.deadlines.days.map(\.tasks.count) == [3, 6, 5, 5, 3, 2, 3, 1, 1, 1, 1, 0, 2, 0])
        #expect(x.deadlines.days.map(\.dow).prefix(3) == ["Mon", "Tue", "Wed"])
        #expect(x.deadlines.overdue.count == 2)
        #expect(x.stuck.blocked.count == 1)
        #expect(x.stuck.review.count == 1)
        #expect(T.relTime(try #require(x.stuck.blocked.first).since, now: x.now) == "4 hours ago")
        #expect(x.missing.unassigned.isEmpty)
        #expect(x.missing.noDue.count == 2)
    }

    @Test(.enabled(if: dhaka)) func boardsMatchTheWeb() throws {
        let x = try demo()
        let rows = x.health.map { [$0.open, $0.overdue.count, $0.doneRecent.count, $0.blocked, $0.review, $0.unassigned] }
        #expect(x.health.map(\.name) == ["Content calendar", "Customer support", "Design studio", "Hiring pipeline", "Marketing campaigns", "Product launch"])
        #expect(rows == [[15, 1, 10, 1, 0, 0], [5, 1, 4, 0, 0, 0], [4, 0, 5, 0, 1, 0], [5, 0, 4, 0, 0, 0], [4, 0, 5, 0, 0, 0], [6, 0, 5, 0, 0, 0]])
        #expect(x.health.map(\.status.label) == ["Needs attention", "Needs attention", "On track", "On track", "On track", "On track"])
        let grid = x.grid.rows.teamSorted { Double($1.open - $0.open) }
        #expect(grid.map(\.person.name) == ["Dana Fisk", "Marco Rossi", "Priya Nair", "Omar Haddad", "Amara Okafor", "Jun Watanabe", "Leo Park", "Sofia Alvarez"])
        #expect(grid.map(\.open) == [10, 10, 9, 6, 5, 4, 4, 4])
        #expect(x.grid.boards.map { grid[0].cells[$0.id]?.tasks.count ?? 0 } == [5, 1, 1, 1, 1, 1])
        #expect(x.grid.boards.map { grid[1].cells[$0.id]?.tasks.count ?? 0 } == [2, 0, 4, 1, 1, 2])
    }

    @Test(.enabled(if: dhaka)) func insightsMatchTheWeb() throws {
        let x = try demo()
        let g = TeamGlance(x)
        #expect([g.done.count, g.slipped.count, g.started.count, g.created.count] == [8, 0, 0, 0] as [Int])
        #expect(g.rows.map { [$0.week.done.count, $0.total, $0.percent] } == [[2, 27, 44], [2, 15, 67], [1, 13, 69], [1, 12, 58], [1, 12, 67], [1, 15, 60]])
        #expect(g.rows.map { [$0.done[13], $0.open[13], $0.overdue[13]] } == [[12, 15, 1], [10, 5, 1], [9, 4, 0], [7, 5, 0], [8, 4, 0], [9, 6, 0]])

        let b = TeamBreakdown(x)
        #expect([b.total, b.donePercent, b.live.count] == [94, 59, 39] as [Int])
        #expect([b.overdue, b.soon, b.later, b.undated].map(\.count) == [2, 28, 6, 3])
        #expect([b.urgent, b.high, b.medium, b.low].map(\.count) == [4, 12, 17, 6])

        let p = TeamPace(x)
        #expect(p.weeks.map(\.done.count) == [0, 0, 0, 0, 11, 11, 11, 22])
        #expect(p.weeks[0].week.label == "Aug 25" && p.weeks[4].week.label == "Sep 22")
        #expect(p.diff == 17)
        #expect(TeamMath.days(p.cycle) == "7.5 days")
        #expect([p.created14, p.done14, p.backlog] == [39, 33, 6] as [Int])
        #expect(p.stuck.count == 29)
        #expect(p.stuck.prefix(4).map(\.key) == ["TSK-272", "TSK-288", "TSK-310", "TSK-296"])
        #expect(TeamMath.days(TeamPace.idle(p.stuck[0], x)) == "24 days")
        #expect(TeamMath.days(p.medianAge) == "14 days")
        #expect(p.rate == 47)
        #expect(p.groups(byPerson: false).prefix(4).map { "\($0.name) \($0.onTime)/\($0.tasks.count) \($0.rate)" }
            == ["Content calendar 3/10 30", "Marketing campaigns 3/8 38", "Hiring pipeline 3/7 43", "Customer support 5/10 50"])

        let d = TeamDeepDive(x)
        #expect(d.columns.map(\.count) == [0, 0, 0, 0, 11, 11, 11, 24])
        #expect(d.series.map { "\($0.name) \($0.total)" } == ["Dana Fisk 16", "Marco Rossi 9", "Jun Watanabe 9", "Sofia Alvarez 8", "Leo Park 5", "Everyone else 10"])
        #expect(d.stages.count == 18)
        #expect(d.stages.prefix(5).map { "\($0.name) \($0.tasks.count) \(TeamMath.days($0.average))" }
            == ["Plan 2 20 days", "Waiting on customer 1 18 days", "Applied 1 17 days", "Investigating 3 16 days", "Review 1 16 days"])
        #expect(d.worst?.name == "Waiting on customer")
        #expect([d.reopened.count, d.rescheduled.count, d.urgentOld.count] == [0, 0, 14] as [Int])
        #expect(TeamMath.days(d.urgentDays) == "7.1 days" && TeamMath.days(d.otherDays) == "7.9 days")
        #expect(d.pace == .faster)

        let sg = TeamSignals(x)
        #expect(sg.inProgress.prefix(4).map { "\($0.person.name) \($0.tasks.count)" } == ["Dana Fisk 9", "Marco Rossi 7", "Priya Nair 5", "Omar Haddad 5"])
        #expect(TeamMath.tenth(try #require(TeamMath.median(sg.inProgress.map { Double($0.tasks.count) }))) == "4.5")
        #expect(sg.jugglers == 2 && sg.mentionCount == 0 && sg.growing == 1)
        #expect(sg.growth.prefix(4).map { "\($0.name) \($0.created.count) \($0.done.count) \($0.net)" }
            == ["Content calendar 17 10 7", "Hiring pipeline 5 4 1", "Design studio 5 5 0", "Marketing campaigns 5 5 0"])
        #expect(sg.days.map(\.count) == [16, 4, 4, 7, 10, 7, 7])
        #expect(sg.busiest == "Mon" && sg.weekendPercent == 25 && sg.completed == 55)

        let load = TeamLoadRow.all(x).teamSorted(TeamLoadRow.sorts[0].cmp)
        #expect(load.prefix(5).map { "\($0.name) \($0.open) \($0.overdue) \($0.done)" }
            == ["Dana Fisk 10 2 16", "Priya Nair 9 1 4", "Marco Rossi 10 0 9", "Omar Haddad 6 0 4", "Amara Okafor 5 0 2"])
        let acts = TeamAct.all(x)
        #expect(acts.count == 77)
        #expect(acts.first?.task.title == "Invoice shows the wrong VAT number")
    }

    @Test func theBoardFilterScopesEveryNumber() throws {
        let x = try demo(scope: ["b_show_0", "gone"])
        #expect(x.scope == ["b_show_0"])
        #expect(x.boards.map(\.id) == ["b_show_0"])
        #expect(x.all.allSatisfy { $0.boardId == "b_show_0" })
        #expect(x.fits(x.state, scope: ["b_show_0"], today: "2026-10-19"))
        #expect(!x.fits(x.state, scope: [], today: "2026-10-19"))
    }

    @Test func mentionsWaitUntilThatPersonReplies() throws {
        let day = 86_400_000.0
        let now = 1_792_400_199_239.0
        let base = try demo()
        let dana = try #require(base.members.first { $0.first == "Dana" }), priya = try #require(base.members.first { $0.first == "Priya" })
        let task = try #require(base.live.first)
        let comment = { (who: String, body: String, ago: Double) -> Doc in ["id": .string(UID.make("c")), "authorId": .string(who), "body": .string(body), "createdAt": .number(now - ago * day)] }
        let waiting = try demo { $0.comments = [task.id: [comment(dana.id, "@Priya can you check? @priya", 5), comment(dana.id, "@Dana note to self", 5), comment(dana.id, "@Priya today", 0.2)]] }
        let one = TeamSignals(waiting)
        #expect(one.mentionCount == 1)
        #expect(one.mentions.first?.person.id == priya.id)
        let answered = try demo { $0.comments = [task.id: [comment(dana.id, "@Priya can you check?", 5), comment(priya.id, "Done", 4)]] }
        #expect(TeamSignals(answered).mentionCount == 0)
    }

    @Test func readsTheRankingAndSaysWhy() throws {
        let data = TeamRankingData(TeamFixtures.raw["ranking"]["30"])
        #expect(data.records.count == 8 && !data.truncated)
        let dana = data.records[0]
        #expect([dana.due, dana.onTime, dana.overdueNow] == [21, 11, 2] as [Int])
        #expect(dana.band == .support && dana.percent == "52%")
        #expect(dana.reason == "52% on time · 2 overdue now")
        #expect(data.records.map(\.band) == [.support, .track, .support, .support, .great, .track, .great, .new])
        #expect(data.records.teamSorted(TeamRecord.byUrgency).map(\.band) == [.support, .support, .support, .track, .track, .great, .great, .new])
        #expect(TeamRecord(userId: "u", band: .new).reason == "Nothing due yet")
        #expect(TeamRecord(userId: "u", band: .new, due: 3).reason == "Only 3 due so far")
        #expect(TeamRankingData(.null).records.isEmpty)
    }

    @Test func readsTheNotes() {
        let notes = TeamFixtures.raw["notes"].array.compactMap(TeamNote.init)
        #expect(notes.map(\.edited) == [false, true])
        #expect(notes[0].body.hasPrefix("Wants to lead"))
    }

    @Test func theBriefingFactsStartWithASummary() throws {
        let x = try demo()
        let facts = x.briefingFacts(TeamRankingData(TeamFixtures.raw["ranking"]["30"]).records).components(separatedBy: "\n")
        #expect(facts[0] == "Summary. Needs support: Dana Fisk, Marco Rossi, Amara Okafor.")
        #expect(facts[1] == "Doing great: 2 people. Too little due to judge: Omar Haddad.")
        #expect(facts.contains { $0.hasPrefix("[b_show_0] Board Content calendar: needs attention, 15 open, 1 overdue") })
    }

    @Test func statusAndLoadRules() {
        #expect(TeamBoardStatus.of(open: 5, overdue: 2, doneRecent: 9, unassigned: 0) == .risk)
        #expect(TeamBoardStatus.of(open: 20, overdue: 3, doneRecent: 0, unassigned: 0) == .risk)
        #expect(TeamBoardStatus.of(open: 20, overdue: 1, doneRecent: 4, unassigned: 0) == .attention)
        #expect(TeamBoardStatus.of(open: 4, overdue: 0, doneRecent: 4, unassigned: 3) == .attention)
        #expect(TeamBoardStatus.of(open: 0, overdue: 0, doneRecent: 0, unassigned: 0) == .good)
        #expect(TeamMath.load(open: 10, average: 6.5) == .high)
        #expect(TeamMath.load(open: 8, average: 5.5) == nil)
        #expect(TeamMath.load(open: 2, average: 5) == .room)
        #expect(TeamMath.round(-2.5) == -2)
        #expect([0.5, 1, 1.04, 9.96, 14.2].map { TeamMath.days($0) } == ["under a day", "1 day", "1 day", "10 days", "14 days"])
        #expect(TeamMath.minutes(45) == "45m" && TeamMath.minutes(534) == "8.9h" && TeamMath.minutes(1440) == "24h")
    }

    private func engine() async -> Engine {
        let e = Engine(http: KitClient(server: ServerConfig.localDev, deviceToken: "tk_x"), deploymentURL: "http://127.0.0.1:9", storage: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), demo: true)
        await e.start()
        return e
    }

    @Test func nudgesReassignsAndPins() async throws {
        let e = await engine(), toasts = Toasts(), me = e.state.userId
        let t = try #require(e.state.tasks.values.first { t in !t.bool("done") && t.strings("assigneeIds").contains { $0 != me } })
        let other = try #require(t.strings("assigneeIds").first { $0 != me })
        let before = e.state.notifications.count
        e.teamNudge(t.id, toasts: toasts)
        #expect(e.state.notifications.count > before)
        #expect(e.state.notifications.first?.str("kind") == "nudge" && e.state.notifications.first?.str("text") == "nudged you about")
        #expect(toasts.items.last?.title.hasPrefix("Nudged ") == true)

        e.teamReassign(t.id, from: other, to: me)
        #expect(e.state.tasks[t.id]?.strings("assigneeIds").last == me)
        #expect(e.state.tasks[t.id]?.strings("assigneeIds").contains(other) == false)
        #expect(e.state.activity[t.id]?.last?.string("text") == "changed the assignees")

        e.toggleTeamWatch(person: other)
        e.toggleTeamWatch(board: "b_show_0")
        #expect(e.teamWatch.people == [other] && e.teamWatch.boards == ["b_show_0"])
        e.toggleTeamWatch(person: other)
        #expect(e.teamWatch.people.isEmpty && e.teamWatch.boards == ["b_show_0"])
    }

    @Test func onlyOwnersAndAdminsManage() async {
        let e = await engine()
        #expect(TeamUI.isManager(e.state))
        for (role, allowed) in [("admin", true), ("member", false), ("guest", false)] {
            var s = e.state
            var roles = s.workspaces[s.currentWorkspaceId ?? ""]?.doc("roles") ?? [:]
            roles[s.userId] = .string(role)
            s.workspaces[s.currentWorkspaceId ?? ""]?["roles"] = .object(roles)
            #expect(TeamUI.isManager(s) == allowed)
            let ui = TeamUI()
            ui.days = 365; ui.scope = ["b_show_0"]
            #expect(ui.rankingArgs(s)["days"]?.int == (allowed ? 365 : 30))
            #expect(ui.rankingArgs(s)["boardIds"] == (allowed ? .strings(["b_show_0"]) : .null))
        }
    }
}
