import SwiftUI
import TaskeniKit

/// The settings pages (features/settings/SettingsPage.jsx `PAGES`).
struct SettingsPageInfo: Identifiable, Hashable {
    enum Group: String, CaseIterable { case you = "You", workspace = "Workspace", connections = "Connections" }

    let group: Group
    let id: String
    let label: String
    let icon: String
    let tone: String

    static let all: [SettingsPageInfo] = [
        .init(group: .you, id: "profile", label: "Profile", icon: "user", tone: "blue"),
        .init(group: .you, id: "preferences", label: "Preferences", icon: "sliders-horizontal", tone: "green"),
        .init(group: .you, id: "notifications", label: "Notifications", icon: "bell", tone: "peach"),
        .init(group: .you, id: "security", label: "Security", icon: "lock", tone: "green"),
        .init(group: .you, id: "my-account", label: "Your account", icon: "folder", tone: "lavender"),
        .init(group: .workspace, id: "general", label: "General", icon: "settings", tone: "gray"),
        .init(group: .workspace, id: "members", label: "Members", icon: "users", tone: "blue"),
        .init(group: .workspace, id: "billing", label: "Plan & billing", icon: "star", tone: "yellow"),
        .init(group: .workspace, id: "ai", label: "Keni AI", icon: "keni-ai", tone: "yellow"),
        .init(group: .workspace, id: "data", label: "Data & Trash", icon: "table-2", tone: "green"),
        .init(group: .workspace, id: "audit", label: "Audit log", icon: "eye", tone: "gray"),
        .init(group: .connections, id: "integrations", label: "Integrations", icon: "link", tone: "peach"),
        .init(group: .connections, id: "api", label: "API & agents", icon: "zap", tone: "lavender"),
    ]

    /// The page for a tab in a link; the old tab names still land on their new page.
    static func page(_ tab: String) -> SettingsPageInfo {
        let old = ["account": "profile", "workspace": "general", "workspaces": "my-account", "developers": "api"]
        let id = old[tab] ?? tab
        return all.first { $0.id == id } ?? all[0]
    }
}

/// Every setting the search box can find: its page, where on it, and other words people use for it.
struct SettingsSearchEntry: Identifiable {
    let page: String
    let anchor: String?
    let label: String
    let words: String
    var id: String { page + label }

    static func find(_ query: String) -> [SettingsSearchEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        return Array(all.filter { ($0.label + " " + $0.words + " " + SettingsPageInfo.page($0.page).label).lowercased().contains(q) }.prefix(12))
    }

    static let all: [SettingsSearchEntry] = [
        ("profile", "set-profile", "Name and photo", "avatar picture full name job title"),
        ("profile", "set-profile", "Email address", "sign-in login"),
        ("profile", "set-profile", "Time zone", "timezone clock hours"),
        ("preferences", "set-appearance", "Theme", "dark mode light mode appearance colors"),
        ("preferences", "set-start", "Start page", "open home default page"),
        ("preferences", "set-start", "Task list density", "compact roomy spacing"),
        ("preferences", "set-start", "Collapsed sidebar", "rail menu narrow"),
        ("notifications", "set-inapp", "In-app notifications", "mentions assignments deadlines comments inbox"),
        ("notifications", "set-email", "Email digest", "daily email inbox"),
        ("notifications", "set-push", "Push notifications", "push desktop alerts badge lock screen"),
        ("security", "set-password", "Password", "change password"),
        ("security", "set-tfa", "Two-step verification", "2fa authenticator otp backup codes mfa"),
        ("security", "set-sessions", "Signed-in devices", "sessions sign out everywhere logout"),
        ("my-account", "set-workspaces", "Your workspaces", "switch new workspace invitations"),
        ("my-account", "set-mydata", "Download my data", "export gdpr personal data"),
        ("my-account", "set-signout", "Sign out", "log out logout"),
        ("my-account", "set-danger", "Delete account", "close account remove me"),
        ("general", "set-ws", "Workspace name and picture", "logo rename"),
        ("general", "set-ws", "Workspace time zone", "timezone"),
        ("general", "set-ws", "Default board visibility", "private boards"),
        ("general", "set-danger", "Leave or delete workspace", "remove workspace"),
        ("members", "set-team", "Members and invitations", "people invite roles admin guest"),
        ("members", "set-owner", "Transfer ownership", "owner"),
        ("billing", nil, "Plan and billing", "pro business seats subscription renewal"),
        ("billing", nil, "Keni AI credits", "ai usage"),
        ("ai", nil, "Keni AI", "artificial intelligence gemini summaries assistant"),
        ("data", "set-data", "Export or import the workspace", "json backup copy"),
        ("data", "set-backups", "Backups", "nightly restore copy"),
        ("data", "set-trello", "Import from Trello", "trello migrate"),
        ("data", "set-csv", "Spreadsheets (CSV)", "csv excel sheets import export"),
        ("data", "set-trash", "Trash", "deleted tasks restore undo"),
        ("audit", nil, "Audit log", "history who changed security log"),
        ("integrations", "Slack", "Slack", "chat channel"),
        ("integrations", "GitHub", "GitHub", "pull requests code pr"),
        ("integrations", "Email to task", "Email to task", "forward email inbox"),
        ("integrations", "Calendar feed", "Calendar feed", "ical google calendar outlook subscribe"),
        ("api", "Agents (MCP)", "AI assistants (MCP)", "claude chatgpt cursor claude code mcp agents"),
        ("api", "REST API", "REST API tokens", "api key token developer"),
        ("api", "Webhooks", "Webhooks", "events http post developer"),
    ].map { SettingsSearchEntry(page: $0.0, anchor: $0.1, label: $0.2, words: $0.3) }
}

/// A page's icon on its tinted tile (`Tile`). Keni AI is its own logo, already on a tile.
struct SettingsTile: View {
    let icon: String
    let tone: String
    var size: CGFloat = 26

    var body: some View {
        if icon == "keni-ai" {
            Image("KeniMark").resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
        } else {
            let t = TKTint.named(tone)
            TKIcon(icon, size: (size * 0.56).rounded()).dynamicTypeSize(.large).foregroundStyle(t.fg)
                .frame(width: size, height: size)
                .background(t.bg, in: .rect(cornerRadius: (size * 0.28).rounded()))
                .accessibilityHidden(true)
        }
    }
}

/// The menu: search, then the pages in their groups with small hints.
struct SettingsMenu: View {
    var current: String?
    var chevrons: Bool
    let go: (String, String?) -> Void
    @Environment(Engine.self) private var engine
    @State private var query = ""
    @State private var slack = ServerValue()
    @State private var ai = ServerValue()

    var body: some View {
        let s = engine.state
        let q = query.trimmingCharacters(in: .whitespaces)
        let ws = s.currentWorkspaceId
        VStack(alignment: .leading, spacing: 16) {
            TKSearchField(placeholder: "Search settings", text: $query) { if let hit = SettingsSearchEntry.find(query).first { jump(hit) } }
            if q.isEmpty {
                ForEach(SettingsPageInfo.Group.allCases, id: \.self) { g in
                    VStack(alignment: .leading, spacing: 2) {
                        let title = g == .workspace ? (s.workspace?.str("name") ?? g.rawValue) : g.rawValue
                        Text(title.uppercased()).tkFont(TKType.eyebrow.with(tracking: 0.02)).foregroundStyle(TK.textTertiary)
                            .padding(.horizontal, 8).padding(.bottom, 4)
                            .accessibilityLabel(Text(title)).accessibilityAddTraits(.isHeader)
                        ForEach(SettingsPageInfo.all.filter { $0.group == g && ($0.id != "audit" || Engine.canManageWorkspace(s)) }) { item($0, s) }
                    }
                }
            } else { results(q) }
        }
        .padding(.vertical, chevrons ? 0 : 1) // beside a page, the web's menu has a 1 px edge
        .loads(slack, engine, "slack:status", ws.map { ["wsId": .string($0)] })
        .loads(ai, engine, "ai:status", ws.map { ["wsId": .string($0), "now": .number(Self.minute)] })
    }

    private static let minute = (Clock.nowMs / 60e3).rounded(.down) * 60e3

    private func jump(_ e: SettingsSearchEntry) {
        query = ""
        go(e.page, e.anchor)
    }

    private func item(_ p: SettingsPageInfo, _ s: AppState) -> some View {
        let on = p.id == current
        let badge = badge(p.id, s)
        return Button { go(p.id, nil) } label: {
            HStack(spacing: 12) {
                SettingsTile(icon: p.icon, tone: p.tone, size: 24)
                Text(p.label).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
                if let badge { TKTag(text: badge.text, tone: badge.tone, size: .sm) }
                if chevrons { TKIcon("chevron-right", size: 15).foregroundStyle(TK.textTertiary) }
            }
            .padding(.horizontal, 8).padding(.vertical, 4).frame(minHeight: 36)
            .background { if on { RoundedRectangle(cornerRadius: 5).fill(TK.surfaceDefault).stroke(TK.borderSubtle, lineWidth: 1).tkShadow(.xs) } }
            .contentShape(.rect)
        }
        .buttonStyle(SettingsMenuPress())
        .tkHitSlop()
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func badge(_ id: String, _ s: AppState) -> (text: String, tone: String)? {
        let plan = s.workspace?.str("plan") ?? "free"
        switch id {
        case "security": return s.account.doc("tfa").bool("enabled") ? nil : ("2FA off", "peach")
        case "members": return ("\(s.workspace?.strings("memberIds").count ?? 0)", "gray")
        case "billing": return (Engine.planNames[plan] ?? "Free", "gray")
        case "ai":
            guard let v = ai.value, v["configured"].bool == true else { return nil }
            return v["enabled"].bool == true ? ("On", "green") : ("Off", "gray")
        case "audit": return plan == "business" ? nil : ("Business", "gray")
        case "integrations":
            guard let v = slack.value else { return nil }
            let n = [v["slack"], v["github"]].count { !$0.isNull }
            return n > 0 ? ("\(n) on", "green") : nil
        default: return nil
        }
    }

    @ViewBuilder private func results(_ q: String) -> some View {
        let hits = SettingsSearchEntry.find(q).filter { $0.page != "audit" || Engine.canManageWorkspace(engine.state) }
        VStack(alignment: .leading, spacing: 2) {
            ForEach(hits) { e in
                let p = SettingsPageInfo.page(e.page)
                Button { jump(e) } label: {
                    HStack(spacing: 12) {
                        SettingsTile(icon: p.icon, tone: p.tone, size: 22)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(e.label).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                            Text(p.group.rawValue + " · " + p.label).tkFont(.meta).foregroundStyle(TK.textTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(8).frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(SettingsMenuPress())
            }
            if hits.isEmpty { SettingsMeta("No settings match “\(q)”.").padding(8) }
        }
    }
}

private struct SettingsMenuPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? TK.surfaceHover : .clear, in: .rect(cornerRadius: 5))
    }
}
