import SwiftUI
import TaskeniKit
import UserNotifications

/// Server, linked account, unlink, notifications, about — plus a hidden token-paste fallback.
struct SettingsView: View {
    @Bindable var state: AppState

    @State private var mode = Preferences().serverMode
    @State private var customApp = Preferences().customAppURL
    @State private var customAPI = Preferences().customAPIURL
    @State private var serverError: String?
    @State private var notifications = Preferences().notificationsEnabled
    @State private var confirmUnlink = false
    @State private var showAdvanced = false
    @State private var tokenInput = ""
    @State private var tokenMessage: String?
    @State private var versionTaps = 0

    var body: some View {
        NavigationStack {
            Form {
                account
                Section("Default board") {
                    Picker("Board", selection: Binding(get: { state.defaultBoardID }, set: { state.defaultBoardID = $0 })) {
                        if state.boards.isEmpty { Text(state.prefs.defaultBoardName ?? "—").tag(state.defaultBoardID) }
                        ForEach(state.boards) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .disabled(state.boards.isEmpty)
                }
                Section {
                    Toggle("Push notifications", isOn: $notifications)
                        .onChange(of: notifications) { _, on in
                            state.prefs.notificationsEnabled = on
                            Task {
                                if on { await PushRegistrar.shared.registerIfPossible() } else { await PushRegistrar.shared.unregister() }
                            }
                        }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("Assignments, mentions and comments. Push needs this build to be signed with Taskeni's Apple Developer account.")
                }
                server
                if showAdvanced { advanced }
                about
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Settings")
            .confirmationDialog("Unlink this device?", isPresented: $confirmUnlink, titleVisibility: .visible) {
                Button("Unlink", role: .destructive) { Task { await state.unlink(revoke: true) } }
            } message: {
                Text("The device token is revoked. You stay signed in to the web app on the Boards tab.")
            }
        }
    }

    private var account: some View {
        Section("Account") {
            if state.isLinked {
                LabeledContent("Name", value: state.linkInfo?.userName ?? "Linked")
                LabeledContent("Workspace", value: state.linkInfo?.workspaceName ?? "—")
                LabeledContent("Server", value: state.server.apiURL.host ?? "")
                Button("Unlink This Device", role: .destructive) { confirmUnlink = true }
            } else {
                Text("Not linked. Sign in on the Boards tab and choose Allow when Taskeni asks to link this device.")
                    .foregroundStyle(.secondary)
                Button("Link Now") {
                    state.tab = .boards
                    NotificationCenter.default.post(name: .taskeniRequestLink, object: nil)
                }
            }
        }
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
            if let serverError { Text(serverError).foregroundStyle(.red).font(.footnote) }
        } header: {
            Text("Server")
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
        } header: {
            Text("Advanced: paste a token")
        } footer: {
            Text("A personal access token from Taskeni → Settings → API & AI agents. Linking from the web app is easier.")
        }
    }

    private var about: some View {
        Section("About") {
            LabeledContent("Version", value: "\(BuildInfo.version) (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"))")
                .contentShape(Rectangle())
                .onTapGesture {
                    versionTaps += 1
                    if versionTaps >= 5 { showAdvanced = true }
                }
                .accessibilityAction(named: "Show advanced settings") { showAdvanced = true }
            LabeledContent("Widgets & share extension", value: SharedStore.isShared ? "Shared" : "Need App Group")
            Link("Open Taskeni on the web", destination: state.server.appURL)
        }
    }
}

extension Notification.Name {
    /// Ask the Boards tab's web view to send `requestLink` to the web app.
    static let taskeniRequestLink = Notification.Name("app.taskeni.requestLink")
}
