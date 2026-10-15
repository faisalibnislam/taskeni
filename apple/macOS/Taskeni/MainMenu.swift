import AppKit
import Carbon.HIToolbox
import TaskeniKit

/// The main menu, built in code. Edit-menu items use the responder chain (target nil), so
/// undo/cut/copy/paste/select-all go to the focused field inside the web view.
@MainActor
enum MainMenu {
    private static weak var quickAddItem: NSMenuItem?

    static func build(app: AppDelegate) -> NSMenu {
        let main = NSMenu()
        let browser = app.mainWindow!

        // App
        let appMenu = submenu(main, "Taskeni")
        appMenu.addItem(withTitle: "About Taskeni", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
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
        let quick = item("Quick Add…", #selector(AppDelegate.showQuickAdd), "", target: app)
        quickAddItem = quick
        file.addItem(quick)
        file.addItem(item("Taskeni Window", #selector(AppDelegate.showMainWindow), "0", target: app))
        file.addItem(.separator())
        file.addItem(item("Open in Browser", #selector(MainWindowController.openInBrowser(_:)), "", target: browser))
        file.addItem(item("Copy Link to Page", #selector(MainWindowController.copyPageLink(_:)), "c", [.command, .shift], target: browser))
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
        edit.addItem(item("Search Taskeni…", #selector(MainWindowController.focusWebSearch(_:)), "f", target: browser))

        // View
        let view = submenu(main, "View")
        view.addItem(item("Reload Page", #selector(MainWindowController.reloadPage(_:)), "r", target: browser))
        view.addItem(item("Reload Ignoring Cache", #selector(MainWindowController.reloadFromOrigin(_:)), "r", [.command, .option], target: browser))
        view.addItem(.separator())
        view.addItem(item("Actual Size", #selector(MainWindowController.actualSize(_:)), "0", [.command, .option], target: browser))
        view.addItem(item("Zoom In", #selector(MainWindowController.zoomIn(_:)), "+", target: browser))
        view.addItem(item("Zoom Out", #selector(MainWindowController.zoomOut(_:)), "-", target: browser))
        view.addItem(.separator())
        view.addItem(item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]))

        // Go
        let go = submenu(main, "Go")
        go.addItem(item("Back", #selector(MainWindowController.goBack(_:)), "[", target: browser))
        go.addItem(item("Forward", #selector(MainWindowController.goForward(_:)), "]", target: browser))
        go.addItem(.separator())
        go.addItem(item("Home", #selector(MainWindowController.goHome(_:)), "h", [.command, .shift], target: browser))
        go.addItem(item("My Tasks", #selector(MainWindowController.goMyTasks(_:)), "m", [.command, .shift], target: browser))
        go.addItem(item("Boards", #selector(MainWindowController.goBoards(_:)), "b", [.command, .shift], target: browser))
        go.addItem(item("Notifications", #selector(MainWindowController.goInbox(_:)), "i", [.command, .shift], target: browser))
        go.addItem(item("Search", #selector(MainWindowController.goSearch(_:)), "", target: browser))

        // Window
        let window = submenu(main, "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window

        // Help
        let help = submenu(main, "Help")
        help.addItem(item("Get an API Token…", #selector(AppDelegate.openHelp), "", target: app))
        help.addItem(item("Keyboard Shortcuts", #selector(AppDelegate.openShortcutsSheet), "", target: app))
        NSApp.helpMenu = help

        updateQuickAddShortcut()
        return main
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

    private static func item(_ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags = [.command], target: AnyObject? = nil) -> NSMenuItem {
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

    /// The web app's own "?" shortcuts sheet.
    @objc func openShortcutsSheet() {
        showMainWindow()
        mainWindow.webView.evaluateJavaScript("document.body.dispatchEvent(new KeyboardEvent('keydown', { key: '?', bubbles: true }))", completionHandler: nil)
    }
}
