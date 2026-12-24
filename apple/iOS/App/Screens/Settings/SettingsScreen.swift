import SwiftUI
import TaskeniKit

/// Settings (features/settings/SettingsPage.jsx). On phones the menu is its own screen and each page
/// has a way back; from 600 pt the menu stands beside the page.
struct SettingsScreen: View {
    let tab: String
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var picked: String?
    @State private var anchor: String?

    var body: some View {
        let wide = width >= TKSize.compactMax
        ScrollViewReader { proxy in
            Page {
                if wide {
                    title.padding(.bottom, 24)
                    HStack(alignment: .top, spacing: 32) {
                        SettingsMenu(current: page.id, chevrons: false) { id, a in open(id, a, wide: true) }.frame(width: 236)
                        content(wide: true).frame(maxWidth: 760, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if isMenu {
                    title.padding(.bottom, 20)
                    SettingsMenu(current: nil, chevrons: true) { id, a in open(id, a, wide: false) }
                    SettingsFooter()
                } else {
                    content(wide: false)
                }
            }
            .task(id: anchor) { await scroll(to: anchor, proxy) }
            .task { await scroll(to: SettingsJump.take(page.id), proxy) }
        }
        .sampleTheme(engine)
        .environment(\.settingsGo) { id, a in open(id, a, wide: wide) }
    }

    private var isMenu: Bool { tab.isEmpty || tab == "menu" }
    private var page: SettingsPageInfo { SettingsPageInfo.page(picked ?? (isMenu ? "profile" : tab)) }

    private var title: some View {
        Text("Settings").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
    }

    private func content(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !wide {
                Button(action: back) {
                    HStack(spacing: 4) { TKIcon("chevron-left", size: 15); Text("Settings") }
                        .tkFont(TKType.control(13)).foregroundStyle(TK.textSecondary).padding(.vertical, 4).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop().padding(.bottom, 12)
                .accessibilityLabel(Text("Back to Settings"))
            }
            HStack(spacing: 16) {
                SettingsTile(icon: page.icon, tone: page.tone, size: 40)
                Text(page.label).tkFont(TKType.h3.with(weight: .medium, tracking: -0.02)).foregroundStyle(TK.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, 20)
            VStack(alignment: .leading, spacing: 16) { body(of: page.id) }.id(page.id + (engine.state.currentWorkspaceId ?? ""))
            SettingsFooter()
        }
    }

    @ViewBuilder private func body(of id: String) -> some View {
        switch id {
        case "preferences": PreferencesPage()
        case "notifications": NotificationsPage()
        case "security": SecurityPage()
        case "my-account": AccountPage()
        case "general": GeneralPage()
        case "members": MembersSettingsPage()
        case "billing": BillingPage()
        case "ai": KeniSettingsPage()
        case "data": DataPage()
        case "audit": AuditPage()
        case "integrations": IntegrationsPage()
        case "api": ApiPage()
        default: ProfilePage()
        }
    }

    private func open(_ id: String, _ to: String?, wide: Bool) {
        if wide {
            picked = id
            anchor = to
        } else {
            SettingsJump.set(id, to)
            router.go(.settings(id))
        }
    }

    /// Back to the menu, also when a link opened this page straight away.
    private func back() {
        if router.stack.count > 1, case .settings("menu") = router.stack[router.stack.count - 2] { router.back() }
        else if !router.stack.isEmpty { router.stack[router.stack.count - 1] = .settings("menu") }
        else { router.go(.settings("menu")) }
    }

    private func scroll(to id: String?, _ proxy: ScrollViewProxy) async {
        guard let id else { return }
        try? await Task.sleep(for: .milliseconds(350))
        withAnimation(TKMotion.normal) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.12)) }
        anchor = nil
    }
}

/// Where on the next page a search result points (the page is a new screen on phones).
@MainActor
private enum SettingsJump {
    private static var next: (page: String, anchor: String)?
    static func set(_ page: String, _ anchor: String?) { next = anchor.map { (page, $0) } }
    static func take(_ page: String) -> String? {
        guard let n = next, n.page == page else { return nil }
        next = nil
        return n.anchor
    }
}

extension EnvironmentValues {
    /// Opens another settings page (and a section on it).
    @Entry var settingsGo: @MainActor (String, String?) -> Void = { _, _ in }
}

/// The version and who operates Taskeni (src/shared/company.ts).
struct SettingsFooter: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Taskeni · Version " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"))
            Text(Self.operatorLine).tint(TK.textTertiary)
        }
        .tkFont(.meta).foregroundStyle(TK.textTertiary).multilineTextAlignment(.center)
        .frame(maxWidth: .infinity).padding(.top, 28).padding(.bottom, 8)
    }

    private static let operatorLine: AttributedString = {
        var link = AttributedString("Space Cherries LLC")
        link.link = URL(string: "https://www.spacecherries.com")
        link.underlineStyle = .single
        return AttributedString("© 2026 Space Cherries LLC · Operated by ") + link
    }()
}
