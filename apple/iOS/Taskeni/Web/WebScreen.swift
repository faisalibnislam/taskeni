import SwiftUI
import TaskeniKit
import WebKit

/// Boards tab: the Taskeni web app.
struct WebScreen: View {
    @Bindable var state: AppState
    @State private var controller: WebController?

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()
            if let controller {
                WebViewHost(webView: controller.webView)
                    .ignoresSafeArea(.container, edges: .bottom)
                    .accessibilityLabel("Taskeni web app")
                if controller.isLoading && controller.progress < 1 {
                    ProgressView(value: controller.progress)
                        .progressViewStyle(.linear)
                        .tint(Theme.yellow)
                        .accessibilityLabel("Loading")
                }
                VStack(spacing: 8) {
                    Spacer()
                    if let error = controller.loadError {
                        banner(icon: "wifi.exclamationmark", text: error, action: "Retry") { controller.reload() }
                    } else if !state.isLinked && !controller.isLoading {
                        banner(icon: "link", text: "Link this device to use Today, Quick add, widgets and notifications.", action: "Link") {
                            controller.send(.requestLink)
                        }
                    }
                }
                .padding()
            }
        }
        .onAppear {
            if controller == nil { controller = WebController(state: state) }
            controller?.syncWithState()
        }
        .onChange(of: state.webRevision) { _, _ in controller?.syncWithState() }
        .onChange(of: state.pendingWebURL) { _, _ in controller?.syncWithState() }
        .sheet(item: Binding(get: { controller?.safariURL }, set: { controller?.safariURL = $0 })) { url in
            SafariView(url: url).ignoresSafeArea()
        }
        .sheet(item: Binding(get: { controller?.shareURL }, set: { controller?.shareURL = $0 })) { url in
            ShareSheet(items: [url])
        }
    }

    private func banner(icon: String, text: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(action, action: perform)
                .buttonStyle(.borderedProminent)
                .tint(Theme.yellow)
                .foregroundStyle(Theme.inkFixed)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

private struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
