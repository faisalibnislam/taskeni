import SwiftUI
import TaskeniKit

/// Signing in, natively, as the web's AuthScreen (src/auth-view/AuthScreen.tsx and
/// generated/AuthReady.jsx): the same steps, copy, checks and messages, the same card.
struct AuthFlow: View {
    enum Step: Equatable { case signin, signup, forgot, reset, twofa }

    let model: AppModel
    @State private var step: Step = .signin
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var password2 = ""
    @State private var code = ""
    @State private var resetCode = ""
    @State private var terms = false
    @State private var busy = false
    @State private var error = ""
    @State private var notice = ""
    @State private var cooldown = 0
    /// The invite link that was opened, while it can still be used: the web's /invite page.
    @State private var invite: InvitePreview?
    @Environment(\.openURL) private var openURL
    @FocusState private var focus: Field?

    /// Return moves to the next field; on the last one it submits.
    private enum Field { case name, email, password, password2, code }

    static let emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
    static let passwordRule = "Use 8 or more characters, with at least one letter and one number."

    static func strongEnough(_ pw: String) -> Bool {
        pw.count >= 8 && pw.contains(where: \.isLetter) && pw.contains(where: \.isNumber)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                HStack(spacing: 6) {
                    Image("TaskeniMark").resizable().frame(width: 32, height: 32)
                    Image("TaskeniWordmark").resizable().renderingMode(.template).scaledToFit()
                        .frame(width: 81, height: 19).foregroundStyle(TK.textPrimary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "Taskeni"))
                .accessibilityAddTraits(.isHeader)

                card
                    .frame(maxWidth: 420)

                HStack(spacing: 6) {
                    Text(alt.text).foregroundStyle(TK.textSecondary)
                    Button(alt.label, action: alt.action)
                        .buttonStyle(.plain)
                        .tkFont(TKType.control(13).with(weight: .medium))
                        .foregroundStyle(TK.textPrimary)
                        .underline(true, pattern: .solid)
                        .tkHitSlop()
                }
                .tkFont(.bodySm)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
            .frame(minHeight: UIScreen.main.bounds.height - 100)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(TK.surfacePage.ignoresSafeArea())
        .task(id: InviteLink.shared.token) {
            guard let token = InviteLink.shared.token else { invite = nil; return }
            let answer: JSONValue
            do { answer = try await model.auth.run("query", "account:invitationPreview", ["token": .string(token)]) } catch {
                if !Task.isCancelled { self.error = "Couldn't open the invitation. Check your connection, then open the link again." }
                return
            }
            guard !Task.isCancelled else { return }
            guard let preview = InvitePreview(answer), preview.status == "pending" else {
                InviteLink.shared.clear()
                error = "That invitation is no longer valid. Ask the workspace owner to send a new one."
                return
            }
            invite = preview
            if email.isEmpty { email = preview.email }
            if step == .signin { go(.signup) }
        }
        .task(id: cooldown) {
            guard cooldown > 0 else { return }
            try? await Task.sleep(for: .seconds(1))
            cooldown -= 1
        }
    }

    // MARK: the card

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .tkFont(TKType.h2.with(tracking: -0.055))
                .foregroundStyle(TK.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .tkFont(.bodySm)
                .foregroundStyle(TK.textSecondary)
                .padding(.top, 8)
                .padding(.bottom, 22)
                .fixedSize(horizontal: false, vertical: true)
            if !error.isEmpty {
                message(error, fill: TK.surfaceDangerSubtle, ink: TK.textDanger).accessibilityAddTraits(.isStaticText)
            }
            if !notice.isEmpty { message(notice, fill: TK.surfaceSuccessSubtle, ink: TK.textPrimary) }
            if step == .signin || step == .signup {
                oauthButtons
            }
            VStack(alignment: .leading, spacing: 14) {
                fields
                if step == .signup { termsRow }
                if step == .signin {
                    linkButton("Forgot password?") { password = ""; go(.forgot) }
                }
                if step == .reset {
                    linkButton(cooldown > 0 ? "Resend code in \(cooldown) s" : "Resend code", disabled: busy || cooldown > 0, action: resend)
                }
                TKButton(submitLabel, variant: .primary, size: .lg, fullWidth: true, action: submit)
                    .disabled(busy)
                    .padding(.top, 4)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tkCard(radius: 14)
        .animation(TKMotion.fast, value: error)
    }

    private func message(_ text: String, fill: Color, ink: Color) -> some View {
        Text(text)
            .tkFont(.bodySm)
            .foregroundStyle(ink)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: .rect(cornerRadius: 8))
            .padding(.bottom, 16)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var oauthButtons: some View {
        VStack(spacing: 10) {
            Button { continueWith("google") } label: {
                HStack(spacing: 10) {
                    TKIcon("brand-google", size: 18)
                    Text("Continue with Google")
                }
                .tkFont(.control(15))
                .foregroundStyle(Color(hex: 0x1F1F1F))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.white, in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: 0x747775), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            Button { continueWithApple() } label: {
                HStack(spacing: 8) {
                    TKIcon("brand-apple", size: 18)
                    Text("Continue with Apple")
                }
                .tkFont(.control(15))
                // Apple's rule: the black button on light backgrounds, the white one on dark.
                .foregroundStyle(Color(light: 0xFFFFFF, dark: 0x000000))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(light: 0x000000, dark: 0xFFFFFF), in: .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            if step == .signup {
                Text("By continuing with Google or Apple, you agree to the Terms of Service and Privacy Policy.")
                    .font(.custom("Geist-Regular", size: 12.5, relativeTo: .caption))
                    .foregroundStyle(TK.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Rectangle().fill(TK.borderSubtle).frame(height: 1)
                Text("or").tkFont(.label).foregroundStyle(TK.textTertiary)
                Rectangle().fill(TK.borderSubtle).frame(height: 1)
            }
            .padding(.vertical, 8)
            .accessibilityHidden(true)
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder private var fields: some View {
        switch step {
        case .signin:
            TKInput("Email", placeholder: "you@company.com", text: $email, kind: .email, onSubmit: { focus = .password })
                .focused($focus, equals: .email).submitLabel(.next)
            TKInput("Password", placeholder: "Your password", text: $password, kind: .password, onSubmit: submit)
                .focused($focus, equals: .password).submitLabel(.go)
        case .signup:
            TKInput("Full name", placeholder: "Alex Morgan", text: $name, kind: .name, onSubmit: { focus = .email })
                .focused($focus, equals: .name).submitLabel(.next)
            TKInput("Work email", placeholder: "you@company.com", text: $email, kind: .email, onSubmit: { focus = .password })
                .focused($focus, equals: .email).submitLabel(.next)
            TKInput("Password", placeholder: "At least 8 characters", text: $password, kind: .password, hint: Self.passwordRule,
                    onSubmit: { if terms { submit() } else { focus = nil } }, isNewPassword: true)
                .focused($focus, equals: .password).submitLabel(.done)
        case .forgot:
            TKInput("Email", placeholder: "you@company.com", text: $email, kind: .email, onSubmit: submit)
                .focused($focus, equals: .email).submitLabel(.send)
        case .reset:
            TKInput("Code from the email", placeholder: "12345678", text: $resetCode, kind: .code)
                .focused($focus, equals: .code)
            TKInput("New password", placeholder: "At least 8 characters", text: $password, kind: .password, hint: Self.passwordRule,
                    onSubmit: { focus = .password2 }, isNewPassword: true)
                .focused($focus, equals: .password).submitLabel(.next)
            TKInput("Confirm new password", placeholder: "Type it again", text: $password2, kind: .password, onSubmit: submit,
                    isNewPassword: true)
                .focused($focus, equals: .password2).submitLabel(.go)
        case .twofa:
            // Backup codes have letters, so this can't be the number pad.
            TKInput("Verification or backup code", placeholder: "123 456", text: $code, kind: .codeOrBackup, onSubmit: submit)
                .focused($focus, equals: .code).submitLabel(.go)
                .onAppear { focus = .code }
        }
    }

    private var termsRow: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { terms.toggle(); error = "" } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(terms ? TK.textPrimary : TK.surfaceDefault)
                    RoundedRectangle(cornerRadius: 6).strokeBorder(terms ? TK.textPrimary : TK.borderStrong, lineWidth: 1.5)
                    if terms { TKIcon("check", size: 13).foregroundStyle(TK.textInverse) }
                }
                .frame(width: 20, height: 20)
                .padding(.top, 1)
            }
            .buttonStyle(.plain)
            .tkHitSlop()
            .accessibilityLabel(Text("Agree to the terms"))
            .accessibilityAddTraits(terms ? [.isSelected] : [])
            Text("I agree to the [Terms of Service](https://taskeni.app/terms) and [Privacy Policy](https://taskeni.app/privacy).")
                .tkFont(.bodySm)
                .foregroundStyle(TK.textSecondary)
                .tint(TK.textPrimary)
        }
    }

    private func linkButton(_ label: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(.plain)
            .tkFont(.label)
            .foregroundStyle(disabled ? TK.textTertiary : TK.textSecondary)
            .underline(!disabled)
            .disabled(disabled)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, -4)
            .tkHitSlop()
    }

    // MARK: copy

    private var title: String {
        switch step {
        case .signin: invite.map { "Sign in to join " + $0.workspace } ?? "Sign in to Taskeni"
        case .signup: invite.map { "Join " + $0.workspace } ?? "Create your account"
        case .forgot: "Reset your password"
        case .reset: "Check your email"
        case .twofa: "Two-step verification"
        }
    }

    private var subtitle: String {
        switch step {
        case .signin: invite == nil ? "Welcome back." : "You already have a Taskeni account. Sign in to accept the invitation."
        case .signup: invite == nil ? "Set up your workspace in about a minute." : "You were invited to this workspace on Taskeni. Create your account to join."
        case .forgot: "Enter the email you sign in with and we'll send you a code."
        case .reset: "If \(email.isEmpty ? "that address" : email) has a Taskeni account, we sent it an 8-digit code. It expires in 15 minutes. Then choose a new password."
        case .twofa: "Enter the 6-digit code from your authenticator app. Lost your phone? Use one of your backup codes instead."
        }
    }

    private var submitLabel: String {
        switch step {
        case .signin: busy ? "Signing in…" : "Sign in"
        case .signup: busy ? "Creating account…" : "Create account"
        case .forgot: busy ? "Sending…" : "Send code"
        case .reset: busy ? "Saving…" : "Save password"
        case .twofa: busy ? "Checking…" : "Verify"
        }
    }

    private var alt: (text: String, label: String, action: () -> Void) {
        switch step {
        case .signin: ("New to Taskeni?", "Create an account", { go(.signup) })
        case .signup: ("Already have an account?", "Sign in", { go(.signin) })
        case .forgot: ("Remembered it?", "Back to sign in", { go(.signin) })
        case .reset: ("Wrong address?", "Use a different email", { go(.forgot) })
        case .twofa: ("Not you?", "Use a different account", { code = ""; password = ""; go(.signin) })
        }
    }

    // MARK: actions

    private func go(_ next: Step) {
        error = ""
        notice = ""
        withAnimation(TKMotion.fast) { step = next }
    }

    private func submit() {
        guard !busy else { return }
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        // The web's checks, before anything is sent.
        switch step {
        case .forgot, .signin:
            if mail.wholeMatch(of: Self.emailPattern) == nil { error = "Enter the email address you sign in with."; return }
            if step == .signin && password.isEmpty { error = "Enter your password."; return }
        case .signup:
            if name.trimmingCharacters(in: .whitespaces).isEmpty { error = "Add your name so teammates know who you are."; return }
            if mail.wholeMatch(of: Self.emailPattern) == nil { error = "Enter a valid work email."; return }
            if !Self.strongEnough(password) { error = Self.passwordRule; return }
            if !terms { error = "Agree to the Terms of Service and Privacy Policy to continue."; return }
        case .reset:
            let digits = resetCode.filter { !$0.isWhitespace }
            if digits.count != 8 || !digits.allSatisfy(\.isNumber) { error = "Enter the 8-digit code from the email."; return }
            if !Self.strongEnough(password) { error = Self.passwordRule; return }
            if password != password2 { error = "The two passwords don't match."; return }
        case .twofa:
            if code.trimmingCharacters(in: .whitespaces).isEmpty { error = "Enter the code from your authenticator app."; return }
        }
        run { [step, name, password, resetCode, code] auth in
            switch step {
            case .signin: return try await auth.signIn(email: mail, password: password)
            case .signup: return try await auth.signUp(name: name.trimmingCharacters(in: .whitespaces), email: mail, password: password)
            case .forgot:
                try await auth.requestReset(email: mail)
                return nil
            case .reset: return try await auth.reset(email: mail, code: resetCode.filter { !$0.isWhitespace }, newPassword: password)
            case .twofa:
                let stage = try await auth.verifySecondStep(code.trimmingCharacters(in: .whitespaces))
                if let left = await auth.backupCodesLeft { await MainActor.run { AppModel.shared.notice = "Backup code used. \(left) left." } }
                return stage
            }
        } after: {
            if step == .forgot {
                email = mail
                resetCode = ""; password = ""; password2 = ""
                cooldown = 30
                go(.reset)
            }
        }
    }

    private func resend() {
        guard !busy, cooldown == 0 else { return }
        run { [email] auth in
            try await auth.requestReset(email: email)
            return nil
        } after: {
            notice = "We sent a new code. Use the newest one."
            cooldown = 30
        }
    }

    private func continueWith(_ provider: String) {
        guard !busy else { return }
        run { auth in
            let (url, verifier) = try await auth.oauthStart(provider)
            let callback = try await OAuthSheet.run(url: url)
            return try await auth.oauthFinish(callback: callback, verifier: verifier)
        }
    }

    private func continueWithApple() {
        guard !busy else { return }
        run { auth in
            let result = try await AppleSignIn.run()
            return try await auth.appleNative(identityToken: result.identityToken, rawNonce: result.nonce, name: result.name)
        }
    }

    /// One sign-in step: busy while it runs, a time limit, the web's wording for failures, then on.
    private func run(_ work: @escaping @Sendable (NativeAuth) async throws -> NativeAuth.Stage?, after: (() -> Void)? = nil) {
        busy = true
        error = ""
        notice = ""
        let auth = model.auth
        Task {
            defer { busy = false }
            do {
                let stage = try await AppModel.withTimeout { try await work(auth) }
                if let stage {
                    if let next = try await model.proceed(stage) { go(next) }
                } else {
                    after?()
                }
            } catch NativeAuth.Failure.cancelled {
                // Closed the Google or Apple sheet: nothing to say.
            } catch {
                self.error = Self.message(for: error, step: step)
            }
        }
    }

    static func message(for error: Error, step: Step) -> String {
        let text = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        if step == .reset, text.contains("didn't work") { return "That code didn't work or has expired." }
        if step == .twofa, text.contains("didn't work") {
            return "That code didn't work. Codes change every 30 seconds, so enter the newest one."
        }
        if text.contains("don't match") { return "That email and password don't match. Try again or reset your password." }
        if text.contains("TooManyFailedAttempts") || text.localizedCaseInsensitiveContains("too many") || text.localizedCaseInsensitiveContains("rate limit") {
            return "Too many attempts. Wait a few minutes, then try again."
        }
        if text.localizedCaseInsensitiveContains("already exists") { return "An account already uses that email. Sign in instead." }
        return text.isEmpty ? "Couldn't complete that. Check your connection and try again." : text
    }
}
