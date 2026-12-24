import SwiftUI
import TaskeniKit
import UserNotifications

/// Settings › Preferences.
struct PreferencesPage: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let p = engine.state.prefs
        let theme = p.str("theme").flatMap { ["light", "dark"].contains($0) ? $0 : nil } ?? "system"
        SettingsSection("Appearance", anchor: "set-appearance") {
            SettingControlRow("Theme", first: true) {
                SettingsSelect(label: "Theme", options: [("system", "System"), ("light", "Light"), ("dark", "Dark")], value: theme) {
                    engine.setPref("theme", .string($0))
                }
            }
        }
        SettingsSection("Working in Taskeni", description: "Just for you.", anchor: "set-start") {
            SettingControlRow("Open Taskeni on", first: true) {
                SettingsSelect(label: "Open Taskeni on", options: [("home", "Home"), ("my", "My tasks"), ("boards", "All boards"), ("inbox", "Inbox")],
                               value: p.str("startPage") ?? "home") {
                    engine.setPref("startPage", .string($0))
                    toasts.push(Toast(title: "Start page set"))
                }
            }
            SettingControlRow("Task list density") {
                SettingsSelect(label: "Task list density", options: [("roomy", "Roomy"), ("compact", "Compact")], value: p.str("density") ?? "roomy") {
                    engine.setPref("density", .string($0))
                }
            }
            SettingControlRow("Start with the sidebar collapsed") {
                TKSwitch(label: "Start with the sidebar collapsed", isOn: Binding(get: { p.bool("sidebarCollapsed") }, set: { on in
                    engine.edit { $0.prefs["sidebarCollapsed"] = .bool(on); $0.prefs["sidebarTouched"] = true }
                }), labelHidden: true)
            }
        }
    }
}

/// Settings › Notifications: in Taskeni, by email, and pushed to this device.
struct NotificationsPage: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router

    private static let kinds: [(key: String, label: String, help: String?)] = [
        ("assigned", "Assignments", nil), ("mentions", "Mentions", nil),
        ("comments", "Comments on tasks I follow", "Tasks you comment on or are assigned."), ("deadlines", "Deadlines", nil),
    ]

    var body: some View {
        let p = engine.state.prefs
        let unread = engine.unreadCount
        SettingsSection("In Taskeni", anchor: "set-inapp") {
            ForEach(Self.kinds, id: \.key) { k in
                SettingControlRow(k.label, help: k.help, first: k.key == "assigned") {
                    TKSwitch(label: k.label, isOn: Binding(get: { p.doc("notify")[k.key]?.bool ?? true }, set: { engine.setNotifyPref(k.key, $0) }), labelHidden: true)
                }
            }
            FlowRow(spacing: 12) {
                TKButton("Mark all as read", icon: "check", size: .sm) {
                    engine.markAllRead()
                    toasts.push(Toast(title: "All notifications marked read"))
                }
                .disabled(unread == 0)
                SettingsMeta(unread == 0 ? "Nothing unread" : "\(unread) unread notification" + (unread == 1 ? "" : "s"))
                TKButton("Open notifications", iconRight: "arrow-right", variant: .subtle, size: .sm) { router.go(.inbox) }
            }
            .padding(.top, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { SettingsLine() }
        }
        SettingsSection("Email", anchor: "set-email") {
            SettingControlRow("Email me", help: "Daily digest at 8:00.", first: true) {
                SettingsSelect(label: "Email me", options: [("daily", "Daily digest at 8:00"), ("instant", "Every notification"), ("off", "Off")],
                               value: p.str("email").flatMap { ["daily", "instant", "off"].contains($0) ? $0 : nil } ?? "daily") {
                    engine.setPref("email", .string($0))
                }
            }
        }
        SettingsSection("Push notifications", description: "When you’re mentioned, assigned or something is due.", anchor: "set-push") {
            let on = p["push"]?.bool ?? true
            SettingControlRow("Send push notifications", first: true) {
                TKSwitch(label: "Send push notifications", isOn: Binding(get: { on }, set: { engine.setPref("push", .bool($0)) }), labelHidden: true)
            }
            if on { SettingControlRow("This \(Self.device)") { DevicePushControl() } }
        }
    }

    static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
}

/// Push on this device: what iOS allows, and Taskeni's own switch for this device.
private struct DevicePushControl: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: UNAuthorizationStatus?
    @State private var wanted = true
    @State private var busy = false

    var body: some View {
        let device = NotificationsPage.device
        FlowRow(spacing: 12) {
            switch status {
            case nil: SettingsMeta("Checking…")
            case .denied:
                SettingsMeta("Blocked on this \(device). Allow notifications for Taskeni in iOS Settings.")
                TKButton("Open iOS Settings", iconRight: "arrow-up-right", size: .sm) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            case .notDetermined:
                TKButton("Turn on notifications", icon: "bell", size: .sm, loading: busy, action: turnOn)
                SettingsMeta("Your \(device) will ask for permission.")
            default:
                if wanted {
                    SettingsMeta("On on this \(device).")
                    TKButton("Turn off here", variant: .subtle, size: .sm, loading: busy, action: turnOff)
                } else {
                    SettingsMeta("Off on this \(device).")
                    TKButton("Turn on notifications", icon: "bell", size: .sm, loading: busy, action: turnOn)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Coming back from iOS Settings shows the new state.
        .task(id: scenePhase) { await refresh() }
    }

    private func refresh() async {
        wanted = TaskeniSession().prefs.notificationsEnabled
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func turnOn() {
        busy = true
        Task {
            let allowed = await PushRegistrar.shared.enable()
            if !allowed { toasts.push(Toast(title: "Notifications not allowed")) }
            await refresh()
            busy = false
        }
    }

    private func turnOff() {
        busy = true
        Task {
            TaskeniSession().prefs.notificationsEnabled = false
            if !engine.isDemo { await PushRegistrar.shared.unregister() }
            await refresh()
            busy = false
        }
    }
}
