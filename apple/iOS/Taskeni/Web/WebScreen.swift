import SwiftUI
import TaskeniKit
import WebKit

/// The app's one web view: signing in (Google and Apple go through the web app's sign-in page).
/// Everything else is native.
@MainActor
final class WebHub {
    static let shared = WebHub()
    private(set) lazy var auth = WebController(state: .shared, embed: true)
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
