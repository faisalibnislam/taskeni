import XCTest

/// The screenshot tour: every screen on the sample data, saved as PNGs. Opt-in: run with
/// `TEST_RUNNER_TASKENI_TOUR=<folder>` (and optionally `TEST_RUNNER_TASKENI_TOUR_MODE=light-default`,
/// `TEST_RUNNER_TASKENI_TOUR_SECTIONS="home inbox"`). Set the simulator's appearance and text size
/// with `xcrun simctl ui` first; `apple/scripts/ios-screenshot-tour.sh` does all of it.
/// iPad screens are taken in landscape (the sidebar beside the page) and, for the main tabs, in
/// portrait too (the top tab bar).
@MainActor
final class ScreenTourUITests: XCTestCase {
    static let sections = ["home", "mytasks", "inbox", "search", "boards", "board", "board-list", "board-table", "board-calendar",
                           "board-timeline", "boardsettings", "task", "quickadd", "keni", "team", "person", "reports", "activity",
                           "analytics", "settings", "settings.profile", "settings.security", "settings.notifications",
                           "settings.appearance", "settings.workspace", "settings.members", "settings.plan", "settings.integrations",
                           "settings.developers", "settings.data", "settings.workspaceData", "settings.trash", "settings.importData"]
    static let portraitOnPad = ["home", "mytasks", "inbox", "board", "task"]

    func testTour() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["TASKENI_TOUR"], !folder.isEmpty else { throw XCTSkip("Set TEST_RUNNER_TASKENI_TOUR=<folder> for the tour.") }
        let mode = env["TASKENI_TOUR_MODE"] ?? "light-default"
        let list = env["TASKENI_TOUR_SECTIONS"].flatMap { $0.isEmpty ? nil : $0.split(separator: " ").map(String.init) } ?? Self.sections
        let device = UITest.isPad ? "ipad" : "iphone"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for section in list {
            shoot(section, landscape: UITest.isPad, name: "\(folder)/\(section)-\(device)-\(mode).png")
            if UITest.isPad, Self.portraitOnPad.contains(section) {
                shoot(section, landscape: false, name: "\(folder)/\(section)-\(device)-portrait-\(mode).png")
            }
        }
        XCUIDevice.shared.orientation = .portrait
    }

    private func shoot(_ section: String, landscape: Bool, name: String) {
        let app = UITest.launch(section, landscape: landscape)
        _ = app.wait(for: .runningForeground, timeout: 10)
        // Let data, sheets and animations settle.
        Thread.sleep(forTimeInterval: 3.5)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: name))
        app.terminate()
    }
}
