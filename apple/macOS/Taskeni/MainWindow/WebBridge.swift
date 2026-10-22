import AppKit
import TaskeniKit
import WebKit

/// Receives `window.webkit.messageHandlers.taskeni.postMessage(…)` from every main window (they
/// share one user content controller) and routes window messages to the window that sent them.
/// Account messages are accepted only from main-frame pages on the configured web app origin;
/// `windowDrag` / `titlebarDoubleClick` only move or zoom the sender's own window, so any main-frame
/// page may send them (the app's own "Couldn't open Taskeni" page does).
@MainActor
final class WebBridge: NSObject, WKScriptMessageHandler {
    private let model: AppModel
    weak var windows: WindowManager?

    init(model: AppModel) {
        self.model = model
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == NativeBridge.handlerName, message.frameInfo.isMainFrame,
              let msg = BridgeMessage(body: message.body) else { return }
        let sender = windows?.controller(for: message.webView)

        switch msg {
        case .windowDrag:
            sender?.pageWantsWindowDrag()
            return
        case .titlebarDoubleClick:
            sender?.pageWantsDoubleClickAction()
            return
        default:
            break
        }

        let origin = message.frameInfo.securityOrigin
        var comps = URLComponents()
        comps.scheme = origin.protocol
        comps.host = origin.host
        if origin.port != 0 { comps.port = origin.port }
        guard let pageURL = comps.url, model.server.isAppOrigin(pageURL) else { return }

        switch msg {
        case .link(let link):
            model.link(link, from: pageURL)
            windows?.installUserScripts()
        case .unlinked:
            Task {
                await model.unlink(revoke: false)
                windows?.installUserScripts()
            }
        case .timerStarted(let info):
            model.timer = info
        case .timerStopped(let key):
            if key == nil || key == model.timer?.taskKey { model.timer = nil }
        case .badge(let count):
            model.badgeCount = count
        case .boards(_, let boards):
            sender?.pageListedBoards(boards)
        case .shell(let version):
            sender?.pageHandlesShell(version: version)
        case .windowDrag, .titlebarDoubleClick:
            break
        case .appleSignIn, .authError:
            break // iPhone/iPad only; on the Mac, Apple sign-in runs in the default browser (OAuthSignIn).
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
