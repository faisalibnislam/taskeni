import XCTest

/// Stress tests for crashes: every screen on a large sample workspace, then a long random walk
/// (taps on whatever is on screen, back, scrolling, rotation, sheets). Opt-in, because they take
/// minutes: run with `TEST_RUNNER_TASKENI_STRESS=1`. `TEST_RUNNER_TASKENI_STRESS_STEPS` (default
/// 300) and `TEST_RUNNER_TASKENI_STRESS_SEED` (default 1) make a walk longer or different; the
/// same seed repeats the same walk. A crash fails the test with the last actions before it.
@MainActor
final class StressUITests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private let scale = ["--demo-scale", "1500", "--demo-many-boards"]

    override func setUpWithError() throws {
        guard env["TASKENI_STRESS"] == "1" else { throw XCTSkip("Set TEST_RUNNER_TASKENI_STRESS=1 for the stress tests.") }
        continueAfterFailure = true
    }

    /// Opens every screen at scale, in portrait and landscape, scrolling each to the end and back.
    func testEveryScreenAtScale() {
        for section in ScreenTourUITests.sections {
            for landscape in [false, true] {
                let app = UITest.launch(section, landscape: landscape, extra: scale)
                guard alive(app, after: "open \(section)\(landscape ? " landscape" : "")") else { continue }
                Thread.sleep(forTimeInterval: 1.5)
                for _ in 0..<4 { app.swipeUp(velocity: .fast) }
                for _ in 0..<4 { app.swipeDown(velocity: .fast) }
                _ = alive(app, after: "scroll \(section)\(landscape ? " landscape" : "")")
                app.terminate()
            }
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// Random taps, back, scrolls, rotations and sheet dismissals, from Home at scale.
    func testRandomWalk() {
        let steps = Int(env["TASKENI_STRESS_STEPS"] ?? "") ?? 300
        var rng = SeededRandom(seed: UInt64(env["TASKENI_STRESS_SEED"] ?? "") ?? 1)
        var app = UITest.launch("home", extra: scale)
        var log: [String] = []
        var crashes = 0
        for step in 0..<steps {
            let action = act(app, rng: &rng)
            log.append("\(step): \(action)")
            if log.count > 15 { log.removeFirst() }
            // A crash leaves the app not running; after going to the background it can take a
            // moment to be in front again, which isn't a crash.
            if app.state != .runningForeground { _ = app.wait(for: .runningForeground, timeout: 6) }
            if app.state == .notRunning || app.state == .unknown {
                crashes += 1
                XCTFail("App stopped after step \(step). Last actions:\n" + log.joined(separator: "\n"))
                UITest.snap("after-crash-\(step)", in: self)
                XCUIDevice.shared.orientation = .portrait
                app = UITest.launch("home", extra: scale)
                log.removeAll()
            }
            if crashes >= 5 { break }
        }
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - Helpers

    private func alive(_ app: XCUIApplication, after what: String) -> Bool {
        if app.wait(for: .runningForeground, timeout: 8), app.state == .runningForeground { return true }
        XCTFail("App not running after: \(what)")
        return false
    }

    /// One random action. Taps are made by coordinate on buttons, cells, switches and fields found
    /// in one accessibility snapshot (fast even on long lists).
    private func act(_ app: XCUIApplication, rng: inout SeededRandom) -> String {
        let roll = Int.random(in: 0..<100, using: &rng)
        let window = app.windows.firstMatch
        switch roll {
        case 0..<55:
            guard let snap = try? app.snapshot() else { return "no snapshot" }
            let screen = window.frame
            var targets: [(String, CGRect)] = []
            collect(snap, into: &targets, screen: screen)
            guard !targets.isEmpty else { return "nothing to tap" }
            let (label, frame) = targets[Int.random(in: 0..<targets.count, using: &rng)]
            let point = window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX - screen.minX, dy: frame.midY - screen.minY))
            point.tap()
            Thread.sleep(forTimeInterval: 0.6)
            return "tap \(label)"
        case 55..<67:
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.exists, back.isHittable { back.tap(); Thread.sleep(forTimeInterval: 0.5); return "back" }
            return "no back"
        case 67..<80:
            if Bool.random(using: &rng) { app.swipeUp(velocity: .fast) } else { app.swipeDown(velocity: .fast) }
            return "scroll"
        case 80..<86:
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            start.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            Thread.sleep(forTimeInterval: 0.5)
            return "drag down (dismiss a sheet)"
        case 86..<91:
            let o: UIDeviceOrientation = XCUIDevice.shared.orientation == .portrait ? .landscapeLeft : .portrait
            XCUIDevice.shared.orientation = o
            Thread.sleep(forTimeInterval: 0.8)
            return "rotate to \(o == .portrait ? "portrait" : "landscape")"
        case 91..<95:
            let cell = app.cells.element(boundBy: Int.random(in: 0..<4, using: &rng))
            if cell.exists, cell.isHittable { cell.swipeLeft(); Thread.sleep(forTimeInterval: 0.5); return "swipe row left" }
            return "no row to swipe"
        case 95..<98:
            let cell = app.cells.element(boundBy: Int.random(in: 0..<4, using: &rng))
            if cell.exists, cell.isHittable { cell.press(forDuration: 1.0); Thread.sleep(forTimeInterval: 0.6); return "long press row" }
            return "no row to press"
        default:
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 1)
            app.activate()
            _ = app.wait(for: .runningForeground, timeout: 6)
            return "background and back"
        }
    }

    /// Tappable elements on screen, skipping the keyboard and anything that signs out.
    private func collect(_ e: XCUIElementSnapshot, into out: inout [(String, CGRect)], screen: CGRect) {
        let kinds: Set<XCUIElement.ElementType> = [.button, .cell, .switch, .textField, .segmentedControl, .tab, .link, .menuItem]
        if e.elementType == .keyboard { return }
        let label = e.label
        let unsafe = ["Sign Out", "Log Out", "Delete Account", "Sign out", "Log out"]
        if kinds.contains(e.elementType), e.isEnabled, !e.frame.isEmpty,
           screen.contains(CGPoint(x: e.frame.midX, y: e.frame.midY)), !unsafe.contains(where: label.contains) {
            out.append(("\(e.elementType.rawValue):\(label.prefix(30))", e.frame))
        }
        for c in e.children { collect(c, into: &out, screen: screen) }
    }
}

/// A small seeded generator so a walk can be repeated (SplitMix64).
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
