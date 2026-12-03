import SwiftUI
import TaskeniKit
import UIKit
import WebKit

/// The whole window. Signed in, the native frame (`AppFrame`: tabs or the iPad sidebar, native
/// lists, web pages under native bars; docs/IOS_HYBRID_PLAN.md). Until then (signing in, a new
/// account's onboarding) the web page itself, edge to edge when it covers the safe areas and inside
/// them until it does. The launch mark stays until the first page is up.
struct ShellView: View {
    @Bindable var web: WebController
    @Bindable var model: ShellModel

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            if model.engine.isReady {
                AppFrame(model: model, nav: model.nav)
                    .transition(.opacity)
            } else {
                WebSlot(webView: web.webView)
                    // The web view moves its own content above the keyboard.
                    .ignoresSafeArea(web.coversSafeArea ? .all : .keyboard)
            }
            // With the last session's lists restored, they show at once; the page starts behind them.
            if !web.hasLoadedOnce && !model.engine.isReady {
                if let error = web.loadError {
                    LoadErrorView(message: error) { web.reload() }
                        .transition(.opacity)
                } else {
                    LaunchCover()
                        .transition(.opacity)
                }
            }
            if web.signInPhase == .finishing {
                SigningInView()
                    .transition(.opacity)
            }
        }
        .animation(TKMotion.crossfade, value: web.hasLoadedOnce)
        .animation(TKMotion.crossfade, value: web.signInPhase)
        .animation(TKMotion.crossfade, value: web.loadError)
        .animation(TKMotion.crossfade, value: model.engine.isReady)
        .sheet(item: $web.safariURL) { url in
            SafariView(url: url).ignoresSafeArea()
        }
        .sheet(item: $web.shareURL) { url in
            ShareSheet(items: [url]).ignoresSafeArea()
        }
        .sheet(isPresented: $model.quickAddOpen) {
            QuickAddSheet(engine: model.engine)
        }
        .alert(String(localized: "Couldn't Sign In"), isPresented: Binding(get: { web.signInError != nil }, set: { if !$0 { web.signInError = nil } })) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: {
            Text(web.signInError ?? "")
        }
        .alert(model.notice?.title ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: {
            Text(model.notice?.message ?? "")
        }
        // Before the native frame, the page keeps its own Light/Dark setting (the status bar, alerts
        // and sheets follow it); the native frame follows the system, as other iOS apps do.
        .preferredColorScheme(model.engine.isReady ? nil : pageScheme)
    }

    /// Light or dark from the page's background (nil until the first page is up: the system's).
    private var pageScheme: ColorScheme? {
        guard let color = web.pageBackground else { return nil }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard color.resolvedColor(with: .current).getRed(&r, green: &g, blue: &b, alpha: &a), a > 0.5 else { return nil }
        return 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.5 ? .dark : .light
    }

    /// The page's own background behind the bars, so the status bar area matches the page.
    private var background: Color {
        if let color = web.pageBackground { return Color(uiColor: color) }
        return Color("Background")
    }
}

/// The same picture as the launch screen (UILaunchScreen), so launching shows no jump; a spinner
/// appears only if the first page takes a while.
private struct LaunchCover: View {
    @State private var slow = false

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            Image("LaunchMark")
                .accessibilityLabel(Text(verbatim: "Taskeni"))
            if slow {
                ProgressView()
                    .controlSize(.regular)
                    .padding(.top, 140)
                    .transition(.opacity)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(TKMotion.crossfade) { slow = true }
        }
        .accessibilityIdentifier("launchCover")
    }
}

/// The first page couldn't load (no connection on first launch, server down).
private struct LoadErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ZStack {
            Color("Background").ignoresSafeArea()
            ContentUnavailableView {
                Label(String(localized: "Can't Open Taskeni"), systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button(String(localized: "Try Again"), action: retry)
                    // Not .borderedProminent: its white label vanishes on the near-white dark-mode tint.
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        }
        .accessibilityIdentifier("loadError")
    }
}

/// Google or Apple said yes; the page is signing in.
private struct SigningInView: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            ProgressView(String(localized: "Signing In…"))
                .controlSize(.large)
        }
        .accessibilityIdentifier("signingIn")
    }
}

/// "Save to Files", AirDrop and the rest for a finished download.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
