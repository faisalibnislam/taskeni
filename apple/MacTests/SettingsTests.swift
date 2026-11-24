import Carbon.HIToolbox
import TaskeniKit
import XCTest
@testable import Taskeni

/// The Settings window's pane routing and helpers, and the Mac sign-in flow's rules.
@MainActor
final class SettingsTests: XCTestCase {
    func testLinksOpenTheRightPane() {
        XCTAssertEqual(MacSettingsTab(page: .root), .general)
        XCTAssertEqual(MacSettingsTab(page: .profile), .account)
        XCTAssertEqual(MacSettingsTab(page: .security), .account)
        XCTAssertEqual(MacSettingsTab(page: .notifications), .notifications)
        XCTAssertEqual(MacSettingsTab(page: .appearance), .appearance)
        // Workspace pages belong to Workspace Settings in the main window, never this window.
        XCTAssertEqual(MacSettingsTab(page: .members), .general)
    }

    func testEveryPaneHasATitleAndIcon() {
        for tab in MacSettingsTab.allCases {
            XCTAssertFalse(tab.title.isEmpty)
            XCTAssertNotNil(Lucide.icon(tab.icon), "\(tab.icon) is in the Lucide set")
        }
    }

    func testSummaryTimeRoundTrips() {
        for minutes in [0, 8 * 60, 8 * 60 + 30, 23 * 60 + 59] {
            XCTAssertEqual(GeneralSettingsPane.minutes(GeneralSettingsPane.date(minutes: minutes)), minutes)
        }
    }

    func testShortcutsListStartsWithTheGlobalShortcut() {
        let display = KeyCombo.display(keyCode: Preferences.defaultHotKeyCode, modifiers: Preferences.defaultHotKeyModifiers)
        XCTAssertEqual(display, "⌃⌥Space")
        let groups = ShortcutsSettingsPane.groups(globalKeys: display)
        XCTAssertEqual(groups.first?.items.first?.keys, display)
        XCTAssertEqual(ShortcutsSettingsPane.groups(globalKeys: nil).first?.items.first?.keys, String(localized: "Off"))
        // No shortcut is listed twice in one group.
        for g in groups { XCTAssertEqual(Set(g.items).count, g.items.count, g.title) }
    }

    func testKeyComboModifiersInMacOrder() {
        let all = UInt32(cmdKey | optionKey | controlKey | shiftKey)
        XCTAssertEqual(KeyCombo.display(keyCode: UInt32(kVK_Return), modifiers: all), "⌃⌥⇧⌘↩")
        XCTAssertEqual(KeyCombo.carbonModifiers(from: [.command, .shift]), UInt32(cmdKey | shiftKey))
    }

    func testPasswordRule() {
        XCTAssertTrue(MacSignInFlow.isStrong("abcdefg1"))
        XCTAssertFalse(MacSignInFlow.isStrong("abcdefgh"))
        XCTAssertFalse(MacSignInFlow.isStrong("12345678"))
        XCTAssertFalse(MacSignInFlow.isStrong("abc1"))
    }

    func testTimeZoneLabel() {
        XCTAssertEqual(SettingsTimeZoneRow.label("America/New_York"), "New York")
        XCTAssertEqual(SettingsTimeZoneRow.label(""), String(localized: "Not set"))
    }

    #if DEBUG
    func testDecliningTheLastInvitationKeepsTheWorkspaceList() async {
        let flow = MacSignInFlow()
        flow.preview("workspaces")
        guard case .chooseWorkspace(let list, let invites, _, _) = flow.step, let invite = invites.first else {
            return XCTFail("preview shows the workspace list")
        }
        await flow.decline(invite)
        guard case .chooseWorkspace(let after, let left, _, _) = flow.step else { return XCTFail("still choosing") }
        XCTAssertEqual(after, list)
        XCTAssertTrue(left.isEmpty)
    }

    func testCreatingFromTheListCanGoBack() {
        let flow = MacSignInFlow()
        flow.preview("workspaces")
        let before = flow.step
        flow.startCreating()
        XCTAssertEqual(flow.step, .createWorkspace(name: "Priya Shah", canGoBack: true))
        flow.backToList()
        XCTAssertEqual(flow.step, before)
    }
    #endif
}
