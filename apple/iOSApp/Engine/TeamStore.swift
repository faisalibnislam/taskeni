import Foundation
import Observation
import TaskeniKit

/// The Team screen's data (GET /team, convex/mobile.ts → team) and its actions: reassign, set a due
/// date, nudge, and Keni AI's briefing. One store for the Team page and every 1:1 page, so moving
/// between them doesn't reload. The period and board filter are remembered on this device.
@MainActor
@Observable
final class TeamStore {
    static let shared = TeamStore()

    static let periods: [(days: Int, label: String)] = [(30, "30 days"), (90, "90 days"), (182, "6 months"), (365, "1 year")]

    private(set) var screen: TeamScreen?
    private(set) var loading = false
    var error: String?
    private(set) var briefing: TeamBriefing?
    private(set) var briefingBusy = false

    var days: Int = UserDefaults.standard.integer(forKey: "teamDays").nonZero ?? 30 {
        didSet { UserDefaults.standard.set(days, forKey: "teamDays"); reload() }
    }
    /// Shares the board filter with team analytics ("analyticsScope"), as the web's Home scope.
    var boards: [String] {
        get { (UserDefaults.standard.string(forKey: "analyticsScope") ?? "").split(separator: ",").map(String.init) }
        set { UserDefaults.standard.set(newValue.sorted().joined(separator: ","), forKey: "analyticsScope"); reload() }
    }

    /// The reload a filter change started: the next change cancels it.
    @ObservationIgnored private var reloading: Task<Void, Never>?
    /// Bumped by each load; only the latest one applies its result (filter changes and edits can
    /// overlap, and an older response may arrive last).
    @ObservationIgnored private var loadRevision = 0

    private func reload() {
        reloading?.cancel()
        reloading = Task { await load() }
    }

    private var tasksById: [String: TeamScreen.TaskRow] = [:]
    private var peopleById: [String: TeamScreen.Person] = [:]
    private var loadedKey = ""

    var periodLabel: String { Self.periods.first { $0.days == days }?.label ?? "30 days" }

    func load(force: Bool = true) async {
        let key = "\(AccountStore.shared.wsId ?? "")|\(days)|\(boards.joined(separator: ","))"
        if !force, key == loadedKey, screen != nil { return }
        guard let api = AppState.shared.session.api() else { return }
        loadRevision += 1
        let revision = loadRevision
        loading = true
        defer { if revision == loadRevision { loading = false } }
        do {
            let s = try await api.team(days: days, boards: boards)
            guard revision == loadRevision else { return }
            screen = s
            tasksById = Dictionary(s.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            peopleById = Dictionary(s.people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            loadedKey = key
            error = nil
        } catch is CancellationError {
        } catch {
            guard revision == loadRevision, !Task.isCancelled else { return }
            self.error = AppState.shared.message(for: error)
        }
    }

    // MARK: lookups

    func task(_ id: String) -> TeamScreen.TaskRow? { tasksById[id] }
    func tasks(_ ids: [String]) -> [TeamScreen.TaskRow] { ids.compactMap { tasksById[$0] } }
    func person(_ id: String) -> TeamScreen.Person? { peopleById[id] }
    func record(_ id: String) -> TeamScreen.Record? { screen?.records.first { $0.userId == id } }
    func standup(_ id: String) -> TeamScreen.StandupRow? { screen?.standup.rows.first { $0.userId == id } }
    func board(_ id: String) -> TeamScreen.Board? { screen?.boards.first { $0.id == id } }

    /// The member's profile (photo, colour) from the workspace, falling back to the screen's names.
    func profile(_ id: String) -> TKPickPerson {
        let p = AccountStore.shared.users[id]
        let t = peopleById[id]
        return TKPickPerson(id: id, name: p?.name ?? t?.name ?? "Someone", color: p?.color ?? t?.color ?? "gray", avatar: p?.avatar, detail: t?.title ?? p?.title)
    }

    var everyone: [TKPickPerson] {
        (screen?.people ?? []).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }.map { profile($0.id) }
    }

    func boardName(_ id: String) -> String {
        board(id)?.name ?? AppState.shared.home?.boards.first { $0.id == id }?.name ?? ""
    }

    // MARK: actions

    /// Hands a task from `from` to `to` (keeping any other assignees). The new assignee is notified.
    func reassign(_ t: TeamScreen.TaskRow, from: String?, to: String) {
        var ids = t.assigneeIds.filter { $0 != from && $0 != to }
        ids.append(to)
        edit(t, failure: "Couldn't reassign \(t.key)", success: "Assigned to \(profile(to).name.split(separator: " ").first ?? "")") { e in e.assignees = .set(ids) }
    }

    func setDue(_ t: TeamScreen.TaskRow, _ iso: String) {
        edit(t, failure: "Couldn't set the due date", success: "Due \(AClock.short(iso))") { e in e.dueDate = .set(iso) }
    }

    private func edit(_ t: TeamScreen.TaskRow, failure: String, success: String, _ change: (inout TaskEdit) -> Void) {
        var e = TaskEdit()
        change(&e)
        let edit = e
        AppState.shared.perform(failure: failure, success: success, undo: nil, rollback: {}) { api in
            _ = try await api.editTask(t.key, edit)
            await TeamStore.shared.load()
        }
    }

    func nudge(_ t: TeamScreen.TaskRow) {
        guard let api = AppState.shared.session.api() else { return }
        Task {
            do {
                let r = try await api.nudge(t.key)
                Haptics.success()
                let names = r.to.map { String($0.split(separator: " ").first ?? "") }.joined(separator: ", ")
                AppState.shared.toast = ToastMessage(text: "Nudge sent. \(names) will see it in Notifications.")
            } catch {
                Haptics.warning()
                AppState.shared.toast = ToastMessage(text: "Couldn't send the nudge. \(AppState.shared.message(for: error))", isError: true)
            }
        }
    }

    /// Someone other than you has this task, so a nudge reaches somebody.
    func canNudge(_ t: TeamScreen.TaskRow) -> Bool { t.assigneeIds.contains { $0 != screen?.me } }

    func brief() async {
        guard let api = AppState.shared.session.api(), !briefingBusy else { return }
        briefingBusy = true
        defer { briefingBusy = false }
        do {
            briefing = try await api.teamBriefing(days: days, boards: boards)
        } catch {
            AppState.shared.toast = ToastMessage(text: "Couldn't write the briefing. \(AppState.shared.message(for: error))", isError: true)
        }
    }

    func clearBriefing() { briefing = nil }

    func reset() {
        screen = nil
        briefing = nil
        loadedKey = ""
    }
}

private extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}

#if DEBUG
// MARK: - Demo mode (`--demo-data`)

/// Lets the Team screens' sample data (Features/Team/TeamDemo.swift) fill the store without a
/// server. Debug builds only, used only when `AppState.shared.isDemo`.
extension TeamStore {
    func demoLoad(_ s: TeamScreen) {
        screen = s
        tasksById = Dictionary(s.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        peopleById = Dictionary(s.people.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        loadedKey = "demo"
        error = nil
    }

    func demoBriefing(_ b: TeamBriefing?, busy: Bool = false) {
        briefing = b
        briefingBusy = busy
    }
}
#endif
