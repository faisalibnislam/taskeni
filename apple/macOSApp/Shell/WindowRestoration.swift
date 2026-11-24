import AppKit
import SwiftUI

/// Reopens every window and tab where it was after Quit or a restart.
///
/// Taskeni does this itself rather than through SwiftUI's restoration. macOS skips that restoration
/// after Quit when "Close windows when quitting an application" is on, and it's on by default. The
/// state is saved as windows change: the page, the task opened as a page, the task in the panel,
/// the frame and the tab groups. SwiftUI's own restoration is turned off on the window scenes.
@MainActor
final class WindowRestoration {
    static let shared = WindowRestoration()

    /// One window or tab.
    struct Snapshot: Codable, Equatable {
        var section: String
        var task: String?
        var inspected: String?
        var frame: String?
    }

    /// A window and its tabs, front to back.
    struct Group: Codable, Equatable {
        var tabs: [Snapshot]
        var selected: Int
    }

    private static let key = "nativeWindowState"

    /// A registered window (or tab): its router, and the tab group it was asked to join.
    private final class Entry {
        let router: Router
        weak var window: NSWindow?
        /// The window whose tab group this one joins (`WindowPlace.tabHost`).
        var tabHost: UUID?
        /// Its saved place in that group (restored tabs); nil for a new tab, which goes after the host.
        var tabIndex: Int?
        init(router: Router) { self.router = router }
    }

    private var entries: [UUID: Entry] = [:]
    /// Tabs that appeared before the window they join, by that window's id.
    private var waiting: [UUID: [UUID]] = [:]
    private var restored = false
    private var saveTask: Task<Void, Never>?
    /// True while windows open and close for a restore or a login launch (nothing is saved then).
    private var paused = false

    /// Launched at login: windows stay closed until Taskeni is opened (the menu bar works).
    var launchedAtLogin = false

    // MARK: tracking

    /// Tracks a window and puts it in its tab group. Returns true when the window is one that a
    /// restore opened in the background (links and notifications don't go to those).
    @discardableResult
    func register(_ id: UUID, router: Router, window: NSWindow, place: WindowPlace? = nil) -> Bool {
        let isNew = entries[id]?.window == nil
        let e = entries[id] ?? Entry(router: router)
        e.window = window
        entries[id] = e
        window.tabbingMode = .automatic
        if isNew {
            e.tabHost = place?.tabHost
            e.tabIndex = place?.tabIndex
            joinTabGroup(id)
            // Tabs that were waiting for this window.
            for tab in waiting.removeValue(forKey: id) ?? [] { joinTabGroup(tab) }
        }
        let fromRestore = restoring.remove(id) != nil
        if fromRestore, restoring.isEmpty { finishRestore() }
        saveSoon()
        return fromRestore
    }

    func unregister(_ id: UUID) {
        entries[id] = nil
        saveSoon()
    }

    /// The id a window registered with (for `WindowPlace.tabHost`).
    func entryID(of window: NSWindow?) -> UUID? {
        guard let window else { return nil }
        return entries.first { $0.value.window === window }?.key
    }

    /// The front Taskeni window and its router: the frontmost visible one, else a minimized one,
    /// else one ordered out (a login launch keeps its window hidden until Taskeni is opened).
    func frontmost() -> (id: UUID, window: NSWindow, router: Router)? {
        let known = entries.compactMap { id, e in e.window.map { (id: id, window: $0, router: e.router) } }
        for w in NSApp.orderedWindows where w.isVisible {
            if let k = known.first(where: { $0.window === w }) { return k }
        }
        return known.first { $0.window.isMiniaturized } ?? known.first
    }

    /// Puts a window into the tab group of its `tabHost`: restored tabs in their saved order, a new
    /// tab (⌘T, Open in New Tab) after the window that asked, in front. A tab whose host hasn't
    /// appeared yet waits for it.
    private func joinTabGroup(_ id: UUID) {
        guard let e = entries[id], let window = e.window, let hostID = e.tabHost, hostID != id else { return }
        guard let host = entries[hostID]?.window else {
            waiting[hostID, default: []].append(id)
            return
        }
        guard !(host.tabbedWindows ?? []).contains(where: { $0 === window }) else { return }
        if let index = e.tabIndex {
            // After the member with the highest saved index below this one (the host is tab 0).
            let rank: (NSWindow) -> Int = { [weak self] w in
                w === host ? 0 : (self?.entries.first { $0.value.window === w }?.value.tabIndex ?? 0)
            }
            let before = (host.tabbedWindows ?? [host]).filter { $0 !== window && rank($0) < index }.max { rank($0) < rank($1) } ?? host
            before.addTabbedWindow(window, ordered: .above)
        } else {
            host.addTabbedWindow(window, ordered: .above)
            window.makeKeyAndOrderFront(nil)
        }
    }

    func saveSoon() {
        guard !paused else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        guard !paused else { return }
        var groups: [Group] = []
        var seen = Set<ObjectIdentifier>()
        // Front to back, so the front window comes back in front.
        for window in NSApp.orderedWindows where window.isVisible || window.isMiniaturized {
            guard !seen.contains(ObjectIdentifier(window)), snapshot(window) != nil else { continue }
            let members = window.tabbedWindows ?? [window]
            members.forEach { seen.insert(ObjectIdentifier($0)) }
            let tabs = members.compactMap(snapshot)
            guard !tabs.isEmpty else { continue }
            let selected = members.firstIndex { $0 === window.tabGroup?.selectedWindow } ?? 0
            groups.append(Group(tabs: tabs, selected: min(selected, tabs.count - 1)))
        }
        if let data = try? JSONEncoder().encode(groups) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    private func snapshot(_ window: NSWindow) -> Snapshot? {
        guard let e = entries.values.first(where: { $0.window === window }) else { return nil }
        let r = e.router
        let task: String? = { if case .task(let key)? = r.currentPath.last { return key } else { return nil } }()
        return Snapshot(section: r.section.restorationKey, task: task,
                        inspected: r.showInspector && !r.showAssistant ? r.inspectedTask : nil,
                        frame: NSStringFromRect(window.frame))
    }

    // MARK: restoring

    /// Restored windows that haven't appeared yet (their `WindowPlace.id`s).
    private var restoring: Set<UUID> = []
    /// Per saved group, front to back: the window to select and bring forward when all are back.
    private var restoreFront: [UUID] = []
    private var restoreDeadline: Task<Void, Never>?

    /// Called by the first window to appear (registered as `id`). Puts the saved front window's
    /// page into it (unless `keepPage`: a link or notification is waiting for it) and opens the
    /// rest at once: each saved group's first tab as a window with its frame, the others as tabs
    /// that join it by id, in their saved order. No timing: windows join their groups whenever
    /// they appear. The saved tabs are selected and the front window raised when all are back.
    func restore(into router: Router, window: NSWindow, id: UUID, keepPage: Bool = false, open: @escaping (WindowPlace) -> Void) {
        guard !restored else { return }
        restored = true
        if launchedAtLogin, !keepPage {
            paused = true
            window.orderOut(nil)
            paused = false
            return
        }
        guard let data = UserDefaults.standard.data(forKey: Self.key),
              let groups = try? JSONDecoder().decode([Group].self, from: data), let first = groups.first?.tabs.first else { return }
        paused = true
        apply(first, to: router, window: window, page: !keepPage)
        var places: [WindowPlace] = []
        restoreFront = []
        for (g, group) in groups.enumerated() {
            // The group's window: the existing window for the first group, else a new one.
            let hostID = g == 0 ? id : UUID()
            var ids = [hostID]
            for (t, tab) in group.tabs.enumerated() where !(g == 0 && t == 0) {
                let placeID = t == 0 ? hostID : UUID()
                places.append(WindowPlace(id: placeID, task: tab.task, section: tab.section, inspected: tab.inspected,
                                          frame: t == 0 ? tab.frame : nil, tabHost: t == 0 ? nil : hostID, tabIndex: t == 0 ? nil : t))
                if t > 0 { ids.append(placeID) }
            }
            restoreFront.append(ids[min(group.selected, ids.count - 1)])
        }
        guard !places.isEmpty else {
            finishRestore()
            return
        }
        restoring = Set(places.map(\.id))
        places.forEach(open)
        // A window that never appears mustn't leave saving paused.
        restoreDeadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.finishRestore()
        }
    }

    /// Every restored window is back: select each group's saved tab, stack the windows in their
    /// saved order with the saved front window key, and start saving again.
    private func finishRestore() {
        restoreDeadline?.cancel()
        restoreDeadline = nil
        restoring = []
        let windows = restoreFront.compactMap { entries[$0]?.window }
        restoreFront = []
        for w in windows.reversed() {
            w.tabGroup?.selectedWindow = w
            w.orderFront(nil)
        }
        windows.first?.makeKeyAndOrderFront(nil)
        paused = false
        saveNow()
    }

    /// Puts a snapshot's place into a window's router (and frame).
    func apply(_ s: Snapshot, to router: Router, window: NSWindow?, page: Bool = true) {
        if page {
            if let section = AppSection(restorationKey: s.section) {
                if case .board(let id) = section { router.openBoard(id) } else { router.section = section }
            }
            if let task = s.task { router.openTaskPage(task) }
            if let key = s.inspected { router.openTask(key) }
        }
        if let f = s.frame, let window {
            let rect = NSRectFromString(f)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(rect) }) { window.setFrame(rect, display: true) }
        }
    }
}

extension AppSection {
    /// A stable name for saving where a window was.
    var restorationKey: String {
        switch self {
        case .home, .settings, .members: "home"
        case .myTasks: "myTasks"
        case .boards: "boards"
        case .inbox: "inbox"
        case .search: "search"
        case .team: "team"
        case .reports: "reports"
        case .activity: "activity"
        case .analytics: "analytics"
        case .timesheet: "timesheet"
        case .workload: "workload"
        case .workspaceSettings, .admin: "workspaceSettings"
        case .board(let id): "board:\(id)"
        }
    }

    init?(restorationKey key: String) {
        if key.hasPrefix("board:") { self = .board(String(key.dropFirst(6))); return }
        let all: [AppSection] = [.home, .myTasks, .boards, .inbox, .search, .team, .reports, .activity, .analytics,
                                 .timesheet, .workload, .workspaceSettings]
        guard let s = all.first(where: { $0.restorationKey == key }) else { return nil }
        self = s
    }
}
