#if DEBUG
import AppKit
import SwiftUI

/// Debug only: `--welcome-preview` (or `--welcome-step code|workspaces|create|finishing`) with
/// `--demo-data` shows the signed-out welcome page in a window of its own, with sample data and
/// nothing sent, for screenshots and UI tests. Sample-data runs are signed in, so the main
/// window never shows it; the main windows are hidden while the preview is up.
@MainActor
enum WelcomePreview {
    private static var window: NSWindow?

    static func showIfAsked() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--welcome-preview") || args.contains("--welcome-step") else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 780),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = String(localized: "Welcome to Taskeni")
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: WelcomeView(state: .shared)
                .modifier(PreviewTypeSize())
                .tint(Palette.accent))
            w.center()
            w.identifier = NSUserInterfaceItemIdentifier("welcome.preview")
            window = w
            w.makeKeyAndOrderFront(nil)
            NSApp.activate()
            // The main window can open after this one (the delegate's launch fallback); keep it
            // out of the way for the first seconds.
            for _ in 0..<10 {
                MacAppDelegate.shared?.mainWindows.forEach { $0.orderOut(nil) }
                w.makeKeyAndOrderFront(nil)
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }
}

/// `--type-size <size>` for the preview window (the main window applies its own).
private struct PreviewTypeSize: ViewModifier {
    func body(content: Content) -> some View {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--type-size"), i + 1 < args.count {
            let sizes: [String: DynamicTypeSize] = ["large": .large, "xLarge": .xLarge, "xxLarge": .xxLarge, "xxxLarge": .xxxLarge,
                                                    "accessibility1": .accessibility1, "accessibility3": .accessibility3, "accessibility5": .accessibility5]
            content.dynamicTypeSize(sizes[args[i + 1]] ?? .large)
        } else {
            content
        }
    }
}
#endif
