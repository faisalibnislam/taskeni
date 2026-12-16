import SwiftUI
import TaskeniKit

/// Settings (features/settings/SettingsPage.jsx): on phones a menu page first, then each page.
struct SettingsScreen: View {
    let tab: String
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width

    static let personal: [(String, String, String)] = [("profile", "Profile", "user"), ("preferences", "Preferences", "sliders-horizontal"),
                                                       ("notifications", "Notifications", "bell"), ("security", "Security", "lock"), ("my-account", "My account", "settings")]
    static let workspace: [(String, String, String)] = [("general", "General", "settings"), ("members", "Members", "users"), ("billing", "Plan & billing", "star"),
                                                        ("ai", "Keni AI", "keni-ai"), ("data", "Data & Trash", "archive"), ("audit", "Audit log", "file-text"),
                                                        ("integrations", "Integrations", "link"), ("api", "API & MCP", "zap")]

    var body: some View {
        Page {
            if tab == "menu" || (tab.isEmpty) {
                Text("Settings").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).padding(.bottom, 20)
                group("Personal", Self.personal)
                group(engine.state.workspace?.string("name") ?? "Workspace", Self.workspace).padding(.top, 24)
            } else {
                Text((Self.personal + Self.workspace).first { $0.0 == tab }?.1 ?? "Settings")
                    .tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).padding(.bottom, 20)
                SettingsPage(tab: tab)
            }
        }
    }

    private func group(_ title: String, _ items: [(String, String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).tkFont(.eyebrow).foregroundStyle(TK.textTertiary)
            VStack(spacing: 0) {
                ForEach(items, id: \.0) { id, label, icon in
                    Button { if id == "members" { router.go(.members) } else { router.go(.settings(id)) } } label: {
                        HStack(spacing: 12) {
                            TKIcon(icon, size: 17).foregroundStyle(TK.textSecondary).frame(width: 24)
                            Text(label).tkFont(.body).foregroundStyle(TK.textPrimary)
                            Spacer()
                            TKIcon("chevron-right", size: 14).foregroundStyle(TK.textTertiary)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 50)
                        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .clipShape(.rect(cornerRadius: 8))
        }
    }
}

/// One settings page.
struct SettingsPage: View {
    let tab: String
    @Environment(Engine.self) private var engine
    @Environment(AppModel.self) private var model
    @Environment(Toasts.self) private var toasts
    @Environment(\.openURL) private var openURL
    @State private var name = ""
    @State private var title = ""
    @State private var wsName = ""
    @State private var current = ""
    @State private var next = ""
    @State private var busy = false
    @State private var billing: JSONValue?
    @State private var ai: JSONValue?
    @State private var confirmEmail = ""
    @State private var confirmSignOut = false
    @State private var confirmDelete = false

    var body: some View {
        let s = engine.state
        let me = s.me
        let role = T.roleOf(s, s.userId)
        let admin = role == "owner" || role == "admin"
        VStack(alignment: .leading, spacing: 16) {
            switch tab {
            case "profile":
                card {
                    HStack(spacing: 16) {
                        TKAvatar(name: me.string("name"), src: me.str("avatar"), color: me.str("color"), size: .xl)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(me.string("name")).tkFont(.h4).foregroundStyle(TK.textPrimary)
                            Text(s.account.string("email")).tkFont(.meta).foregroundStyle(TK.textTertiary)
                        }
                    }
                    TKInput("Full name", placeholder: "Your name", text: $name, kind: .name)
                    TKInput("Job title", placeholder: "Designer, Engineer…", text: $title)
                    TKButton("Save profile", variant: .primary, size: .sm) {
                        engine.edit { st in st.users[st.userId]?["name"] = .string(name.trimmingCharacters(in: .whitespaces)); st.users[st.userId]?["title"] = .string(title) }
                        toasts.push(Toast(tone: .success, title: "Profile saved"))
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .onAppear { name = me.string("name"); title = me.string("title") }
            case "preferences":
                card {
                    Text("Appearance").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TKSegmented(options: [("system", "System", nil), ("light", "Light", nil), ("dark", "Dark", nil)],
                                selection: Binding(get: { s.prefs.str("theme") ?? "system" }, set: { v in engine.edit { $0.prefs["theme"] = .string(v) } }),
                                fullWidth: true)
                    Text("Start page").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TKSelect(options: [("home", "Home"), ("my", "My tasks"), ("inbox", "Inbox"), ("boards", "All boards")],
                             selection: Binding(get: { s.prefs.str("startPage") ?? "home" }, set: { v in engine.edit { $0.prefs["startPage"] = .string(v) } }))
                }
            case "notifications":
                card {
                    Text("Tell me when…").tkFont(.label).foregroundStyle(TK.textSecondary)
                    toggle("I’m assigned a task", "assigned")
                    toggle("Someone mentions me", "mentions")
                    toggle("Someone comments on a task I follow", "comments")
                    toggle("A task of mine is due or overdue", "deadlines")
                }
            case "security":
                card {
                    Text("Two-step verification").tkFont(.h4).foregroundStyle(TK.textPrimary)
                    let tfa = s.account.doc("tfa")
                    Text(tfa.bool("enabled") ? "On. \(tfa.int("backupLeft") ?? 0) backup codes left." : "Off. Turn it on from the web app (Settings › Security) with your authenticator app.")
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                }
                if s.account.bool("hasPassword") || engine.isDemo {
                    card {
                        Text("Change password").tkFont(.h4).foregroundStyle(TK.textPrimary)
                        TKInput("Current password", placeholder: "Current password", text: $current, kind: .password)
                        TKInput("New password", placeholder: "At least 8 characters", text: $next, kind: .password, hint: AuthFlow.passwordRule, isNewPassword: true)
                        TKButton(busy ? "Saving…" : "Change password", variant: .primary, size: .sm) { changePassword() }
                            .disabled(busy || current.isEmpty || !AuthFlow.strongEnough(next))
                    }
                }
                card {
                    Text("Sessions").tkFont(.h4).foregroundStyle(TK.textPrimary)
                    TKButton("Sign out everywhere else", size: .sm) {
                        Task {
                            do { try await engine.action("account:signOutOtherSessions"); toasts.push(Toast(tone: .success, title: "Signed out of your other sessions")) }
                            catch { toasts.push(Toast(tone: .error, title: "Couldn’t sign out the other sessions", description: error.localizedDescription)) }
                        }
                    }
                    TKButton("Sign out of this device", variant: .destructiveSubtle, size: .sm) { confirmSignOut = true }
                }
            case "my-account":
                card {
                    row("Email", s.account.string("email"))
                    row("Verified", s.account.bool("verified") ? "Yes" : "Not yet")
                }
                card {
                    Text("Delete account").tkFont(.h4).foregroundStyle(TK.textDanger)
                    Text("Deletes your account and removes you from every workspace. Workspaces you own must be handed over or deleted first. This can’t be undone.")
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                    TKInput("Type your email to confirm", placeholder: s.account.string("email"), text: $confirmEmail, kind: .email)
                    TKButton("Delete my account", variant: .destructive, size: .sm) { confirmDelete = true }
                        .disabled(confirmEmail.lowercased() != s.account.string("email").lowercased() || confirmEmail.isEmpty)
                }
            case "general":
                card {
                    TKInput("Workspace name", placeholder: "Workspace", text: $wsName)
                        .disabled(!admin)
                    Text("New boards are visible to").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TKSelect(options: [("workspace", "Everyone in the workspace"), ("private", "Only members added")],
                             selection: Binding(get: { s.workspace?.str("defaultVisibility") ?? "workspace" },
                                                set: { v in engine.edit { st in if let w = st.currentWorkspaceId { st.workspaces[w]?["defaultVisibility"] = .string(v) } } }))
                        .disabled(!admin)
                    row("Time zone", s.workspace?.str("timezone") ?? TimeZone.current.identifier)
                    if admin {
                        TKButton("Save", variant: .primary, size: .sm) {
                            engine.edit { st in if let w = st.currentWorkspaceId { st.workspaces[w]?["name"] = .string(wsName.trimmingCharacters(in: .whitespaces)) } }
                            toasts.push(Toast(tone: .success, title: "Workspace saved"))
                        }
                        .disabled(wsName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .onAppear { wsName = s.workspace?.string("name") ?? "" }
            case "billing":
                card {
                    let plan = billing?["plan"].string ?? s.workspace?.str("plan") ?? "free"
                    row("Plan", ["pro": "Pro", "business": "Business"][plan] ?? "Free")
                    if let st = billing?["status"].string { row("Status", st.capitalized) }
                    Text("Plans and billing are managed on the web.").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                }
                .task { if let w = s.currentWorkspaceId, !engine.isDemo { billing = try? await engine.query("billing:status", ["wsId": .string(w)]) } }
            case "ai":
                card {
                    Text("Keni AI").tkFont(.h4).foregroundStyle(TK.textPrimary)
                    Text("Keni AI answers questions about the work each person can see and suggests changes they can apply. No workspace data leaves Taskeni until you turn it on.")
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                    if let a = ai {
                        TKSwitch(label: "On for this workspace", isOn: Binding(get: { a["enabled"].bool ?? false }, set: { on in
                            Task {
                                if let w = s.currentWorkspaceId { try? await engine.mutation("ai:setEnabled", ["wsId": .string(w), "enabled": .bool(on)]) }
                                await loadAI()
                            }
                        }))
                        .disabled(!admin)
                        if let used = a["used"].double, let allowance = a["allowance"].double {
                            row("Used this month", "\(Int(used)) of \(Int(allowance)) credits")
                        }
                    } else {
                        Text(engine.isDemo ? "Shown when you’re signed in." : "Loading…").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                }
                .task { await loadAI() }
            default:
                card {
                    Text("This part of Settings is on the web: exports and restores, the audit log, integrations (Slack, GitHub, email to task, calendar feed), API tokens, webhooks and MCP.")
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                    TKButton("Open in Safari", icon: "arrow-up-right", size: .sm) {
                        openURL(model.server.appURL(path: "/settings/" + tab))
                    }
                }
            }
        }
        .alert("Sign Out of This Device?", isPresented: $confirmSignOut) {
            Button("Cancel", role: .cancel) {}
            Button("Sign Out", role: .destructive) { Task { await model.signOut() } }
        } message: {
            Text(engine.pendingCount > 0 ? "\(engine.pendingCount) changes haven’t synced yet and will be lost." : "You can sign in again any time.")
        }
        .alert("Delete Your Account?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Account", role: .destructive) {
                Task {
                    do { try await engine.mutation("account:deleteAccount", ["confirmEmail": .string(confirmEmail)]); await model.signOut() }
                    catch { toasts.push(Toast(tone: .error, title: "Couldn’t delete the account", description: error.localizedDescription)) }
                }
            }
        } message: { Text("This can’t be undone.") }
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) { content() }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .tkCard(shadow: .xs)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).tkFont(.label).foregroundStyle(TK.textTertiary)
            Spacer()
            Text(value).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
        }
    }

    private func toggle(_ label: String, _ key: String) -> some View {
        Toggle(isOn: Binding(get: { engine.state.prefs.doc("notify")[key]?.bool ?? true }, set: { on in
            engine.edit { st in var n = st.prefs.doc("notify"); n[key] = .bool(on); st.prefs["notify"] = .object(n) }
        })) { Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary) }
        .tint(TK.accent)
    }

    private func changePassword() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await engine.action("account:changePassword", ["current": .string(current), "next": .string(next)])
                current = ""; next = ""
                toasts.push(Toast(tone: .success, title: "Password changed"))
            } catch {
                toasts.push(Toast(tone: .error, title: "Couldn’t change the password", description: (error as? LocalizedError)?.errorDescription))
            }
        }
    }

    private func loadAI() async {
        guard let w = engine.state.currentWorkspaceId, !engine.isDemo else { return }
        ai = try? await engine.query("ai:status", ["wsId": .string(w), "now": .number(Clock.nowMs)])
    }
}
