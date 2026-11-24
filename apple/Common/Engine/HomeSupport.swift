import Foundation
import Observation
import TaskeniKit
import UserNotifications
#if os(macOS)
import AppKit
#endif


/// Home's cards about your own work (web: features/home/MyHome.jsx), below At a glance, Your tasks
/// and Inbox, in pairs that sit side by side when there's room: My week ahead + Waiting on me, Done
/// lately + My track record, My time this week + My boards, then Following. The data comes in
/// one call (GET /home/mine); the track record is GET /team (members get their own record).
@MainActor
@Observable
final class MyHomeStore {
    static let shared = MyHomeStore()
    private(set) var data: MyHomeData?
    private(set) var record: TeamScreen.Record?
    private(set) var recordLoading = false
    var days = 30 {
        didSet { Task { await loadRecord() } }
    }

    func load() async {
        guard let api = AppState.shared.session.api() else { return }
        let offset = TimeZone.current.secondsFromGMT() / 60
        if let d = try? await api.myHome(today: DueText.local(.now), offsetMinutes: offset) { data = d }
    }

    func loadRecord() async {
        guard let api = AppState.shared.session.api() else { return }
        recordLoading = true
        defer { recordLoading = false }
        if let s = try? await api.team(days: days) { record = s.records.first { $0.userId == s.me } }
    }

    func reset() {
        data = nil
        record = nil
    }
}

/// The last few tasks you opened, newest first, for search's start screen. Kept on this device.
enum RecentTasks {
    /// `detail` is the grey line: "TSK-12 · Marketing", or "in Social Media Creation" for a subtask.
    struct Entry { let key: String; let title: String; let detail: String }
    private static let storeKey = "recentTasks.v2"

    static var list: [Entry] {
        (UserDefaults.standard.string(forKey: storeKey) ?? "").split(separator: "\n").compactMap { line in
            let p = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            return p.count == 3 ? Entry(key: p[0], title: p[2], detail: p[1]) : nil
        }
    }

    static func add(key: String, title: String, detail: String) {
        guard !key.isEmpty else { return }
        let clean = { (s: String) in s.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }
        let line = [key, clean(detail), clean(title)].joined(separator: "\t")
        let rest = list.filter { $0.key != key }.map { [$0.key, $0.detail, $0.title].joined(separator: "\t") }
        UserDefaults.standard.set(([line] + rest).prefix(5).joined(separator: "\n"), forKey: storeKey)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: storeKey) }
}


/// The app icon badge, only when notifications are allowed (never triggers a permission prompt).
enum AppBadge {
    static func set(_ count: Int) async {
        #if os(macOS)
        // The Dock badge needs no notification permission on the Mac.
        await MainActor.run { NSApp?.dockTile.badgeLabel = count > 0 ? String(count) : nil }
        #else
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus

        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        try? await UNUserNotificationCenter.current().setBadgeCount(count)
        #endif
    }
}
