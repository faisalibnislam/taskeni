import AppKit
import ServiceManagement
import SwiftUI
import TaskeniKit

/// Settings: token (Keychain), server, default board, launch at login, hotkey, morning summary.
struct MacPreferencesView: View {
    let model: AppModel

    /// The developer Server tab, hidden like the iPhone app's: shown in debug builds, when a
    /// non-production server is in use (so you can switch back), or when Settings opens with ⌥ held.
    @State private var showsServer = Self.serverTabByDefault

    private static var serverTabByDefault: Bool {
        #if DEBUG
        return true
        #else
        return Preferences().serverMode != .production || NSEvent.modifierFlags.contains(.option)
        #endif
    }

    var body: some View {
        TabView {
            Tab("Account", systemImage: "person.crop.circle") {
                AccountTab(model: model)
            }
            Tab("General", systemImage: "gearshape") {
                GeneralTab(model: model)
            }
            if showsServer {
                Tab("Server", systemImage: "server.rack") {
                    ServerTab(model: model)
                }
            }
        }
        .frame(width: 520)
        .padding(20)
        // The Settings window is reused: check ⌥ each time it comes forward.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            guard !showsServer, NSEvent.modifierFlags.contains(.option),
                  (note.object as? NSWindow)?.contentViewController is NSHostingController<MacPreferencesView> else { return }
            showsServer = true
        }
    }
}

// MARK: - Account

private struct AccountTab: View {
    let model: AppModel
    @State private var tokenInput = ""
    @State private var message: String?
    @State private var isError = false
    @State private var testing = false
    @State private var showAdvanced = false
    @State private var confirmUnlink = false

    var body: some View {
        Form {
            Section {
                if model.hasToken {
                    LabeledContent("Linked to") {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(model.linkInfo?.userName ?? "Taskeni account")
                            Text(model.linkInfo?.workspaceName ?? model.workspaceName ?? model.server.apiURL.host ?? "")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        Button {
                            testConnection()
                        } label: {
                            if testing { ProgressView().controlSize(.small) } else { Text("Test connection") }
                        }
                        .disabled(testing)
                        Spacer()
                        Button("Unlink this Mac…", role: .destructive) { confirmUnlink = true }
                            .confirmationDialog("Unlink this Mac?", isPresented: $confirmUnlink) {
                                Button("Unlink", role: .destructive, action: unlink)
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("This Mac's device token is revoked. The menu bar, Shortcuts and the share extension stop working until you link again.")
                            }
                    }
                } else {
                    Text("Sign in to Taskeni in the main window; this Mac connects to your account by itself.")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Link this Mac…") {
                        (NSApp.delegate as? AppDelegate)?.requestLink(nil)
                    }
                    .buttonStyle(.borderedProminent)
                }
                if let message {
                    Label(message, systemImage: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(isError ? .red : .green)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Account")
            } footer: {
                Text("Linking gives the menu bar, Shortcuts and the share extension a device token, stored in your Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Default board") {
                Picker("Board", selection: Binding(get: { model.defaultBoardID }, set: { model.defaultBoardID = $0 })) {
                    if model.boards.isEmpty {
                        Text(model.prefs.defaultBoardName ?? "—").tag(model.defaultBoardID)
                    }
                    ForEach(model.boards) { board in
                        Text(board.name).tag(Optional(board.id))
                    }
                }
                .disabled(model.boards.isEmpty)
                Text("New tasks from quick add, Shortcuts and the share extension go here unless you pick another board.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                DisclosureGroup("Advanced: paste a token", isExpanded: $showAdvanced) {
                    HStack {
                        SecureField("tk_…", text: $tokenInput)
                            .textContentType(.password)
                            .onSubmit(save)
                        Button("Save", action: save)
                            .disabled(tokenInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Text("For a personal access token made in Taskeni → Settings → API and agents. Linking from the web app is easier.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .task { if model.hasToken && model.boards.isEmpty { await model.refreshBoards() } }
    }

    private func unlink() {
        Task {
            await model.unlink(revoke: true)
            (NSApp.delegate as? AppDelegate)?.installUserScripts()
            message = "Unlinked. The token was revoked."
            isError = false
        }
    }

    private func save() {
        do {
            try model.saveToken(tokenInput)
            tokenInput = ""
            message = "Token saved to your Keychain."
            isError = false
            testConnection()
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }

    private func testConnection() {
        guard let api = model.api() else { return }
        testing = true
        Task {
            defer { testing = false }
            do {
                let me = try await api.me()
                let ws = me.workspace.map { " · \($0.name)" } ?? ""
                message = "Connected as \(me.name.isEmpty ? me.email : me.name)\(ws)."
                isError = false
                await model.refreshAll()
            } catch {
                message = error.localizedDescription
                isError = true
            }
        }
    }
}

// MARK: - General

private struct GeneralTab: View {
    let model: AppModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var hotKeyEnabled = Preferences().hotKeyEnabled
    @State private var keyCode = Preferences().hotKeyCode
    @State private var modifiers = Preferences().hotKeyModifiers
    @State private var hotKeyError: String?
    @State private var summaryEnabled = Preferences().summaryEnabled
    @State private var summaryTime = DailySummaryScheduler.fireDate(on: Date(), minutes: Preferences().summaryMinutes)
    @State private var notificationsDenied = false

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Open Taskeni at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }

            Section("Quick add shortcut") {
                Toggle("Global shortcut", isOn: $hotKeyEnabled)
                    .onChange(of: hotKeyEnabled) { _, on in
                        model.prefs.hotKeyEnabled = on
                        applyHotKey()
                    }
                LabeledContent("Shortcut") {
                    HStack {
                        HotKeyRecorder(keyCode: $keyCode, modifiers: $modifiers) {
                            model.prefs.hotKeyCode = keyCode
                            model.prefs.hotKeyModifiers = modifiers
                            applyHotKey()
                        }
                        Button("Reset") {
                            keyCode = Preferences.defaultHotKeyCode
                            modifiers = Preferences.defaultHotKeyModifiers
                            model.prefs.hotKeyCode = keyCode
                            model.prefs.hotKeyModifiers = modifiers
                            applyHotKey()
                        }
                    }
                }
                .disabled(!hotKeyEnabled)
                if let hotKeyError {
                    Text(hotKeyError).font(.caption).foregroundStyle(.red)
                }
            }

            Section {
                Toggle("Morning summary", isOn: $summaryEnabled)
                    .onChange(of: summaryEnabled) { _, on in
                        model.prefs.summaryEnabled = on
                        if on {
                            Task { notificationsDenied = !(await Notifier.shared.requestAuthorization()) }
                        }
                        (NSApp.delegate as? AppDelegate)?.summary?.reschedule()
                    }
                DatePicker("Time", selection: $summaryTime, displayedComponents: .hourAndMinute)
                    .disabled(!summaryEnabled)
                    .onChange(of: summaryTime) { _, t in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: t)
                        model.prefs.summaryMinutes = (c.hour ?? 9) * 60 + (c.minute ?? 0)
                        model.prefs.summaryLastSent = nil
                        (NSApp.delegate as? AppDelegate)?.summary?.reschedule()
                    }
                Button("Send a summary now") {
                    Task { await (NSApp.delegate as? AppDelegate)?.summary?.send(force: true) }
                }
                .disabled(!model.hasToken)
                if notificationsDenied {
                    Text("Notifications are off for Taskeni. Turn them on in System Settings → Notifications.")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text("A daily notification like “3 tasks due today”, while Taskeni is running in the menu bar. Web push notifications from the web app aren't available in the Mac app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change the login item: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
        if SMAppService.mainApp.status == .requiresApproval {
            loginError = "Approve Taskeni in System Settings → General → Login Items."
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    private func applyHotKey() {
        let ok = (NSApp.delegate as? AppDelegate)?.registerHotKey() ?? true
        hotKeyError = ok ? nil : "That shortcut is already used by another app. Pick a different one."
    }
}

// MARK: - Server

private struct ServerTab: View {
    let model: AppModel
    @State private var mode = Preferences().serverMode
    @State private var appURL = Preferences().customAppURL
    @State private var apiURL = Preferences().customAPIURL
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Picker("Server", selection: $mode) {
                    ForEach(ServerConfig.Mode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.radioGroup)
                switch mode {
                case .production:
                    LabeledContent("Web app", value: ServerConfig.production.appURL.absoluteString)
                    LabeledContent("API site", value: ServerConfig.production.apiURL.absoluteString)
                case .local:
                    LabeledContent("Web app", value: ServerConfig.localDev.appURL.absoluteString)
                    LabeledContent("API site", value: ServerConfig.localDev.apiURL.absoluteString)
                case .custom:
                    TextField("Web app URL", text: $appURL, prompt: Text("https://app.example.com"))
                    TextField("API site URL", text: $apiURL, prompt: Text("https://your-deployment.convex.site"))
                }
                HStack {
                    Spacer()
                    Button("Apply", action: apply).keyboardShortcut(.defaultAction)
                }
                if let error {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("Server")
            } footer: {
                Text("The API site is the Convex HTTP actions URL (…convex.site), not the web app. Tokens are saved per API site.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func apply() {
        if mode == .custom {
            guard ServerConfig.parseBaseURL(appURL) != nil, ServerConfig.parseBaseURL(apiURL) != nil else {
                error = "Enter both URLs, like https://app.example.com."
                return
            }
            model.prefs.customAppURL = appURL
            model.prefs.customAPIURL = apiURL
        }
        error = nil
        model.prefs.serverMode = mode
        model.reloadServer()
        (NSApp.delegate as? AppDelegate)?.serverChanged()
    }
}
