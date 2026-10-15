import SwiftUI
import TaskeniKit
import WebKit

/// The app's web views, created once and reused: one embedded view for boards (switching boards
/// is an in-app navigation, not a page load), one for sign-in, one full web app for everything
/// without a native screen. All share the same website data store, so one sign-in covers them.
@MainActor
final class WebHub {
    static let shared = WebHub()
    private(set) lazy var boards = WebController(state: .shared, embed: true)
    private(set) lazy var auth = WebController(state: .shared, embed: true)
    private(set) lazy var full = WebController(state: .shared, embed: false)
}

/// Hosts a WebController: progress bar, first-load placeholder, error banner, Safari and share sheets.
struct WebContainer: View {
    let controller: WebController
    var placeholder: String = "Opening Taskeni…"

    var body: some View {
        @Bindable var c = controller
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()
            WebViewHost(webView: controller.webView)
                .opacity(controller.hasLoadedOnce ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: controller.hasLoadedOnce)
            if !controller.hasLoadedOnce && controller.loadError == nil {
                VStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    Text(placeholder).font(.subheadline).foregroundStyle(Theme.ink2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if controller.isLoading && controller.hasLoadedOnce && controller.progress < 1 {
                ProgressView(value: controller.progress)
                    .progressViewStyle(.linear)
                    .tint(Theme.ink)
                    .accessibilityLabel("Loading")
            }
            if let error = controller.loadError {
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark").accessibilityHidden(true)
                        Text(error).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("Retry") { controller.reload() }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.action)
                            .foregroundStyle(Theme.onAction)
                    }
                    .padding(14)
                    .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    .padding()
                }
            }
        }
        .sheet(item: $c.safariURL) { url in SafariView(url: url).ignoresSafeArea() }
        .sheet(item: $c.shareURL) { url in ShareSheet(items: [url]) }
    }
}

struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> UIView {
        // A container, so the shared web view can move between screens without SwiftUI owning it.
        let v = UIView()
        v.backgroundColor = .clear
        attach(to: v)
        return v
    }
    func updateUIView(_ view: UIView, context: Context) {
        if webView.superview !== view { attach(to: view) }
    }
    private func attach(to v: UIView) {
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            webView.topAnchor.constraint(equalTo: v.topAnchor),
            webView.bottomAnchor.constraint(equalTo: v.bottomAnchor),
        ])
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// The full web app in a sheet: settings, members, automations, and anything else without a native screen.
struct FullWebAppSheet: View {
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss
    private var controller: WebController { WebHub.shared.full }

    var body: some View {
        NavigationStack {
            WebContainer(controller: controller)
                .ignoresSafeArea(.container, edges: .bottom)
                .navigationTitle(controller.title.isEmpty ? "Taskeni" : controller.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                    ToolbarItemGroup(placement: .primaryAction) {
                        if controller.canGoBack {
                            Button { controller.goBack() } label: { Label("Back", systemImage: "chevron.backward") }
                        }
                        Button { controller.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
                    }
                }
        }
        .onAppear { controller.load(state.fullWebURL ?? state.server.appURL) }
    }
}
