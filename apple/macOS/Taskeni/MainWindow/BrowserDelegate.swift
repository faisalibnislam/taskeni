import AppKit
import TaskeniKit
import UniformTypeIdentifiers
import WebKit

/// Navigation policy, JavaScript panels, file uploads and downloads for the main web view.
@MainActor
final class BrowserDelegate: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    weak var webView: WKWebView?
    /// A main-frame page load committed / finished (the window tracks whether the page handles the Mac shell).
    var onCommit: (@MainActor () -> Void)?
    var onFinish: (@MainActor () -> Void)?
    /// Opens a new tab for `window.open` / `target=_blank` and returns its web view (created with
    /// WebKit's configuration, so WebKit loads the page into it).
    var openNewTab: (@MainActor (WKWebViewConfiguration) -> WKWebView?)?
    private let model: AppModel
    /// Where each download is being written.
    private var destinations: [ObjectIdentifier: URL] = [:]

    init(model: AppModel) {
        self.model = model
    }

    // MARK: navigation

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        if action.shouldPerformDownload { return (.download, preferences) }
        guard let url = action.request.url else { return (.cancel, preferences) }
        let scheme = url.scheme?.lowercased() ?? ""

        // mailto:, tel:, facetime:, x-apple… — hand to the system.
        if !["http", "https", "about", "blob", "data", "javascript", "file"].contains(scheme) {
            NSWorkspace.shared.open(url)
            return (.cancel, preferences)
        }

        let isMainFrame = action.targetFrame?.isMainFrame ?? true
        // "Continue with Google" (and any other OAuth provider): run it in a system sign-in sheet.
        // The backend counts as "internal" (it's the API host), so check the path, not the host.
        if isMainFrame && OAuthSignIn.isOAuthStart(url) && !model.server.isAppOrigin(url) {
            OAuthSignIn.start(url, in: webView, appURL: model.server.appURL)
            return (.cancel, preferences)
        }
        if isMainFrame && !model.server.isInternal(url) {
            // External link: default browser.
            NSWorkspace.shared.open(url)
            return (.cancel, preferences)
        }
        // ⌘-click / middle-click on an in-app link: keep it in this window.
        return (.allow, preferences)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if !response.canShowMIMEType { return .download }
        if let http = response.response as? HTTPURLResponse,
           let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
           disposition.lowercased().hasPrefix("attachment") {
            return .download
        }
        return .allow
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        onCommit?()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onFinish?()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showLoadError(error, in: webView)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    private func showLoadError(_ error: Error, in webView: WKWebView) {
        let ns = error as NSError
        // Cancelled navigations (e.g. we sent a link to the browser) and frame-load interruptions aren't errors.
        if ns.code == NSURLErrorCancelled || (ns.domain == "WebKitErrorDomain" && ns.code == 102) { return }
        let message = ns.code == NSURLErrorNotConnectedToInternet || ns.code == NSURLErrorCannotConnectToHost || ns.code == NSURLErrorCannotFindHost
            ? "Taskeni can't be reached. Check your connection" + (model.server.mode == .production ? "." : ", and that the local dev server is running at \(model.server.appURL.absoluteString).")
            : ns.localizedDescription
        let html = """
        <!doctype html><meta charset="utf-8"><meta name="color-scheme" content="light dark">
        <style>
          :root { color-scheme: light dark; --bg:#EEF0EE; --fg:#1E2120; --muted:#4F5652; --btn:#1E2120; --on-btn:#FFFFFF }
          @media (prefers-color-scheme: dark) { :root { --bg:#121514; --fg:#EEF2EF; --muted:#BFC6C1; --btn:#EEF2EF; --on-btn:#121514 } }
          body { background:var(--bg); color:var(--fg); font: 15px -apple-system, system-ui; display:grid; place-items:center; height:100vh; margin:0 }
          div { max-width: 420px; text-align:center; padding: 24px }
          h1 { font-size: 20px; margin: 0 0 8px }
          p { color: var(--muted); line-height: 1.5 }
          button { background: var(--btn); color: var(--on-btn); border:0; border-radius: 10px; padding: 9px 16px; font: 600 14px -apple-system; cursor:pointer }
        </style>
        <div><h1>Couldn't open Taskeni</h1><p>\(message.replacingOccurrences(of: "<", with: "&lt;"))</p>
        <button onclick="location.href=\(String(reflecting: model.server.appURL.absoluteString))">Try again</button></div>
        <script>
          // No title bar over this page: drag the window from anywhere but the button.
          addEventListener('mousedown', (e) => {
            const h = window.webkit && webkit.messageHandlers && webkit.messageHandlers.taskeni;
            if (!h || e.button !== 0 || e.ctrlKey || e.target.closest('button')) return;
            e.preventDefault();
            h.postMessage({ type: e.detail === 2 ? 'titlebarDoubleClick' : 'windowDrag' });
          });
        </script>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    // MARK: windows & panels

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // target=_blank / window.open: in-app pages open in a new tab; everything else in the browser.
        if let url = action.request.url {
            if model.server.isInternal(url) && url.scheme?.hasPrefix("http") == true {
                if let tab = openNewTab?(configuration) { return tab }
                webView.load(URLRequest(url: url))
            } else if url.scheme != "about" {
                NSWorkspace.shared.open(url)
            }
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        await present(alert, in: webView)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        return await present(alert, in: webView) == .alertFirstButtonReturn
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        let alert = NSAlert()
        alert.messageText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        return await present(alert, in: webView) == .alertFirstButtonReturn ? field.stringValue : nil
    }

    @discardableResult
    private func present(_ alert: NSAlert, in webView: WKWebView) async -> NSApplication.ModalResponse {
        guard let window = webView.window else { return alert.runModal() }
        return await alert.beginSheetModal(for: window)
    }

    /// <input type="file">: attachments, CSV import.
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        panel.resolvesAliases = true
        panel.prompt = "Upload"
        guard let window = webView.window else { return panel.runModal() == .OK ? panel.urls : nil }
        let response = await panel.beginSheetModal(for: window)
        return response == .OK ? panel.urls : nil
    }

    // MARK: WKDownloadDelegate — exports and attachments go to ~/Downloads

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        let url = Self.uniqueURL(in: folder, for: suggestedFilename.isEmpty ? "Taskeni download" : suggestedFilename)
        destinations[ObjectIdentifier(download)] = url
        return url
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let url = destinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
        Notifier.shared.post(.download, title: "Downloaded \(url.lastPathComponent)", body: "Saved to your Downloads folder. Click to show it in Finder.", file: url)
        // Bounce the Downloads stack in the Dock.
        DistributedNotificationCenter.default().post(name: .init("com.apple.DownloadFileFinished"), object: url.path)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let url = destinations.removeValue(forKey: ObjectIdentifier(download))
        Notifier.shared.post(.error, title: "Download failed", body: (url?.lastPathComponent).map { "\($0): \(error.localizedDescription)" } ?? error.localizedDescription)
    }

    static func uniqueURL(in folder: URL, for name: String) -> URL {
        let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        var candidate = folder.appendingPathComponent(safe)
        let base = (safe as NSString).deletingPathExtension
        let ext = (safe as NSString).pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }
}
