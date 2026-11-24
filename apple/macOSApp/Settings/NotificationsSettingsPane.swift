import SwiftUI
import TaskeniKit
import UserNotifications

/// Settings › Notifications: push on this Mac, what you're told about (shared with the web), how
/// often Taskeni emails you, and marking everything read.
struct NotificationsSettingsPane: View {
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
    @State private var pushOn = AppState.shared.prefs.notificationsEnabled
    @State private var status: UNAuthorizationStatus?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { pushOn }, set: setPush)) {
                    SettingsTwoLine(String(localized: "Push Notifications"),
                                    detail: String(localized: "Assignments, mentions and comments from your team, with Mark as Done."))
                }
                    .toggleStyle(TaskeniSwitchStyle())
                .accessibilityIdentifier("settings.notifications.push")
                if status == .denied {
                    LabeledContent {
                        Button("Open System Settings…") { Platform.openNotificationSettings() }
                    } label: {
                        Label {
                            Text("Notifications are off for Taskeni in System Settings.")
                        } icon: {
                            Icon("triangle-alert", size: 14).foregroundStyle(Palette.warning)
                        }
                    }
                }
            } header: {
                Text("On This Mac")
            }

            Section {
                ForEach(Self.kinds) { k in
                    Toggle(isOn: Binding(get: { account.notify[k.id] ?? true }, set: { setNotify(k.id, $0) })) {
                        SettingsTwoLine(k.title, detail: k.detail)
                    }
                        .toggleStyle(TaskeniSwitchStyle())
                    .accessibilityIdentifier("settings.notify.\(k.id)")
                }
            } header: {
                Text("What You're Told About")
            } footer: {
                Text("Applies everywhere you use Taskeni.").font(.footnote).foregroundStyle(Palette.secondary)
            }

            Section {
                Picker("Email Me", selection: emailBinding) {
                    Text("Daily Digest at 8:00").tag("daily")
                    Text("Every Notification").tag("instant")
                    Text("Off").tag("off")
                }
                .accessibilityIdentifier("settings.notifications.email")
            } header: {
                Text("Email")
            }

            Section {
                LabeledContent {
                    Button("Mark All as Read") {
                        state.markRead(all: true)
                        SettingsDemo.toast(String(localized: "All notifications marked read"))
                    }
                    .disabled(state.unread == 0)
                } label: {
                    Text(state.unread == 0 ? String(localized: "Nothing unread") : String(localized: "\(state.unread) unread in your Inbox"))
                }
            }
        }
        .settingsPane(height: 560)
        .task { await refreshStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshStatus() }
        }
        .settingsError($error, title: String(localized: "Couldn't Save the Change"))
    }

    private var emailBinding: Binding<String> {
        Binding(get: {
            let v = account.prefs["email"]?.string ?? "daily"
            return ["daily", "instant", "off"].contains(v) ? v : "daily"
        }, set: { new in
            #if DEBUG
            if SettingsDemo.isOn {
                account.setDemoPref("email", .string(new))
                return
            }
            #endif
            Task {
                do { try await account.setPref("email", .string(new)) } catch { self.error = errorText(error) }
            }
        })
    }

    private func refreshStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func setPush(_ on: Bool) {
        pushOn = on
        state.prefs.notificationsEnabled = on
        if SettingsDemo.isOn { return }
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

/// Settings › Appearance: Automatic, Light or Dark as three swatches like System Settings',
/// shared with the web app and applied to every window at once.
struct AppearanceSettingsPane: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 20) {
                    ForEach(AppearanceChoice.allCases) { c in
                        AppearanceSwatch(choice: c, selected: account.appearance == c) { pick(c) }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } header: {
                Text("Appearance")
            } footer: {
                Text("Automatic follows your Mac's setting. The choice is shared with Taskeni on the web.")
                    .font(.footnote).foregroundStyle(Palette.secondary)
            }
        }
        .settingsPane(height: 260)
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

/// A small window drawing in light, dark or both halves, with its name below.
private struct AppearanceSwatch: View {
    let choice: AppearanceChoice
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview
                    .frame(width: 96, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(selected ? Palette.accent : Palette.separator, lineWidth: selected ? 3 : 1)
                    }
                Text(choice.label)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(Palette.ink)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.label)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityValue(selected ? String(localized: "Selected") : "")
        .accessibilityIdentifier("settings.appearance.\(choice.rawValue)")
    }

    @ViewBuilder
    private var preview: some View {
        switch choice {
        case .light: half(dark: false)
        case .dark: half(dark: true)
        case .system:
            HStack(spacing: 0) {
                half(dark: false).frame(width: 48).clipped()
                half(dark: true).frame(width: 48).clipped()
            }
        }
    }

    /// A tiny window: a sidebar, a title bar and two rows.
    private func half(dark: Bool) -> some View {
        let bg = dark ? Color(white: 0.16) : Color(white: 0.97)
        let side = dark ? Color(white: 0.24) : Color(white: 0.89)
        let line = dark ? Color(white: 0.42) : Color(white: 0.75)
        return ZStack(alignment: .topLeading) {
            bg
            HStack(spacing: 0) {
                side.frame(width: 26)
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(line).frame(width: 34, height: 5)
                    Capsule().fill(line.opacity(0.7)).frame(width: 50, height: 4)
                    Capsule().fill(line.opacity(0.7)).frame(width: 42, height: 4)
                }
                .padding(8)
            }
        }
        .frame(width: 96, height: 62)
    }
}
