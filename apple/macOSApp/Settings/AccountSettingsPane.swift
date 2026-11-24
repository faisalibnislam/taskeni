import PhotosUI
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Settings › Account: your profile (photo, name, job title, time zone; saved on their own as on
/// the web), then sign-in and security: password, two-step verification, sessions, signing out
/// and deleting the account.
struct AccountSettingsPane: View {
    private enum Field { case name, title }

    private var account: AccountStore { AccountStore.shared }
    private var state: AppState { AppState.shared }

    @State private var name = ""
    @State private var jobTitle = ""
    @State private var timezone = ""
    @State private var filledFor: String?
    @State private var saving = false
    @State private var photo: PhotosPickerItem?
    @State private var photoWorking = false
    @FocusState private var focus: Field?

    @State private var changingPassword = false
    @State private var settingUpTwoStep = false
    @State private var backupCodes: SettingsBackupCodes?
    @State private var deleting = false
    @State private var confirm: SettingsConfirm?
    @State private var confirmSignOut = false
    @State private var working: String?
    @State private var error: String?

    private var dirty: Bool {
        guard let me = account.me else { return false }
        return name != me.name || jobTitle != (me.title ?? "") || timezone != (me.timezone ?? "")
    }

    var body: some View {
        Form {
            header
            profile
            security
            signOutSection
        }
        .settingsPane(height: 640)
        .onAppear(perform: fill)
        .onChange(of: account.me?.id) { _, _ in fill() }
        .onChange(of: focus) { old, new in if old != nil, new == nil { save() } }
        .onChange(of: timezone) { _, _ in save() }
        .onChange(of: photo) { _, item in if let item { load(item) } }
        .onDisappear { if dirty { save() } }
        .sheet(isPresented: $changingPassword) { ChangePasswordSheet() }
        .sheet(isPresented: $settingUpTwoStep) { TwoStepSetupSheet() }
        .sheet(item: $backupCodes) { codes in BackupCodesSheet(codes: codes.codes, first: false) }
        .sheet(isPresented: $deleting) { DeleteAccountSheet() }
        .confirmationDialog("Sign out of Taskeni on this Mac?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) { Task { await state.signOut() } }
                .accessibilityIdentifier("settings.signOut.confirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Unsent changes stay on this Mac. Your other devices stay signed in.")
        }
        .settingsConfirm($confirm)
        .settingsError($error)
    }

    // MARK: header

    private var header: some View {
        Section {
            let home = state.home?.me
            let shownName = account.me?.name ?? home?.name ?? state.linkInfo?.userName ?? String(localized: "Not signed in")
            let email = account.account?.email ?? account.me?.email ?? home?.email
            let detail = [account.myRole.map(SettingsRoleTag.label), account.me?.title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            HStack(spacing: 14) {
                Avatar(name: shownName, color: account.me?.color ?? home?.color, image: account.me?.avatar ?? home?.avatar, size: 56)
                    .overlay { if photoWorking { ProgressView().controlSize(.small) } }
                VStack(alignment: .leading, spacing: 2) {
                    Text(shownName).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
                    if let email { Text(email).foregroundStyle(Palette.secondary) }
                    if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(Palette.secondary) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settings.account.header")
        }
    }

    // MARK: profile

    private var profile: some View {
        Section {
            LabeledContent("Photo") {
                HStack(spacing: 8) {
                    Button("Choose Picture…") { choosePicture() }
                        .accessibilityIdentifier("settings.profile.photo")
                    PhotosPicker(selection: $photo, matching: .images) { Text("From Photos…") }
                    if account.me?.avatar != nil {
                        Button("Remove", role: .destructive) { setAvatar(nil) }
                    }
                }
                .disabled(photoWorking)
            }
            TextField("Name", text: $name, prompt: Text("Your name"))
                .textContentType(.name)
                .focused($focus, equals: .name)
                .onSubmit(save)
                .accessibilityIdentifier("settings.profile.name")
            TextField("Job Title", text: $jobTitle, prompt: Text("Design lead"))
                .textContentType(.jobTitle)
                .focused($focus, equals: .title)
                .onSubmit(save)
                .accessibilityIdentifier("settings.profile.title")
            LabeledContent("Email") {
                Text(account.account?.email ?? account.me?.email ?? "").textSelection(.enabled)
            }
            SettingsTimeZoneRow(selection: $timezone)
        } header: {
            Text("Profile")
        } footer: {
            Text("Changes save as you make them. Contact support to change your email.")
                .font(.subheadline).foregroundStyle(Palette.secondary)
        }
    }

    // MARK: security

    @ViewBuilder
    private var security: some View {
        let tfa = account.account?.tfa
        Section {
            if account.account?.hasPassword != false {
                LabeledContent("Password") {
                    Button("Change Password…") { changingPassword = true }
                        .accessibilityIdentifier("settings.security.password")
                }
            }
            LabeledContent {
                HStack(spacing: 8) {
                    if tfa?.enabled == true {
                        SettingsActionButton(title: String(localized: "New Backup Codes…"), working: working == "codes") { newCodes() }
                        Button("Turn Off…", role: .destructive) { askTurnOff() }
                    } else {
                        Button("Set Up…") { settingUpTwoStep = true }
                            .accessibilityIdentifier("settings.security.twoStep")
                    }
                }
                .disabled(working != nil)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Two-Step Verification")
                    Text(tfa?.enabled == true
                         ? (tfa?.backupLeft).map { String(localized: "On · \($0) backup codes left") } ?? String(localized: "On")
                         : String(localized: "Off · asks for a code from an authenticator app"))
                        .font(.subheadline)
                        .foregroundStyle(tfa?.enabled == true ? Palette.success : Palette.secondary)
                }
            }
            LabeledContent {
                SettingsActionButton(title: String(localized: "Sign Out Other Sessions…"), working: working == "sessions") { askSignOutOthers() }
                    .disabled(working != nil)
                    .accessibilityIdentifier("settings.security.sessions")
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sessions")
                    Text(sessionLine).font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
        } header: {
            Text("Sign-In & Security")
        }
    }

    private var sessionLine: String {
        if let linked = state.linkInfo?.linkedAt {
            return String(localized: "This Mac, signed in \(linked.formatted(date: .abbreviated, time: .omitted))")
        }
        if let started = account.account?.sessionStartedAt {
            return String(localized: "This Mac, signed in \(SettingsDates.day(started))")
        }
        return String(localized: "This Mac stays signed in.")
    }

    private var signOutSection: some View {
        Section {
            HStack {
                Button("Sign Out…") { confirmSignOut = true }
                    .accessibilityIdentifier("settings.signOut")
                Spacer()
                Button("Delete Account…", role: .destructive) { deleting = true }
                    .accessibilityIdentifier("settings.security.delete")
            }
        } footer: {
            Text("Deleting your account removes you from every workspace.")
                .font(.subheadline).foregroundStyle(Palette.secondary)
        }
    }

    // MARK: profile actions

    private func fill() {
        guard let me = account.me, filledFor != me.id else { return }
        filledFor = me.id
        name = me.name
        jobTitle = me.title ?? ""
        timezone = me.timezone ?? ""
    }

    private func save() {
        guard dirty, !saving, let me = account.me else { return }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            name = me.name
            return
        }
        saving = true
        let (n, t, z) = (name, jobTitle, timezone)
        Task {
            defer { saving = false }
            if let e = await SettingsDemo.attempt({ try await account.saveProfile(name: n, title: t, timezone: z) }) {
                error = e
            } else if !SettingsDemo.isOn {
                SettingsDemo.toast(String(localized: "Saved"))
            }
        }
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a picture for your profile.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let image = NSImage(contentsOf: url) else {
            error = String(localized: "That picture couldn't be opened.")
            return
        }
        setAvatar(image)
    }

    private func load(_ item: PhotosPickerItem) {
        photo = nil
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let image = NSImage(data: data) else {
                error = String(localized: "That picture couldn't be opened.")
                return
            }
            setAvatar(image)
        }
    }

    private func setAvatar(_ image: NSImage?) {
        photoWorking = true
        Task {
            defer { photoWorking = false }
            if let e = await SettingsDemo.attempt({ try await account.setAvatar(image) }) { error = e }
        }
    }

    // MARK: security actions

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
            action: String(localized: "Turn Off"), field: String(localized: "6-Digit Code")) { code in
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
            message: String(localized: "The web app and your other devices will ask you to sign in again. This Mac stays signed in."),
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

// MARK: - Sheets

/// A Mac sheet's frame: a grouped form with Cancel and the default button at the bottom.
private struct SheetFrame<Content: View, Buttons: View>: View {
    let title: LocalizedStringKey
    var message: LocalizedStringKey?
    @ViewBuilder var content: Content
    @ViewBuilder var buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if let message {
                    Text(message).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding([.horizontal, .top], 20)
            Form { content }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer()
                buttons
            }
            .controlSize(.large)
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 440)
        .background(Palette.background)
    }
}

private struct ChangePasswordSheet: View {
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
        SheetFrame(title: "Change Password", message: "Your other devices will be signed out.") {
            Section {
                SecureField("Current Password", text: $current)
                    .textContentType(.password)
                    .focused($focus, equals: .current)
                    .onSubmit { focus = .new }
                SecureField("New Password", text: $new)
                    .textContentType(.newPassword)
                    .focused($focus, equals: .new)
                    .onSubmit { focus = .again }
                SecureField("Confirm New Password", text: $again)
                    .textContentType(.newPassword)
                    .focused($focus, equals: .again)
                    .onSubmit { if canSave { save() } }
            } footer: {
                Text(mismatch ? "The new passwords don't match." : "8 or more characters, with at least one letter and one number.")
                    .font(.subheadline)
                    .foregroundStyle(mismatch ? Palette.danger : Palette.secondary)
            }
        } buttons: {
            if saving { ProgressView().controlSize(.small) }
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Change Password") { save() }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
        }
        .onAppear { focus = .current }
        .settingsError($error, title: String(localized: "Couldn't Change the Password"))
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

private struct TwoStepSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var secret: String?
    @State private var otpURL: String?
    @State private var code = ""
    @State private var working = false
    @State private var codes: [String]?
    @State private var error: String?
    @FocusState private var codeFocused: Bool

    var body: some View {
        Group {
            if let codes {
                BackupCodesSheet(codes: codes, first: true)
            } else {
                setup
            }
        }
        .task { await start() }
        .settingsError($error)
    }

    private var setup: some View {
        SheetFrame(title: "Set Up Two-Step Verification", message: "Scan the code with an authenticator app such as Passwords, then enter the code it shows.") {
            Section {
                HStack(alignment: .top, spacing: 16) {
                    if let otpURL, let qr = SettingsQRCode.image(otpURL) {
                        Image(nsImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 140, height: 140)
                            .padding(8)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityLabel("QR code to scan with an authenticator app")
                    } else {
                        ProgressView().frame(width: 156, height: 156)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        if let otpURL, let url = URL(string: otpURL) {
                            Button("Add to Passwords on This Mac") { NSWorkspace.shared.open(url) }
                        }
                        if let secret {
                            Text("Setup Key").font(.subheadline).foregroundStyle(Palette.secondary)
                            Text(Self.grouped(secret)).font(.body.monospaced()).textSelection(.enabled)
                            Button("Copy Setup Key") { Clipboard.copy(secret) }
                                .controlSize(.small)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                TextField("6-Digit Code", text: $code)
                    .textContentType(.oneTimeCode)
                    .font(.body.monospacedDigit())
                    .focused($codeFocused)
                    .onChange(of: code) { _, v in
                        let digits = String(v.filter(\.isNumber).prefix(6))
                        if digits != v { code = digits }
                        if digits.count == 6, !working { confirm() }
                    }
                    .accessibilityIdentifier("settings.twoStep.code")
            }
        } buttons: {
            if working { ProgressView().controlSize(.small) }
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Turn On") { confirm() }
                .keyboardShortcut(.defaultAction)
                .disabled(code.count != 6 || working)
        }
        .onAppear { codeFocused = true }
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
                Motion.perform { codes = result }
            } catch {
                code = ""
                self.error = errorText(error)
            }
        }
    }
}

private struct BackupCodesSheet: View {
    let codes: [String]
    let first: Bool
    @Environment(\.dismiss) private var dismiss

    private var text: String {
        let email = AccountStore.shared.account?.email ?? ""
        return String(localized: "Taskeni backup codes for \(email)") + "\n\n" + codes.joined(separator: "\n") + "\n\n" + String(localized: "Each code works once.")
    }

    var body: some View {
        SheetFrame(title: first ? "Two-Step Verification Is On" : "New Backup Codes",
                   message: first ? "Save these backup codes somewhere safe. Each works once and isn't shown again."
                                  : "Save these backup codes somewhere safe. Each works once and isn't shown again. Your old codes no longer work.") {
            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                    ForEach(codes, id: \.self) { c in
                        Text(c).font(.body.monospaced()).foregroundStyle(Palette.ink).textSelection(.enabled)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityIdentifier("settings.backupCodes")
            }
        } buttons: {
            Button("Copy Codes") { Clipboard.copy(codes.joined(separator: "\n")) }
            Button("Save…") { SettingsFiles.save(Data(text.utf8), name: "Taskeni backup codes.txt") }
            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct DeleteAccountSheet: View {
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
        SheetFrame(title: "Delete Your Account?", message: "Workspaces only you are in are deleted too. This can't be undone.") {
            if !blocking.isEmpty {
                Section {
                    Label {
                        Text("Make someone else the owner of \(blocking.map(\.name).formatted(.list(type: .and))) first, in Workspace Settings › Workspace › Transfer Ownership.")
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Icon("triangle-alert", size: 16).foregroundStyle(Palette.warning)
                    }
                }
            } else {
                Section {
                    TextField("Email", text: $typed, prompt: Text(verbatim: email))
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("settings.delete.email")
                } footer: {
                    Text("Type your email address to confirm.").font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
        } buttons: {
            if working { ProgressView().controlSize(.small) }
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            if blocking.isEmpty {
                Button("Delete Account", role: .destructive) { delete() }
                    .disabled(!matches || working)
            }
        }
        .settingsError($error, title: String(localized: "Couldn't Delete the Account"))
    }

    private func delete() {
        working = true
        let confirmEmail = typed.trimmingCharacters(in: .whitespaces)
        Task {
            defer { working = false }
            if let e = await SettingsDemo.attempt({ try await account.deleteAccount(confirmEmail: confirmEmail) }) {
                error = e
            } else {
                dismiss()
            }
        }
    }
}
