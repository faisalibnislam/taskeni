import AppKit
import Observation

/// The calendar day, updated when it changes (midnight, a time zone change, waking from sleep on
/// another day), so labels that depend on today (Home's date, the Inbox's "Yesterday") move on
/// without a timer. Changing day also refreshes Home, which moves the due dates on.
@MainActor @Observable
final class DayClock {
    static let shared = DayClock()

    /// The start of today.
    private(set) var day = Calendar.current.startOfDay(for: .now)

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { DayClock.shared.check() }
            })
        }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { DayClock.shared.check() }
        })
    }

    /// Moves `day` on if the date changed, and refreshes Home for the new day.
    func check() {
        let now = Calendar.current.startOfDay(for: .now)
        guard now != day else { return }
        day = now
        Task { await AppState.shared.refreshHome() }
    }
}
