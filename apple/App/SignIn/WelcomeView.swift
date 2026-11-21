import AuthenticationServices
import SwiftUI
import TaskeniKit

/// First run and signed-out state: what Taskeni is, and every way to sign in, all native
/// (`SignInFlow`): Apple, Google, email and password. Signing in may ask for the two-step code and
/// which workspace to open; someone new names their first workspace.
struct WelcomeView: View {
    let state: AppState
    @State private var flow = SignInFlow()
    @State private var email: EmailMode?
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.colorScheme) private var colorScheme

    enum EmailMode: String, Identifiable {
        case signIn, signUp
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 12) {
                    BrandMark(size: 44)
                    Text("Taskeni").font(TK.Font.number).foregroundStyle(Theme.ink)
                }
                Text("Your team's work, on one board everyone reads.")
                    .font(.display(hSize == .regular ? 52 : 38))
                    .tracking(-1)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 20) {
                    feature("sun.max", tone: "peach", "Your day at a glance", "What's overdue, due today, and coming up, across every board.")
                    feature("plus.circle", tone: "green", "Add tasks in a second", "Type “Write brief fri 3pm !high” and it's done. Works offline too.")
                    feature("square.grid.2x2", tone: "blue", "Every board, every view", "Board, List, Calendar, Timeline and Table, live with your team.")
                    feature("bell.badge", tone: "peach", "Never miss a mention", "Assignments, comments and reminders as notifications and widgets.")
                }
                if state.server.mode != .production {
                    Label("Server: \(state.server.mode.label) (\(state.server.appURL.host ?? ""))", systemImage: "server.rack")
                        .font(TK.Font.meta)
                        .foregroundStyle(Theme.ink3)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, hSize == .regular ? 80 : 32)
            .padding(.bottom, 24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.background.ignoresSafeArea())
        // Signing in is always in reach, whatever the screen size.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                appleButton
                Button {
                    Haptics.tap()
                    Task { await flow.oauth("google") }
                } label: {
                    HStack(spacing: 12) {
                        Image("GoogleG").resizable().scaledToFit().frame(width: 18, height: 18).accessibilityHidden(true)
                        Text("Continue with Google")
                    }
                }
                .buttonStyle(GoogleButtonStyle())
                Button { email = .signIn } label: {
                    HStack(spacing: 8) {
                        TKIcon("mail", size: 14).accessibilityHidden(true)
                        Text("Continue with email")
                    }
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                Button { email = .signUp } label: {
                    Text("New to Taskeni? \(Text("Create an account").foregroundStyle(Theme.ink).fontWeight(.medium))")
                        .foregroundStyle(Theme.ink2)
                        .font(TK.Font.body)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background(Theme.background.opacity(0.94).ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
            .disabled(flow.busy)
        }
        .sheet(item: $email) { mode in
            EmailSignInSheet(flow: flow, startAs: mode).presentationCornerRadius(TK.R.dialog)
        }
        // Two-step code, choosing or naming the workspace (after Google or Apple, too).
        .sheet(isPresented: Binding(get: { email == nil && flow.needsMore }, set: { if !$0 { flow.reset() } })) {
            NavigationStack { SignInNextStep(flow: flow) }.presentationCornerRadius(TK.R.dialog)
        }
        .overlay {
            if let provider = flow.provider {
                SigningInView(provider: provider, finishing: flow.step == .finishing, onCancel: nil)
                    .transition(.opacity)
            } else if flow.step == .finishing {
                SigningInView(provider: nil, finishing: true, onCancel: nil).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: flow.provider)
        .tkAlert(Binding(get: { email == nil ? flow.error : nil }, set: { if $0 == nil { flow.error = nil } }), title: "Couldn't sign in")
        .onChange(of: state.isLinked) { _, linked in if linked { email = nil } }
    }

    /// Apple's own Sign in with Apple button (App Review requires Apple's button, not a copy of
    /// its logo). On iOS it runs Apple's sheet itself and hands the credential to `SignInFlow`.
    /// The Mac signs in with Apple through the web (`oauth("apple")`), so there the same button
    /// is drawn under a plain button that starts that flow.
    @ViewBuilder
    private var appleButton: some View {
        let style: SignInWithAppleButton.Style = colorScheme == .dark ? .white : .black
        #if os(iOS)
        SignInWithAppleButton(.continue) { request in
            Haptics.tap()
            flow.prepareApple(request)
        } onCompletion: { result in
            let credential = AppleIDSheet.Credential(result)
            Task { await flow.completeApple(credential) }
        }
        .signInWithAppleButtonStyle(style)
        .frame(height: 50)
        .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
        // Rebuilt when the appearance flips, so the style follows it.
        .id(colorScheme)
        #else
        Button {
            Haptics.tap()
            Task { await flow.oauth("apple") }
        } label: {
            SignInWithAppleButton(.continue, onRequest: { _ in }, onCompletion: { _ in })
                .signInWithAppleButtonStyle(style)
                .frame(height: 50)
                .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .id(colorScheme)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Continue with Apple")
        #endif
    }

    private func feature(_ icon: String, tone: String, _ title: String, _ body: String) -> some View {
        let t = Tone.of(tone)
        return HStack(alignment: .top, spacing: 16) {
            TKIcon(TKIconLibrary.lucide(icon), size: 16)
                .font(TK.Font.headline)
                .foregroundStyle(t.fg)
                .frame(width: 40, height: 40)
                .background(t.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(TK.Font.headline).foregroundStyle(Theme.ink)
                Text(body).font(TK.Font.body).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension SignInFlow {
    /// A step after signing in that needs the person: the code, or the workspace.
    var needsMore: Bool {
        switch step {
        case .secondStep, .chooseWorkspace, .createWorkspace: return true
        default: return false
        }
    }
}

/// Google's sign-in button: their light and dark themes (white or #131314 fill, grey outline, the
/// full-colour G), same size as the app's other buttons.
struct GoogleButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        let dark = scheme == .dark
        configuration.label
            .font(TK.Font.headline)
            .padding(.horizontal, 24)
            .frame(minHeight: 50)
            .frame(maxWidth: .infinity)
            .background(dark ? Color(red: 0.075, green: 0.075, blue: 0.078) : .white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(dark ? Color(red: 0.557, green: 0.569, blue: 0.561) : Color(red: 0.455, green: 0.467, blue: 0.459), lineWidth: 1) }
            .foregroundStyle(dark ? Color(red: 0.89, green: 0.89, blue: 0.89) : Color(red: 0.122, green: 0.122, blue: 0.122))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? TK.Motion.pressScale : 1)
            .animation(TK.Motion.press(configuration.isPressed), value: configuration.isPressed)
    }
}

/// Signing in with Google or Apple: shown while their sheet is up (behind it) and while the app
/// finishes, instead of the web page.
struct SigningInView: View {
    /// "google" or "apple", or nil once it's only finishing.
    let provider: String?
    let finishing: Bool
    let onCancel: (() -> Void)?
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                // A slow breath while waiting; still under Reduce Motion (the spinner shows progress).
                BrandMark(size: 64)
                    .scaleEffect(reduceMotion ? 1 : pulse ? 1.04 : 0.96)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
                VStack(spacing: 8) {
                    Text(finishing ? "Signing you in" : provider == "apple" ? "Continuing with Apple" : "Continuing with Google")
                        .font(TK.Font.heading)
                        .foregroundStyle(Theme.ink)
                    Text(finishing ? "Setting up Taskeni on this \(Platform.deviceKind)…" : "Finish in the window that opens.")
                        .font(TK.Font.body)
                        .foregroundStyle(Theme.ink2)
                }
                TKSpinner(size: 20).foregroundStyle(TK.ink2)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            if let onCancel, !finishing {
                VStack {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .font(TK.Font.headline)
                        .foregroundStyle(Theme.ink2)
                        .frame(minHeight: 44)
                        .padding(.bottom, 24)
                }
            }
        }
        .onAppear { pulse = true }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The Taskeni mark on its yellow tile, as in the logo.
struct BrandMark: View {
    var size: CGFloat = 40
    var body: some View {
        Image("Mark")
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .foregroundStyle(Theme.inkFixed)
            .padding(size * 0.2)
            .frame(width: size, height: size)
            .background(Theme.brandYellow, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .accessibilityHidden(true)
    }
}
