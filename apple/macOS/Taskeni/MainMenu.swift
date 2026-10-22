import AppKit
import Carbon.HIToolbox
import Sparkle
import TaskeniKit

/// The main menu, built in code. Window actions use the responder chain (target nil): the key
/// Taskeni window handles them (MainWindowController); with no Taskeni window in front they reach
/// AppDelegate, which forwards them to the front-most one. Edit-menu items go to the focused field
/// inside the web view (undo/cut/copy/paste/select-all).
@MainActor
enum MainMenu {
    private static weak var quickAddItem: NSMenuItem?
    private static weak var goMenu: NSMenu?
    /// Go-menu items from here on are the boards.
    private static let boardsTag = 4242

    static func build(app: AppDelegate) -> NSMenu {
        let main = NSMenu()

        // App
        let appMenu = submenu(main, "Taskeni")
        appMenu.addItem(withTitle: "About Taskeni", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(item("Check for Updates…", #selector(SPUStandardUpdaterController.checkForUpdates(_:)), "", target: app.updater))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Settings…", #selector(AppDelegate.showSettings), ",", target: app))
        appMenu.addItem(.separator())
        let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: "Services")
        NSApp.servicesMenu = services.submenu
        appMenu.addItem(services)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Taskeni", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Taskeni", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // File
        let file = submenu(main, "File")
        file.addItem(item("New Task", #selector(MainWindowController.newTask(_:)), "n"))
        file.addItem(item("New Window", #selector(AppDelegate.newWindow(_:)), "n", [.command, .shift], target: app))
        file.addItem(item("New Tab", #selector(NSResponder.newWindowForTab(_:)), "t"))
        let quick = item("Quick Add…", #selector(AppDelegate.showQuickAdd), "", target: app)
        quickAddItem = quick
        file.addItem(quick)
        file.addItem(.separator())
        file.addItem(item("Open in Browser", #selector(MainWindowController.openInBrowser(_:)), ""))
        file.addItem(item("Copy Link to Page", #selector(MainWindowController.copyPageLink(_:)), "c", [.command, .shift]))
        file.addItem(.separator())
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        // Edit
        let edit = submenu(main, "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(item("Redo", Selector(("redo:")), "z", [.command, .shift]))
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(item("Paste and Match Style", #selector(NSTextView.pasteAsPlainText(_:)), "v", [.command, .option, .shift]))
        edit.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        // ⌘F goes to the web app's search rather than a native find bar.
        edit.addItem(item("Search Taskeni…", #selector(MainWindowController.focusWebSearch(_:)), "f"))

        // View
        let view = submenu(main, "View")
        for (i, title) in ["Board", "List", "Table", "Calendar", "Timeline"].enumerated() {
            let v = item(title, #selector(MainWindowController.setBoardView(_:)), String(i + 1))
            v.tag = i
            view.addItem(v)
        }
        view.addItem(.separator())
        view.addItem(item("Toggle Sidebar", #selector(MainWindowController.toggleTaskeniSidebar(_:)), "s", [.command, .control]))
        view.addItem(.separator())
        view.addItem(item("Reload Page", #selector(MainWindowController.reloadPage(_:)), "r"))
        view.addItem(item("Reload Ignoring Cache", #selector(MainWindowController.reloadFromOrigin(_:)), "r", [.command, .option]))
        view.addItem(.separator())
        view.addItem(item("Actual Size", #selector(MainWindowController.actualSize(_:)), "0", [.command, .option]))
        view.addItem(item("Zoom In", #selector(MainWindowController.zoomIn(_:)), "+"))
        view.addItem(item("Zoom Out", #selector(MainWindowController.zoomOut(_:)), "-"))
        view.addItem(.separator())
        view.addItem(item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]))

        // Go
        let go = submenu(main, "Go")
        go.addItem(item("Back", #selector(MainWindowController.goBack(_:)), "["))
        go.addItem(item("Forward", #selector(MainWindowController.goForward(_:)), "]"))
        go.addItem(.separator())
        go.addItem(item("Home", #selector(MainWindowController.goHome(_:)), "h", [.command, .shift]))
        go.addItem(item("My Tasks", #selector(MainWindowController.goMyTasks(_:)), "m", [.command, .shift]))
        go.addItem(item("Notifications", #selector(MainWindowController.goInbox(_:)), "i", [.command, .shift]))
        go.addItem(item("Boards", #selector(MainWindowController.goBoards(_:)), "b", [.command, .shift]))
        go.addItem(item("Search", #selector(MainWindowController.goSearch(_:)), ""))
        goMenu = go
        setBoards(app.boardList)

        // Window
        let window = submenu(main, "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(item("Taskeni Window", #selector(AppDelegate.showMainWindow), "0", target: app))
        window.addItem(.separator())
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window

        // Help
        let help = submenu(main, "Help")
        help.addItem(item("Get an API Token…", #selector(AppDelegate.openHelp), "", target: app))
        help.addItem(item("Keyboard Shortcuts", #selector(MainWindowController.openShortcutsSheet(_:)), ""))
        NSApp.helpMenu = help

        updateQuickAddShortcut()
        return main
    }

    /// Go menu: every board in the front window's workspace after the fixed items, grouped like the
    /// sidebar (Starred, categories, Boards) when the page sends sections, the first nine on ⌥⌘1–9.
    static func setBoards(_ boards: [BoardRef]) {
        guard let go = goMenu else { return }
        while let last = go.items.last, last.tag == boardsTag { go.removeItem(last) }
        guard !boards.isEmpty else { return }
        let sep = NSMenuItem.separator()
        sep.tag = boardsTag
        go.addItem(sep)
        var i = 0
        for run in BoardRef.grouped(boards) {
            if let title = run.title {
                let header = NSMenuItem.sectionHeader(title: title)
                header.tag = boardsTag
                go.addItem(header)
            }
            for b in run.boards {
                let it = item(b.name, #selector(MainWindowController.openBoard(_:)), i < 9 ? String(i + 1) : "", [.command, .option])
                it.representedObject = b.id
                it.tag = boardsTag
                it.image = boardSwatch(b.colorHex)
                go.addItem(it)
                i += 1
            }
        }
    }

    /// A board's colour tile for the Go and Dock menus: a small rounded square in the board's
    /// pastel colour with a faint dark edge (so it holds up on light and dark menus). The web app's
    /// tiles also carry the board's Lucide icon; native menus show the colour only.
    static func boardSwatch(_ hex: String?) -> NSImage? {
        guard let hex = BoardRef.validHex(hex), let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        let fill = NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        let image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 3.5, yRadius: 3.5)
            fill.setFill()
            path.fill()
            NSColor(srgbRed: 30 / 255, green: 33 / 255, blue: 32 / 255, alpha: 0.18).setStroke()
            path.lineWidth = 0.75
            path.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }

    /// Shows the global shortcut next to File → Quick Add… (display only; Carbon handles the key).
    static func updateQuickAddShortcut() {
        guard let item = quickAddItem else { return }
        let prefs = Preferences()
        guard prefs.hotKeyEnabled, let key = keyEquivalent(for: prefs.hotKeyCode) else {
            item.keyEquivalent = ""
            return
        }
        item.keyEquivalent = key
        var mask: NSEvent.ModifierFlags = []
        let m = prefs.hotKeyModifiers
        if m & UInt32(cmdKey) != 0 { mask.insert(.command) }
        if m & UInt32(optionKey) != 0 { mask.insert(.option) }
        if m & UInt32(controlKey) != 0 { mask.insert(.control) }
        if m & UInt32(shiftKey) != 0 { mask.insert(.shift) }
        item.keyEquivalentModifierMask = mask
    }

    private static func keyEquivalent(for code: UInt32) -> String? {
        if Int(code) == kVK_Space { return " " }
        let name = KeyCombo.keyName(code)
        return name.count == 1 ? name.lowercased() : nil
    }

    private static func submenu(_ main: NSMenu, _ title: String) -> NSMenu {
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        holder.submenu = menu
        main.addItem(holder)
        return menu
    }

    static func item(_ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags = [.command], target: AnyObject? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = modifiers
        i.target = target
        return i
    }
}

extension AppDelegate {
    @objc func openHelp() {
        open(model.server.appURL(path: "/settings/developers"))
    }
}
