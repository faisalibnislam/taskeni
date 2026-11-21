import SwiftUI
import TaskeniKit
import UserNotifications

/// Settings › Notifications: push on this device, what you're told about (shared with the web),
/// and marking everything read.
struct SettingsNotificationsView: View {
    private struct Kind: Identifiable {
        let id: String
        let title: String
        let detail: String
    }

    private static let kinds = [
        Kind(id: "assigned", title: String(localized: "Assignments"), detail: String(localized: "When someone assigns you a task.")),
        Kind(id: "mentions", title: String(localized: "Mentions"), detail: String(localized: "When someone types your name in a comment.")),
        Kind(id: "comments", title: String(localized: "Comments on Tasks You Follow"), detail: String(localized: "You follow tasks you comment on or are assigned to.")),
        Kind(id: "deadlines", title: String(localized: "Deadlines"), detail: String(localized: "On the day a task assigned to you is due.")),
    ]

    private var account: AccountStore { AccountStore.shared }
    private var state: AppState { AppState.shared }
    @State private var pushOn = Preferences().notificationsEnabled
    @State private var status: UNAuthorizationStatus?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { pushOn }, set: { setPush($0) })) {
                    SettingsTwoLine(String(localized: "Push Notifications"), detail: nil)
                }.toggleStyle(TaskeniSwitchStyle())
                .accessibilityIdentifier("settings.notifications.push")
                if status == .denied {
                    Button { Platform.openNotificationSettings() } label: {
                        Label("Allow Notifications in Settings", lucide: "settings")
                    }
                }
            } header: {
                Text("On This \(Platform.deviceKind)")
            } footer: {
                if status == .denied { Text("Notifications are turned off for Taskeni in the Settings app.") }
            }
            .cellBackground()

            Section {
                ForEach(Self.kinds) { k in
                    Toggle(isOn: Binding(get: { account.notify[k.id] ?? true }, set: { setNotify(k.id, $0) })) {
                        SettingsTwoLine(k.title, detail: k.detail)
                    }.toggleStyle(TaskeniSwitchStyle())
                    .accessibilityIdentifier("settings.notify.\(k.id)")
                }
            } header: {
                Text("What You're Told About")
            } footer: {
                Text("Applies everywhere you use Taskeni.")
            }
            .cellBackground()

            Section {
                Button("Mark All as Read") {
                    state.markRead(all: true)
                    SettingsDemo.toast(String(localized: "All notifications marked read"))
                }
                .disabled(state.unread == 0)
            } footer: {
                Text(state.unread == 0 ? String(localized: "Nothing unread.") : String(localized: "\(state.unread) unread."))
            }
            .cellBackground()
        }
        .settingsPage(String(localized: "Notifications"))
        .task {
            await SettingsLoader.load()
            await refreshStatus()
        }
        .settingsError($error, title: String(localized: "Couldn't Save the Change"))
    }

    private func refreshStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func setPush(_ on: Bool) {
        pushOn = on
        state.prefs.notificationsEnabled = on
        Task {
            if on { _ = await PushRegistrar.shared.enable() } else { await PushRegistrar.shared.unregister() }
            await refreshStatus()
        }
    }

    private func setNotify(_ key: String, _ on: Bool) {
        #if DEBUG
        if SettingsDemo.isOn {
            var n = account.prefs["notify"]?.object ?? [:]
            n[key] = .bool(on)
            account.setDemoPref("notify", .object(n))
            return
        }
        #endif
        Task {
            do { try await account.setNotify(key, on) } catch { self.error = errorText(error) }
        }
    }
}

/// Settings › Appearance: Automatic, Light or Dark, shared with the web app and applied at once.
struct SettingsAppearanceView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var error: String?

    private static func icon(_ c: AppearanceChoice) -> String {
        switch c {
        case .system: "smartphone"
        case .light: "sun"
        case .dark: "moon"
        }
    }

    var body: some View {
        Form {
            Section {
                ForEach(AppearanceChoice.allCases) { c in
                    Button { pick(c) } label: {
                        HStack {
                            Label {
                                Text(c.label).foregroundStyle(Palette.ink)
                            } icon: {
                                SettingsTile(icon: Self.icon(c), tone: c == .dark ? "lavender" : c == .light ? "yellow" : "gray")
                            }
                            Spacer()
                            if account.appearance == c {
                                Image(lucide: "check").foregroundStyle(Palette.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(account.appearance == c ? .isSelected : [])
                    .accessibilityIdentifier("settings.appearance.\(c.rawValue)")
                }
            } footer: {
                Text("Automatic follows your \(Platform.deviceKind)'s setting. The choice is shared with Taskeni on the web.")
            }
            .cellBackground()
        }
        .settingsPage(String(localized: "Appearance"))
        .sensoryFeedback(.selection, trigger: account.appearance)
        .settingsError($error, title: String(localized: "Couldn't Save the Change"))
    }

    private func pick(_ c: AppearanceChoice) {
        guard c != account.appearance else { return }
        if SettingsDemo.isOn {
            account.appearance = c
            return
        }
        Task {
            do { try await account.setAppearance(c) } catch { self.error = errorText(error) }
        }
    }
}
