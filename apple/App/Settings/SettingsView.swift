import SwiftUI
import TaskeniKit
import UserNotifications

/// Account, workspace, notifications, appearance, data, help, and (hidden) server and token settings.
struct SettingsView: View {
    @Bindable var state: AppState
    var isSheet = false
    /// iPad's App tab: appearance, quick add, help and sign out (the other pages are tabs there).
    var appOnly = false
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
            if !appOnly { profile }
            Section {
                if !appOnly {
                NavigationLink { ProfileSettingsView() } label: { SettingsLabel(title: "Profile", icon: "person.crop.circle.fill", tone: "blue") }
                NavigationLink { SecuritySettingsView() } label: { SettingsLabel(title: "Sign-in and security", icon: "lock.fill", tone: "green") }
                NavigationLink { NotificationSettingsView(state: state) } label: { SettingsLabel(title: "Notifications", icon: "bell.badge.fill", tone: "red") }
                }
                WebPicker(selection: Binding(get: { account.appearance }, set: { choice in
                    Task {
                        do { try await account.setAppearance(choice) } catch { self.error = errorText(error) }
                    }
                })) {
                    ForEach(AppearanceChoice.allCases) { Text($0.label).tag($0) }
                } label: {
                    SettingsLabel(title: "Appearance", icon: "circle.lefthalf.filled", tone: "lavender", accessory: nil)
                }
            } header: {
                Text(appOnly ? "Appearance" : "Account")
            }
            if !appOnly {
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
                    SettingsLabel(title: "All workspaces", icon: "layout-grid", tone: "gray",
                                  value: account.myInvitations.isEmpty ? nil : "\(account.myInvitations.count) new")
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
            }
            Section("Quick add") {
                WebPicker("Default board", selection: Binding(get: { state.defaultBoardID }, set: { state.defaultBoardID = $0 })) {
                    if state.boards.isEmpty { Text(state.prefs.defaultBoardName ?? "—").tag(state.defaultBoardID) }
                    ForEach(state.boards) { Text($0.name).tag(Optional($0.id)) }
                }
                .disabled(state.boards.isEmpty)
            }
            if !appOnly {
                Section {
                    NavigationLink { DataSettingsView() } label: { SettingsLabel(title: "Your data", icon: "square.and.arrow.down.fill", tone: "blue") }
                }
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
                    Button { confirmSignOut = true } label: {
                        HStack(spacing: 12) {
                            TKIcon("arrow-left", size: 16)
                                .frame(width: 30, height: 30)
                                .background(TK.dangerSubtle, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                            Text("Sign out")
                            Spacer()
                        }
                        .foregroundStyle(TK.danger)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
        .tkPage()
        .safeAreaInset(edge: .top, spacing: 0) {
            if isSheet {
                HStack(alignment: .center) {
                    Text("Settings")
                        .font(TK.Font.titleLg)
                        .tracking(-0.6)
                        .foregroundStyle(TK.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    TKIconButton(icon: "x", label: "Close settings", variant: .secondary, size: .md) { dismiss() }
                }
                .padding(.horizontal, TK.pagePad)
                .padding(.top, 8)
                .padding(.bottom, 4)
                .background(TK.page)
            }
        }
        .tkConfirm(isPresented: $confirmSignOut, title: "Sign out of Taskeni on this device?",
                   message: "Widgets, Siri and notifications stop until you sign in again. Tasks waiting to send stay on this device.",
                   confirmTitle: "Sign out", destructive: true) {
            Task {
                await state.signOut()
                dismiss()
            }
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
                        Text(account.me?.name ?? state.home?.me.name ?? state.linkInfo?.userName ?? "Not signed in").font(TK.Font.h4).foregroundStyle(TK.ink)
                        if let email = account.account?.email ?? state.home?.me.email, !email.isEmpty {
                            Text(email).font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                        }
                        if let role = account.myRole {
                            Text(RoleTag.label(role) + (account.me?.title.flatMap { $0.isEmpty ? nil : " · " + $0 } ?? ""))
                                .font(TK.Font.meta)
                                .foregroundStyle(TK.ink3)
                        }
                    }
                    Spacer()
                    TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3)
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func row(_ title: String, icon: String, tone: String, external: Bool = false) -> some View {
        SettingsLabel(title: title, icon: icon, tone: tone, accessory: external ? "arrow-up-right" : "chevron-right")
            .contentShape(Rectangle())
    }

    private var server: some View {
        Section {
            WebPicker("Server", selection: $mode) {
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
            if let serverError { Text(serverError).foregroundStyle(TK.danger).font(TK.Font.meta) }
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
            if let tokenMessage { Text(tokenMessage).font(TK.Font.meta) }
            LabeledContent("Widgets and share extension", value: SharedStore.isShared ? "Shared" : "Need App Group")
        } header: {
            Text("Paste a token (advanced)")
        } footer: {
            Text("A personal access token from Taskeni → Settings → API and agents. Signing in is easier.")
        }
    }
}

/// Settings on iPad, as on the web: one page with tabs (Account, This workspace, Plan & billing,
/// All workspaces, Notifications, Data, Integrations, API and agents), each showing its page.
struct WebSettingsTabs: View {
    @Bindable var state: AppState
    @AppStorage("settingsTab") private var tab = "account"
    private var account: AccountStore { AccountStore.shared }

    private var tabs: [(id: String, title: String, badge: Int)] {
        [("account", "Account", 0), ("security", "Sign-in and security", 0), ("notifications", "Notifications", 0),
         ("workspace", "This workspace", 0), ("plan", "Plan & billing", 0), ("workspaces", "All workspaces", account.myInvitations.count),
         ("integrations", "Integrations", 0), ("api", "API and agents", 0), ("data", "Data", 0), ("app", "App", 0)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your profile, workspaces, notifications, data, and connected apps.")
                .font(.geist(size: 13, relativeTo: .footnote))
                .foregroundStyle(Theme.ink2)
                .padding(.horizontal, 32)
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(tabs, id: \.id) { t in
                        let on = t.id == tab
                        Button { tab = t.id } label: {
                            HStack(spacing: 6) {
                                Text(t.title)
                                if t.badge > 0 {
                                    Text("\(t.badge)").font(.geist(size: 11, weight: .medium, relativeTo: .caption2))
                                        .padding(.horizontal, 5).frame(minHeight: 18)
                                        .background(Theme.muted, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                }
                            }
                            .font(.geist(size: 14, weight: on ? .medium : .regular, relativeTo: .subheadline))
                            .foregroundStyle(on ? Theme.ink : Theme.ink2)
                            .padding(.horizontal, 10)
                            .frame(height: 40)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(on ? Theme.ink : .clear).frame(height: 2)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(.horizontal, 22)
            }
            .scrollIndicators(.hidden)
            .overlay(alignment: .bottom) { Rectangle().fill(Web.borderSubtle).frame(height: 1).padding(.horizontal, 32) }
            .padding(.top, 10)
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 8)
                .id(tab)
        }
        .background(Theme.background)
        .task { await account.load() }
    }

    @ViewBuilder
    private var page: some View {
        switch tab {
        case "security": SecuritySettingsView()
        case "notifications": NotificationSettingsView(state: state)
        case "workspace": WorkspaceSettingsView()
        case "plan": PlanView()
        case "workspaces": WorkspacesView()
        case "integrations": IntegrationsView()
        case "api": DevelopersView()
        case "data": DataSettingsView()
        case "app": SettingsView(state: state, appOnly: true)
        default: ProfileSettingsView()
        }
    }
}

extension Notification.Name {
    /// Ask web views to send `requestLink` to the web app.
    static let taskeniRequestLink = Notification.Name("app.taskeni.requestLink")
}
