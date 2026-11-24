import SwiftUI
import TaskeniKit

/// Signed out, in the main window: the Taskeni mark and the ways in. Apple and Google open the
/// system sign-in sheet over this window; email and password, creating an account and resetting a
/// password happen right here, then any later step (the two-step code, choosing, joining or
/// creating a workspace) replaces the form in place. All native, driven by `MacSignInFlow`.
struct WelcomeView: View {
    @Bindable var state: AppState
    @State private var flow = MacSignInFlow()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var busyOverlay: Bool { flow.provider != nil || flow.step == .finishing }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero
                Group {
                    switch flow.step {
                    case .start:
                        WelcomeStartForm(flow: flow)
                    default:
                        WelcomeNextStep(flow: flow)
                    }
                }
                .frame(width: 340)
                .id(stepKey)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                                    removal: .move(edge: .leading).combined(with: .opacity)))
                serverNote
            }
            .padding(.vertical, 48)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center) { length, _ in length }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Palette.background)
        .overlay { if busyOverlay { WelcomeProgress(provider: flow.provider) } }
        .motion(Motion.standard, value: stepKey)
        .motion(Motion.standard, value: busyOverlay)
        .navigationTitle("Welcome to Taskeni")
        .accessibilityIdentifier("welcome")
        #if DEBUG
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "--welcome-step"), i + 1 < args.count { flow.preview(args[i + 1]) }
            else if args.contains("--welcome-preview") { flow.preview(nil) }
        }
        #endif
    }

    /// One value per step, so a step change slides (or fades) the form.
    private var stepKey: String {
        switch flow.step {
        case .start: "start"
        case .secondStep: "code"
        case .chooseWorkspace: "choose"
        case .createWorkspace: "create"
        case .finishing: "finishing"
        }
    }

    private var hero: some View {
        VStack(spacing: 12) {
            Image("Mark")
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text("Welcome to Taskeni")
                .font(.bigTitle)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Your team's work, on one board everyone reads.")
                .font(.title3)
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 420)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("welcome.hero")
    }

    @ViewBuilder
    private var serverNote: some View {
        if state.server.mode != .production {
            Text("Server: \(state.server.mode.label) (\(state.server.appURL.host() ?? ""))")
                .font(.subheadline)
                .foregroundStyle(Palette.tertiary)
        }
    }
}

// MARK: - First step: Apple, Google, email

/// Apple and Google, then email and password in place. The mode switches between signing in,
/// creating an account, asking for a reset code and setting the new password.
private struct WelcomeStartForm: View {
    enum Mode: String { case signIn, signUp, forgot, resetCode }
    private enum Field: Hashable { case name, email, password, code }

    @Bindable var flow: MacSignInFlow
    @State private var mode: Mode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @FocusState private var focus: Field?
    @Environment(\.colorScheme) private var colorScheme

    private var emailOK: Bool { email.contains("@") && email.contains(".") }

    private var canSubmit: Bool {
        guard !flow.busy else { return false }
        switch mode {
        case .signIn: return emailOK && !password.isEmpty
        case .signUp: return emailOK && MacSignInFlow.isStrong(password) && !name.trimmingCharacters(in: .whitespaces).isEmpty
        case .forgot: return emailOK
        case .resetCode: return code.count >= 6 && MacSignInFlow.isStrong(password)
        }
    }

    private var submitTitle: LocalizedStringKey {
        switch mode {
        case .signIn: "Sign In"
        case .signUp: "Create Account"
        case .forgot: "Send Code"
        case .resetCode: "Set Password and Sign In"
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            if mode == .signIn || mode == .signUp {
                providers
                divider
            } else {
                Text(mode == .forgot ? "Reset Your Password" : "Enter the Code We Sent")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            fields
            message
            WelcomeSubmitButton(title: submitTitle, busy: flow.busy, enabled: canSubmit, action: submit)
            links
        }
        .onAppear { if focus == nil { focus = .email } }
        .motion(Motion.standard, value: mode)
    }

    private var providers: some View {
        VStack(spacing: 10) {
            Button { Task { await flow.oauth("apple") } } label: {
                Label {
                    Text("Continue with Apple")
                } icon: {
                    Image(systemName: "apple.logo").accessibilityHidden(true)
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 22)
            }
            .buttonStyle(AppleSignInButtonStyle(dark: colorScheme == .dark))
            .controlSize(.large)
            .accessibilityIdentifier("welcome.apple")

            Button { Task { await flow.oauth("google") } } label: {
                Label {
                    Text("Continue with Google")
                } icon: {
                    Image("GoogleG").resizable().scaledToFit().frame(width: 15, height: 15).accessibilityHidden(true)
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 22)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .accessibilityIdentifier("welcome.google")
        }
        .disabled(flow.busy)
    }

    private var divider: some View {
        HStack(spacing: 10) {
            Rectangle().fill(Palette.separator).frame(height: 1)
            Text("or").font(.subheadline).foregroundStyle(Palette.tertiary)
            Rectangle().fill(Palette.separator).frame(height: 1)
        }
        .accessibilityHidden(true)
    }

    private var fields: some View {
        VStack(spacing: 8) {
            if mode == .signUp {
                TextField("Your Name", text: $name)
                    .textContentType(.name)
                    .focused($focus, equals: .name)
                    .onSubmit { focus = .email }
                    .accessibilityIdentifier("signIn.name")
            }
            if mode != .resetCode {
                TextField("Email", text: $email)
                    .textContentType(.username)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .onSubmit { if mode == .forgot { submit() } else { focus = .password } }
                    .accessibilityIdentifier("signIn.email")
            }
            if mode == .resetCode {
                TextField("8-Digit Code", text: $code)
                    .textContentType(.oneTimeCode)
                    .font(.body.monospacedDigit())
                    .focused($focus, equals: .code)
                    .onSubmit { focus = .password }
                    .accessibilityIdentifier("signIn.code")
            }
            if mode != .forgot {
                SecureField(mode == .resetCode ? "New Password" : "Password", text: $password)
                    .textContentType(mode == .signIn ? .password : .newPassword)
                    .focused($focus, equals: .password)
                    .onSubmit(submit)
                    .accessibilityIdentifier("signIn.password")
            }
        }
        .textFieldStyle(.roundedBorder)
        .controlSize(.large)
    }

    @ViewBuilder
    private var message: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch mode {
            case .signUp: hint("8 or more characters, with at least one letter and one number. We'll email you to confirm your address.")
            case .forgot: hint("We'll email you an 8-digit code.")
            case .resetCode: hint("Enter the code we sent to \(email). Your other devices will be signed out.")
            case .signIn: EmptyView()
            }
            if let error = flow.error {
                Label {
                    Text(error).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Icon("circle-alert", size: 14, relativeTo: .callout)
                }
                .font(.callout)
                .foregroundStyle(Palette.danger)
                .accessibilityIdentifier("signIn.error")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var links: some View {
        HStack(spacing: 14) {
            switch mode {
            case .signIn:
                switchButton("Forgot Password?", to: .forgot, id: "signIn.forgot")
                Text("·").foregroundStyle(Palette.tertiary).accessibilityHidden(true)
                switchButton("Create an Account", to: .signUp, id: "welcome.signUp")
            case .signUp:
                switchButton("Already Have an Account? Sign In", to: .signIn, id: "signIn.toSignIn")
            case .forgot, .resetCode:
                switchButton("Back to Sign In", to: .signIn, id: "signIn.back")
            }
        }
        .font(.callout)
        .padding(.top, 2)
    }

    private func switchButton(_ title: LocalizedStringKey, to next: Mode, id: String) -> some View {
        Button(title) {
            flow.error = nil
            password = ""
            mode = next
            focus = next == .signUp ? .name : .email
        }
        .buttonStyle(.link)
        .accessibilityIdentifier(id)
    }

    private func submit() {
        guard canSubmit else { return }
        Task {
            switch mode {
            case .signIn: await flow.signIn(email: email, password: password)
            case .signUp: await flow.signUp(name: name, email: email, password: password)
            case .forgot:
                if await flow.requestReset(email: email) {
                    password = ""
                    mode = .resetCode
                    focus = .code
                }
            case .resetCode: await flow.reset(email: email, code: code, newPassword: password)
            }
        }
    }
}

/// The form's default button: prominent (ink) once the form can be sent; a plain bordered button
/// until then, since the prominent style's light label vanishes on the disabled fill.
private struct WelcomeSubmitButton: View {
    let title: LocalizedStringKey
    let busy: Bool
    let enabled: Bool
    var fill = true
    var id = "signIn.submit"
    let action: () -> Void

    var body: some View {
        let button = Button(action: action) {
            ZStack {
                Text(title).opacity(busy ? 0 : 1)
                if busy { ProgressView().controlSize(.small) }
            }
            .frame(maxWidth: fill ? .infinity : nil)
        }
        Group {
            if enabled {
                button.buttonStyle(.prominent)
            } else {
                button.buttonStyle(.bordered).disabled(true)
            }
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier(id)
    }
}

/// Apple's sign-in button look for a custom control (black in light mode, white in dark), as the
/// HIG allows when the system button can't be used: the Mac app signs in with Apple through the
/// web flow.
private struct AppleSignInButtonStyle: ButtonStyle {
    let dark: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(dark ? Color.black : Color.white)
            .padding(.vertical, 7)
            .padding(.horizontal, 14)
            .background(Capsule().fill(dark ? Color.white : Color.black))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
            .contentShape(Capsule())
    }
}

// MARK: - Later steps

/// After signing in: the two-step code, choosing a workspace (or joining one you're invited to),
/// or creating the first one.
private struct WelcomeNextStep: View {
    @Bindable var flow: MacSignInFlow
    @State private var code = ""
    @State private var workspaceName = ""
    @State private var timezone = TimeZone.current.identifier
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            content
            if let error = flow.error {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("signIn.error")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch flow.step {
        case .secondStep(let email):
            title("Two-Step Verification")
            Text("Enter the code from your authenticator app for \(email). No app? Use one of your backup codes.")
                .font(.callout)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("6-Digit Code or Backup Code", text: $code)
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .textContentType(.oneTimeCode)
                .font(.body.monospaced())
                .focused($focused)
                .onSubmit(verify)
                .onChange(of: code) { _, v in
                    if v.count == 6, v.allSatisfy(\.isNumber), !flow.busy { verify() }
                }
                .accessibilityIdentifier("signIn.code")
                .onAppear { focused = true }
            buttons(primary: "Continue", enabled: code.count >= 6, action: verify)

        case .chooseWorkspace(let list, let invitations, let current, _):
            title("Choose a Workspace")
            if !invitations.isEmpty {
                section("Invitations") {
                    ForEach(invitations) { inv in
                        HStack(spacing: 10) {
                            WorkspaceTile(name: inv.workspaceName, size: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(inv.workspaceName).foregroundStyle(Palette.ink)
                                if let by = inv.invitedBy {
                                    Text("Invited by \(by)").font(.subheadline).foregroundStyle(Palette.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Button("Decline") { Task { await flow.decline(inv) } }
                                .controlSize(.small)
                            Button("Join") { Task { await flow.accept(inv) } }
                                .buttonStyle(.prominent)
                                .controlSize(.small)
                                .accessibilityIdentifier("signIn.join.\(inv.id)")
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: "Join") { Task { await flow.accept(inv) } }
                        .accessibilityAction(named: "Decline") { Task { await flow.decline(inv) } }
                    }
                }
            }
            if !list.isEmpty {
                section("Your Workspaces") {
                    ForEach(list) { ws in
                        Button { Task { await flow.choose(ws) } } label: {
                            HStack(spacing: 10) {
                                WorkspaceTile(name: ws.name, size: 28)
                                Text(ws.name).foregroundStyle(Palette.ink)
                                Spacer(minLength: 8)
                                if ws.id == current { Text("Last Used").font(.subheadline).foregroundStyle(Palette.secondary) }
                                Image(lucide: "chevron-right", size: 13).foregroundStyle(Palette.tertiary)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .rowHighlight()
                        .accessibilityIdentifier("signIn.workspace.\(ws.id)")
                    }
                }
            }
            HStack {
                Button("Cancel") { flow.reset() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("New Workspace…") { flow.startCreating() }
                    .accessibilityIdentifier("signIn.newWorkspace")
            }
            .disabled(flow.busy)

        case .createWorkspace(let name, let canGoBack):
            title(Self.firstName(name).map { String(localized: "Welcome, \($0)") } ?? String(localized: "Welcome to Taskeni"))
            Text("A workspace holds your team's boards. You can invite people once it's made.")
                .font(.callout)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Form {
                TextField("Workspace Name", text: $workspaceName)
                    .focused($focused)
                    .onSubmit(create)
                    .accessibilityIdentifier("signIn.workspaceName")
                SettingsTimeZoneRow(selection: $timezone)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .frame(height: 110)
            .padding(.horizontal, -20)
            .onAppear {
                focused = true
                if workspaceName.isEmpty {
                    workspaceName = Self.firstName(name).map { String(localized: "\($0)'s Team") } ?? ""
                }
            }
            buttons(primary: "Create Workspace", enabled: !workspaceName.trimmingCharacters(in: .whitespaces).isEmpty,
                    cancelTitle: canGoBack ? "Back" : "Cancel", cancel: { canGoBack ? flow.backToList() : flow.reset() }, action: create)

        case .start, .finishing:
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.title2.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func section<Content: View>(_ header: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(header).font(.subheadline.weight(.medium)).foregroundStyle(Palette.secondary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 2) { content() }
                .card(padding: 8)
        }
    }

    private func buttons(primary: LocalizedStringKey, enabled: Bool, cancelTitle: LocalizedStringKey = "Cancel",
                         cancel: (() -> Void)? = nil, action: @escaping () -> Void) -> some View {
        HStack {
            Button(cancelTitle) { (cancel ?? flow.reset)() }
                .keyboardShortcut(.cancelAction)
            Spacer()
            WelcomeSubmitButton(title: primary, busy: flow.busy, enabled: enabled && !flow.busy, fill: false, id: "signIn.continue", action: action)
        }
        .controlSize(.large)
    }

    private static func firstName(_ name: String) -> String? {
        name.split(separator: " ").first.map(String.init).flatMap { $0.isEmpty ? nil : $0 }
    }

    private func verify() {
        guard code.count >= 6, !flow.busy else { return }
        Task { await flow.verify(code.trimmingCharacters(in: .whitespaces)) }
    }

    private func create() {
        guard !workspaceName.trimmingCharacters(in: .whitespaces).isEmpty, !flow.busy else { return }
        Task { await flow.createWorkspace(name: workspaceName, timezone: timezone) }
    }
}

// MARK: - Progress

/// "Continuing with Google" over the page while the sign-in sheet is up or the Mac is linking.
private struct WelcomeProgress: View {
    let provider: String?
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var title: String {
        switch provider {
        case "apple": String(localized: "Continuing with Apple")
        case "google": String(localized: "Continuing with Google")
        default: String(localized: "Signing You In")
        }
    }

    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial)
            VStack(spacing: 14) {
                // The mark breathes while it waits; with Reduce Motion it holds still.
                if reduce {
                    mark
                } else {
                    mark.phaseAnimator([0.94, 1.06]) { view, scale in
                        view.scaleEffect(scale)
                    } animation: { _ in Motion.pulse }
                }
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
                Text(provider == nil ? "Setting up Taskeni on this Mac…" : "Finish in the window that opens.")
                    .font(.callout)
                    .foregroundStyle(Palette.secondary)
                    .multilineTextAlignment(.center)
                ProgressView().controlSize(.small)
            }
            .padding(32)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("welcome.progress")
        }
        .transition(.opacity)
    }

    private var mark: some View {
        Image("Mark")
            .resizable()
            .scaledToFit()
            .frame(width: 52, height: 52)
            .accessibilityHidden(true)
    }
}
