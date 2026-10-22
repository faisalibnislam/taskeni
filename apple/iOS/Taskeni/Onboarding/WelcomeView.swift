import SwiftUI
import TaskeniKit

/// First run and signed-out state: what Taskeni is, and sign in / create account.
struct WelcomeView: View {
    @Bindable var state: AppState
    @State private var auth: AuthMode?
    @Environment(\.horizontalSizeClass) private var hSize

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
        GeometryReader { geo in
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HStack(spacing: 12) {
                        BrandMark(size: 52)
                        Text("Taskeni").font(.title.weight(.bold)).foregroundStyle(Theme.ink)
                    }
                    Text("Your team's work, on one board everyone reads.")
                        .font(.display(hSize == .regular ? 52 : 40))
                        .tracking(-1)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 16) {
                        feature("sun.max", tone: "peach", "Your day at a glance", "What's overdue, due today, and coming up, across every board.")
                        feature("plus.circle", tone: "green", "Add tasks in a second", "Type “Write brief fri 3pm !high” and it's done. Works offline too.")
                        feature("square.grid.2x2", tone: "blue", "Every board, every view", "Board, List, Table, Calendar and Timeline, with your team in real time.")
                        feature("bell.badge", tone: "peach", "Never miss a mention", "Assignments, comments and reminders as notifications and widgets.")
                    }
                    VStack(spacing: 12) {
                        Button { auth = .google } label: {
                            HStack(spacing: 10) {
                                Image("GoogleG").resizable().scaledToFit().frame(width: 18, height: 18).accessibilityHidden(true)
                                Text("Continue with Google")
                            }
                        }
                        .buttonStyle(GoogleButtonStyle())
                        Button { auth = .apple } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "apple.logo").font(.body.weight(.semibold)).accessibilityHidden(true)
                                Text("Continue with Apple")
                            }
                        }
                        .buttonStyle(AppleButtonStyle())
                        Button("Create a free account") { auth = .signUp }
                            .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                        Button("Sign in") { auth = .signIn }
                            .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    }
                    .padding(.top, 6)
                    Text("Free for teams of up to 10. Your data stays yours, and you can export it any time.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink3)
                    if state.server.mode != .production {
                        Label("Server: \(state.server.mode.label) (\(state.server.appURL.host ?? ""))", systemImage: "server.rack")
                            .font(.caption)
                            .foregroundStyle(Theme.ink3)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 32)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: hSize == .regular ? .center : .top)
            }
        }
        }
        .sheet(item: $auth) { mode in
            AuthSheet(state: state, mode: mode)
                .interactiveDismissDisabled(false)
        }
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
