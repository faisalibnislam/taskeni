import SwiftUI
import TaskeniKit

/// First run and signed-out state: what Taskeni is, and sign in / create account.
struct WelcomeView: View {
    @Bindable var state: AppState
    @State private var auth: AuthMode?
    @Environment(\.horizontalSizeClass) private var hSize

    enum AuthMode: String, Identifiable {
        case signIn = "/signin", signUp = "/signup"
        var id: String { rawValue }
        var title: String { self == .signIn ? "Sign in" : "Create account" }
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

/// The web app's sign-in or sign-up page. After signing in, the web app asks to connect this
/// device (Allow); the link closes this sheet and the native app takes over.
struct AuthSheet: View {
    @Bindable var state: AppState
    let mode: WelcomeView.AuthMode
    @Environment(\.dismiss) private var dismiss
    private var controller: WebController { WebHub.shared.auth }

    var body: some View {
        NavigationStack {
            WebContainer(controller: controller, placeholder: mode == .signIn ? "Opening sign in…" : "Opening sign up…")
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
        .onAppear { controller.load(state.server.appURL(path: mode.rawValue)) }
        .onChange(of: state.isLinked) { _, linked in if linked { dismiss() } }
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
