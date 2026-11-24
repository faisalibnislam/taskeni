import SwiftUI
import TaskeniKit

/// Settings › Advanced (hidden: Debug builds, a non-production server, or ⌥ held while Settings
/// opens): which server Taskeni talks to, and pasting a token by hand.
struct AdvancedSettingsPane: View {
    private var state: AppState { AppState.shared }
    @State private var mode: ServerConfig.Mode = AppState.shared.prefs.serverMode
    @State private var appURL = AppState.shared.prefs.customAppURL
    @State private var apiURL = AppState.shared.prefs.customAPIURL
    @State private var serverError: String?
    @State private var token = ""
    @State private var tokenMessage: String?
    @State private var tokenFailed = false

    var body: some View {
        Form {
            Section {
                Picker("Server", selection: $mode) {
                    ForEach(ServerConfig.Mode.allCases) { Text($0.label).tag($0) }
                }
                .accessibilityIdentifier("settings.advanced.server")
                if mode == .custom {
                    TextField("Web App URL", text: $appURL, prompt: Text(verbatim: "https://app.example.com"))
                        .autocorrectionDisabled()
                    TextField("API Site URL", text: $apiURL, prompt: Text(verbatim: "https://…convex.site"))
                        .autocorrectionDisabled()
                } else {
                    LabeledContent("Web App", value: (mode == .local ? ServerConfig.localDev : ServerConfig.production).appURL.absoluteString)
                }
                if let serverError { Text(serverError).font(.subheadline).foregroundStyle(Palette.danger) }
                LabeledContent {
                    Button("Apply") { apply() }
                        .disabled(mode == state.prefs.serverMode && mode != .custom)
                } label: {
                    Text("Now: \(state.server.mode.label)").foregroundStyle(Palette.secondary)
                }
            } header: {
                Text("Server")
            } footer: {
                Text(mode == .local ? "Local dev: http://localhost:3100 and the Convex site at http://127.0.0.1:3213." : "Switching server signs this Mac out of the current one.")
                    .font(.subheadline).foregroundStyle(Palette.secondary)
            }

            Section {
                SecureField("Token", text: $token, prompt: Text(verbatim: "tk_…"))
                LabeledContent {
                    Button("Save Token") { saveToken() }
                        .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
                } label: {
                    if let tokenMessage {
                        Text(tokenMessage).font(.subheadline).foregroundStyle(tokenFailed ? Palette.danger : Palette.success)
                    }
                }
                LabeledContent("Share Extension", value: SharedStore.isShared ? String(localized: "Shared") : String(localized: "Needs App Group"))
            } header: {
                Text("Paste a Token")
            } footer: {
                Text("For testing. Create a token in Workspace Settings › API & Agents.")
                    .font(.subheadline).foregroundStyle(Palette.secondary)
            }
        }
        .settingsPane(height: 420)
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
        SettingsDemo.toast(String(localized: "Server: \(mode.label)"))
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
