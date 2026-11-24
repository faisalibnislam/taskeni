import Foundation
import Synchronization
import TaskeniKit
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// Small engine helpers the stores share. No SwiftUI views here.

// MARK: - Haptics

/// The system's feedback generators, kept prepared so a haptic never lags the tap.
@MainActor
enum Haptics {
    #if os(iOS)
    private static let notice = UINotificationFeedbackGenerator()
    private static let impact = UIImpactFeedbackGenerator(style: .light)
    private static let selection = UISelectionFeedbackGenerator()
    static func success() { notice.notificationOccurred(.success); notice.prepare() }
    static func warning() { notice.notificationOccurred(.warning); notice.prepare() }
    static func error() { notice.notificationOccurred(.error); notice.prepare() }
    static func tap() { impact.impactOccurred(); impact.prepare() }
    static func select() { selection.selectionChanged(); selection.prepare() }
    #else
    // The Mac's trackpad haptics are for alignment and level changes under the pointer (HIG), not
    // for confirmations: success, warning, error and tap give none.
    static func success() {}
    static func warning() {}
    static func error() {}
    static func tap() {}
    static func select() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    #endif
}

// MARK: - Dates

/// Due dates arrive as "YYYY-MM-DD" in the workspace's zone; "today" comes from the server.
enum DueText {
    private static let iso: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Parses "yyyy-MM-dd" (UTC midnight). Memoized and bounded: rows ask for the same few days.
    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        if let hit = parsed.withLock({ $0[s] }) { return hit }
        let d = iso.date(from: s)
        parsed.withLock {
            if $0.count >= 1_000 { $0.removeAll(keepingCapacity: true) }
            $0[s] = d
        }
        return d
    }
    private static let parsed = Mutex<[String: Date?]>([:])
    private static let utc: TimeZone = TimeZone(identifier: "UTC")!
    private static let weekdayStyle = Date.FormatStyle(timeZone: utc).weekday(.wide)
    private static let dayStyle = Date.FormatStyle(timeZone: utc).month(.abbreviated).day()
    private static let dayYearStyle = Date.FormatStyle(timeZone: utc).month(.abbreviated).day().year()

    static func string(_ d: Date) -> String { iso.string(from: d) }
    /// The calendar day of `d` on this device ("today" here, not in UTC).
    static func local(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func days(from today: String, to due: String) -> Int? {
        guard let a = date(today), let b = date(due) else { return nil }
        return Int((b.timeIntervalSince(a) / 86_400).rounded())
    }

    /// Today, Tomorrow, Yesterday, a weekday within the week, then "Oct 10" (with the year when
    /// it isn't this year). Localized.
    static func label(_ due: String, today: String) -> String {
        guard let d = days(from: today, to: due), let date = date(due) else { return due }
        switch d {
        case 0: return String(localized: "Today")
        case 1: return String(localized: "Tomorrow")
        case -1: return String(localized: "Yesterday")
        case 2...6: return date.formatted(weekdayStyle)
        default:
            let sameYear = due.prefix(4) == today.prefix(4)
            return date.formatted(sameYear ? dayStyle : dayYearStyle)
        }
    }

    /// "Oct 10" (always short, for tight places).
    static func short(_ due: String) -> String {
        guard let date = date(due) else { return due }
        return date.formatted(dayStyle)
    }

    /// "15:00" → "3:00 PM" in the person's locale.
    static func time(_ hhmm: String?) -> String? {
        guard let hhmm, hhmm.count == 5, let h = Int(hhmm.prefix(2)), let m = Int(hhmm.suffix(2)) else { return nil }
        var c = DateComponents()
        c.hour = h
        c.minute = m
        guard let d = Calendar.current.date(from: c) else { return hhmm }
        return d.formatted(date: .omitted, time: .shortened)
    }

    static func add(_ days: Int, to day: String) -> String {
        guard let d = date(day) else { return day }
        return string(d.addingTimeInterval(Double(days) * 86_400))
    }

    /// The Monday after `today` (or a week from today if today is Sunday).
    static func nextWeek(from today: String) -> String {
        guard let d = date(today) else { return today }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let weekday = cal.component(.weekday, from: d) // 1 = Sunday
        let ahead = (9 - weekday) % 7
        return add(ahead == 0 ? 7 : ahead, to: today)
    }

    /// A UTC-midnight `Date` for a day string, as a local-calendar date for a `DatePicker`
    /// (which shows the device's zone), and back.
    static func pickerDate(_ day: String?) -> Date? {
        guard let day, let p = date(day) else { return nil }
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = utc
        let c = utcCal.dateComponents([.year, .month, .day], from: p)
        return Calendar.current.date(from: c)
    }

    static func day(fromPicker date: Date) -> String { local(date) }
}

/// "just now", "5 minutes ago", "yesterday", then the date (the web's relTime).
enum RelTime {
    static func text(_ ms: Double, now: Date = .now) -> String {
        let s = max(1, Int(((now.timeIntervalSince1970 * 1000 - ms) / 1000).rounded()))
        if s < 60 { return String(localized: "just now") }
        let m = Int((Double(s) / 60).rounded())
        if m < 60 { return m == 1 ? String(localized: "1 minute ago") : String(localized: "\(m) minutes ago") }
        let h = Int((Double(m) / 60).rounded())
        if h < 24 { return h == 1 ? String(localized: "1 hour ago") : String(localized: "\(h) hours ago") }
        let d = Int((Double(h) / 24).rounded())
        if d < 7 { return d == 1 ? String(localized: "yesterday") : String(localized: "\(d) days ago") }
        return Date(timeIntervalSince1970: ms / 1000).formatted(.dateTime.month(.abbreviated).day().year())
    }
}

extension Date {
    init(ms: Double) { self.init(timeIntervalSince1970: ms / 1000) }
    var ms: Double { timeIntervalSince1970 * 1000 }
}

// MARK: - Toasts

/// A short message over the app (an edit's result, with Undo, or an error).
struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    /// A Lucide icon name (or an SF Symbol name, mapped to the web set).
    var icon: String = "circle-check"
    var isError = false
    var undoTitle: String? = nil
    /// When `undo` really undoes an edit: the edit's name ("Archive"). The toast then also puts
    /// it on the window's undo stack, so shake to undo and ⌘Z ("Undo Archive") reach it after
    /// the toast has gone. Nil for other actions in the undo slot ("Open").
    var undoName: String? = nil
    var undo: (@MainActor () -> Void)? = nil

    static func == (a: ToastMessage, b: ToastMessage) -> Bool { a.id == b.id }
}

// MARK: - People

/// A person to show or pick: a member's name, colour, photo and title.
struct TKPickPerson: Identifiable, Hashable {
    let id: String
    let name: String
    var color: String = "gray"
    var avatar: String? = nil
    var detail: String? = nil
}

// MARK: - Errors

func errorText(_ error: Error) -> String {
    (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
}

// MARK: - Platform

enum Clipboard {
    #if os(iOS)
    @MainActor static func copy(_ text: String) { UIPasteboard.general.string = text }
    @MainActor static func copy(_ url: URL) { UIPasteboard.general.url = url }
    #else
    @MainActor static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
    @MainActor static func copy(_ url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([url as NSURL])
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }
    #endif
}

@MainActor
enum Platform {
    #if os(iOS)
    static func open(_ url: URL) { UIApplication.shared.open(url) }
    /// "Priya's iPhone": names the device in Settings › Developers.
    static var deviceName: String { UIDevice.current.name }
    /// "iPhone" or "iPad", for copy like "On this iPhone".
    static var deviceKind: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
    static var platform: String { "ios" }
    /// The window to anchor system sheets (sign-in) to.
    static func keyWindow() -> UIWindow {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) { return key }
        // No scene (a background launch or a scene closing): a detached window rather than a crash.
        guard let scene = scenes.first else { return UIWindow(frame: .zero) }
        return UIWindow(windowScene: scene)
    }
    /// A VoiceOver announcement.
    static func announce(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
    static func openNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
    }
    /// Whether the app is in front (pollers pause in the background).
    static var isActive: Bool { UIApplication.shared.applicationState == .active }
    #else
    static func open(_ url: URL) { NSWorkspace.shared.open(url) }
    /// "Priya's MacBook Pro".
    static var deviceName: String { Host.current().localizedName ?? "Mac" }
    static var deviceKind: String { "Mac" }
    static var platform: String { "macos" }
    /// The window to anchor system sheets (sign-in) to.
    static func keyWindow() -> NSWindow {
        NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first { $0.isVisible } ?? NSWindow()
    }
    /// A VoiceOver announcement.
    static func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    static func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
    }
    /// Whether a Taskeni window is in front or the app is active (pollers pause otherwise).
    static var isActive: Bool { NSApp.isActive || NSApp.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) } }
    #endif
}

// MARK: - Images

extension PlatformImage {
    /// JPEG data for uploads (profile and workspace pictures).
    func jpeg(_ quality: CGFloat) -> Data? {
        #if os(iOS)
        jpegData(compressionQuality: quality)
        #else
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: quality])
        #endif
    }

    /// The image drawn into a square of `side` points, cropped to fill.
    func squareCropped(_ side: CGFloat) -> PlatformImage {
        let scale = max(side / size.width, side / size.height)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        let rect = CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height)
        #if os(iOS)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in draw(in: rect) }
        #else
        return NSImage(size: CGSize(width: side, height: side), flipped: false) { _ in
            self.draw(in: rect)
            return true
        }
        #endif
    }
}

/// Handoff between Taskeni on iPhone, iPad and Mac. The activity types match the Mac app's
/// (`app.taskeni.task.view`, `app.taskeni.page.view`): a task carries its web link plus taskId,
/// boardId and key; a page carries its web link. Without the app, the other device opens the link.
enum Handoff {
    static let taskType = "app.taskeni.task.view"
    static let pageType = "app.taskeni.page.view"

    static func describeTask(_ a: NSUserActivity, id: String, key: String, title: String, boardId: String, url: URL) {
        a.title = "\(key) \(title)"
        a.webpageURL = url
        a.addUserInfoEntries(from: ["taskId": id, "boardId": boardId, "key": key])
        a.requiredUserInfoKeys = ["taskId", "boardId", "key"]
        a.isEligibleForHandoff = true
        a.isEligibleForSearch = false
    }

    static func describePage(_ a: NSUserActivity, title: String, url: URL) {
        a.title = title
        a.webpageURL = url
        a.isEligibleForHandoff = true
        a.isEligibleForSearch = false
    }

    /// Opens what another device handed over: the task (by key or id), else its web link.
    @MainActor static func continueTask(_ a: NSUserActivity, in state: AppState) {
        if let key = (a.userInfo?["key"] as? String) ?? (a.userInfo?["taskId"] as? String), !key.isEmpty {
            state.openTask(key)
        } else if let url = a.webpageURL {
            state.open(url)
        }
    }

    @MainActor static func continuePage(_ a: NSUserActivity, in state: AppState) {
        if let url = a.webpageURL { state.open(url) }
    }
}
