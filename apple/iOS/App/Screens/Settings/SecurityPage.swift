import CoreImage.CIFilterBuiltins
import SwiftUI
import TaskeniKit

/// Settings › Security: password, two-step verification, signing out everywhere.
struct SecurityPage: View {
    enum Sheet: Identifiable { case password, turnOn(TwoStepSetup), turnOff, codes([String], first: Bool)
        var id: String { switch self { case .password: "p"; case .turnOn: "on"; case .turnOff: "off"; case .codes(_, let f): "c\(f)" } }
    }

    @Environment(Engine.self) private var engine
    @Environment(AppModel.self) private var model
    @Environment(Toasts.self) private var toasts
    @State private var sheet: Sheet?
    @State private var ask: SettingsAsk?
    @State private var busy: String?

    var body: some View {
        let s = engine.state
        let tfa = s.account.doc("tfa")
        let on = tfa.bool("enabled")
        if !on {
            TKNote("Two-step verification is off. Turning it on means a stolen password alone can’t get into your account.", warning: true)
        }
        SettingsSection("Password", anchor: "set-password") { EmptyView() } actions: {
            TKButton("Change password", size: .sm) { sheet = .password }
        }
        SettingsSection("Two-step verification", description: on
            ? "Signing in asks for a 6-digit code from your authenticator app. \(tfa.int("backupLeft") ?? 0) backup codes left."
            : "Add a second step to sign in: a 6-digit code from an authenticator app such as 1Password, Google Authenticator, or Authy.",
                        anchor: "set-tfa") {
            FlowRow(spacing: 8) {
                TKButton(on ? "Turn off" : "Set up authenticator app", icon: "lock", variant: on ? .secondary : .primary, size: .sm, loading: busy == "tfa") {
                    if on { sheet = .turnOff } else { startSetup() }
                }
                if on { TKButton("New backup codes", variant: .subtle, size: .sm, loading: busy == "codes") { askForCodes() } }
            }
        } actions: { TKTag(text: on ? "On" : "Off", tone: on ? "green" : "gray", size: .sm) }
        SettingsSection("Signed-in devices", description: "Signed in on this device since " + T.fmtLong(T.toISO(Date(timeIntervalSince1970: s.sessionStartedAt / 1000)))
            + ". Sessions end after 30 days. Signing out everywhere ends every session, including this one.", anchor: "set-sessions") { EmptyView() } actions: {
            TKButton("Sign out everywhere", icon: "arrow-right", size: .sm) {
                ask = SettingsAsk(title: "Sign out everywhere?", message: "Including this one." + unsent, action: "Sign out everywhere", danger: false) {
                    do {
                        // The other sessions first: if that fails, say so and stay signed in to try again.
                        try await engine.settingsCall(.action, "account:signOutOtherSessions")
                        await model.signOut()
                        return nil
                    } catch { return Engine.errorText(error) }
                }
            }
        }
        .settingsAsk($ask)
        .sheet(item: $sheet) { which in
            switch which {
            case .password: PasswordDialog()
            case .turnOn(let setup): TwoStepSetupDialog(setup: setup) { codes in sheet = .codes(codes, first: true) }
            case .turnOff: TwoStepOffDialog()
            case .codes(let codes, let first): BackupCodesDialog(codes: codes, first: first)
            }
        }
    }

    private var unsent: String {
        engine.pendingCount > 0 ? " \(engine.pendingCount) changes haven’t synced yet and will be lost." : ""
    }

    private func startSetup() {
        busy = "tfa"
        Task {
            if let r = await toasts.run(fail: "Couldn't start the setup", { try await engine.settingsCall(.mutation, "account:startTotpSetup") }),
               let setup = TwoStepSetup(r) { sheet = .turnOn(setup) }
            busy = nil
        }
    }

    /// New codes stop the old ones working, so ask first.
    private func askForCodes() {
        ask = SettingsAsk(title: "Get new backup codes?", message: "Your old codes stop working.", action: "New backup codes", danger: false) {
            do {
                let r = try await engine.settingsCall(.mutation, "account:regenerateBackupCodes")
                let codes = r["codes"].array.compactMap(\.string)
                Task { try? await Task.sleep(for: .milliseconds(450)); sheet = .codes(codes, first: false) }
                return nil
            } catch { return Engine.errorText(error) }
        }
    }
}

/// What `account:startTotpSetup` returns.
struct TwoStepSetup: Equatable {
    let secret: String
    let url: String

    init?(_ r: JSONValue) {
        guard let secret = r["secret"].string, let url = r["otpauthUrl"].string else { return nil }
        self.secret = secret
        self.url = url
    }

    /// "ABCD EFGH IJKL".
    var grouped: String {
        stride(from: 0, to: secret.count, by: 4).map { i in String(secret.dropFirst(i).prefix(4)) }.joined(separator: " ")
    }

    func qr(side: CGFloat) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(url.utf8)
        f.correctionLevel = "M"
        let c = CIFilter.falseColor()
        c.inputImage = f.outputImage
        c.color0 = CIColor(red: 30 / 255, green: 33 / 255, blue: 32 / 255)
        c.color1 = .white
        guard let img = c.outputImage else { return nil }
        let k = side * 3 / img.extent.width
        return CIContext().createCGImage(img.transformed(by: .init(scaleX: k, y: k)), from: CGRect(x: 0, y: 0, width: side * 3, height: side * 3)).map { UIImage(cgImage: $0) }
    }
}

struct PasswordDialog: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var next = ""
    @State private var again = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        TKDialog("Change password", description: "Use 8 or more characters.") {
            VStack(alignment: .leading, spacing: 16) {
                if let error { TKErrorState(title: "Couldn't update your password", description: error) }
                TKInput("Current password", placeholder: "Your current password", text: $current, kind: .password, size: .md)
                TKInput("New password", placeholder: "At least 8 characters", text: $next, kind: .password, size: .md, isNewPassword: true)
                TKInput("Confirm new password", placeholder: "Type it again", text: $again, kind: .password, size: .md, onSubmit: save, isNewPassword: true)
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(busy)
            TKButton("Update password", variant: .primary, fullWidth: true, loading: busy, action: save)
        }
        .interactiveDismissDisabled(busy)
    }

    private func save() {
        guard !busy else { return }
        if let problem = Engine.passwordProblem(next, again) { error = problem; return }
        busy = true
        error = nil
        Task {
            do {
                try await engine.settingsCall(.action, "account:changePassword", ["current": .string(current), "next": .string(next)])
                toasts.push(Toast(tone: .success, title: "Password updated"))
                dismiss()
            } catch { self.error = Engine.errorText(error) }
            busy = false
        }
    }
}

private struct TwoStepSetupDialog: View {
    let setup: TwoStepSetup
    let done: ([String]) -> Void
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false
    @State private var qr: UIImage?
    @State private var copied = false

    var body: some View {
        TKDialog("Set up two-step verification", description: "Scan with your authenticator app, or enter the setup key.", large: true) {
            VStack(alignment: .leading, spacing: 16) {
                if let error { TKErrorState(title: "That code didn't work", description: error) }
                if let qr {
                    Image(uiImage: qr).interpolation(.none).resizable().frame(width: 176, height: 176)
                        .padding(8).background(.white, in: .rect(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Text("QR code for your authenticator app"))
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Setup key").tkFont(.label).foregroundStyle(TK.textSecondary).padding(.bottom, 8)
                    HStack(spacing: 8) {
                        Text(setup.grouped).font(.system(.subheadline, design: .monospaced)).foregroundStyle(TK.textPrimary).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel(Text("Setup key")).accessibilityValue(Text(setup.secret.map(String.init).joined(separator: " ")))
                        TKButton(copied ? "Copied" : "Copy", icon: copied ? "check" : "copy", size: .sm) { UIPasteboard.general.string = setup.secret; copied = true }
                    }
                    .modifier(TKFieldBox(radius: 5, padX: 12))
                    TKFieldMessage("Time-based · 6 digits · 30 seconds")
                }
                TKInput("Code from the app", placeholder: "123 456", text: $code, kind: .code, size: .md, hint: "Enter the 6-digit code.", onSubmit: confirm)
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(busy)
            TKButton("Turn on", variant: .primary, fullWidth: true, loading: busy, action: confirm)
        }
        .interactiveDismissDisabled(busy)
        .task { qr = setup.qr(side: 176) }
    }

    private func confirm() {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                let r = try await engine.settingsCall(.mutation, "account:confirmTotpSetup", ["code": .string(code)])
                done(r["codes"].array.compactMap(\.string))
            } catch { self.error = Engine.errorText(error) }
            busy = false
        }
    }
}

private struct TwoStepOffDialog: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        TKDialog("Turn off two-step verification?", description: "Enter a current code to confirm.", danger: true) {
            VStack(alignment: .leading, spacing: 16) {
                if let error { TKErrorState(title: "That code didn't work", description: error) }
                TKInput("Code from the app", placeholder: "123 456", text: $code, kind: .code, size: .md, onSubmit: turnOff)
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(busy)
            TKButton("Turn off", variant: .destructive, fullWidth: true, loading: busy, action: turnOff)
        }
        .interactiveDismissDisabled(busy)
    }

    private func turnOff() {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                try await engine.settingsCall(.mutation, "account:disableTotp", ["code": .string(code)])
                toasts.push(Toast(title: "Two-step verification is off"))
                dismiss()
            } catch { self.error = Engine.errorText(error) }
            busy = false
        }
    }
}

/// `showBackupCodes`: the codes, once, with a way to keep them.
private struct BackupCodesDialog: View {
    let codes: [String]
    let first: Bool
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var file: SharedFile?
    @State private var copied = false
    @State private var error: String?

    var body: some View {
        TKDialog(first ? "Two-step verification is on" : "New backup codes",
                 description: "Save them somewhere safe; each works once and isn’t shown again." + (first ? "" : " Your old codes no longer work.")) {
            VStack(alignment: .leading, spacing: 16) {
                if let error { TKErrorState(title: error) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], spacing: 8) {
                    ForEach(codes, id: \.self) { Text($0).font(.system(.subheadline, design: .monospaced)).textSelection(.enabled) }
                }
                .foregroundStyle(TK.textSecondary)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
                TKButton(copied ? "Copied" : "Copy", icon: copied ? "check" : "copy", size: .sm) { UIPasteboard.general.string = codes.joined(separator: "\n"); copied = true }
            }
        } footer: {
            TKButton("Done", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Download codes", variant: .primary, fullWidth: true) {
                let text = "Taskeni backup codes for " + engine.state.account.string("email") + "\n\n" + codes.joined(separator: "\n") + "\n\nEach code works once."
                do { file = try SharedFile.write("taskeni-backup-codes.txt", Data(text.utf8)) } catch { self.error = "Couldn’t save the codes. Copy them instead." }
            }
        }
        .sharesFile($file)
        // Shown only once: a stray swipe doesn't lose them.
        .interactiveDismissDisabled()
    }
}
