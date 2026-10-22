import SwiftUI
import TaskeniKit

/// Password, two-step verification, other sessions, and deleting the account.
struct SecuritySettingsView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var changingPassword = false
    @State private var settingUpTwoStep = false
    @State private var turningOff = false
    @State private var offCode = ""
    @State private var backupCodes: [String]?
    @State private var confirmSignOutOthers = false
    @State private var deleting = false
    @State private var error: String?

    private var twoStepOn: Bool { account.account?.tfa?.enabled == true }

    var body: some View {
        Form {
            if account.account?.hasPassword != false {
                Section {
                    Button("Change password") { changingPassword = true }
                } header: {
                    Text("Password")
                } footer: {
                    Text("Use 8 or more characters, with a letter and a number. Changing it signs you out on your other devices.")
                }
            }
            Section {
                LabeledContent("Status") {
                    Text(twoStepOn ? "On" : "Off").foregroundStyle(twoStepOn ? Theme.success : Theme.ink3)
                }
                if twoStepOn {
                    Button("New backup codes") {
                        run { backupCodes = try await account.newBackupCodes() }
                    }
                    Button("Turn off", role: .destructive) { offCode = ""; turningOff = true }
                } else {
                    Button("Set up an authenticator app") { settingUpTwoStep = true }
                }
            } header: {
                Text("Two-step verification")
            } footer: {
                if twoStepOn {
                    Text("Signing in asks for a 6-digit code from your authenticator app. \(account.account?.tfa?.backupLeft ?? 0) backup codes left.")
                } else {
                    Text("Add a second step to signing in: a 6-digit code from an authenticator app, such as Passwords, 1Password or Google Authenticator.")
                }
            }
            Section {
                Button("Sign out everywhere else") { confirmSignOutOthers = true }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Ends every other session: the web app and your other devices. This iPhone stays signed in.")
            }
            Section {
                Button("Delete account…", role: .destructive) { deleting = true }
            } footer: {
                Text("Removes your sign-in and takes you off every workspace and board. Your comments stay, credited to a deleted user. Workspaces where you are the only member are deleted too.")
            }
        }
        .settingsPage("Sign-in and security")
        .sheet(isPresented: $changingPassword) { ChangePasswordSheet() }
        .sheet(isPresented: $settingUpTwoStep) { TwoStepSetupSheet() }
        .sheet(isPresented: $deleting) { DeleteAccountSheet() }
        .sheet(item: Binding(get: { backupCodes.map(BackupCodes.init) }, set: { backupCodes = $0?.codes })) { BackupCodesView(codes: $0.codes, first: false) }
        .alert("Turn off two-step verification?", isPresented: $turningOff) {
            TextField("6-digit code", text: $offCode).keyboardType(.numberPad).textContentType(.oneTimeCode)
            Button("Cancel", role: .cancel) {}
            Button("Turn off", role: .destructive) {
                run {
                    try await account.disableTwoStep(offCode)
                    AppState.shared.toast = ToastMessage(text: "Two-step verification is off")
                }
            }
        } message: {
            Text("Enter the current code from your authenticator app.")
        }
        .confirmationDialog("Sign out everywhere else?", isPresented: $confirmSignOutOthers, titleVisibility: .visible) {
            Button("Sign out other sessions", role: .destructive) {
                run {
                    try await account.signOutOtherSessions()
                    AppState.shared.toast = ToastMessage(text: "Signed out everywhere else", icon: "checkmark.circle.fill")
                }
            }
        } message: {
            Text("The web app and your other devices will ask you to sign in again.")
        }
        .errorAlert($error)
        .task { await account.load() }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

private struct BackupCodes: Identifiable {
    let codes: [String]
    var id: String { codes.joined() }
}

private struct ChangePasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var new = ""
    @State private var again = ""
    @State private var saving = false
    @State private var error: String?

    private var valid: Bool { !current.isEmpty && new.count >= 8 && new == again }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Current password", text: $current).textContentType(.password)
                }
                Section {
                    SecureField("New password", text: $new).textContentType(.newPassword)
                    SecureField("Confirm new password", text: $again).textContentType(.newPassword)
                } footer: {
                    if !again.isEmpty && new != again {
                        Text("The new passwords don't match.").foregroundStyle(Theme.danger)
                    } else {
                        Text("8 or more characters, with at least one letter and one number.")
                    }
                }
            }
            .settingsPage("Change password")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button("Update") {
                            saving = true
                            Task {
                                defer { saving = false }
                                do {
                                    try await AccountStore.shared.changePassword(current: current, new: new)
                                    AppState.shared.toast = ToastMessage(text: "Password changed", icon: "checkmark.circle.fill")
                                    dismiss()
                                } catch { self.error = errorText(error) }
                            }
                        }
                        .disabled(!valid)
                    }
                }
            }
            .errorAlert($error)
        }
    }
}

/// Turning on two-step verification: add the key to an authenticator, confirm a code, keep the backup codes.
private struct TwoStepSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var secret = ""
    @State private var otpURL = ""
    @State private var code = ""
    @State private var codes: [String]?
    @State private var working = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if let codes {
                    BackupCodesView(codes: codes, first: true, embedded: true)
                } else {
                    form
                }
            }
            .toolbar {
                ToolbarItem(placement: codes == nil ? .cancellationAction : .confirmationAction) {
                    Button(codes == nil ? "Cancel" : "Done") { dismiss() }
                }
            }
        }
        .task {
            guard secret.isEmpty else { return }
            do {
                let s = try await AccountStore.shared.startTwoStep()
                secret = s.secret
                otpURL = s.url
            } catch { self.error = errorText(error) }
        }
        .errorAlert($error)
    }

    private var form: some View {
        Form {
            Section {
                if let url = URL(string: otpURL), !otpURL.isEmpty {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Add to an authenticator app on this iPhone", systemImage: "key.viewfinder")
                    }
                }
                if let qr = QRCode.image(otpURL), !otpURL.isEmpty {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 180, height: 180)
                        .padding(10)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("QR code to scan with an authenticator app on another device")
                }
                LabeledContent("Setup key") {
                    Text(Self.grouped(secret))
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .multilineTextAlignment(.trailing)
                }
                Button("Copy setup key") {
                    UIPasteboard.general.string = secret
                    Haptics.success()
                }
                .disabled(secret.isEmpty)
            } header: {
                Text("1. Add Taskeni to your authenticator")
            } footer: {
                Text("Open it in an authenticator app on this iPhone, scan the code from another device, or type the setup key.")
            }
            Section {
                TextField("6-digit code", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.title3.monospacedDigit())
                    .onChange(of: code) { _, c in
                        // Six digits is a whole code: check it straight away.
                        if c.filter(\.isNumber).count == 6 && !working { confirm() }
                    }
                if working { ProgressView().frame(maxWidth: .infinity) }
            } header: {
                Text("2. Enter the code it shows")
            } footer: {
                Text("Two-step verification turns on as soon as the code checks out.")
            }
        }
        .settingsPage("Two-step verification")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Turn on", action: confirm).disabled(code.filter(\.isNumber).count != 6 || working)
            }
        }
    }

    private func confirm() {
        working = true
        Task {
            defer { working = false }
            do { codes = try await AccountStore.shared.confirmTwoStep(code) } catch {
                self.error = errorText(error)
                code = ""
            }
        }
    }

    static func grouped(_ s: String) -> String {
        stride(from: 0, to: s.count, by: 4).map { i in
            let start = s.index(s.startIndex, offsetBy: i)
            return String(s[start..<(s.index(start, offsetBy: 4, limitedBy: s.endIndex) ?? s.endIndex)])
        }.joined(separator: " ")
    }
}

/// One-time backup codes, shown once.
struct BackupCodesView: View {
    let codes: [String]
    let first: Bool
    var embedded = false
    @Environment(\.dismiss) private var dismiss

    private var text: String {
        "Taskeni backup codes for \(AccountStore.shared.account?.email ?? "")\n\n" + codes.joined(separator: "\n") + "\n\nEach code works once."
    }

    var body: some View {
        let content = Form {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(codes, id: \.self) { Text($0).font(.body.monospaced()).foregroundStyle(Theme.ink) }
                }
                .padding(.vertical, 8)
                .textSelection(.enabled)
            } header: {
                Text(first ? "Two-step verification is on" : "New backup codes")
            } footer: {
                Text("Save these somewhere safe. Each one works once if you lose your authenticator app. You won't see them again." + (first ? "" : " Your old codes no longer work."))
            }
            Section {
                ShareLink(item: text) { Label("Save or share codes", systemImage: "square.and.arrow.up") }
                Button {
                    UIPasteboard.general.string = codes.joined(separator: "\n")
                    Haptics.success()
                } label: { Label("Copy codes", systemImage: "doc.on.doc") }
            }
        }
        .settingsPage("Backup codes")
        if embedded {
            content
        } else {
            NavigationStack {
                content.toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            }
        }
    }
}

private struct DeleteAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var working = false
    @State private var error: String?
    private var account: AccountStore { AccountStore.shared }

    /// Shared workspaces you own block deleting until someone else owns them.
    private var blocking: [AccountStore.Workspace] {
        guard let me = account.me else { return [] }
        return account.memberWorkspaces.filter { $0.ownerId == me.id && ($0.memberIds?.count ?? 0) > 1 }
    }

    var body: some View {
        NavigationStack {
            Form {
                if !blocking.isEmpty {
                    Section {
                        Text("You own \(blocking.map(\.name).formatted(.list(type: .and))). Make someone else the owner in Workspace settings first, then delete your account.")
                            .foregroundStyle(Theme.ink2)
                    }
                } else {
                    Section {
                        TextField(account.account?.email ?? "Email address", text: $email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Type your email address to confirm")
                    } footer: {
                        Text("This can't be undone. Workspaces where you're the only member are deleted with it.")
                    }
                    Section {
                        Button(role: .destructive) {
                            working = true
                            Task {
                                defer { working = false }
                                do {
                                    try await account.deleteAccount(confirmEmail: email)
                                    dismiss()
                                } catch { self.error = errorText(error) }
                            }
                        } label: {
                            HStack {
                                Text("Delete my account")
                                if working { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(email.trimmingCharacters(in: .whitespaces).lowercased() != (account.account?.email ?? "").lowercased() || working)
                    }
                }
            }
            .settingsPage("Delete account")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .errorAlert($error)
        }
    }
}
