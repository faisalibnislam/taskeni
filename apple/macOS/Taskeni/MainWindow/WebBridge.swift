import AppKit
import TaskeniKit
import WebKit

/// Receives `window.webkit.messageHandlers.taskeni.postMessage(…)` from the web app.
/// Only main-frame messages from the configured web app origin are accepted.
@MainActor
final class WebBridge: NSObject, WKScriptMessageHandler {
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == NativeBridge.handlerName, message.frameInfo.isMainFrame else { return }
        let origin = message.frameInfo.securityOrigin
        var comps = URLComponents()
        comps.scheme = origin.protocol
        comps.host = origin.host
        if origin.port != 0 { comps.port = origin.port }
        guard let pageURL = comps.url, model.server.isAppOrigin(pageURL) else { return }
        guard let msg = BridgeMessage(body: message.body) else { return }
        switch msg {
        case .link(let link):
            model.link(link, from: pageURL)
            (NSApp.delegate as? AppDelegate)?.mainWindow.installUserScripts()
        case .unlinked:
            Task {
                await model.unlink(revoke: false)
                (NSApp.delegate as? AppDelegate)?.mainWindow.installUserScripts()
            }
        case .timerStarted(let info):
            model.timer = info
        case .timerStopped(let key):
            if key == nil || key == model.timer?.taskKey { model.timer = nil }
        case .badge(let count):
            model.badgeCount = count
        }
    }
}

/// WKUserContentController retains its handlers; this breaks the cycle.
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: (any WKScriptMessageHandler)?
    init(_ target: any WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}
