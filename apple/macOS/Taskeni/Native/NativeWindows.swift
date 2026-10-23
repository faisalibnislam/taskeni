import AppKit
import SwiftUI
import TaskeniKit

/// One Taskeni window (or tab): the shared sidebar layout, natively, with its own `Router`.
@MainActor
final class NativeWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let router: Router
    private unowned let manager: NativeWindowManager

    init(manager: NativeWindowManager, section: AppSection, frame: NSRect?) {
        self.manager = manager
        router = Router(section: section, sidebar: true)
        let root = MacRootView(state: .shared).environment(router)
        let host = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "taskeni"
        window.setContentSize(NSSize(width: 1180, height: 780))
        window.minSize = NSSize(width: 760, height: 480)
        window.isReleasedWhenClosed = false
        window.title = "Taskeni"
        if let frame { window.setFrame(frame, display: false) } else { window.center() }
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: window

    func windowDidBecomeKey(_ notification: Notification) {
        AppState.shared.router = router
        manager.didActivate(self)
    }

    func windowWillClose(_ notification: Notification) {
        manager.closed(self)
    }

    func windowDidMove(_ notification: Notification) { manager.saveSoon() }
    func windowDidResize(_ notification: Notification) { manager.saveSoon() }

    // MARK: menu actions (File, Go, View)

    @objc func newTask(_ sender: Any?) { router.showQuickAdd = true }
    @objc func goHome(_ sender: Any?) { go(.home) }
    @objc func goMyTasks(_ sender: Any?) { go(.home) }
    @objc func goInbox(_ sender: Any?) { go(.inbox) }
    @objc func goBoards(_ sender: Any?) { go(.boards) }
    @objc func goSearch(_ sender: Any?) { go(.search) }
    @objc func focusWebSearch(_ sender: Any?) { go(.search) }
    @objc func askKeni(_ sender: Any?) { router.showAssistant = true }
    @objc func openSettingsSection(_ sender: Any?) { go(.settings) }

    @objc func openBoard(_ sender: Any?) {
        guard let id = (sender as? NSMenuItem)?.representedObject as? String else { return }
        showWindow(nil)
        router.openBoard(id)
    }

    /// View › Board, List, Table, Calendar, Timeline (⌘1–5) for the board in front.
    @objc func setBoardView(_ sender: Any?) {
        guard case .board(let id) = router.section, let tag = (sender as? NSMenuItem)?.tag else { return }
        let kinds: [BoardViewKind] = [.board, .list, .table, .calendar, .timeline]
        guard kinds.indices.contains(tag) else { return }
        NotificationCenter.default.post(name: .taskeniSetBoardView, object: id, userInfo: ["view": kinds[tag].rawValue])
    }

    @objc func toggleTaskeniSidebar(_ sender: Any?) {
        NSApp.sendAction(#selector(NSSplitViewController.toggleSidebar(_:)), to: nil, from: sender)
    }

    @objc func goBack(_ sender: Any?) {
        switch router.section {
        case .home: _ = router.homePath.popLast()
        case .boards, .board: _ = router.boardsPath.popLast()
        case .inbox: _ = router.inboxPath.popLast()
        case .search: _ = router.searchPath.popLast()
        case .settings, .reports, .analytics: break
        }
    }

    @objc func goForward(_ sender: Any?) {}

    @objc func reloadPage(_ sender: Any?) {
        Task { await AppState.shared.refreshAll() }
        if case .board(let id) = router.section { NotificationCenter.default.post(name: .taskeniBoardChanged, object: id) }
    }

    @objc func reloadFromOrigin(_ sender: Any?) { reloadPage(sender) }

    /// File › Copy Link to Page: the web address of what's on screen.
    @objc func copyPageLink(_ sender: Any?) {
        Clipboard.copy(pageURL)
        AppState.shared.toast = ToastMessage(text: "Link copied", icon: "link")
    }

    @objc func openInBrowser(_ sender: Any?) { NSWorkspace.shared.open(pageURL) }

    @objc func openShortcutsSheet(_ sender: Any?) {}

    private var pageURL: URL {
        let server = AppState.shared.server
        switch router.section {
        case .home:
            if case .task(let key) = router.homePath.last { return server.appURL(path: "/t/\(key)") }
            return server.appURL(path: "/home")
        case .board(let id): return server.appURL(path: "/b/\(id)")
        case .boards: return server.appURL(path: "/boards")
        case .inbox: return server.appURL(path: "/inbox")
        case .search: return server.appURL(path: "/search")
        case .settings: return server.appURL(path: "/settings")
        case .reports: return server.appURL(path: "/reports")
        case .analytics: return server.appURL(path: "/home")
        }
    }

    private func go(_ section: AppSection) {
        showWindow(nil)
        router.section = section
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(setBoardView(_:)):
            if case .board = router.section { return true }
            return false
        case #selector(goForward(_:)), #selector(openShortcutsSheet(_:)):
            return false
        default:
            return true
        }
    }

    /// For saving: "home", "board:b_…" and so on.
    var sectionCode: String {
        switch router.section {
        case .home: return "home"
        case .boards: return "boards"
        case .board(let id): return "board:" + id
        case .inbox: return "inbox"
        case .search: return "search"
        case .settings: return "settings"
        case .reports: return "reports"
        case .analytics: return "analytics"
        }
    }

    static func section(_ code: String) -> AppSection {
        if code.hasPrefix("board:") { return .board(String(code.dropFirst(6))) }
        switch code {
        case "boards": return .boards
        case "inbox": return .inbox
        case "search": return .search
        case "settings": return .settings
        case "reports": return .reports
        case "analytics": return .analytics
        default: return .home
        }
    }
}

/// Every Taskeni window and tab, saved as they change and reopened at launch.
@MainActor
final class NativeWindowManager {
    private(set) var controllers: [NativeWindowController] = []
    private weak var lastActive: NativeWindowController?
    private var saveScheduled = false
    private static let saveKey = "nativeWindows"

    var front: NativeWindowController? {
        if let key = NSApp.keyWindow, let c = controllers.first(where: { $0.window === key }) { return c }
        if let last = lastActive, last.window?.isVisible == true { return last }
        return controllers.first { $0.window?.isVisible == true } ?? controllers.first
    }

    var hasVisibleWindow: Bool { controllers.contains { $0.window?.isVisible == true || $0.window?.isMiniaturized == true } }

    func frontOrNew() -> NativeWindowController {
        if let f = front { return f }
        return make(section: .home, frame: nil)
    }

    func showWindows() {
        let c = frontOrNew()
        c.showWindow(nil)
        AppState.shared.router = c.router
        NSApp.activate()
    }

    @discardableResult
    func newWindow(section: AppSection = .home) -> NativeWindowController {
        let from = front?.window
        let c = make(section: section, frame: from?.frame)
        if let from, let w = c.window {
            let next = w.cascadeTopLeft(from: NSPoint(x: from.frame.minX, y: from.frame.maxY))
            w.cascadeTopLeft(from: next)
        }
        c.showWindow(nil)
        saveSoon()
        return c
    }

    /// ⌘T: a tab next to the front window.
    func newTab() {
        guard let host = front?.window else { newWindow(); return }
        let c = make(section: front?.router.section ?? .home, frame: host.frame)
        if let w = c.window { host.addTabbedWindow(w, ordered: .above); w.makeKeyAndOrderFront(nil) }
        saveSoon()
    }

    private func make(section: AppSection, frame: NSRect?) -> NativeWindowController {
        let c = NativeWindowController(manager: self, section: section, frame: frame)
        controllers.append(c)
        return c
    }

    func didActivate(_ c: NativeWindowController) {
        lastActive = c
        saveSoon()
    }

    func closed(_ c: NativeWindowController) {
        controllers.removeAll { $0 === c }
        saveSoon()
    }

    // MARK: saving and restoring

    private struct Saved: Codable {
        struct Group: Codable { var frame: String; var tabs: [String]; var selected: Int }
        var groups: [Group]
    }

    func saveSoon() {
        guard !saveScheduled else { return }
        saveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.saveScheduled = false
            self?.saveNow()
        }
    }

    func saveNow() {
        var seen = Set<ObjectIdentifier>()
        var groups: [Saved.Group] = []
        for w in NSApp.orderedWindows {
            guard let c = controllers.first(where: { $0.window === w }), !seen.contains(ObjectIdentifier(c)) else { continue }
            let members = (w.tabbedWindows ?? [w]).compactMap { tw in controllers.first { $0.window === tw } }
            members.forEach { seen.insert(ObjectIdentifier($0)) }
            let selected = members.firstIndex { $0.window === (w.tabGroup?.selectedWindow ?? w) } ?? 0
            groups.append(.init(frame: NSStringFromRect(w.frame), tabs: members.map(\.sectionCode), selected: selected))
        }
        if let data = try? JSONEncoder().encode(Saved(groups: groups)) { UserDefaults.standard.set(data, forKey: Self.saveKey) }
    }

    /// Reopens the windows and tabs from last time (or one window on Home).
    func restore(show: Bool) {
        guard let data = UserDefaults.standard.data(forKey: Self.saveKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data), !saved.groups.isEmpty else {
            let c = make(section: .home, frame: nil)
            if show { c.showWindow(nil); AppState.shared.router = c.router }
            return
        }
        for group in saved.groups.reversed() {
            let frame = NSRectFromString(group.frame)
            let members = group.tabs.map { make(section: NativeWindowController.section($0), frame: frame.isEmpty ? nil : frame) }
            guard let first = members.first?.window else { continue }
            for m in members.dropFirst() { if let w = m.window { first.addTabbedWindow(w, ordered: .above) } }
            if show {
                let pick = members.indices.contains(group.selected) ? members[group.selected] : members[0]
                pick.window?.makeKeyAndOrderFront(nil)
                AppState.shared.router = pick.router
            }
        }
    }
}
