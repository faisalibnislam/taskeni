import SwiftUI
import TaskeniKit
import UserNotifications

/// Account, notifications, defaults, the full web app, help, and (hidden) server and token settings.
struct SettingsView: View {
    @Bindable var state: AppState
    var isSheet = false
    @Environment(\.dismiss) private var dismiss

    @State private var mode = Preferences().serverMode
    @State private var customApp = Preferences().customAppURL
    @State private var customAPI = Preferences().customAPIURL
    @State private var serverError: String?
    @State private var notifications = Preferences().notificationsEnabled
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var confirmSignOut = false
    @State private var showAdvanced = false
    @State private var tokenInput = ""
    @State private var tokenMessage: String?
    @State private var versionTaps = 0

    var body: some View {
        Form {
            profile
            Section {
                Button { open("/settings/account") } label: { row("Account, profile, and security", icon: "person.crop.circle", tone: "blue") }
                Button { open("/members") } label: { row("Members and invitations", icon: "person.2.fill", tone: "green") }
                Button { open("/settings/workspace") } label: { row("Workspace settings", icon: "building.2.fill", tone: "lavender") }
                Button { open("/settings/notifications") } label: { row("Notification settings", icon: "bell.badge.fill", tone: "red") }
                Button { open("/settings/integrations") } label: { row("Integrations", icon: "puzzlepiece.extension.fill", tone: "peach") }
                Button { open("/home") } label: { row("Open the full web app", icon: "safari.fill", tone: "yellow") }
            } footer: {
                Text("These open Taskeni's web app inside the app, signed in as you.")
            }
            Section("Quick add") {
                Picker("Default board", selection: Binding(get: { state.defaultBoardID }, set: { state.defaultBoardID = $0 })) {
                    if state.boards.isEmpty { Text(state.prefs.defaultBoardName ?? "—").tag(state.defaultBoardID) }
                    ForEach(state.boards) { Text($0.name).tag(Optional($0.id)) }
                }
                .disabled(state.boards.isEmpty)
            }
            Section {
                Toggle("Push notifications", isOn: $notifications)
                    .tint(Theme.success)
                    .onChange(of: notifications) { _, on in
                        state.prefs.notificationsEnabled = on
                        Task {
                            if on { await PushRegistrar.shared.enable() } else { await PushRegistrar.shared.unregister() }
                            await refreshNotificationStatus()
                        }
                    }
                if notificationStatus == .denied {
                    Button("Allow notifications in iOS Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text("Assignments, mentions, comments on tasks you follow, and reminders. Choose which ones in Notification settings.")
            }
            Section("Help") {
                Link(destination: URL(string: "https://taskeni.app/help")!) { row("Help center", icon: "questionmark.circle.fill", tone: "blue", external: true) }
                Link(destination: URL(string: "mailto:support@taskeni.app")!) { row("Contact support", icon: "envelope.fill", tone: "green", external: true) }
                Link(destination: URL(string: "https://taskeni.app/legal/privacy")!) { row("Privacy", icon: "hand.raised.fill", tone: "gray", external: true) }
                Link(destination: URL(string: "https://taskeni.app/legal/terms")!) { row("Terms", icon: "doc.text.fill", tone: "gray", external: true) }
            }
            if showAdvanced {
                server
                advanced
            }
            Section {
                if state.isLinked {
                    Button("Sign out", role: .destructive) { confirmSignOut = true }
                }
                LabeledContent("Version", value: "\(BuildInfo.version) (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"))")
                    .contentShape(Rectangle())
                    .onTapGesture {
                        versionTaps += 1
                        if versionTaps >= 5 { withAnimation { showAdvanced = true } }
                    }
                    .accessibilityAction(named: "Show advanced settings") { showAdvanced = true }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(isSheet ? .inline : .large)
        .toolbar {
            if isSheet { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .confirmationDialog("Sign out of Taskeni on this device?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                Task {
                    await state.signOut()
                    dismiss()
                }
            }
        } message: {
            Text("Widgets, Siri and notifications stop until you sign in again. Tasks waiting to send stay on this device.")
        }
        .task { await refreshNotificationStatus() }
    }

    private var profile: some View {
        Section {
            HStack(spacing: 14) {
                Avatar(name: state.home?.me.name ?? state.linkInfo?.userName ?? "You", color: state.home?.me.color ?? "teal", image: state.home?.me.avatar, size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.home?.me.name ?? state.linkInfo?.userName ?? "Not signed in").font(.headline).foregroundStyle(Theme.ink)
                    if let email = state.home?.me.email, !email.isEmpty { Text(email).font(.subheadline).foregroundStyle(Theme.ink2) }
                    HStack(spacing: 6) {
                        Text(state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "")
                        if let plan = state.home?.workspace.plan {
                            Text(plan.capitalized)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.yellow, in: Capsule())
                                .foregroundStyle(Theme.inkFixed)
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.ink3)
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func row(_ title: String, icon: String, tone: String, external: Bool = false) -> some View {
        let t = Tone.of(tone)
        return HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(t.fg)
                .frame(width: 30, height: 30)
                .background(t.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title).foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Image(systemName: external ? "arrow.up.right" : "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.ink3)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    private func open(_ path: String) {
        if isSheet { dismiss() }
        state.openFullWeb(state.server.appURL(path: path))
    }

    private func refreshNotificationStatus() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private var server: some View {
        Section {
            Picker("Server", selection: $mode) {
                ForEach(ServerConfig.Mode.allCases) { Text($0.label).tag($0) }
            }
            if mode == .custom {
                TextField("Web app URL", text: $customApp, prompt: Text("https://app.example.com"))
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("API site URL", text: $customAPI, prompt: Text("https://…convex.site"))
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            } else {
                LabeledContent("Web app", value: (mode == .local ? ServerConfig.localDev : ServerConfig.production).appURL.absoluteString)
            }
            Button("Apply") {
                if mode == .custom {
                    guard ServerConfig.parseBaseURL(customApp) != nil, ServerConfig.parseBaseURL(customAPI) != nil else {
                        serverError = "Enter both URLs, like https://app.example.com."
                        return
                    }
                    state.prefs.customAppURL = customApp
                    state.prefs.customAPIURL = customAPI
                }
                serverError = nil
                state.prefs.serverMode = mode
                state.reloadServer()
            }
            if let serverError { Text(serverError).foregroundStyle(Theme.danger).font(.footnote) }
        } header: {
            Text("Server (advanced)")
        } footer: {
            Text("Local dev uses http://localhost:3100 and the Convex site at http://127.0.0.1:3213 (Simulator only).")
        }
    }

    private var advanced: some View {
        Section {
            SecureField("tk_…", text: $tokenInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Save Token") {
                do {
                    try state.saveManualToken(tokenInput)
                    tokenInput = ""
                    tokenMessage = "Saved to the Keychain."
                } catch {
                    tokenMessage = error.localizedDescription
                }
            }
            .disabled(tokenInput.isEmpty)
            if let tokenMessage { Text(tokenMessage).font(.footnote) }
            LabeledContent("Widgets and share extension", value: SharedStore.isShared ? "Shared" : "Need App Group")
        } header: {
            Text("Paste a token (advanced)")
        } footer: {
            Text("A personal access token from Taskeni → Settings → API & AI agents. Signing in is easier.")
        }
    }
}

extension Notification.Name {
    /// Ask web views to send `requestLink` to the web app.
    static let taskeniRequestLink = Notification.Name("app.taskeni.requestLink")
}
