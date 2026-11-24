import AppKit
import XCTest

/// Opens every sheet, popover, alert and panel it can reach on sample data and keeps a screenshot
/// of each as an attachment named after the modal ("board.newList", "task.snooze", …).
///
/// Most modals open through the Debug launch argument `--modal <name>` (Support/DebugModal.swift;
/// each view handles its own names next to the state it sets). Export the pictures with
/// `xcrun xcresulttool export attachments --path <xcresult> --output-path <dir>`.
///
/// `TEST_RUNNER_TASKENI_TOUR_APPEARANCE=dark` shoots dark mode; `TEST_RUNNER_TASKENI_TOUR_ONLY=board.,task.snooze`
/// keeps the modals whose names start with one of the prefixes.
final class ModalTourUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private struct Stop {
        let name: String
        let args: [String]
        /// No `--modal`: the section itself is the modal (palette, quick add) or it's a panel.
        var plain = false
        var panel = false
    }

    private static func stops(_ section: [String], _ names: [String]) -> [Stop] {
        names.map { Stop(name: $0, args: section) }
    }

    private static let board = ["--section", "board", "--no-guide"]
    private static let task = ["--section", "task-page"]
    private static func boardSettings(_ page: String) -> [String] { ["--section", "boardsettings", "--boardsettings-page", page] }
    private static func workspace(_ page: String) -> [String] { ["--section", "workspace-settings", "--workspace-page", page] }

    // MARK: tours

    func testBoardModals() {
        tour(Self.stops(Self.board, ["board.filter", "board.newList", "board.saveFilter", "board.guide", "board.archived", "board.legend",
                                     "board.renameList", "board.limit", "board.due", "board.assign", "board.labels", "board.move",
                                     "board.moveToBoard", "board.alsoShow", "board.delete"])
             + Self.stops(["--section", "board-calendar", "--no-guide"], ["board.calendarAdd"]))
    }

    func testTaskModals() {
        tour(Self.stops(Self.task, ["task.series", "task.seriesEnd", "task.proof", "task.move", "task.place", "task.snooze", "task.dueSheet",
                                    "task.presenter.move", "task.picker.due", "task.picker.start", "task.picker.labels", "task.picker.assignees",
                                    "task.picker.move", "task.picker.estimate", "task.picker.log", "task.checklistDelete", "task.blocker"]))
    }

    func testPagesModals() {
        tour(Self.stops(["--section", "home"], ["home.taskSet", "home.info"])
             + Self.stops(["--section", "inbox"], ["inbox.markAll", "inbox.archiveAll", "inbox.filter"])
             + Self.stops(["--section", "inbox", "--inbox-select"], ["inbox.remind"])
             + Self.stops(["--section", "mytasks"], ["mytasks.trash"])
             + Self.stops(["--section", "boards"], ["boards.new"])
             + Self.stops(["--section", "panel-keni"], ["keni.rename", "keni.delete"])
             + Self.stops(["--section", "team"], ["team.taskSet", "team.assign", "team.due", "team.scope"])
             + Self.stops(["--section", "person"], ["person.reassign"])
             + Self.stops(["--section", "timesheet"], ["timesheet.entries"])
             + Self.stops(["--section", "analytics"], ["analytics.taskSet", "analytics.scorecard", "analytics.people"])
             + [Stop(name: "palette", args: ["--section", "palette"], plain: true),
                Stop(name: "quickadd", args: ["--section", "quickadd"], plain: true)])
    }

    func testBoardSettingsModals() {
        tour(Self.stops(Self.boardSettings("general"), ["bs.duplicate", "bs.newCategory", "bs.colours", "bs.icons", "bs.archiveBoard", "bs.deleteBoard"])
             + Self.stops(Self.boardSettings("lists"), ["bs.list", "bs.listArchive"])
             + Self.stops(Self.boardSettings("labels"), ["bs.label", "bs.labelDelete"])
             + Self.stops(Self.boardSettings("fields"), ["bs.field", "bs.fieldDelete"])
             + Self.stops(Self.boardSettings("templates"), ["bs.template", "bs.templateDelete"])
             + Self.stops(Self.boardSettings("automations"), ["bs.rule", "bs.ruleDelete"])
             + Self.stops(Self.boardSettings("members"), ["bs.memberRemove"])
             + Self.stops(Self.boardSettings("sharing"), ["bs.rotateLink"])
             + Self.stops(Self.boardSettings("email"), ["bs.newAddress"]))
    }

    func testWorkspaceModals() {
        tour(Self.stops(Self.workspace("workspace"), ["workspace.new", "workspace.confirmField"])
             + Self.stops(Self.workspace("members"), ["workspace.invite"])
             + Self.stops(Self.workspace("integrations"), ["workspace.github", "workspace.calendarFeed", "workspace.slack"])
             + Self.stops(Self.workspace("developers"), ["workspace.agentKey", "workspace.token", "workspace.addHook", "workspace.hook", "workspace.confirm"])
             + Self.stops(Self.workspace("data"), ["workspace.csv", "workspace.restore"]))
    }

    func testSettingsAndPanels() {
        tour(Self.stops(["--section", "settings", "--settings-tab", "account"],
                        ["settings.password", "settings.twoStep", "settings.backupCodes", "settings.deleteAccount", "settings.signOut", "settings.timeZone"])
             + [Stop(name: "panel.menubar", args: ["--menubar-panel", "--menubar-tab", "today"], plain: true, panel: true),
                Stop(name: "panel.quickadd", args: ["--quickadd-bar"], plain: true, panel: true)])
    }

    // MARK: running

    private var appearance: String { ProcessInfo.processInfo.environment["TASKENI_TOUR_APPEARANCE"] ?? "light" }

    private func wanted(_ name: String) -> Bool {
        guard let only = ProcessInfo.processInfo.environment["TASKENI_TOUR_ONLY"], !only.isEmpty else { return true }
        return only.split(separator: ",").contains { name.hasPrefix($0) }
    }

    private func tour(_ stops: [Stop]) {
        var missing: [String] = []
        for stop in stops where wanted(stop.name) {
            let app = XCUIApplication()
            app.launchArguments = ["--demo-data", "-ApplePersistenceIgnoreState", "YES", "--appearance", appearance] + stop.args
                + (stop.plain ? [] : ["--modal", stop.name])
            app.launch()
            _ = app.windows.firstMatch.waitForExistence(timeout: 10)
            let shown = stop.panel ? true : waitForModal(app)
            Thread.sleep(forTimeInterval: stop.panel ? 3 : 0.8)  // let the sheet or popover finish animating in
            if !shown { missing.append(stop.name) }
            // No dots: xcresulttool treats what follows one as the file extension.
            capture(app, name: (shown ? "" : "nomodal-") + stop.name.replacingOccurrences(of: ".", with: "-") + "-" + appearance, panel: stop.panel)
            app.terminate()
        }
        if !missing.isEmpty { print("ModalTour: no modal found for \(missing.joined(separator: ", "))") }
    }

    private static let modalTypes: [XCUIElement.ElementType] = [.sheet, .popover, .dialog]

    private func waitForModal(_ app: XCUIApplication) -> Bool {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if Self.modalTypes.contains(where: { app.descendants(matching: $0).firstMatch.exists }) { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return false
    }

    /// The window that holds the modal (or the front window), plus any popover or sheet sticking
    /// out of it, cropped from a screen shot.
    private func capture(_ app: XCUIApplication, name: String, panel: Bool) {
        var rect = CGRect.null
        if panel {
            for w in app.windows.allElementsBoundByIndex where w.exists && w.frame.width > 40 { rect = rect.union(w.frame) }
        } else {
            var window = app.windows.firstMatch
            for type in Self.modalTypes {
                let holder = app.windows.containing(type, identifier: nil).firstMatch
                if holder.exists { window = holder; break }
            }
            if window.exists { rect = window.frame }
            for type in Self.modalTypes {
                for e in app.descendants(matching: type).allElementsBoundByIndex where e.exists { rect = rect.union(e.frame) }
            }
        }
        let shot = XCUIScreen.main.screenshot()
        let attachment: XCTAttachment
        if let cropped = crop(shot.image, to: rect.insetBy(dx: -8, dy: -8)) {
            attachment = XCTAttachment(image: cropped)
        } else {
            attachment = XCTAttachment(screenshot: shot)
        }
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func crop(_ image: NSImage, to rect: CGRect) -> NSImage? {
        guard !rect.isNull, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let screen = NSScreen.screens.first?.frame, screen.width > 0 else { return nil }
        let scale = CGFloat(cg.width) / screen.width
        let bounds = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
        let pixels = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
            .integral.intersection(bounds)
        guard !pixels.isEmpty, let part = cg.cropping(to: pixels) else { return nil }
        return NSImage(cgImage: part, size: NSSize(width: pixels.width / scale, height: pixels.height / scale))
    }
}
