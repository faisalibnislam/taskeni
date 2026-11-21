import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

#if os(iOS)
typealias PlatformWindow = UIWindow
#else
typealias PlatformWindow = NSWindow
#endif

/// Tracks the pointer over a view (iPad with a trackpad or mouse) for the web's hover fills.
struct TKHover<Content: View>: View {
    @ViewBuilder let content: (_ hovered: Bool) -> Content
    @State private var hovered = false
    var body: some View {
        // Hover fills fade in and out (colour only, so also with Reduce Motion).
        content(hovered).onHover { on in withAnimation(TKMotion.fast) { hovered = on } }
    }
}

extension View {
    /// Opens a view's actions menu: press and hold, or right-click with a trackpad or mouse on iPad.
    /// A button underneath still gets the tap that ends a hold; it should ignore it while its menu is open.
    func onMenuGesture(minimumDuration: Double = 0.45, perform action: @escaping () -> Void) -> some View {
        #if os(iOS)
        simultaneousGesture(LongPressGesture(minimumDuration: minimumDuration).onEnded { _ in
            Haptics.tap()
            action()
        })
        .gesture(SecondaryClick(action: action))
        #else
        self
        #endif
    }
}

#if os(iOS)
/// A right-click (secondary button) from a pointer; touches don't trigger it.
private struct SecondaryClick: UIGestureRecognizerRepresentable {
    let action: () -> Void

    /// Never holds up taps, long presses or scrolling: it only ever ends on a secondary click.
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { touch.type == .indirectPointer }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let tap = UITapGestureRecognizer()
        tap.buttonMaskRequired = .secondary
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        return tap
    }
    func handleUIGestureRecognizerAction(_ recognizer: UITapGestureRecognizer, context: Context) {
        if recognizer.state == .ended { action() }
    }
}
#endif

/// The few app-level things the shared screens need from UIKit (iPhone/iPad) or AppKit (Mac).
extension PlatformImage {
    /// JPEG data for uploads (profile and workspace pictures).
    func jpeg(_ quality: CGFloat) -> Data? {
        #if os(iOS)
        jpegData(compressionQuality: quality)
        #else
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
        #endif
    }

    /// The image drawn into a square of `side` points, cropped to fill.
    func squareCropped(_ side: CGFloat) -> PlatformImage {
        let scale = max(side / size.width, side / size.height)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        let rect = CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height)
        #if os(iOS)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in draw(in: rect) }
        #else
        let out = NSImage(size: NSSize(width: side, height: side))
        out.lockFocus()
        draw(in: rect)
        out.unlockFocus()
        return out
        #endif
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    static func copy(_ url: URL) {
        #if os(iOS)
        UIPasteboard.general.url = url
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([url as NSURL])
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        #endif
    }
}

@MainActor
enum Platform {
    /// Opens a link in the default browser or its app.
    static func open(_ url: URL) {
        #if os(iOS)
        UIApplication.shared.open(url)
        #else
        NSWorkspace.shared.open(url)
        #endif
    }

    /// "Priya's iPhone", "Priya's MacBook Pro": names the device in Settings › API and agents.
    static var deviceName: String {
        #if os(iOS)
        UIDevice.current.name
        #else
        Host.current().localizedName ?? "Mac"
        #endif
    }

    /// Round or square buttons that sit in the toolbar (the account photo, the Keni AI tile).
    static var toolbarTileSize: CGFloat {
        #if os(iOS)
        36
        #else
        24
        #endif
    }

    /// "iPhone", "iPad" or "Mac", for copy like "On this iPhone".
    static var deviceKind: String {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        #else
        "Mac"
        #endif
    }

    static var settingsAppName: String {
        #if os(iOS)
        "iOS Settings"
        #else
        "System Settings"
        #endif
    }

    static func openNotificationSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
        #else
        let id = Bundle.main.bundleIdentifier ?? "app.taskeni.mac"
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") { NSWorkspace.shared.open(url) }
        #endif
    }

    /// The window to anchor system sheets (sign-in) to.
    static func keyWindow() -> PlatformWindow {
        #if os(iOS)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) { return key }
        guard let scene = scenes.first else { preconditionFailure("No window scene for the sign-in sheet") }
        return UIWindow(windowScene: scene)
        #else
        NSApp.keyWindow ?? NSApp.windows.first ?? NSWindow()
        #endif
    }

    static var platform: String {
        #if os(iOS)
        "ios"
        #else
        "macos"
        #endif
    }

    /// VoiceOver announcement.
    static func announce(_ text: String) {
        #if os(iOS)
        UIAccessibility.post(notification: .announcement, argument: text)
        #else
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        #endif
    }
}

// MARK: - iPhone/iPad-only modifiers, as no-ops on the Mac

enum KeyboardKind { case email, number, url, plain }

extension View {
    /// Inline navigation titles on iPhone/iPad; the Mac has no large titles.
    func inlineTitle() -> some View {
        #if os(iOS)
        toolbarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    func largeTitle() -> some View {
        #if os(iOS)
        toolbarTitleDisplayMode(.large)
        #else
        self
        #endif
    }

    func keyboard(_ kind: KeyboardKind) -> some View {
        #if os(iOS)
        switch kind {
        case .email: return AnyView(keyboardType(.emailAddress))
        case .number: return AnyView(keyboardType(.numberPad))
        case .url: return AnyView(keyboardType(.URL))
        case .plain: return AnyView(self)
        }
        #else
        self
        #endif
    }

    func noAutocapitalization() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    func sentenceCapitalization() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.sentences)
        #else
        self
        #endif
    }

    /// Grouped lists: inset grouped on iPhone/iPad, the standard inset style on the Mac.
    func groupedList() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    /// Sheet heights on iPhone/iPad (the Mac sizes sheets to their content).
    func sheetDetents(_ detents: Set<PresentationDetent>) -> some View {
        #if os(iOS)
        presentationDetents(detents)
        #else
        self
        #endif
    }

    /// The list's rows always show their reorder handles (iPhone/iPad edit mode; the Mac drags anyway).
    func alwaysEditing() -> some View {
        #if os(iOS)
        environment(\.editMode, .constant(.active))
        #else
        self
        #endif
    }
}

extension ToolbarItemPlacement {
    /// Trailing in the navigation bar on iPhone/iPad, the primary toolbar spot on the Mac.
    static var trailingBar: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .primaryAction
        #endif
    }

    /// A note under the content: the bottom toolbar on iPhone/iPad, the status area on the Mac.
    static var footerBar: ToolbarItemPlacement {
        #if os(iOS)
        .bottomBar
        #else
        .status
        #endif
    }

    static var leadingBar: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }
}

extension SearchFieldPlacement {
    /// Always showing under the title on iPhone/iPad; the toolbar's search field on the Mac.
    static var alwaysVisibleSearch: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .always)
        #else
        .toolbar
        #endif
    }
}

extension View {
    /// Hides the iPhone tab bar on pushed screens (the Mac has none).
    func hidesTabBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .tabBar)
        #else
        self
        #endif
    }
}

#if os(iOS)
/// The system share sheet (Save to Files, AirDrop, Mail…).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
#endif

extension View {
    /// A list row on a white card (iPhone/iPad grouped lists); on the Mac, rows sit flat on the
    /// window background with separators, as in Mail and Reminders.
    func cardRow() -> some View {
        #if os(iOS)
        listRowBackground(Theme.card)
        #else
        listRowBackground(Color.clear)
        #endif
    }
}

extension View {
    /// A menu drawn as its own label (pills, ⋯ buttons): no bezel or arrow on the Mac.
    func plainMenu() -> some View {
        #if os(macOS)
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        #else
        self
        #endif
    }
}
