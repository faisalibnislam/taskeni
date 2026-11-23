import Foundation
import Observation
import TaskeniKit

/// Team analytics for the Analytics page and Team › Insights: one store, and every number worked
/// out once per load or scope change (not in `body`).
@MainActor
@Observable
final class AnalyticsModel {
    static let shared = AnalyticsModel()

    let store = AnalyticsStore()
    private(set) var derived: AnalyticsDerived?

    /// The boards covered: shared with the Team page ("analyticsScope", as the web's Home scope).
    var scope: [String] {
        get { TeamStore.shared.boards }
        set { TeamStore.shared.boards = newValue; recompute() }
    }

    func load(force: Bool = false) async {
        #if DEBUG
        if AppState.shared.isDemo {
            if !store.loaded { AnalyticsDemo.prepare(store) }
            if derived == nil || force { recompute() }
            return
        }
        #endif
        if store.loaded && !force && derived != nil { return }
        await store.load()
        recompute()
    }

    func recompute() {
        guard store.loaded else { return }
        let live = Set(store.visibleBoards.map(\.id))
        let ids = Set(scope).intersection(live)
        derived = AnalyticsDerived(store.snapshot(scope: ids, today: AppState.shared.today))
    }

    /// Whether you may open someone's scorecard: yourself, or anyone if you manage the workspace.
    func canSeeScorecard(_ id: String) -> Bool {
        id == AccountStore.shared.me?.id || AccountStore.shared.canManage
    }
}

/// Everything the analytics cards show, computed once from a `TeamAnalytics` snapshot.
@MainActor
struct AnalyticsDerived {
    typealias T = AData.Task
    let a: TeamAnalytics
    let boardRows: [TeamAnalytics.BoardRow]
    let week: TeamAnalytics.Week
    let overview: TeamAnalytics.Overview
    let velocity: TeamAnalytics.Velocity
    let aging: TeamAnalytics.Aging
    let stuck: [T]
    let onTime: TeamAnalytics.OnTime
    let throughput: TeamAnalytics.Throughput
    let stages: [TeamAnalytics.Stage]
    let quality: TeamAnalytics.Quality
    let wip: [(id: String, name: String, tasks: [T])]
    let mentions: [(id: String, name: String, mentions: [TeamAnalytics.Mention])]
    let growth: [TeamAnalytics.Growth]
    let weekday: [Int]
    let load: (rows: [TeamAnalytics.Load], unassigned: [T], average: Double)

    init(_ a: TeamAnalytics) {
        self.a = a
        boardRows = a.boardRows()
        week = a.week
        overview = a.overview
        velocity = a.velocity
        aging = a.aging
        stuck = a.stuckTasks
        onTime = a.onTimeRate
        throughput = a.throughputByPerson
        stages = a.stages
        quality = a.quality
        wip = a.wip
        mentions = a.unansweredMentions
        growth = a.scopeGrowth
        weekday = a.byWeekday
        load = a.load
    }

    func boardName(_ id: String) -> String { a.boardById[id]?.name ?? "" }
}

/// The tasks behind a number, for a sheet.
struct AnalyticsTaskSet: Identifiable {
    let id = UUID()
    let title: String
    let tasks: [AData.Task]
}
