import SwiftUI
import TaskeniKit

/// A pane of the Settings window (⌘,): personal things only. Workspace administration lives in the
/// main window (Workspace Settings).
enum MacSettingsTab: String, CaseIterable, Identifiable {
    case general, account, notifications, appearance, shortcuts, advanced
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .account: String(localized: "Account")
        case .notifications: String(localized: "Notifications")
        case .appearance: String(localized: "Appearance")
        case .shortcuts: String(localized: "Shortcuts")
        case .advanced: String(localized: "Advanced")
        }
    }

    var icon: String {
        switch self {
        case .general: "settings"
        case .account: "user"
        case .notifications: "bell"
        case .appearance: "palette"
        case .shortcuts: "keyboard"
        case .advanced: "sliders-horizontal"
        }
    }

    /// The pane a link to a `SettingsPage` opens (`router.openSettings(.profile)` and so on).
    init(page: SettingsPage) {
        switch page {
        case .profile, .security: self = .account
        case .notifications: self = .notifications
        case .appearance: self = .appearance
        default: self = .general
        }
    }
}

/// The Settings window: a toolbar of panes the system draws (the window's title follows the pane,
/// its zoom and minimise buttons are dimmed), opening at `MacSettingsRouter.shared.page` when a
/// link asks for a page and otherwise at the pane last viewed.
struct MacSettingsView: View {
    @State private var router = MacSettingsRouter.shared
    @AppStorage("settings.lastPane") private var lastPane = MacSettingsTab.general.rawValue
    @State private var tab: MacSettingsTab = .general
    @State private var showAdvanced = MacSettingsView.advancedAllowed
    @State private var opened = false

    /// The server picker stays hidden in Release unless the Mac is already on another server or
    /// ⌥ is held while Settings opens.
    static var advancedAllowed: Bool {
        #if DEBUG
        return true
        #else
        return AppState.shared.server.mode != .production || NSEvent.modifierFlags.contains(.option)
        #endif
    }

    var body: some View {
        TabView(selection: $tab) {
            pane(.general) { GeneralSettingsPane() }
            pane(.account) { AccountSettingsPane() }
            pane(.notifications) { NotificationsSettingsPane() }
            pane(.appearance) { AppearanceSettingsPane() }
            pane(.shortcuts) { ShortcutsSettingsPane() }
            if showAdvanced || tab == .advanced {
                pane(.advanced) { AdvancedSettingsPane() }
            }
        }
        .modifier(SettingsTypeSize())
        .tint(Palette.accent)
        .onAppear {
            // Runs each time the window opens (and SwiftUI may call it again on a pane switch).
            guard !opened else { return }
            opened = true
            if NSEvent.modifierFlags.contains(.option) { showAdvanced = true }
            open(router.page, fallback: MacSettingsTab(rawValue: lastPane) ?? .general)
            if let t = router.tab { tab = t; router.tab = nil }
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "--settings-tab"), i + 1 < args.count, let t = MacSettingsTab(rawValue: args[i + 1]) { tab = t }
            #endif
        }
        .onChange(of: router.page) { _, page in if page != .root { open(page, fallback: tab) } }
        .onChange(of: router.tab) { _, t in if let t { tab = t; router.tab = nil } }
        .onChange(of: tab) { _, t in lastPane = t.rawValue }
        .onDisappear { opened = false }
        .task { await SettingsLoader.load() }
    }

    /// Shows the pane a link asked for (then forgets the request, so ⌘, restores the last pane).
    private func open(_ page: SettingsPage, fallback: MacSettingsTab) {
        tab = page == .root ? fallback : MacSettingsTab(page: page)
        router.page = .root
    }

    private func pane<Content: View>(_ t: MacSettingsTab, @ViewBuilder content: () -> Content) -> some View {
        content()
            .tabItem { Label(t.title, lucide: t.icon) }
            .tag(t)
            .accessibilityIdentifier("settings.pane.\(t.rawValue)")
    }
}

/// `--type-size <size>` (Debug) for the Settings window, as the main window applies it.
private struct SettingsTypeSize: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--type-size"), i + 1 < args.count {
            let sizes: [String: DynamicTypeSize] = ["large": .large, "xLarge": .xLarge, "xxLarge": .xxLarge, "xxxLarge": .xxxLarge,
                                                    "accessibility1": .accessibility1, "accessibility3": .accessibility3, "accessibility5": .accessibility5]
            content.dynamicTypeSize(sizes[args[i + 1]] ?? .large)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    /// A Settings pane: a grouped form at the Settings window's width, in one of two heights
    /// (tall panes 600 pt and scrolling, short ones 400 pt), so switching tabs moves the window's
    /// bottom edge by 200 pt at most. The last group keeps 20 pt from the edge.
    func settingsPane(height: CGFloat) -> some View {
        formStyle(.grouped)
            .contentMargins(.bottom, 20, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .frame(width: 580, height: height >= 500 ? 600 : 400)
    }
}
