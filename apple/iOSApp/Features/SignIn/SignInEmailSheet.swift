import SwiftUI
import TaskeniKit

/// Email sign in, sign up and password reset, then (in the same sheet) any step after it.
struct SignInEmailSheet: View {
    enum Mode: String, Identifiable {
        case signIn, signUp, forgot, resetCode
        var id: String { rawValue }
    }

    private enum Field { case name, email, password, code }

    @Bindable var flow: SignInFlow
    @State private var mode: Mode
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss

    init(flow: SignInFlow, startAs: Mode) {
        self.flow = flow
        _mode = State(initialValue: startAs)
    }

    static func strong(_ p: String) -> Bool {
        p.count >= 8 && p.contains(where: \.isLetter) && p.contains(where: \.isNumber)
    }

    private var emailOK: Bool { email.contains("@") && email.contains(".") }

    private var canSubmit: Bool {
        guard !flow.busy else { return false }
        switch mode {
        case .signIn: return emailOK && !password.isEmpty
        case .signUp: return emailOK && Self.strong(password) && !name.trimmingCharacters(in: .whitespaces).isEmpty
        case .forgot: return emailOK
        case .resetCode: return code.count >= 6 && Self.strong(password)
        }
    }

    private var title: String {
        switch mode {
        case .signIn: String(localized: "Sign In")
        case .signUp: String(localized: "Create Account")
        case .forgot, .resetCode: String(localized: "Reset Password")
        }
    }

    private var submitTitle: String {
        switch mode {
        case .signIn: String(localized: "Sign In")
        case .signUp: String(localized: "Create Account")
        case .forgot: String(localized: "Send Code")
        case .resetCode: String(localized: "Set Password and Sign In")
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if flow.needsMoreSteps {
                    SignInNextStep(flow: flow)
                } else {
                    form
                }
            }
        }
        .interactiveDismissDisabled(flow.busy)
    }

    private var form: some View {
        Form {
            Section {
                if mode == .signUp {
                    TextField("Your Name", text: $name)
                        .textContentType(.name)
                        .focused($focus, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focus = .email }
                        .accessibilityIdentifier("signIn.name")
                }
                if mode != .resetCode {
                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(mode == .forgot ? .send : .next)
                        .onSubmit { if mode == .forgot { submit() } else { focus = .password } }
                        .accessibilityIdentifier("signIn.email")
                }
                if mode == .resetCode {
                    TextField("8-digit code", text: $code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .font(.body.monospacedDigit())
                        .focused($focus, equals: .code)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                }
                if mode != .forgot {
                    SecureField(mode == .resetCode ? "New Password" : "Password", text: $password)
                        .textContentType(mode == .signIn ? .password : .newPassword)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { if canSubmit { submit() } }
                        .accessibilityIdentifier("signIn.password")
                }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    switch mode {
                    case .signUp: Text("8 or more characters, with at least one letter and one number. We'll email you to confirm your address.")
                    case .forgot: Text("We'll email you an 8-digit code.")
                    case .resetCode: Text("Enter the code we sent to \(email). Your other devices will be signed out.")
                    case .signIn: EmptyView()
                    }
                    if let error = flow.error {
                        Label {
                            Text(error)
                        } icon: {
                            Icon("circle-alert", size: 16, relativeTo: .footnote)
                        }
                        .foregroundStyle(Palette.danger)
                        .accessibilityIdentifier("signIn.error")
                    }
                }
            }
            .cellBackground()

            Section {
                Button { submit() } label: {
                    HStack {
                        Spacer()
                        if flow.busy { ProgressView() } else { Text(submitTitle).fontWeight(.semibold) }
                        Spacer()
                    }
                    .frame(minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(!canSubmit)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("signIn.submit")
            }

            Section {
                switch mode {
                case .signIn:
                    switchButton("Forgot Your Password?", to: .forgot)
                    switchButton("New to Taskeni? Create an Account", to: .signUp)
                case .signUp:
                    switchButton("Already Have an Account? Sign In", to: .signIn)
                case .forgot, .resetCode:
                    switchButton("Back to Sign In", to: .signIn)
                }
            }
            .listRowBackground(Color.clear)
        }
        .groupedPage()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) {
                    flow.reset()
                    dismiss()
                }
            }
        }
        .onAppear { focus = mode == .signUp ? .name : .email }
        .motion(Motion.standard, value: mode)
    }

    private func switchButton(_ title: LocalizedStringKey, to next: Mode) -> some View {
        Button(title) {
            flow.error = nil
            password = ""
            mode = next
            focus = next == .signUp ? .name : .email
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: Metrics.touch)
    }

    private func submit() {
        guard canSubmit else { return }
        focus = nil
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

/// After signing in: the two-step code, choosing a workspace, or creating the first one.
struct SignInNextStep: View {
    @Bindable var flow: SignInFlow
    @State private var code = ""
    @State private var workspaceName = ""
    @State private var timezone = TimeZone.current.identifier
    @FocusState private var focused: Bool

    var body: some View {
        content
            .groupedPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { flow.reset() } }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch flow.step {
        case .secondStep(let email):
            Form {
                Section {
                    TextField("6-digit code or backup code", text: $code)
                        .textContentType(.oneTimeCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .focused($focused)
                        .submitLabel(.continue)
                        .onSubmit { verify() }
                        .onChange(of: code) { _, v in
                            if v.count == 6, v.allSatisfy(\.isNumber), !flow.busy { verify() }
                        }
                        .accessibilityIdentifier("signIn.code")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Enter the code from your authenticator app for \(email). No app? Use one of your backup codes.")
                        if let error = flow.error { Text(error).foregroundStyle(Palette.danger) }
                    }
                }
                .cellBackground()
            }
            .navigationTitle("Two-Step Verification")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if flow.busy { ProgressView() } else {
                        Button("Continue", role: .confirm) { verify() }.disabled(code.count < 6)
                    }
                }
            }
            .onAppear { focused = true }

        case .chooseWorkspace(let list, let current):
            List {
                Section {
                    ForEach(list) { ws in
                        Button { Task { await flow.choose(ws) } } label: {
                            HStack(spacing: 12) {
                                WorkspaceTile(name: ws.name, size: 36)
                                Text(ws.name).foregroundStyle(Palette.ink)
                                Spacer()
                                if ws.id == current { Text("Last Used").font(.subheadline).foregroundStyle(Palette.secondary) }
                            }
                            .contentShape(Rectangle())
                        }
                        .disabled(flow.busy)
                        .cellBackground()
                    }
                } header: {
                    Text("Open Which Workspace?")
                } footer: {
                    Text("You can switch any time in Settings › Switch Workspace.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Choose Workspace")

        case .createWorkspace(let name):
            Form {
                Section {
                    TextField("Workspace Name", text: $workspaceName)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { create() }
                    SettingsTimeZoneRow(selection: $timezone)
                } header: {
                    Text(Self.firstName(name).map { String(localized: "Welcome, \($0)") } ?? String(localized: "Welcome to Taskeni"))
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("A workspace holds your team's boards. You can invite people once it's made.")
                        if let error = flow.error { Text(error).foregroundStyle(Palette.danger) }
                    }
                }
                .cellBackground()
            }
            .navigationTitle("New Workspace")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if flow.busy { ProgressView() } else {
                        Button("Create", role: .confirm) { create() }
                            .disabled(workspaceName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onAppear {
                if workspaceName.isEmpty {
                    workspaceName = Self.firstName(name).map { String(localized: "\($0)'s team") } ?? ""
                }
            }

        case .start, .finishing:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
