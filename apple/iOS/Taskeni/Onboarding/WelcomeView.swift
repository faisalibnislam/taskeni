import SwiftUI
import TaskeniKit

/// First run and signed-out state: what Taskeni is, and sign in / create account.
///
/// Google and Apple never show the web page: it loads out of sight (`start=google|apple`), hands
/// over to Google's or Apple's own sheet, and signs in while a native screen shows progress; the
/// link that follows switches the app to Home. Email opens the web page in a sheet.
struct WelcomeView: View {
    @Bindable var state: AppState
    @State private var auth: AuthMode?
    /// Google or Apple, running out of sight.
    @State private var quick: AuthMode?
    @State private var quickStarted = false
    @State private var errorText: String?
    @Environment(\.horizontalSizeClass) private var hSize
    private var web: WebController { WebHub.shared.auth }
    /// The sign-in web view is only made once Google or Apple is tapped: making a WKWebView takes
    /// a moment, and doing it while the welcome screen first draws left it blank on launch.
    private var quickPhase: WebController.SignInPhase { quick == nil ? .idle : web.signInPhase }
    private var quickLoadError: String? { quick == nil ? nil : web.loadError }

    enum AuthMode: String, Identifiable {
        case signIn, signUp, google, apple
        var id: String { rawValue }
        /// The web page to open. `start=google` / `start=apple`: the sign-in page starts that sign-in
        /// straight away (Apple's in the app's own sheet, see `AppleSignIn`).
        func url(_ server: ServerConfig) -> URL {
            let page = server.appURL(path: self == .signUp ? "/signup" : "/signin")
            guard self == .google || self == .apple, var c = URLComponents(url: page, resolvingAgainstBaseURL: false) else { return page }
            c.queryItems = [URLQueryItem(name: "start", value: rawValue)]
            return c.url ?? page
        }
        var title: String { self == .signUp ? "Create account" : "Sign in" }
        var placeholder: String {
            switch self {
            case .signIn: "Opening sign in…"
            case .signUp: "Opening sign up…"
            case .google: "Opening Google…"
            case .apple: "Opening Sign in with Apple…"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 12) {
                    BrandMark(size: 44)
                    Text("Taskeni").font(.title2.weight(.bold)).foregroundStyle(Theme.ink)
                }
                Text("Your team's work, on one board everyone reads.")
                    .font(.display(hSize == .regular ? 52 : 38))
                    .tracking(-1)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 18) {
                    feature("sun.max", tone: "peach", "Your day at a glance", "What's overdue, due today, and coming up, across every board.")
                    feature("plus.circle", tone: "green", "Add tasks in a second", "Type “Write brief fri 3pm !high” and it's done. Works offline too.")
                    feature("square.grid.2x2", tone: "blue", "Every board, every view", "Board, List, Calendar, Timeline and Table, live with your team.")
                    feature("bell.badge", tone: "peach", "Never miss a mention", "Assignments, comments and reminders as notifications and widgets.")
                }
                if state.server.mode != .production {
                    Label("Server: \(state.server.mode.label) (\(state.server.appURL.host ?? ""))", systemImage: "server.rack")
                        .font(.caption)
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
            VStack(spacing: 10) {
                Button { startQuick(.apple) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "apple.logo").font(.body.weight(.semibold)).accessibilityHidden(true)
                        Text("Continue with Apple")
                    }
                }
                .buttonStyle(AppleButtonStyle())
                Button { startQuick(.google) } label: {
                    HStack(spacing: 10) {
                        Image("GoogleG").resizable().scaledToFit().frame(width: 18, height: 18).accessibilityHidden(true)
                        Text("Continue with Google")
                    }
                }
                .buttonStyle(GoogleButtonStyle())
                Button { auth = .signIn } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "envelope").font(.body.weight(.semibold)).accessibilityHidden(true)
                        Text("Continue with email")
                    }
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                Button { auth = .signUp } label: {
                    (Text("New to Taskeni? ").foregroundStyle(Theme.ink2) + Text("Create an account").foregroundStyle(Theme.ink).fontWeight(.semibold))
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background(Theme.background.opacity(0.94).ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
        }
        .sheet(item: $auth) { mode in
            AuthSheet(state: state, mode: mode)
                .interactiveDismissDisabled(false)
        }
        // The sign-in page for Google and Apple, out of sight but in the window (its sheets need one).
        .background {
            if quick != nil {
                WebViewHost(webView: web.webView).frame(width: 2, height: 2).opacity(0.01).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .overlay {
            if let quick {
                SigningInView(provider: quick, finishing: web.signInPhase == .finishing) { endQuick(error: nil) }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: quick)
        .onChange(of: quickPhase) { _, phase in
            guard quick != nil else { return }
            if phase != .idle { quickStarted = true } else if quickStarted { endQuick(error: web.signInError) }
        }
        .onChange(of: quickLoadError) { _, error in
            if quick != nil, let error { endQuick(error: error) }
        }
        .alert("Couldn't sign in", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func startQuick(_ mode: AuthMode) {
        Haptics.tap()
        quickStarted = false
        quick = mode
        web.signInError = nil
        web.load(mode.url(state.server))
        // If neither Google's nor Apple's sheet appears (the page didn't load), don't wait forever.
        Task {
            try? await Task.sleep(for: .seconds(20))
            if quick == mode && !quickStarted { endQuick(error: "Couldn't reach Taskeni. Check your connection and try again.") }
        }
    }

    private func endQuick(error: String?) {
        quick = nil
        quickStarted = false
        if let error, !state.isLinked { errorText = error }
    }

    private func feature(_ icon: String, tone: String, _ title: String, _ body: String) -> some View {
        let t = Tone.of(tone)
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(t.fg)
                .frame(width: 40, height: 40)
                .background(t.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(body).font(.subheadline).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The web app's sign-in or sign-up page. After signing in, the web app links this device by itself;
/// the link closes this sheet and the native app takes over.
struct AuthSheet: View {
    @Bindable var state: AppState
    let mode: WelcomeView.AuthMode
    @Environment(\.dismiss) private var dismiss
    private var controller: WebController { WebHub.shared.auth }

    var body: some View {
        NavigationStack {
            WebContainer(controller: controller, placeholder: mode.placeholder)
                .ignoresSafeArea(.container, edges: .bottom)
                .overlay {
                    // Google or Apple said yes: the page signs in and links out of sight.
                    if controller.signInPhase == .finishing {
                        SigningInView(provider: nil, finishing: true, onCancel: nil).transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: controller.signInPhase)
                .navigationTitle(mode.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button { controller.send(.requestLink) } label: { Label("Connect this device", systemImage: "link") }
                            Button { controller.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
                        } label: { Label("More", systemImage: "ellipsis") }
                    }
                }
        }
        .onAppear { controller.load(mode.url(state.server)) }
        .onChange(of: state.isLinked) { _, linked in if linked { dismiss() } }
    }
}

/// Google's sign-in button: their light and dark themes (white or #131314 fill, grey outline, the
/// full-colour G), same size as the app's other buttons.
struct GoogleButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        let dark = scheme == .dark
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .frame(maxWidth: .infinity)
            .background(dark ? Color(red: 0.075, green: 0.075, blue: 0.078) : .white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(dark ? Color(red: 0.557, green: 0.569, blue: 0.561) : Color(red: 0.455, green: 0.467, blue: 0.459), lineWidth: 1))
            .foregroundStyle(dark ? Color(red: 0.89, green: 0.89, blue: 0.89) : Color(red: 0.122, green: 0.122, blue: 0.122))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Apple's sign-in button: black with white text (white with black text in dark mode), the same
/// size as the app's other buttons.
struct AppleButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        let dark = scheme == .dark
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .frame(maxWidth: .infinity)
            .background(dark ? Color.white : Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(dark ? Color.black : Color.white)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Signing in with Google or Apple: shown while their sheet is up (behind it) and while the app
/// finishes, instead of the web page.
struct SigningInView: View {
    /// Google or Apple, or nil for "whichever" (the email sheet's own Google/Apple buttons).
    let provider: WelcomeView.AuthMode?
    let finishing: Bool
    let onCancel: (() -> Void)?
    @State private var pulse = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 22) {
                BrandMark(size: 64)
                    .scaleEffect(pulse ? 1.04 : 0.96)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
                VStack(spacing: 6) {
                    Text(finishing ? "Signing you in" : provider == .apple ? "Continuing with Apple" : "Continuing with Google")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(finishing ? "Setting up Taskeni on this \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")…" : "Finish in the window that opens.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)
                }
                ProgressView().controlSize(.regular).tint(Theme.ink2)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            if let onCancel, !finishing {
                VStack {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .font(.body.weight(.medium))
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
