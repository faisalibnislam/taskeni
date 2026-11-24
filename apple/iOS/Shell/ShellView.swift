import SwiftUI
import TaskeniKit
import UIKit
import WebKit

/// The whole window: the web app, edge to edge when the page covers the safe areas itself and
/// inside them until it does, so nothing sits under the status bar, the home indicator, the
/// camera or an iPhone Duo's fold. The launch mark stays until the first page is up.
struct ShellView: View {
    @Bindable var web: WebController
    @Bindable var model: ShellModel

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            WebViewHost(webView: web.webView)
                // The web view moves its own content above the keyboard.
                .ignoresSafeArea(web.coversSafeArea ? .all : .keyboard)
            if !web.hasLoadedOnce {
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
        .animation(.smooth, value: web.hasLoadedOnce)
        .animation(.smooth, value: web.signInPhase)
        .animation(.smooth, value: web.loadError)
        .sheet(item: $web.safariURL) { url in
            SafariView(url: url).ignoresSafeArea()
        }
        .sheet(item: $web.shareURL) { url in
            ShareSheet(items: [url]).ignoresSafeArea()
        }
        .alert(String(localized: "Couldn't Sign In"), isPresented: Binding(get: { web.signInError != nil }, set: { if !$0 { web.signInError = nil } })) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: {
            Text(web.signInError ?? "")
        }
        .alert(model.notice ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button(String(localized: "OK"), role: .cancel) {}
        }
    }

    /// The page's own background behind the bars, so the status bar area matches the page.
    private var background: Color {
        if let color = web.pageBackground { return Color(uiColor: color) }
        return Color("Background")
    }
}

/// The WKWebView, placed by SwiftUI (it is created once and kept by `WebController`).
struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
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
            withAnimation(.smooth) { slow = true }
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
