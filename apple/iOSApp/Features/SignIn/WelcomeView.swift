import AuthenticationServices
import SwiftUI
import TaskeniKit

/// Signed out: the Taskeni mark, one line, and the ways in (Apple, Google, email). Everything
/// is native and driven by `SignInFlow`; no web page is involved.
struct WelcomeView: View {
    var state: AppState
    @State private var flow = SignInFlow()
    @State private var email: SignInEmailSheet.Mode?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var busyOverlay: Bool { flow.provider != nil || flow.step == .finishing }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 40)
                    hero
                    Spacer(minLength: 40)
                    actions
                        .frame(maxWidth: 420)
                    serverNote
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.background.ignoresSafeArea())
        .overlay { if busyOverlay { SignInProgress(provider: flow.provider) } }
        .motion(Motion.standard, value: busyOverlay)
        .disabled(flow.busy)
        .sheet(item: $email, onDismiss: { if !state.isLinked { flow.reset() } }) { mode in
            SignInEmailSheet(flow: flow, startAs: mode)
        }
        .sheet(isPresented: Binding(get: { email == nil && flow.needsMoreSteps }, set: { if !$0 { flow.reset() } })) {
            NavigationStack { SignInNextStep(flow: flow) }
        }
        .alert("Couldn't Sign In", isPresented: Binding(get: { email == nil && flow.error != nil }, set: { if !$0 { flow.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(flow.error ?? "")
        }
        .onChange(of: state.isLinked) { _, linked in if linked { email = nil } }
    }

    private var hero: some View {
        VStack(spacing: 18) {
            Image("Mark")
                .resizable()
                .scaledToFit()
                .frame(width: typeSize.isAccessibilitySize ? 64 : 84, height: typeSize.isAccessibilitySize ? 64 : 84)
                .accessibilityHidden(true)
            Text("Taskeni")
                .font(.bigTitle)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Your team's work, on one board everyone reads.")
                .font(.title3)
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 360)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("welcome.hero")
    }

    private var actions: some View {
        VStack(spacing: 12) {
            SignInWithAppleButton(.continue) { request in
                flow.prepareApple(request)
            } onCompletion: { result in
                Task { await flow.completeApple(AppleIDSheet.Credential(result)) }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 50)
            .clipShape(Capsule())
            .id(colorScheme)
            .accessibilityIdentifier("welcome.apple")

            Button {
                Task { await flow.oauth("google") }
            } label: {
                HStack(spacing: 10) {
                    Image("GoogleG").resizable().scaledToFit().frame(width: 18, height: 18).accessibilityHidden(true)
                    Text("Continue with Google")
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
            }
            // Bordered in ink: glass over the page's flat colour reads as a grey pill.
            .buttonStyle(.bordered)
            .tint(Palette.ink)
            .controlSize(.large)
            .buttonBorderShape(typeSize.isAccessibilitySize ? .roundedRectangle(radius: 20) : .capsule)
            .accessibilityIdentifier("welcome.google")

            Button { email = .signIn } label: {
                Label("Continue with Email", lucide: "mail")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            // Bordered in ink: glass over the page's flat colour reads as a grey pill.
            .buttonStyle(.bordered)
            .tint(Palette.ink)
            .controlSize(.large)
            .buttonBorderShape(typeSize.isAccessibilitySize ? .roundedRectangle(radius: 20) : .capsule)
            .accessibilityIdentifier("welcome.email")

            Button { email = .signUp } label: {
                Text("New to Taskeni? **Create an Account**")
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: Metrics.touch)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("welcome.signUp")
        }
    }

    @ViewBuilder
    private var serverNote: some View {
        if state.server.mode != .production {
            Text("Server: \(state.server.mode.label) (\(state.server.appURL.host() ?? ""))")
                .font(.footnote)
                .foregroundStyle(Palette.tertiary)
                .padding(.top, 8)
        }
    }
}

extension SignInFlow {
    /// The two-step code, or choosing or creating the workspace: another sheet after signing in.
    var needsMoreSteps: Bool {
        switch step {
        case .secondStep, .chooseWorkspace, .createWorkspace: true
        case .start, .finishing: false
        }
    }
}

/// "Continuing with Google" over the page while a system sheet is up or the device is linking.
private struct SignInProgress: View {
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
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            VStack(spacing: 16) {
                // The mark breathes while it waits; with Reduce Motion it holds still.
                if reduce {
                    mark
                } else {
                    mark.phaseAnimator([0.94, 1.06]) { view, scale in
                        view.scaleEffect(scale)
                    } animation: { _ in Motion.pulse }
                }
                Text(title).font(.headline).foregroundStyle(Palette.ink)
                Text(provider == nil ? "Setting up Taskeni on this \(Platform.deviceKind)…" : "Finish in the window that opens.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .multilineTextAlignment(.center)
                ProgressView()
            }
            .padding(32)
            .accessibilityElement(children: .combine)
        }
        .transition(.opacity)
    }

    private var mark: some View {
        Image("Mark")
            .resizable()
            .scaledToFit()
            .frame(width: 56, height: 56)
            .accessibilityHidden(true)
    }
}
