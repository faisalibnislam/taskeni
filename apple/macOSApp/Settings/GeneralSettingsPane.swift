import ServiceManagement
import SwiftUI
import TaskeniKit
import UserNotifications

/// Settings › General: opening at login, where Taskeni shows (Dock, menu bar), the global quick-add
/// shortcut and default board, the morning summary, and the start page and list density shared
/// with the web app.
struct GeneralSettingsPane: View {
    private var state: AppState { AppState.shared }
    private var account: AccountStore { AccountStore.shared }

    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval
    @AppStorage(MacAppDelegate.showInDockKey) private var showInDock = true
    @AppStorage(MenuBarController.visibleKey) private var showInMenuBar = true

    @State private var hotKeyOn = AppState.shared.prefs.hotKeyEnabled
    @State private var keyCode = AppState.shared.prefs.hotKeyCode
    @State private var modifiers = AppState.shared.prefs.hotKeyModifiers
    @State private var hotKeyTaken = false

    @State private var summaryOn = AppState.shared.prefs.summaryEnabled
    @State private var summaryTime = GeneralSettingsPane.date(minutes: AppState.shared.prefs.summaryMinutes)
    @State private var sendingSummary = false
    @State private var notificationsDenied = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at Login", isOn: Binding(get: { openAtLogin }, set: setOpenAtLogin))
                    .toggleStyle(TaskeniSwitchStyle())
                    .accessibilityIdentifier("settings.general.login")
                Toggle("Show in Dock", isOn: Binding(get: { showInDock }, set: setDock))
                    .toggleStyle(TaskeniSwitchStyle())
                    .disabled(showInDock && !showInMenuBar)
                    .accessibilityIdentifier("settings.general.dock")
                Toggle("Show in Menu Bar", isOn: $showInMenuBar)
                    .toggleStyle(TaskeniSwitchStyle())
                    .disabled(showInMenuBar && !showInDock)
                    .accessibilityIdentifier("settings.general.menuBar")
            } header: {
                Text("Startup")
            } footer: {
                if loginNeedsApproval {
                    footnote("Allow Taskeni in System Settings › General › Login Items.", warning: true)
                } else if !showInDock || !showInMenuBar {
                    footnote("Taskeni stays in either the Dock or the menu bar, so you can always reach it.")
                }
            }

            updatesSection

            Section {
                Toggle("Global Shortcut", isOn: Binding(get: { hotKeyOn }, set: setHotKeyOn))
                    .toggleStyle(TaskeniSwitchStyle())
                    .accessibilityIdentifier("settings.general.hotKey")
                LabeledContent("Shortcut") {
                    HStack(spacing: 8) {
                        HotKeyRecorder(keyCode: $keyCode, modifiers: $modifiers, onChange: saveHotKey)
                            .accessibilityIdentifier("settings.general.hotKeyRecorder")
                        Button("Reset") { resetHotKey() }
                            .disabled(keyCode == Preferences.defaultHotKeyCode && modifiers == Preferences.defaultHotKeyModifiers)
                    }
                }
                .disabled(!hotKeyOn)
                Picker("Default Board", selection: Binding(get: { state.defaultBoardID }, set: { state.defaultBoardID = $0 })) {
                    if state.boards.isEmpty {
                        Text(state.prefs.defaultBoardName ?? "—").tag(state.defaultBoardID)
                    }
                    ForEach(state.boards, id: \.id) { b in
                        Text(b.name).tag(Optional(b.id))
                    }
                }
                .disabled(state.boards.isEmpty)
                .accessibilityIdentifier("settings.general.defaultBoard")
            } header: {
                Text("Quick Add")
            } footer: {
                if hotKeyTaken {
                    footnote("Another app uses \(KeyCombo.display(keyCode: keyCode, modifiers: modifiers)). Choose another shortcut.", warning: true)
                } else {
                    footnote("Press \(KeyCombo.display(keyCode: keyCode, modifiers: modifiers)) anywhere to add a task. New tasks from Quick Add, the share menu and Shortcuts go to the default board.")
                }
            }

            Section {
                Toggle("Send a Morning Summary", isOn: Binding(get: { summaryOn }, set: setSummaryOn))
                    .toggleStyle(TaskeniSwitchStyle())
                    .accessibilityIdentifier("settings.general.summary")
                DatePicker("Time", selection: $summaryTime, displayedComponents: .hourAndMinute)
                    .disabled(!summaryOn)
                    .onChange(of: summaryTime) { _, t in
                        state.prefs.summaryMinutes = Self.minutes(t)
                        MacAppDelegate.shared?.rescheduleSummary()
                    }
                LabeledContent {
                    SettingsActionButton(title: String(localized: "Send Now"), working: sendingSummary) { sendSummary() }
                        .accessibilityIdentifier("settings.general.summaryNow")
                } label: {
                    Text("Test the Notification")
                }
            } header: {
                Text("Morning Summary")
            } footer: {
                if notificationsDenied {
                    HStack {
                        footnote("Notifications are off for Taskeni.", warning: true)
                        // One sentence at one size, in the app's colours (not system blue at 13 pt).
                        Button("Open System Settings…") { Platform.openNotificationSettings() }
                            .buttonStyle(.link)
                            .font(.subheadline)
                            .tint(Palette.info)
                    }
                } else {
                    footnote("A notification listing what's due today, at the time you choose.")
                }
            }

            Section {
                Picker("Start Page", selection: prefBinding("startPage", default: "home")) {
                    Text("Home").tag("home")
                    Text("My Tasks").tag("my")
                    Text("All Boards").tag("boards")
                    Text("Inbox").tag("inbox")
                }
                .accessibilityIdentifier("settings.general.startPage")
                Picker("List Density", selection: prefBinding("density", default: "roomy")) {
                    Text("Roomy").tag("roomy")
                    Text("Compact").tag("compact")
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings.general.density")
            } header: {
                Text("Taskeni")
            } footer: {
                footnote("Shared with Taskeni on the web and your other devices.")
            }
        }
        .settingsPane(height: 820)
        .settingsError($error, title: String(localized: "Couldn't Save the Change"))
        .task { await refreshNotificationStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLoginStatus()
            Task { await refreshNotificationStatus() }
        }
    }

    // MARK: updates

    /// Sparkle's own settings: automatic checks (daily) and automatic downloads, installed on quit.
    private var updatesSection: some View {
        @Bindable var updates = UpdaterModel.shared
        return Section {
            Toggle("Automatically Check for Updates", isOn: $updates.automaticallyChecks)
                .toggleStyle(TaskeniSwitchStyle())
                .accessibilityIdentifier("settings.general.autoCheck")
            Toggle("Automatically Download Updates", isOn: $updates.automaticallyDownloads)
                .toggleStyle(TaskeniSwitchStyle())
                .disabled(!updates.automaticallyChecks || !updates.allowsAutomaticDownloads)
                .accessibilityIdentifier("settings.general.autoDownload")
            LabeledContent {
                Button("Check Now") { updates.checkForUpdates() }
                    .disabled(!updates.canCheckForUpdates)
                    .accessibilityIdentifier("settings.general.checkNow")
            } label: {
                Text("Check for Updates")
            }
        } header: {
            Text("Updates")
        } footer: {
            if let last = updates.lastCheck {
                footnote("Last checked \(last.formatted(.relative(presentation: .named))). Downloaded updates install when you quit Taskeni.")
            } else {
                footnote("Taskeni looks for updates once a day. Downloaded updates install when you quit Taskeni.")
            }
        }
    }

    private func footnote(_ text: LocalizedStringKey, warning: Bool = false) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(warning ? Palette.warning : Palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: startup

    private func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            self.error = error.localizedDescription
        }
        refreshLoginStatus()
    }

    private func refreshLoginStatus() {
        let status = SMAppService.mainApp.status
        openAtLogin = status == .enabled
        loginNeedsApproval = status == .requiresApproval
    }

    private func setDock(_ on: Bool) {
        showInDock = on
        let settingsWindow = NSApp.keyWindow
        MacAppDelegate.shared?.applyDockVisibility()
        // Changing the activation policy deactivates the app; keep Settings in front.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            NSApp.activate()
            settingsWindow?.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: quick add

    private func setHotKeyOn(_ on: Bool) {
        hotKeyOn = on
        state.prefs.hotKeyEnabled = on
        hotKeyTaken = !(MacAppDelegate.shared?.registerHotKey() ?? true)
    }

    private func saveHotKey() {
        state.prefs.hotKeyCode = keyCode
        state.prefs.hotKeyModifiers = modifiers
        hotKeyTaken = !(MacAppDelegate.shared?.registerHotKey() ?? true)
    }

    private func resetHotKey() {
        keyCode = Preferences.defaultHotKeyCode
        modifiers = Preferences.defaultHotKeyModifiers
        saveHotKey()
    }

    // MARK: summary

    private func setSummaryOn(_ on: Bool) {
        summaryOn = on
        state.prefs.summaryEnabled = on
        MacAppDelegate.shared?.rescheduleSummary()
        if on { Task { _ = await Notifier.shared.requestAuthorization(); await refreshNotificationStatus() } }
    }

    private func sendSummary() {
        sendingSummary = true
        Task {
            defer { sendingSummary = false }
            if SettingsDemo.isOn {
                SettingsDemo.toast(String(localized: "Sample data: no notification sent."), icon: "info")
                return
            }
            await MacAppDelegate.shared?.sendSummaryNow()
            await refreshNotificationStatus()
        }
    }

    private func refreshNotificationStatus() async {
        notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    static func date(minutes: Int) -> Date {
        Calendar.current.date(byAdding: .minute, value: minutes, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }

    static func minutes(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 8) * 60 + (c.minute ?? 0)
    }

    // MARK: account preferences (shared with the web app)

    private func prefBinding(_ key: String, default value: String) -> Binding<String> {
        Binding(get: { account.prefs[key]?.string ?? value }, set: { new in
            #if DEBUG
            if SettingsDemo.isOn {
                account.setDemoPref(key, .string(new))
                return
            }
            #endif
            Task {
                do { try await account.setPref(key, .string(new)) } catch { self.error = errorText(error) }
            }
        })
    }
}
