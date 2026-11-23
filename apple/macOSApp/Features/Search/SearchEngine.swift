import Foundation
import Observation
import TaskeniKit

/// A task found in a description or a comment (server full-text search), or by meaning (Keni AI
/// search), with the matching snippet.
struct SearchHit: Identifiable, Equatable {
    enum Match: String { case title, description, comment, smart }
    let task: TaskSummary
    let match: Match
    let snippet: String
    let commentId: String?

    var id: String { task.id + (commentId.map { ":" + $0 } ?? "") }
    /// Where the task should open: at the comment when the match is one.
    var focus: String? { commentId.map { "c-\($0)" } }
}

/// What a search found, by kind. Tasks are title and key matches (this device's lists and the
/// server's); `deep` are description and comment matches the title list doesn't already show.
struct SearchResults: Equatable {
    var query = ""
    var tasks: [TaskSummary] = []
    var boards: [HomeData.BoardGlance] = []
    var people: [AccountStore.Profile] = []
    var deep: [SearchHit] = []
    var smart: [SearchHit] = []

    var isEmpty: Bool { tasks.isEmpty && boards.isEmpty && people.isEmpty && deep.isEmpty && smart.isEmpty }
    var count: Int { tasks.count + boards.count + people.count + deep.count + smart.count }
}

/// Searches for the Search page and the command palette: local boards, people and tasks at once,
/// then the server's title search (REST), its description and comment search
/// (`platform:search`) and, while the workspace's Keni AI is on, search by meaning
/// (`smartSearch:search`). Each query cancels the one before.
@MainActor
@Observable
final class SearchEngine {
    enum Phase: Equatable { case idle, searching, done, failed(String) }

    private(set) var phase: Phase = .idle
    private(set) var results = SearchResults()
    /// Keni AI search is running (it answers after the keyword results).
    private(set) var smartLoading = false
    /// Whether the workspace's Keni AI search is on (nil until known).
    private(set) var smartOn: Bool?

    nonisolated static let minChars = 2
    nonisolated static let smartMinChars = 3

    private var state: AppState { AppState.shared }

    /// Runs `query` after a short pause (call from `.task(id:)`, which cancels the last run).
    func run(_ raw: String, debounce: Duration = .milliseconds(250), limit: Int = 40) async {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= Self.minChars else {
            phase = .idle
            results = SearchResults(query: q)
            smartLoading = false
            return
        }
        // What's on this device answers at once.
        var r = Self.local(q, state: state, people: Self.people(q))
        r.tasks = Array(r.tasks.prefix(limit))
        results = r
        phase = .searching
        try? await Task.sleep(for: debounce)
        if Task.isCancelled { return }
        do {
            async let titled = remoteTasks(q)
            async let deep = deepHits(q)
            let (more, hits) = try await (titled, deep)
            if Task.isCancelled { return }
            results = Self.merge(r, more: more, deep: hits, limit: limit)
            phase = .done
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            // Local matches still show; the error explains why there's nothing more.
            phase = results.isEmpty ? .failed(state.message(for: error)) : .done
        }
        await runSmart(q)
    }

    /// Keni AI search, under the keyword results, only while it's on.
    private func runSmart(_ q: String) async {
        guard q.count >= Self.smartMinChars else { return }
        if smartOn == nil { smartOn = await smartEnabled() }
        guard smartOn == true else { return }
        smartLoading = true
        defer { smartLoading = false }
        try? await Task.sleep(for: .milliseconds(200))
        if Task.isCancelled { return }
        let hits = (try? await smartHits(q)) ?? []
        if Task.isCancelled { return }
        let shown = Set(results.tasks.map(\.id) + results.deep.map(\.task.id))
        var seen = Set<String>()
        results.smart = hits.filter { !shown.contains($0.task.id) && seen.insert($0.task.id).inserted }
    }

    // MARK: Pure parts (tested)

    /// Boards, people and tasks on this device that match `q` (every word, case-insensitive; a
    /// task key matches exactly).
    static func local(_ q: String, state: AppState, people: [AccountStore.Profile] = []) -> SearchResults {
        let words = InboxModel.words(q)
        let boards = BoardSection.glances(state).filter { b in words.allSatisfy { b.name.lowercased().contains($0) } }
        var tasks: [TaskSummary] = []
        if let h = state.home {
            var seen = Set<String>()
            for t in h.overdue + h.dueToday + h.upcoming + h.later where matches(t, q: q, words: words) && seen.insert(t.id).inserted {
                tasks.append(t)
            }
        }
        return SearchResults(query: q, tasks: tasks, boards: boards, people: people)
    }

    static func matches(_ t: TaskSummary, q: String, words: [String]) -> Bool {
        if t.key.caseInsensitiveCompare(q) == .orderedSame { return true }
        let hay = "\(t.title) \(t.key)".lowercased()
        return words.allSatisfy { hay.contains($0) }
    }

    /// Adds the server's title matches after the local ones (no repeats), and keeps the deep hits
    /// the title list doesn't already show, except comments, which always add a snippet.
    static func merge(_ base: SearchResults, more: [TaskSummary], deep: [SearchHit], limit: Int) -> SearchResults {
        var r = base
        var seen = Set(r.tasks.map(\.id))
        for t in more where seen.insert(t.id).inserted { r.tasks.append(t) }
        r.tasks = Array(r.tasks.prefix(limit))
        let titled = Set(r.tasks.map(\.id))
        var deepSeen = Set<String>()
        r.deep = deep.filter { h in
            h.match != .title && (h.match == .comment || !titled.contains(h.task.id)) && deepSeen.insert(h.id).inserted
        }
        return r
    }

    /// Workspace members whose name or email matches (owners and admins only, as their person
    /// pages are theirs).
    static func people(_ q: String) -> [AccountStore.Profile] {
        let account = AccountStore.shared
        guard account.canManage || AppState.shared.isDemo else { return [] }
        let words = InboxModel.words(q)
        return account.users.values
            .filter { p in p.deleted != true && words.allSatisfy { w in p.name.lowercased().contains(w) || (p.email?.lowercased().contains(w) ?? false) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .prefix(6)
            .map { $0 }
    }

    /// Decodes a server hit (a task summary with `match`, `snippet` and `commentId`).
    static func hit(_ v: JSONValue) -> SearchHit? {
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        guard let data = try? JSONEncoder().encode(v), let task = try? dec.decode(TaskSummary.self, from: data) else { return nil }
        return SearchHit(task: task, match: SearchHit.Match(rawValue: v["match"].string ?? "") ?? .title,
                         snippet: v["snippet"].string ?? "", commentId: v["commentId"].string)
    }

    // MARK: Server

    private func remoteTasks(_ q: String) async throws -> [TaskSummary] {
        #if DEBUG
        if state.isDemo { return [] }
        #endif
        return try await state.search(q)
    }

    private func deepHits(_ q: String) async throws -> [SearchHit] {
        #if DEBUG
        if state.isDemo { return SearchDemo.deep(q, state: state) }
        #endif
        guard let c = state.session.convex(), let wsId = AccountStore.shared.wsId else { return [] }
        // Description and comment search is extra: if it fails, the title results still stand.
        guard let v = try? await c.query("platform:search", ["wsId": .string(wsId), "q": .string(String(q.prefix(200)))]) else { return [] }
        return v.array.compactMap(Self.hit)
    }

    private func smartEnabled() async -> Bool {
        #if DEBUG
        if state.isDemo { return true }
        #endif
        guard let c = state.session.convex(), let wsId = AccountStore.shared.wsId else { return false }
        return (try? await c.query("smartSearch:enabled", ["wsId": .string(wsId)]))?.bool == true
    }

    private func smartHits(_ q: String) async throws -> [SearchHit] {
        #if DEBUG
        if state.isDemo { return SearchDemo.smart(q, state: state) }
        #endif
        guard let c = state.session.convex(), let wsId = AccountStore.shared.wsId else { return [] }
        let v = try await c.action("smartSearch:search", ["wsId": .string(wsId), "q": .string(q)])
        return v.array.compactMap(Self.hit).map { SearchHit(task: $0.task, match: .smart, snippet: $0.snippet, commentId: $0.commentId) }
    }
}

// MARK: - Recent searches and boards

/// Searches you ran (shared by the Search page and the palette; the iPhone app's key), newest
/// first, eight at most.
enum RecentSearches {
    static let key = "recentSearches"

    static func list(_ raw: String) -> [String] { raw.split(separator: "\n").map(String.init) }

    /// `raw` with `q` (two or more characters) at the top.
    static func adding(_ q: String, to raw: String) -> String {
        let q = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= SearchEngine.minChars else { return raw }
        return ([q] + list(raw).filter { $0.caseInsensitiveCompare(q) != .orderedSame }).prefix(8).joined(separator: "\n")
    }

    static func remember(_ q: String) {
        let d = UserDefaults.standard
        d.set(adding(q, to: d.string(forKey: key) ?? ""), forKey: key)
    }
}

/// Boards you opened from search or the palette, newest first (for the palette's Recent group).
enum RecentBoards {
    private static let key = "recentBoards.mac"

    static var ids: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func add(_ id: String) {
        UserDefaults.standard.set(Array(([id] + ids.filter { $0 != id }).prefix(6)), forKey: key)
    }
}

#if DEBUG
/// Sample description, comment and Keni AI hits for `--demo-data` (the demo has no server).
@MainActor
enum SearchDemo {
    private static var tasks: [TaskSummary] {
        guard let h = AppState.shared.home else { return [] }
        return h.overdue + h.dueToday + h.upcoming + h.later
    }

    static func deep(_ q: String, state: AppState) -> [SearchHit] {
        let words = InboxModel.words(q)
        let others = tasks.filter { !SearchEngine.matches($0, q: q, words: words) }
        guard others.count >= 2 else { return [] }
        return [
            SearchHit(task: others[0], match: .comment, snippet: "…Marco: we agreed the \(q) copy goes out with Thursday's newsletter, not before…", commentId: "c_demo1"),
            SearchHit(task: others[1], match: .description, snippet: "…check the \(q) checklist in the shared drive before you send anything…", commentId: nil),
        ]
    }

    static func smart(_ q: String, state: AppState) -> [SearchHit] {
        let words = InboxModel.words(q)
        let others = tasks.filter { !SearchEngine.matches($0, q: q, words: words) }
        guard others.count >= 4 else { return [] }
        return [
            SearchHit(task: others[2], match: .smart, snippet: "Planning for the September release and its announcement", commentId: nil),
            SearchHit(task: others[3], match: .smart, snippet: "Priya: the press kit should follow the same schedule", commentId: "c_demo2"),
        ]
    }
}
#endif
