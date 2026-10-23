import SwiftUI
import TaskeniKit
import UserNotifications

/// Account, workspace, notifications, appearance, data, help, and (hidden) server and token settings.
struct SettingsView: View {
    @Bindable var state: AppState
    var isSheet = false
    @Environment(\.dismiss) private var dismiss

    @State private var mode = Preferences().serverMode
    @State private var customApp = Preferences().customAppURL
    @State private var customAPI = Preferences().customAPIURL
    @State private var serverError: String?
    @State private var error: String?
    @State private var confirmSignOut = false
    @State private var showAdvanced = false
    @State private var tokenInput = ""
    @State private var tokenMessage: String?
    @State private var versionTaps = 0

    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        Form {
            profile
            Section {
                NavigationLink { ProfileSettingsView() } label: { SettingsLabel(title: "Profile", icon: "person.crop.circle.fill", tone: "blue") }
                NavigationLink { SecuritySettingsView() } label: { SettingsLabel(title: "Sign-in and security", icon: "lock.fill", tone: "green") }
                NavigationLink { NotificationSettingsView(state: state) } label: { SettingsLabel(title: "Notifications", icon: "bell.badge.fill", tone: "red") }
                Picker(selection: Binding(get: { account.appearance }, set: { choice in
                    Task {
                        do { try await account.setAppearance(choice) } catch { self.error = errorText(error) }
                    }
                })) {
                    ForEach(AppearanceChoice.allCases) { Text($0.label).tag($0) }
                } label: {
                    SettingsLabel(title: "Appearance", icon: "circle.lefthalf.filled", tone: "lavender")
                }
                .pickerStyle(.menu)
            } header: {
                Text("Account")
            }
            Section {
                NavigationLink { WorkspaceSettingsView() } label: {
                    SettingsLabel(title: "Workspace", icon: "building.2.fill", tone: "peach", value: account.workspace?.name)
                }
                NavigationLink { MembersView() } label: {
                    SettingsLabel(title: "Members", icon: "person.2.fill", tone: "teal", value: account.workspace.map { "\($0.memberIds?.count ?? 0)" })
                }
                NavigationLink { PlanView() } label: {
                    SettingsLabel(title: "Plan", icon: "sparkles", tone: "yellow", value: account.billing?["planName"].string)
                }
                NavigationLink { WorkspacesView() } label: {
                    HStack {
                        SettingsLabel(title: "All workspaces", icon: "square.stack.3d.up.fill", tone: "gray")
                        if !account.myInvitations.isEmpty {
                            Spacer()
                            Text("\(account.myInvitations.count) new")
                                .font(.geist(.caption).weight(.semibold))
                                .foregroundStyle(Theme.onAction)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Theme.action, in: Capsule())
                        }
                    }
                }
            } header: {
                Text(account.workspace?.name ?? state.linkInfo?.workspaceName ?? "Workspace")
            }
            Section {
                NavigationLink { IntegrationsView() } label: { SettingsLabel(title: "Integrations", icon: "puzzlepiece.extension.fill", tone: "peach") }
                NavigationLink { DevelopersView() } label: { SettingsLabel(title: "API and agents", icon: "chevron.left.forwardslash.chevron.right", tone: "lavender") }
            } header: {
                Text("Connected apps")
            }
            Section("Quick add") {
                Picker("Default board", selection: Binding(get: { state.defaultBoardID }, set: { state.defaultBoardID = $0 })) {
                    if state.boards.isEmpty { Text(state.prefs.defaultBoardName ?? "—").tag(state.defaultBoardID) }
                    ForEach(state.boards) { Text($0.name).tag(Optional($0.id)) }
                }
                .disabled(state.boards.isEmpty)
            }
            Section {
                NavigationLink { DataSettingsView() } label: { SettingsLabel(title: "Your data", icon: "square.and.arrow.down.fill", tone: "blue") }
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
                LabeledContent("Version", value: BuildInfo.version)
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
        .modifier(SettingsTitleMode(inline: isSheet))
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
        .errorAlert($error)
        .task { await account.load() }
        .refreshable { await account.load() }
    }

    private var profile: some View {
        Section {
            NavigationLink { ProfileSettingsView() } label: {
                HStack(spacing: 14) {
                    Avatar(name: account.me?.name ?? state.home?.me.name ?? state.linkInfo?.userName ?? "You",
                           color: account.me?.color ?? state.home?.me.color ?? "teal",
                           image: account.me?.avatar ?? state.home?.me.avatar, size: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.me?.name ?? state.home?.me.name ?? state.linkInfo?.userName ?? "Not signed in").font(.geist(.headline)).foregroundStyle(Theme.ink)
                        if let email = account.account?.email ?? state.home?.me.email, !email.isEmpty {
                            Text(email).font(.geist(.subheadline)).foregroundStyle(Theme.ink2)
                        }
                        if let role = account.myRole {
                            Text(RoleTag.label(role) + (account.me?.title.flatMap { $0.isEmpty ? nil : " · " + $0 } ?? ""))
                                .font(.geist(.footnote))
                                .foregroundStyle(Theme.ink3)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func row(_ title: String, icon: String, tone: String, external: Bool = false) -> some View {
        HStack {
            SettingsLabel(title: title, icon: icon, tone: tone)
            Spacer(minLength: 8)
            Image(systemName: external ? "arrow.up.right" : "chevron.right")
                .font(.geist(.caption).weight(.semibold))
                .foregroundStyle(Theme.ink3)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    private var server: some View {
        Section {
            Picker("Server", selection: $mode) {
                ForEach(ServerConfig.Mode.allCases) { Text($0.label).tag($0) }
            }
            if mode == .custom {
                TextField("Web app URL", text: $customApp, prompt: Text("https://app.example.com"))
                    .keyboard(.url).noAutocapitalization().autocorrectionDisabled()
                TextField("API site URL", text: $customAPI, prompt: Text("https://…convex.site"))
                    .keyboard(.url).noAutocapitalization().autocorrectionDisabled()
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
            if let serverError { Text(serverError).foregroundStyle(Theme.danger).font(.geist(.footnote)) }
        } header: {
            Text("Server (advanced)")
        } footer: {
            Text("Local dev uses http://localhost:3100 and the Convex site at http://127.0.0.1:3213 (Simulator only).")
        }
    }

    private var advanced: some View {
        Section {
            SecureField("tk_…", text: $tokenInput)
                .noAutocapitalization()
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
            if let tokenMessage { Text(tokenMessage).font(.geist(.footnote)) }
            LabeledContent("Widgets and share extension", value: SharedStore.isShared ? "Shared" : "Need App Group")
        } header: {
            Text("Paste a token (advanced)")
        } footer: {
            Text("A personal access token from Taskeni → Settings → API and agents. Signing in is easier.")
        }
    }
}

extension Notification.Name {
    /// Ask web views to send `requestLink` to the web app.
    static let taskeniRequestLink = Notification.Name("app.taskeni.requestLink")
}

private struct SettingsTitleMode: ViewModifier {
    let inline: Bool
    func body(content: Content) -> some View {
        if inline { content.inlineTitle() } else { content.largeTitle() }
    }
}
