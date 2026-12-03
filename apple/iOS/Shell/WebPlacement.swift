import SwiftUI
import UIKit
import WebKit

/// Where the one web view sits (docs/IOS_HYBRID_PLAN.md, "One web view, two jobs"). A screen that
/// shows a web page puts a `WebSlot` in its layout; the slot most recently on screen holds the web
/// view, and a slot that loses it keeps a still picture of the page so a navigation transition
/// never shows a blank screen. With no page on screen the web view waits in the parking slot
/// behind the native screens: still in the window, so WebKit keeps the engine running.
@MainActor
final class WebPlacement {
    static let shared = WebPlacement()

    private var stack: [WeakSlot] = []

    func attach(_ slot: WebSlotView, webView: WKWebView) {
        stack.removeAll { $0.slot == nil || $0.slot === slot }
        // The parking slot only takes the web view when nothing else wants it.
        if slot.isParking { stack.insert(WeakSlot(slot), at: 0) } else { stack.append(WeakSlot(slot)) }
        settle(webView)
    }

    func detach(_ slot: WebSlotView, webView: WKWebView) {
        stack.removeAll { $0.slot == nil || $0.slot === slot }
        settle(webView)
    }

    private func settle(_ webView: WKWebView) {
        guard let owner = stack.last(where: { $0.slot?.window != nil })?.slot else { return }
        guard webView.superview !== owner else { return }
        if let previous = webView.superview as? WebSlotView, !previous.isParking { previous.keepStill(of: webView) }
        owner.adopt(webView)
    }

    private final class WeakSlot {
        weak var slot: WebSlotView?
        init(_ slot: WebSlotView) { self.slot = slot }
    }
}

/// A place the web view can sit.
final class WebSlotView: UIView {
    let isParking: Bool
    private let webView: WKWebView
    private var still: UIView?

    init(webView: WKWebView, parking: Bool) {
        self.webView = webView
        self.isParking = parking
        super.init(frame: .zero)
        clipsToBounds = true
        // The parking slot never takes touches meant for the native screens above it.
        isUserInteractionEnabled = !parking
        accessibilityElementsHidden = parking
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { WebPlacement.shared.attach(self, webView: webView) } else { WebPlacement.shared.detach(self, webView: webView) }
    }

    #if DEBUG
    override func layoutSubviews() {
        super.layoutSubviews()
        ShellLog.shell.notice("SLOT \(self.isParking ? "parking" : "main") bounds \(self.bounds.width)x\(self.bounds.height) web \(self.webView.superview === self ? "here" : "away") win \(self.window?.bounds.width ?? -1)")
    }
    #endif

    func adopt(_ webView: WKWebView) {
        still?.removeFromSuperview()
        still = nil
        webView.frame = bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(webView)
    }

    /// The page as it last looked, while another screen has the web view.
    func keepStill(of webView: WKWebView) {
        guard still == nil, let snapshot = webView.snapshotView(afterScreenUpdates: false) else { return }
        snapshot.frame = bounds
        snapshot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(snapshot)
        still = snapshot
    }
}

/// SwiftUI's handle on a slot.
struct WebSlot: UIViewRepresentable {
    let webView: WKWebView
    var parking = false

    func makeUIView(context: Context) -> WebSlotView { WebSlotView(webView: webView, parking: parking) }
    func updateUIView(_ view: WebSlotView, context: Context) {}
}
