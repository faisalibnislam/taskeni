import SwiftUI
import TaskeniKit

/// Settings, as a sheet from the account button: your own settings (profile, sign-in, notifications,
/// appearance, your data, Quick add, help, sign out) in its own navigation stack, the profile
/// header, then grouped rows like the system Settings app. Opens at `start` when a link asks for
/// a page. The workspace's admin pages live in the Workspace section instead (owner, 2026-11-24).
struct SettingsView: View {
    var start: SettingsPage = .root
    @State private var path = NavigationPath()
    @State private var opened = false

    var body: some View {
        NavigationStack(path: $path) {
            SettingsRoot()
                .toastHost()
                .navigationDestination(for: SettingsPage.self) { SettingsDestination(page: $0).toastHost() }
                .navigationDestination(for: SettingsSubpage.self) { sub in
                    switch sub {
                    case .workspaces: SettingsWorkspacesView().toastHost()
                    }
                }
        }
        .onAppear {
            guard !opened else { return }
            opened = true
            if start != .root { path.append(start) }
        }
    }
}

/// Pages pushed inside Settings that links don't open directly.
enum SettingsSubpage: Hashable {
    case workspaces
}

/// The page for a `SettingsPage`.
struct SettingsDestination: View {
    let page: SettingsPage

    var body: some View {
        switch page {
        case .root: SettingsRoot()
        case .profile: SettingsProfileView()
        case .security: SettingsSecurityView()
        case .notifications: SettingsNotificationsView()
        case .appearance: SettingsAppearanceView()
        case .workspace: SettingsWorkspaceView()
        case .members: SettingsMembersView()
        case .plan: SettingsPlanView()
        case .integrations: SettingsIntegrationsView()
        case .developers: SettingsDevelopersView()
        case .data: SettingsDataView(scope: .mine)
        case .workspaceData: SettingsDataView(scope: .workspace)
        case .trash: TrashView()
        case .importData: ImportView()
        }
    }
}

/// The first page.
private struct SettingsRoot: View {
    private var account: AccountStore { AccountStore.shared }
    private var state: AppState { AppState.shared }
    @State private var versionTaps = 0
    @State private var showAdvanced = false
    @State private var confirmSignOut = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                NavigationLink(value: SettingsPage.profile) { SettingsProfileHeader() }
                    .accessibilityIdentifier("settings.profile")
            }
            .cellBackground()

            Section("Account") {
                row(.security, "Sign-In & Security", icon: "shield", tone: "green")
                row(.notifications, "Notifications", icon: "bell", tone: "red")
                row(.appearance, "Appearance", icon: "palette", tone: "lavender", value: account.appearance.label)
            }
            .cellBackground()

            Section {
                NavigationLink(value: SettingsSubpage.workspaces) {
                    LabeledContent {
                        if !account.myInvitations.isEmpty {
                            Text("\(account.myInvitations.count) new").foregroundStyle(Palette.danger)
                        }
                    } label: {
                        SettingsRowLabel(String(localized: "Switch Workspace"), icon: "layout-grid", tone: "gray")
                    }
                }
                .accessibilityIdentifier("settings.row.workspaces")
            } header: {
                Text("Workspaces")
            } footer: {
                // Where the workspace's settings went.
                if state.router.wide {
                    Text("Workspace settings, members, plan, connected apps, import and trash are in the sidebar, under Workspace.")
                } else {
                    Text("Workspace settings, members, plan, connected apps, import and trash are on Home, under Workspace.")
                }
            }
            .cellBackground()

            Section("Your Data") {
                row(.data, "Export My Data", icon: "database", tone: "blue")
            }
            .cellBackground()

            quickAdd
            help
            if showAdvanced { SettingsAdvancedSections() }

            Section {
                if state.isLinked {
                    Button(role: .destructive) { confirmSignOut = true } label: {
                        Text("Sign Out").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("settings.signOut")
                    .confirmationDialog("Sign out of Taskeni on this device?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                        Button("Sign Out", role: .destructive) {
                            Task {
                                state.router.showSettings = false
                                await state.signOut()
                            }
                        }
                        .accessibilityIdentifier("settings.signOut.confirm")
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Unsent changes stay on this device.")
                    }
                }
                Button { tapVersion() } label: {
                    LabeledContent("Version", value: BuildInfo.version)
                }
                .foregroundStyle(Palette.ink)
                .accessibilityIdentifier("settings.version")
                .accessibilityAction(named: "Show advanced settings") { Motion.perform { showAdvanced = true } }
            }
            .cellBackground()
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { state.router.showSettings = false }
                    .accessibilityIdentifier("settings.close")
            }
        }
        .settingsError($error)
        .task { await SettingsLoader.load() }
        .refreshable { await SettingsLoader.load(force: true) }
    }

    private func row(_ page: SettingsPage, _ title: String.LocalizationValue, icon: String, tone: String, value: String? = nil) -> some View {
        NavigationLink(value: page) {
            LabeledContent {
                if let value { Text(value).lineLimit(1) }
            } label: {
                SettingsRowLabel(String(localized: title), icon: icon, tone: tone)
            }
        }
        .accessibilityIdentifier("settings.row.\(page.rawValue)")
    }

    private var quickAdd: some View {
        Section {
            Picker(selection: Binding(get: { state.defaultBoardID }, set: { state.defaultBoardID = $0 })) {
                if state.boards.isEmpty {
                    Text(state.prefs.defaultBoardName ?? "—").tag(state.defaultBoardID)
                }
                ForEach(state.boards, id: \.id) { b in
                    Text(b.name).tag(Optional(b.id))
                }
            } label: {
                SettingsRowLabel(String(localized: "Default Board"), icon: "plus", tone: "yellow")
            }
            .pickerStyle(.menu)
            .disabled(state.boards.isEmpty)
        } header: {
            Text("Quick Add")
        } footer: {
            Text("New tasks from Quick Add, the share sheet and Shortcuts go here.")
        }
        .cellBackground()
    }

    private var help: some View {
        Section {
            link("Help Center", "https://taskeni.app/help", icon: "info")
            link("Contact Support", "mailto:support@taskeni.app", icon: "mail")
            link("Privacy Policy", "https://taskeni.app/legal/privacy", icon: "lock")
            link("Terms of Service", "https://taskeni.app/legal/terms", icon: "file-text")
        } header: {
            Text("Help")
        } footer: {
            // The operator (src/shared/company.ts on the web): markdown makes the name a link.
            Text("Taskeni is operated by [Space Cherries LLC](https://www.spacecherries.com).")
        }
        .cellBackground()
    }

    private func link(_ title: String.LocalizationValue, _ url: String, icon: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                SettingsRowLabel(String(localized: title), icon: icon, tone: "gray")
                Spacer()
                Image(lucide: "arrow-up-right", size: 16).foregroundStyle(Palette.tertiary)
            }
        }
        .accessibilityHint("Opens outside Taskeni")
    }

    private func tapVersion() {
        guard !showAdvanced else { return }
        versionTaps += 1
        if versionTaps >= 5 {
            Haptics.success()
            Motion.perform { showAdvanced = true }
        }
    }
}

/// Loads the account once per sheet (or the sample account in the demo).
@MainActor
enum SettingsLoader {
    static func load(force: Bool = false) async {
        #if DEBUG
        if SettingsDemo.isOn {
            if AccountStore.shared.me == nil { SettingsFixtures.loadAccount() }
            return
        }
        #endif
        if force || !AccountStore.shared.loaded { await AccountStore.shared.load() }
    }
}

/// Your photo, name and email at the top of Settings.
private struct SettingsProfileHeader: View {
    private var account: AccountStore { AccountStore.shared }
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let home = AppState.shared.home?.me
        let name = account.me?.name ?? home?.name ?? AppState.shared.linkInfo?.userName ?? String(localized: "Not signed in")
        let email = account.account?.email ?? account.me?.email ?? home?.email
        let role = account.myRole.map(SettingsRoleTag.label)
        let detail = MetaLine.join([role, account.me?.title])
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            Avatar(name: name, color: account.me?.color ?? home?.color, image: account.me?.avatar ?? home?.avatar, size: typeSize.isAccessibilitySize ? 80 : 60)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.title3).foregroundStyle(Palette.ink)
                if let email { Text(email).font(.subheadline).foregroundStyle(Palette.secondary) }
                if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(Palette.secondary) }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your profile")
    }
}

/// Hidden until the version is tapped five times: the server and a pasted token.
private struct SettingsAdvancedSections: View {
    private var state: AppState { AppState.shared }
    @State private var mode: ServerConfig.Mode = AppState.shared.prefs.serverMode
    @State private var appURL = AppState.shared.prefs.customAppURL
    @State private var apiURL = AppState.shared.prefs.customAPIURL
    @State private var serverError: String?
    @State private var token = ""
    @State private var tokenMessage: String?
    @State private var tokenFailed = false

    var body: some View {
        Section {
            Picker("Server", selection: $mode) {
                ForEach(ServerConfig.Mode.allCases) { Text($0.label).tag($0) }
            }
            if mode == .custom {
                TextField("Web app URL", text: $appURL, prompt: Text(verbatim: "https://app.example.com"))
                    .keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("API site URL", text: $apiURL, prompt: Text(verbatim: "https://…convex.site"))
                    .keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            } else {
                LabeledContent("Web App", value: (mode == .local ? ServerConfig.localDev : ServerConfig.production).appURL.absoluteString)
            }
            if let serverError { Text(serverError).font(.footnote).foregroundStyle(Palette.danger) }
            Button("Apply") { apply() }
        } header: {
            Text("Server (Advanced)")
        } footer: {
            Text(mode == .local ? "Local dev: http://localhost:3100 and the Convex site at http://127.0.0.1:3213 (Simulator only)." : "Production API site: https://intent-heron-742.convex.site")
        }
        .cellBackground()

        Section {
            SecureField("Token", text: $token, prompt: Text(verbatim: "tk_…"))
                .textContentType(.password).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Save Token") { saveToken() }
                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
            if let tokenMessage {
                Text(tokenMessage).font(.footnote).foregroundStyle(tokenFailed ? Palette.danger : Palette.success)
            }
            LabeledContent("Widgets and Share Extension", value: SharedStore.isShared ? String(localized: "Shared") : String(localized: "Need App Group"))
        } header: {
            Text("Paste a Token (Advanced)")
        }
        .cellBackground()
    }

    private func apply() {
        serverError = nil
        if mode == .custom {
            guard ServerConfig.parseBaseURL(appURL) != nil, ServerConfig.parseBaseURL(apiURL) != nil else {
                serverError = String(localized: "Enter both URLs, like https://app.example.com.")
                return
            }
            state.prefs.customAppURL = appURL
            state.prefs.customAPIURL = apiURL
        }
        state.prefs.serverMode = mode
        state.reloadServer()
        Haptics.success()
    }

    private func saveToken() {
        do {
            try state.saveManualToken(token)
            token = ""
            tokenFailed = false
            tokenMessage = String(localized: "Saved to the Keychain.")
            AccountStore.shared.reset()
            Task { await AccountStore.shared.load() }
        } catch {
            tokenFailed = true
            tokenMessage = errorText(error)
        }
    }
}
