import Observation
import SwiftUI
import TaskeniKit

/// One live server query of a Reports or Team screen (the web's `useQuery`): asks once over HTTP, so
/// a refusal or a lost connection says why, then follows the live answer.
@MainActor
@Observable
final class ServerQuery {
    enum Phase: Equatable {
        case loading
        case loaded(JSONValue)
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    @ObservationIgnored private var asked: [String: JSONValue]?

    var value: JSONValue? { if case .loaded(let v) = phase { v } else { nil } }
    var failure: String? { if case .failed(let m) = phase { m } else { nil } }

    /// Runs until its task is cancelled. The same question again keeps the answer on screen.
    func follow(_ name: String, _ args: [String: JSONValue], on engine: Engine) async {
        if engine.isDemo { phase = .loaded(DemoAnswers.value(name, args)); return }
        if asked != args || failure != nil { phase = .loading }
        asked = args
        do {
            let first = try await engine.query(name, args)
            guard !Task.isCancelled, asked == args else { return }
            phase = .loaded(first)
        } catch {
            guard !Task.isCancelled, asked == args else { return }
            if value == nil { phase = .failed(error.localizedDescription) }
        }
        for await v in engine.watch(name, args) {
            guard !Task.isCancelled, asked == args else { return }
            phase = .loaded(v)
        }
    }
}

/// What the sample workspace answers for these screens (`cannedQuery` in demo/DemoApp.jsx): Keni AI
/// is on, everything else is empty. Debug builds can add `-fixtures` for full charts and tables.
enum DemoAnswers {
    static let note = "This is a live demo with sample data. Sign up free to use this in your own workspace."

    static func value(_ name: String, _ args: [String: JSONValue]) -> JSONValue {
        #if DEBUG
        if TeamFixtures.on, let v = TeamFixtures.value(name, args) { return v }
        #endif
        return name == "ai:status" ? ["configured": true, "enabled": true] : .null
    }
}

/// The page's period and board filter, shared by the Team page and each person's page (the web's
/// `ui.teamDays` and `ui.homeScope`), and the numbers worked out for them.
@MainActor
@Observable
final class TeamUI {
    static let shared = TeamUI()

    var days = 30
    var scope: [String] = []
    let ranking = ServerQuery()
    @ObservationIgnored private var cached: TeamIndex?
    @ObservationIgnored private var insights: TeamInsightSet?

    /// The index for the store as it is now, reused until something it reads changes.
    func index(_ s: AppState) -> TeamIndex {
        let today = T.todayISO()
        if let cached, cached.fits(s, scope: scope, today: today) { return cached }
        let next = TeamIndex(s, scope: scope, today: today)
        cached = next
        insights = nil
        return next
    }

    func insights(_ x: TeamIndex) -> TeamInsightSet {
        if let insights, insights.index === x { return insights }
        let next = TeamInsightSet(x)
        insights = next
        return next
    }

    var records: [TeamRecord] { ranking.value.map { TeamRankingData($0).records } ?? [] }

    /// `useRanking`'s arguments. Queries don't read the clock, so the hour goes along.
    func rankingArgs(_ s: AppState) -> [String: JSONValue] {
        // Members have no switch or filter: their card is always the last 30 days.
        let manager = Self.isManager(s), boards = manager ? scope.filter { s.boards[$0] != nil } : []
        return ["wsId": .string(s.currentWorkspaceId ?? ""), "days": .num(manager ? days : 30), "now": .number(Self.hour),
                "boardIds": boards.isEmpty ? .null : .strings(boards)]
    }

    static var hour: Double { (Clock.nowMs / 3_600_000).rounded(.down) * 3_600_000 }

    static func isManager(_ s: AppState) -> Bool { ["owner", "admin"].contains(T.roleOf(s, s.userId)) }
}

/// The Insights tab's cards, worked out together once per data change.
@MainActor
final class TeamInsightSet {
    let index: TeamIndex
    lazy var glance = TeamGlance(index)
    lazy var breakdown = TeamBreakdown(index)
    lazy var pace = TeamPace(index)
    lazy var dive = TeamDeepDive(index)
    lazy var signals = TeamSignals(index)
    lazy var load = TeamLoadRow.all(index)
    lazy var acts = TeamAct.all(index)
    init(_ x: TeamIndex) { index = x }
}

/// Keeps a query running while the screen is up; it starts over when its question changes, on Try
/// again, and when the connection returns after a failure.
private struct Following: ViewModifier {
    let query: ServerQuery
    let name: String
    let args: [String: JSONValue]
    let on: Bool
    let retry: Int
    @Environment(Engine.self) private var engine
    @State private var back = 0

    private struct Key: Equatable { let args: [String: JSONValue]; let on: Bool; let retry: Int; let back: Int }

    func body(content: Content) -> some View {
        content
            .task(id: Key(args: args, on: on, retry: retry, back: back)) { if on { await query.follow(name, args, on: engine) } }
            .onChange(of: engine.online) { _, now in if now && query.failure != nil { back += 1 } }
    }
}

extension View {
    func following(_ query: ServerQuery, _ name: String, _ args: [String: JSONValue], on: Bool = true, retry: Int = 0) -> some View {
        modifier(Following(query: query, name: name, args: args, on: on, retry: retry))
    }
}
