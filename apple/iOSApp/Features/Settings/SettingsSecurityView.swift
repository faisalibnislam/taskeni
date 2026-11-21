import SwiftUI
import TaskeniKit

/// Settings › Sign-In & Security: password, two-step verification, other sessions and deleting
/// the account.
struct SettingsSecurityView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var changingPassword = false
    @State private var settingUpTwoStep = false
    @State private var backupCodes: SettingsBackupCodes?
    @State private var deleting = false
    @State private var confirm: SettingsConfirm?
    @State private var working: String?
    @State private var error: String?

    var body: some View {
        let tfa = account.account?.tfa
        Form {
            if account.account?.hasPassword != false {
                Section {
                    Button("Change Password") { changingPassword = true }
                        .accessibilityIdentifier("settings.security.password")
                } header: {
                    Text("Password")
                } footer: {
                    Text("Other devices are signed out.")
                }
                .cellBackground()
            }

            Section {
                LabeledContent("Status") {
                    Text(tfa?.enabled == true ? "On" : "Off")
                        .foregroundStyle(tfa?.enabled == true ? Palette.success : Palette.secondary)
                }
                if tfa?.enabled == true {
                    SettingsActionButton(title: String(localized: "New Backup Codes"), working: working == "codes") { newCodes() }
                        .disabled(working != nil)
                    Button("Turn Off", role: .destructive) { askTurnOff() }
                        .disabled(working != nil)
                } else {
                    Button("Set Up an Authenticator App") { settingUpTwoStep = true }
                        .accessibilityIdentifier("settings.security.twoStep")
                }
            } header: {
                Text("Two-Step Verification")
            } footer: {
                if tfa?.enabled == true, let left = tfa?.backupLeft {
                    Text("\(left) backup codes left.")
                } else {
                    Text("Asks for a code from an authenticator app when you sign in.")
                }
            }
            .cellBackground()

            Section {
                SettingsActionButton(title: String(localized: "Sign Out Everywhere Else"), working: working == "sessions") { askSignOutOthers() }
                    .disabled(working != nil)
            } header: {
                Text("Sessions")
            } footer: {
                Text("This \(Platform.deviceKind) stays signed in.")
            }
            .cellBackground()

            Section {
                Button("Delete Account…", role: .destructive) { deleting = true }
                    .accessibilityIdentifier("settings.security.delete")
            } footer: {
                Text("Removes you from every workspace.")
            }
            .cellBackground()
        }
        .settingsPage(String(localized: "Sign-In & Security"))
        .sheet(isPresented: $changingPassword) { SettingsChangePasswordSheet() }
        .sheet(isPresented: $settingUpTwoStep) { SettingsTwoStepSetupSheet() }
        .sheet(item: $backupCodes) { codes in
            NavigationStack {
                SettingsBackupCodesView(codes: codes.codes, first: false)
            }
        }
        .sheet(isPresented: $deleting) { SettingsDeleteAccountSheet() }
        .settingsConfirm($confirm)
        .settingsError($error)
        .task { await SettingsLoader.load() }
    }

    private func newCodes() {
        working = "codes"
        Task {
            defer { working = nil }
            if SettingsDemo.isOn {
                backupCodes = SettingsBackupCodes(codes: SettingsBackupCodes.sample)
                return
            }
            do { backupCodes = SettingsBackupCodes(codes: try await account.newBackupCodes()) } catch { self.error = errorText(error) }
        }
    }

    private func askTurnOff() {
        confirm = SettingsConfirm(
            title: String(localized: "Turn Off Two-Step Verification?"),
            message: String(localized: "Enter the current code from your authenticator app."),
            action: String(localized: "Turn Off"), field: String(localized: "6-digit code")) { code in
                working = "off"
                Task {
                    defer { working = nil }
                    if let e = await SettingsDemo.attempt({ try await account.disableTwoStep(code.trimmingCharacters(in: .whitespaces)) }) {
                        error = e
                    } else if !SettingsDemo.isOn {
                        SettingsDemo.toast(String(localized: "Two-step verification is off"))
                    }
                }
            }
    }

    private func askSignOutOthers() {
        confirm = SettingsConfirm(
            title: String(localized: "Sign Out Everywhere Else?"),
            message: String(localized: "The web app and your other devices will ask you to sign in again."),
            action: String(localized: "Sign Out Other Sessions")) { _ in
                working = "sessions"
                Task {
                    defer { working = nil }
                    if let e = await SettingsDemo.attempt({ try await account.signOutOtherSessions() }) {
                        error = e
                    } else if !SettingsDemo.isOn {
                        SettingsDemo.toast(String(localized: "Signed out everywhere else"))
                    }
                }
            }
    }
}

struct SettingsBackupCodes: Identifiable {
    let id = UUID()
    let codes: [String]
    static let sample = ["7KQ2-M9XA", "P4TD-8WNE", "C3VB-6HJR", "Z8LM-2QFS", "R5NY-7GKD", "H2WC-9TPA", "B6XE-4MUL", "F9JS-3RVQ"]
}

// MARK: - Change password

private struct SettingsChangePasswordSheet: View {
    private enum Field { case current, new, again }
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var new = ""
    @State private var again = ""
    @State private var saving = false
    @State private var error: String?
    @FocusState private var focus: Field?

    private var mismatch: Bool { !again.isEmpty && new != again }
    private var canSave: Bool { !current.isEmpty && new.count >= 8 && new == again && !saving }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Current Password", text: $current)
                        .textContentType(.password)
                        .focused($focus, equals: .current)
                        .submitLabel(.next)
                        .onSubmit { focus = .new }
                } header: {
                    Text("Current")
                }
                .cellBackground()
                Section {
                    SecureField("New Password", text: $new)
                        .textContentType(.newPassword)
                        .focused($focus, equals: .new)
                        .submitLabel(.next)
                        .onSubmit { focus = .again }
                    SecureField("Confirm New Password", text: $again)
                        .textContentType(.newPassword)
                        .focused($focus, equals: .again)
                        .submitLabel(.done)
                        .onSubmit { if canSave { save() } }
                } header: {
                    Text("New")
                } footer: {
                    if mismatch {
                        Text("The new passwords don't match.").foregroundStyle(Palette.danger)
                    } else {
                        Text("8 or more characters, with at least one letter and one number.")
                    }
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle("Change Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button("Update", role: .confirm) { save() }.disabled(!canSave)
                    }
                }
            }
            .onAppear { focus = .current }
            .settingsError($error, title: String(localized: "Couldn't Change the Password"))
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            if let e = await SettingsDemo.attempt({ try await AccountStore.shared.changePassword(current: current, new: new) }) {
                error = e
            } else {
                if !SettingsDemo.isOn { SettingsDemo.toast(String(localized: "Password changed")) }
                dismiss()
            }
        }
    }
}

// MARK: - Two-step setup

private struct SettingsTwoStepSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var secret: String?
    @State private var otpURL: String?
    @State private var code = ""
    @State private var working = false
    @State private var codes: [String]?
    @State private var error: String?
    @FocusState private var codeFocused: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let codes {
                    SettingsBackupCodesView(codes: codes, first: true, embedded: true)
                } else {
                    setup
                }
            }
            .navigationTitle("Two-Step Verification")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if codes != nil {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } }
                } else {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        if working { ProgressView() } else {
                            Button("Turn On", role: .confirm) { confirm() }.disabled(code.count != 6)
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(codes != nil)
        .task { await start() }
        .settingsError($error)
    }

    private var setup: some View {
        Form {
            Section {
                if let otpURL, let url = URL(string: otpURL) {
                    Button { openURL(url) } label: { Label("Add to an Authenticator App on This \(Platform.deviceKind)", lucide: "key-round") }
                }
                if let otpURL, let qr = SettingsQRCode.image(otpURL) {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 220)
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("QR code to scan with an authenticator app on another device")
                }
                if let secret {
                    LabeledContent("Setup Key") {
                        Text(Self.grouped(secret)).font(.body.monospaced()).textSelection(.enabled)
                    }
                    Button {
                        Clipboard.copy(secret)
                        Haptics.success()
                    } label: { Label("Copy Setup Key", lucide: "copy") }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            } header: {
                Text("1. Add Taskeni to Your App")
            }
            .cellBackground()
            Section {
                TextField("6-digit code", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.body.monospacedDigit())
                    .focused($codeFocused)
                    .onChange(of: code) { _, v in
                        let digits = String(v.filter(\.isNumber).prefix(6))
                        if digits != v { code = digits }
                        if digits.count == 6, !working { confirm() }
                    }
            } header: {
                Text("2. Enter the Code It Shows")
            }
            .cellBackground()
        }
        .groupedPage()
    }

    static func grouped(_ s: String) -> String {
        stride(from: 0, to: s.count, by: 4).map { i in
            let a = s.index(s.startIndex, offsetBy: i)
            return String(s[a..<s.index(a, offsetBy: min(4, s.count - i))])
        }.joined(separator: " ")
    }

    private func start() async {
        guard secret == nil else { return }
        if SettingsDemo.isOn {
            secret = "JBSWY3DPEHPK3PXPJBSWY3DP"
            otpURL = "otpauth://totp/Taskeni:priya@example.com?secret=JBSWY3DPEHPK3PXPJBSWY3DP&issuer=Taskeni"
            return
        }
        do {
            let r = try await AccountStore.shared.startTwoStep()
            secret = r.secret
            otpURL = r.url
        } catch {
            self.error = errorText(error)
        }
    }

    private func confirm() {
        guard code.count == 6, !working else { return }
        working = true
        Task {
            defer { working = false }
            if SettingsDemo.isOn {
                Motion.perform { codes = SettingsBackupCodes.sample }
                return
            }
            do {
                let result = try await AccountStore.shared.confirmTwoStep(code)
                Haptics.success()
                Motion.perform { codes = result }
            } catch {
                code = ""
                self.error = errorText(error)
            }
        }
    }
}

// MARK: - Backup codes

struct SettingsBackupCodesView: View {
    let codes: [String]
    let first: Bool
    var embedded = false
    @Environment(\.dismiss) private var dismiss

    private var shareText: String {
        let email = AccountStore.shared.account?.email ?? ""
        return String(localized: "Taskeni backup codes for \(email)") + "\n\n" + codes.joined(separator: "\n") + "\n\n" + String(localized: "Each code works once.")
    }

    var body: some View {
        Form {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 12)], alignment: .leading, spacing: 12) {
                    ForEach(codes, id: \.self) { c in
                        Text(c).font(.body.monospaced()).foregroundStyle(Palette.ink).textSelection(.enabled)
                    }
                }
                .padding(.vertical, 6)
            } header: {
                Text(first ? "Two-Step Verification Is On" : "New Backup Codes")
            } footer: {
                Text(first ? "Save them somewhere safe; each works once and isn't shown again." : "Save them somewhere safe; each works once and isn't shown again. Your old codes no longer work.")
            }
            .cellBackground()
            Section {
                ShareLink(item: shareText) { Label("Save or Share Codes", lucide: "share-2") }
                Button {
                    Clipboard.copy(codes.joined(separator: "\n"))
                    Haptics.success()
                } label: { Label("Copy Codes", lucide: "copy") }
            }
            .cellBackground()
        }
        .groupedPage()
        .navigationTitle(embedded ? String(localized: "Two-Step Verification") : String(localized: "Backup Codes"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !embedded {
                ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } }
            }
        }
    }
}

// MARK: - Delete account

private struct SettingsDeleteAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var working = false
    @State private var error: String?
    private var account: AccountStore { AccountStore.shared }

    /// Shared workspaces you own: someone else has to own them first.
    private var blocking: [AccountStore.Workspace] {
        guard let me = account.me else { return [] }
        return account.memberWorkspaces.filter { $0.ownerId == me.id && ($0.memberIds?.count ?? 0) > 1 }
    }

    private var email: String { account.account?.email ?? account.me?.email ?? "" }
    private var matches: Bool {
        !email.isEmpty && typed.trimmingCharacters(in: .whitespaces).lowercased() == email.lowercased()
    }

    var body: some View {
        NavigationStack {
            Form {
                if !blocking.isEmpty {
                    Section {
                        Label {
                            Text("Make someone else the owner of \(blocking.map(\.name).formatted(.list(type: .and))) first.")
                                .foregroundStyle(Palette.ink)
                        } icon: {
                            Icon("triangle-alert", size: 18).foregroundStyle(Palette.warning)
                        }
                    } footer: {
                        Text("Settings › Workspace › Transfer Ownership.")
                    }
                    .cellBackground()
                } else {
                    Section {
                        TextField("Email", text: $typed, prompt: Text(verbatim: email))
                            .keyboardType(.emailAddress)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Type your email address to confirm")
                    } footer: {
                        Text("Workspaces only you are in go too. This can't be undone.")
                    }
                    .cellBackground()
                    Section {
                        Button(role: .destructive) { delete() } label: {
                            HStack {
                                Text("Delete My Account")
                                if working { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(!matches || working)
                    }
                    .cellBackground()
                }
            }
            .groupedPage()
            .navigationTitle("Delete Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } } }
            .settingsError($error, title: String(localized: "Couldn't Delete the Account"))
        }
    }

    private func delete() {
        working = true
        let confirmEmail = typed.trimmingCharacters(in: .whitespaces)
        Task {
            defer { working = false }
            if let e = await SettingsDemo.attempt({
                try await account.deleteAccount(confirmEmail: confirmEmail)
                AppState.shared.router.showSettings = false
            }) {
                error = e
            } else {
                dismiss()
            }
        }
    }
}
