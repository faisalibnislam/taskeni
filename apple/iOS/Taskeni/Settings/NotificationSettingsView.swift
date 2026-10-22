import SwiftUI
import TaskeniKit
import UserNotifications

/// Push on this device, and which kinds of notifications you get at all (shared with the web app).
struct NotificationSettingsView: View {
    @Bindable var state: AppState
    private var account: AccountStore { AccountStore.shared }
    @State private var push = Preferences().notificationsEnabled
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var error: String?

    private static let kinds: [(key: String, title: String, detail: String)] = [
        ("assigned", "Assignments", "When someone assigns you a task."),
        ("mentions", "Mentions", "When someone types your name in a comment."),
        ("comments", "Comments on tasks you follow", "You follow tasks you comment on or are assigned to."),
        ("deadlines", "Deadlines", "On the day a task assigned to you is due."),
    ]

    var body: some View {
        Form {
            Section {
                Toggle("Push notifications", isOn: $push)
                    .tint(Theme.success)
                    .onChange(of: push) { _, on in
                        state.prefs.notificationsEnabled = on
                        Task {
                            if on { await PushRegistrar.shared.enable() } else { await PushRegistrar.shared.unregister() }
                            await refreshStatus()
                        }
                    }
                if status == .denied {
                    Button("Allow notifications in iOS Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } header: {
                Text("On this iPhone")
            } footer: {
                Text("Banners and sounds on this device for the kinds below.")
            }
            Section {
                ForEach(Self.kinds, id: \.key) { kind in
                    Toggle(isOn: Binding(get: { account.notify[kind.key] ?? true }, set: { on in
                        Task {
                            do { try await account.setNotify(kind.key, on) } catch { self.error = errorText(error) }
                        }
                    })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title)
                            Text(kind.detail).font(.footnote).foregroundStyle(Theme.ink3)
                        }
                    }
                    .tint(Theme.success)
                }
            } header: {
                Text("What you're told about")
            } footer: {
                Text("Turning one off keeps it out of your inbox and off your devices, everywhere you use Taskeni.")
            }
            Section {
                Button("Mark all as read") {
                    state.markRead(all: true)
                    state.toast = ToastMessage(text: "All notifications marked read", icon: "checkmark.circle.fill")
                }
                .disabled(state.unread == 0)
            } footer: {
                Text(state.unread == 0 ? "Nothing unread." : "\(state.unread) unread.")
            }
        }
        .settingsPage("Notifications")
        .errorAlert($error)
        .task { await refreshStatus() }
    }

    private func refreshStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}
