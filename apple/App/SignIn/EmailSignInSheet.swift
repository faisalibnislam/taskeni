import SwiftUI
import TaskeniKit

/// Sign in, create an account, or reset a forgotten password with email, natively.
struct EmailSignInSheet: View {
    let flow: SignInFlow
    let startAs: WelcomeView.EmailMode
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var newPassword = ""
    @FocusState private var focus: Field?

    enum Mode { case signIn, signUp, forgot, resetCode }
    enum Field { case name, email, password, code, newPassword }

    private var title: String {
        switch mode {
        case .signIn: return "Sign in"
        case .signUp: return "Create account"
        case .forgot, .resetCode: return "Reset password"
        }
    }

    private static func strong(_ p: String) -> Bool { p.count >= 8 && p.contains(where: \.isLetter) && p.contains(where: \.isNumber) }

    private var canSubmit: Bool {
        let e = email.trimmingCharacters(in: .whitespaces)
        let okEmail = e.contains("@") && e.contains(".")
        switch mode {
        case .signIn: return okEmail && !password.isEmpty
        case .signUp: return okEmail && Self.strong(password) && !name.trimmingCharacters(in: .whitespaces).isEmpty
        case .forgot: return okEmail
        case .resetCode: return code.count >= 6 && Self.strong(newPassword)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if flow.needsMore {
                    SignInNextStep(flow: flow)
                } else {
                    form
                }
            }
        }
        .onAppear {
            mode = startAs == .signUp ? .signUp : .signIn
            focus = startAs == .signUp ? .name : .email
        }
        .onChange(of: AppState.shared.isLinked) { _, linked in if linked { dismiss() } }
    }

    private var form: some View {
        Form {
            Section {
                if mode == .signUp {
                    TextField("Your name", text: $name)
                        .textContentType(.name)
                        .focused($focus, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focus = .email }
                }
                if mode != .resetCode {
                    TextField("Email address", text: $email)
                        .textContentType(.username)
                        .keyboard(.email)
                        .noAutocapitalization()
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(mode == .forgot ? .send : .next)
                        .onSubmit { if mode == .forgot { submit() } else { focus = .password } }
                }
                if mode == .signIn || mode == .signUp {
                    SecureField("Password", text: $password)
                        .textContentType(mode == .signUp ? .newPassword : .password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)
                }
                if mode == .resetCode {
                    TextField("8-digit code", text: $code)
                        .textContentType(.oneTimeCode)
                        .keyboard(.number)
                        .focused($focus, equals: .code)
                    SecureField("New password", text: $newPassword)
                        .textContentType(.newPassword)
                        .focused($focus, equals: .newPassword)
                        .submitLabel(.go)
                        .onSubmit(submit)
                }
            } footer: {
                switch mode {
                case .signUp: Text("8 or more characters, with at least one letter and one number. We'll email you to confirm your address.")
                case .forgot: Text("We'll email you an 8-digit code.")
                case .resetCode: Text("Enter the code we sent to \(email). Your other devices will be signed out.")
                case .signIn: EmptyView()
                }
            }
            if let error = flow.error {
                Section { Text(error).foregroundStyle(Theme.danger) }
            }
            Section {
                Button(action: submit) {
                    HStack {
                        Text(submitTitle).fontWeight(.semibold)
                        Spacer()
                        if flow.busy { TKSpinner().foregroundStyle(TK.ink3) }
                    }
                }
                .disabled(!canSubmit || flow.busy)
            }
            Section {
                switch mode {
                case .signIn:
                    Button("Forgot your password?") { switchTo(.forgot) }
                    Button("New to Taskeni? Create an account") { switchTo(.signUp) }
                case .signUp:
                    Button("Already have an account? Sign in") { switchTo(.signIn) }
                case .forgot, .resetCode:
                    Button("Back to sign in") { switchTo(.signIn) }
                }
            }
            .font(.geist(.subheadline))
        }
        .settingsPage(title)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { flow.reset(); dismiss() } }
        }
    }

    private var submitTitle: String {
        switch mode {
        case .signIn: return "Sign in"
        case .signUp: return "Create account"
        case .forgot: return "Send code"
        case .resetCode: return "Set password and sign in"
        }
    }

    private func switchTo(_ m: Mode) {
        flow.error = nil
        withAnimation(.snappy) { mode = m }
        focus = m == .signUp ? .name : .email
    }

    private func submit() {
        guard canSubmit, !flow.busy else { return }
        Task {
            switch mode {
            case .signIn: await flow.signIn(email: email, password: password)
            case .signUp: await flow.signUp(name: name, email: email, password: password)
            case .forgot:
                if await flow.requestReset(email: email) {
                    mode = .resetCode
                    focus = .code
                }
            case .resetCode: await flow.reset(email: email, code: code, newPassword: newPassword)
            }
        }
    }
}

/// After signing in: the two-step code, which workspace to open, or naming the first one.
struct SignInNextStep: View {
    let flow: SignInFlow
    @State private var code = ""
    @State private var workspaceName = ""
    @State private var timezone = TimeZone.current.identifier
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            switch flow.step {
            case .secondStep(let email):
                Form {
                    Section {
                        TextField("6-digit code or backup code", text: $code)
                            .textContentType(.oneTimeCode)
                            .noAutocapitalization()
                            .autocorrectionDisabled()
                            .font(.geist(.title3).monospacedDigit())
                            .focused($focused)
                            .onSubmit(verify)
                            .onChange(of: code) { _, c in if c.filter(\.isNumber).count == 6 && c.count == 6 { verify() } }
                    } header: {
                        Text("Two-step verification")
                    } footer: {
                        Text("Enter the code from your authenticator app for \(email). No app? Use one of your backup codes.")
                    }
                    if let error = flow.error { Section { Text(error).foregroundStyle(Theme.danger) } }
                    Section {
                        Button(action: verify) {
                            HStack { Text("Continue").fontWeight(.semibold); Spacer(); if flow.busy { TKSpinner().foregroundStyle(TK.ink3) } }
                        }
                        .disabled(code.count < 6 || flow.busy)
                    }
                }
                .settingsPage("Sign in")
                .onAppear { focused = true }
            case .chooseWorkspace(let workspaces, let current):
                List {
                    Section {
                        ForEach(workspaces) { ws in
                            Button { Task { await flow.choose(ws) } } label: {
                                HStack(spacing: 12) {
                                    WorkspaceTile(name: ws.name, size: 32)
                                    Text(ws.name).foregroundStyle(Theme.ink)
                                    Spacer()
                                    if ws.id == current { Text("Last used").font(.geist(.footnote)).foregroundStyle(Theme.ink3) }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(flow.busy)
                        }
                    } header: {
                        Text("Open which workspace?")
                    } footer: {
                        Text("You can switch any time in Settings › All workspaces.")
                    }
                }
                .groupedList()
                .settingsPage("Choose a workspace")
            case .createWorkspace(let name):
                Form {
                    Section {
                        TextField("Workspace name", text: $workspaceName)
                            .focused($focused)
                            .submitLabel(.done)
                            .onSubmit(create)
                        TimeZoneRow(title: "Time zone", selection: $timezone)
                    } header: {
                        Text(name.isEmpty ? "Welcome to Taskeni" : "Welcome, \(name.split(separator: " ").first.map(String.init) ?? name)")
                    } footer: {
                        Text("A workspace holds your team's boards. You can invite people once it's made.")
                    }
                    if let error = flow.error { Section { Text(error).foregroundStyle(Theme.danger) } }
                    Section {
                        Button(action: create) {
                            HStack { Text("Create workspace").fontWeight(.semibold); Spacer(); if flow.busy { TKSpinner().foregroundStyle(TK.ink3) } }
                        }
                        .disabled(workspaceName.trimmingCharacters(in: .whitespaces).isEmpty || flow.busy)
                    }
                }
                .settingsPage("Your workspace")
                .onAppear {
                    if workspaceName.isEmpty, let first = name.split(separator: " ").first { workspaceName = "\(first)'s team" }
                    focused = true
                }
            default:
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { flow.reset() } }
        }
    }

    private func verify() {
        guard code.count >= 6, !flow.busy else { return }
        Task { await flow.verify(code) }
    }

    private func create() {
        Task { await flow.createWorkspace(name: workspaceName, timezone: timezone) }
    }
}
