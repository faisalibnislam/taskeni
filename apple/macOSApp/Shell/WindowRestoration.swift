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

    private final class Entry {
        let router: Router
        weak var window: NSWindow?
        init(router: Router) { self.router = router }
    }

    private var entries: [UUID: Entry] = [:]
    private var restored = false
    private var saveTask: Task<Void, Never>?
    /// True while windows open and close for a restore or a login launch (nothing is saved then).
    private var paused = false

    /// Launched at login: windows stay closed until Taskeni is opened (the menu bar works).
    var launchedAtLogin = false

    // MARK: tracking

    func register(_ id: UUID, router: Router, window: NSWindow) {
        let e = entries[id] ?? Entry(router: router)
        e.window = window
        entries[id] = e
        saveSoon()
    }

    func unregister(_ id: UUID) {
        entries[id] = nil
        saveSoon()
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

    /// Called by the first window to appear. Puts the saved front window's page into it and opens
    /// the rest (windows, and tabs in their groups).
    func restore(into router: Router, window: NSWindow, open: @escaping (WindowPlace) -> Void) {
        guard !restored else { return }
        restored = true
        if launchedAtLogin {
            paused = true
            window.orderOut(nil)
            paused = false
            return
        }
        guard let data = UserDefaults.standard.data(forKey: Self.key),
              let groups = try? JSONDecoder().decode([Group].self, from: data), let first = groups.first?.tabs.first else { return }
        paused = true
        apply(first, to: router, window: window)
        Task {
            // The first group's other tabs, then the other groups (each a window with its tabs).
            var host: NSWindow? = window
            for (g, group) in groups.enumerated() {
                for (t, tab) in group.tabs.enumerated() where !(g == 0 && t == 0) {
                    let asTab = t > 0
                    if asTab { WindowTabs.host = host }
                    open(WindowPlace(task: tab.task, section: tab.section, inspected: tab.inspected, frame: asTab ? nil : tab.frame, asTab: asTab))
                    try? await Task.sleep(for: .milliseconds(350))
                    if t == 0 { host = NSApp.keyWindow }
                }
                if g == 0 { host = nil }
            }
            // The saved front window ends up in front.
            window.makeKeyAndOrderFront(nil)
            paused = false
            saveNow()
        }
    }

    /// Puts a snapshot's place into a window's router (and frame).
    func apply(_ s: Snapshot, to router: Router, window: NSWindow?) {
        if let section = AppSection(restorationKey: s.section) {
            if case .board(let id) = section { router.openBoard(id) } else { router.section = section }
        }
        if let task = s.task { router.openTaskPage(task) }
        if let key = s.inspected { router.openTask(key) }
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
