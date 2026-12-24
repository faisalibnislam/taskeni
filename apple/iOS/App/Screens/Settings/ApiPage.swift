import SwiftUI
import TaskeniKit

/// Settings › API & agents: the MCP connector, REST tokens and webhooks.
struct ApiPage: View {
    @Environment(Engine.self) private var engine
    @Environment(AppModel.self) private var model
    @State private var status = ServerValue()

    var body: some View {
        let site = (status.value?["siteUrl"].string ?? model.server.apiURL.absoluteString).replacing(/\/$/, with: "")
        HStack(alignment: .top, spacing: 12) {
            TKIcon("info", size: 15).foregroundStyle(TK.textTertiary).padding(.top, 2)
            Text("**What is this?** These let other software use Taskeni on your behalf. AI assistants like Claude or ChatGPT can read and update your tasks (MCP); your own scripts can use the REST API; webhooks tell another service when something changes. If you’re not sure you need them, you can ignore this page.")
                .tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .loads(status, engine, "slack:status", engine.state.currentWorkspaceId.map { ["wsId": .string($0)] })
        AgentsSection(site: site)
        RestSection(site: site)
        WebhooksSection()
    }
}

// MARK: agents

private struct AgentsSection: View {
    let site: String
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var rows = ServerValue()
    @State private var creating = false
    @State private var ask: SettingsAsk?

    var body: some View {
        let url = site + "/mcp"
        SettingsSection("Agents (MCP)", description: "Let AI agents read and update your tasks, as you.", mark: .agents) {
            TKSecretBox(label: "MCP server URL", value: url) { toasts.push(Toast(title: "Copied")) }
            SettingsMeta("When an agent connects, Taskeni asks you to approve it and choose read or read & write access.").padding(.top, 12)
            VStack(spacing: 0) {
                guide("Claude", .claude) {
                    SettingsSteps(items: ["Open Settings → Connectors → Add custom connector.", "Name it Taskeni and paste the server URL.", "Connect, then approve it in Taskeni."])
                }
                guide("ChatGPT", .chatgpt) {
                    SettingsSteps(items: ["Turn on developer mode in ChatGPT’s settings.", "Create a connector and paste the server URL.", "ChatGPT opens Taskeni so you can approve it."])
                }
                guide("Claude Code", .claudeCode) {
                    SettingsCode(code: "claude mcp add --transport http taskeni \(url)")
                    SettingsMeta("Run /mcp in Claude Code to sign in through your browser, or use an agent API key with the header shown when you create one.")
                }
                guide("Cursor", .cursor) {
                    SettingsCode(label: "Add to .cursor/mcp.json", code: "{\n  \"mcpServers\": {\n    \"taskeni\": {\n      \"url\": \"\(url)\"\n    }\n  }\n}")
                }
            }
            .padding(.top, 12)
            SettingsEyebrow("Connected agents").padding(.top, 8)
            connections
        } actions: { TKButton("Create agent API key", icon: "plus", size: .sm) { creating = true } }
        .loads(rows, engine, "mcp:listConnections", [:])
        .settingsAsk($ask)
        .sheet(isPresented: $creating, onDismiss: { rows.attempt += 1 }) { AgentKeyDialog() }
    }

    private func guide<C: View>(_ title: String, _ mark: BrandMark.Kind, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) { BrandMark(mark, size: 22); Text(title).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary) }
            content()
        }
        .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { SettingsLine() }
    }

    @ViewBuilder private var connections: some View {
        switch rows.phase {
        case .loading: SettingsLoading()
        case .failed(let why): SettingsLoadError(title: "Agents", reason: why) { rows.retry() }
        case .ready(.null): SettingsLoadError(title: "Agents") { rows.retry() }
        case .ready(let v):
            let list = v.array.map(\.object)
            if list.isEmpty { SettingsMeta("No agents connected yet.") }
            ForEach(list, id: \.id) { c in
                let key = c.str("kind") == "apiKey"
                let title = c.str("name").flatMap { $0.isEmpty ? nil : $0 } ?? (key ? "API key" : "Agent")
                SettingsListRow(title, meta: "\(key ? "API key" : "Signed in with OAuth") · added \(settingsRelDate(c.num("createdAt"))) · last used \(settingsRelDate(c.num("lastUsedAt")))",
                                first: c.id == list.first?.id) {
                    ForEach(c.strings("scopes"), id: \.self) { s in
                        TKTag(text: s == "tasks:read" ? "read" : s == "tasks:write" ? "write" : s, tone: s == "tasks:write" ? "peach" : "blue", size: .sm)
                    }
                    TKButton("Disconnect", variant: .destructiveSubtle, size: .sm) { disconnect(c) }
                }
                .contextMenu { Button("Disconnect", systemImage: "xmark", role: .destructive) { disconnect(c) } }
            }
        }
    }

    private func disconnect(_ c: Doc) {
        ask = SettingsAsk(title: "Disconnect \(c.string("name", "this agent"))?", message: "It loses access right away.", action: "Disconnect") {
            do {
                try await engine.settingsCall(.mutation, "mcp:revokeConnection", ["id": .string(c.id)])
                toasts.push(Toast(tone: .success, title: "Agent disconnected"))
                rows.attempt += 1
                return nil
            } catch { return Engine.errorText(error) }
        }
    }
}

private struct AgentKeyDialog: View {
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var scope = "read"
    @State private var saving = false
    @State private var error: String?
    @State private var made: (key: String, url: String)?

    var body: some View {
        if let made {
            TKDialog("Agent API key created", description: "Copy the key now. It isn’t shown again.", large: true) {
                VStack(alignment: .leading, spacing: 16) {
                    TKSecretBox(label: "API key", value: made.key)
                    SettingsCode(label: "Claude Code", code: "claude mcp add --transport http taskeni \(made.url) --header \"Authorization: Bearer \(made.key)\"")
                    TKNote("Anyone with this key can act as you within its access. Disconnect it below if it leaks.")
                }
            } footer: { TKButton("Done", variant: .primary, fullWidth: true) { dismiss() } }
            .interactiveDismissDisabled()
        } else {
            TKDialog("Create agent API key", description: "For agents that can’t sign in through a browser.") {
                VStack(alignment: .leading, spacing: 16) {
                    if let error { TKErrorState(title: "Couldn’t create the key", description: error) }
                    TKInput("Name", placeholder: "Claude Code on my laptop", text: $name, size: .md, onSubmit: create)
                    LabeledSelect(label: "Access", options: [("read", "Read only"), ("write", "Read & write")], selection: $scope)
                }
            } footer: {
                TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(saving)
                TKButton("Create key", variant: .primary, fullWidth: true, loading: saving, action: create)
            }
            .interactiveDismissDisabled(saving)
        }
    }

    private func create() {
        guard !saving else { return }
        saving = true
        error = nil
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        let scopes = scope == "write" ? ["tasks:read", "tasks:write"] : ["tasks:read"]
        Task {
            do {
                let r = try await engine.settingsCall(.action, "mcp:createApiKey", ["name": .string(n.isEmpty ? "Agent key" : n), "scopes": .strings(scopes)])
                guard let key = r["apiKey"].string else { throw KitClient.Failure.server("") }
                made = (key, r["url"].string ?? "")
            } catch { self.error = Engine.errorText(error) }
            saving = false
        }
    }
}

/// `DS.Select` with a label, in dialogs.
struct LabeledSelect: View {
    let label: String
    let options: [(value: String, label: String)]
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).tkFont(.label).foregroundStyle(TK.textSecondary)
            TKSelect(options: options, selection: $selection).accessibilityLabel(Text(label))
                .accessibilityValue(Text(options.first { $0.value == selection }?.label ?? "")).frame(maxWidth: 260)
        }
    }
}

// MARK: REST

private struct RestSection: View {
    let site: String
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var rows = ServerValue()
    @State private var creating = false
    @State private var ask: SettingsAsk?

    private static let endpoints: [(String, String, String)] = [
        ("GET", "/me", "You and the token’s workspace"), ("GET", "/boards", "Boards you can see"), ("GET", "/boards/:board/summary", "Lists and task counts"),
        ("GET", "/tasks?mine=1&due=today|week|overdue&board=…&q=…", "Find tasks"), ("GET", "/tasks/:task", "One task, by key (TSK-12) or id"),
        ("POST", "/tasks", "{ board, list?, title, description?, assignees?, due_date?, due_time?, priority?, labels? }"),
        ("PATCH", "/tasks/:task", "{ title?, description?, assignees?, due_date?, due_time?, priority?, labels?, done?, list?, board? }"),
        ("POST", "/tasks/:task/comments", "{ body }"),
    ]

    var body: some View {
        let base = site + "/api/v1"
        SettingsSection("REST API", description: "Personal tokens that act as you.", mark: .rest) {
            tokens
            VStack(alignment: .leading, spacing: 12) {
                SettingsEyebrow("Endpoints").padding(.bottom, -8)
                TKSecretBox(label: "Base URL", value: base) { toasts.push(Toast(title: "Copied")) }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Self.endpoints, id: \.2) { method, path, what in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(method).fontWeight(.semibold).frame(minWidth: 48, alignment: .leading)
                                Text(path).fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(.footnote, design: .monospaced)).foregroundStyle(TK.textPrimary)
                            SettingsMeta(what)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                SettingsCode(label: "Example", code: "curl -H \"Authorization: Bearer tk_…\" \"\(base)/tasks?mine=1&due=today\"")
                SettingsMeta("Requests are rate-limited per token. Errors come back as JSON with a message.")
            }
            .padding(.top, 16)
        } actions: { TKButton("Create token", icon: "plus", size: .sm) { creating = true } }
        .loads(rows, engine, "rest:listTokens", [:])
        .settingsAsk($ask)
        .sheet(isPresented: $creating, onDismiss: { rows.attempt += 1 }) { TokenDialog() }
    }

    @ViewBuilder private var tokens: some View {
        switch rows.phase {
        case .loading: SettingsLoading()
        case .failed(let why): SettingsLoadError(title: "REST API", reason: why) { rows.retry() }
        case .ready(.null): SettingsLoadError(title: "REST API") { rows.retry() }
        case .ready(let v):
            let list = v.array.map(\.object)
            if list.isEmpty { SettingsMeta("No tokens yet.") }
            ForEach(list, id: \.id) { t in token(t, first: t.id == list.first?.id) }
        }
    }

    private func token(_ t: Doc, first: Bool) -> some View {
        let write = t.str("scope") == "write"
        let meta = [engine.state.workspaces[t.string("wsId")]?.str("name") ?? "Another workspace", t.string("prefix") + "…",
                    "created " + settingsRelDate(t.num("createdAt")), "last used " + settingsRelDate(t.num("lastUsedAt"))].joined(separator: " · ")
        return SettingsListRow(t.string("name"), meta: meta, first: first) {
            TKTag(text: write ? "Read & write" : "Read", tone: write ? "peach" : "blue", size: .sm)
            TKButton("Revoke", variant: .destructiveSubtle, size: .sm) { revoke(t) }
        }
        .contextMenu {
            Button("Copy token prefix", systemImage: "doc.on.doc") { toasts.copy(t.string("prefix")) }
            Divider()
            Button("Revoke token", systemImage: "xmark", role: .destructive) { revoke(t) }
        }
    }

    private func revoke(_ t: Doc) {
        let message = t.bool("device") ? "The Taskeni app on that device is signed out." : "Anything using it stops working right away."
        ask = SettingsAsk(title: "Revoke \(t.string("name"))?", message: message, action: "Revoke token") {
            do {
                try await engine.settingsCall(.mutation, "rest:revokeToken", ["id": .string(t.id)])
                toasts.push(Toast(tone: .success, title: "Token revoked"))
                rows.attempt += 1
                return nil
            } catch { return Engine.errorText(error) }
        }
    }
}

private struct TokenDialog: View {
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var workspace: String?
    @State private var scope = "read"
    @State private var saving = false
    @State private var error: String?
    @State private var token: String?

    var body: some View {
        if let token {
            TKDialog("Token created", description: "Copy it now. It isn’t shown again.", large: true) { TKSecretBox(label: "API token", value: token) } footer: {
                TKButton("Done", variant: .primary, fullWidth: true) { dismiss() }
            }
            .interactiveDismissDisabled()
        } else {
            let mine = Engine.myWorkspaces(engine.state)
            TKDialog("Create API token") {
                VStack(alignment: .leading, spacing: 16) {
                    if let error { TKErrorState(title: "Couldn’t create the token", description: error) }
                    TKInput("Name", placeholder: "Weekly report script", text: $name, size: .md, onSubmit: create)
                    LabeledSelect(label: "Workspace", options: mine.map { ($0.id, $0.string("name")) }, selection: Binding(get: { chosen }, set: { workspace = $0 }))
                    LabeledSelect(label: "Access", options: [("read", "Read"), ("write", "Read & write")], selection: $scope)
                }
            } footer: {
                TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(saving)
                TKButton("Create token", variant: .primary, fullWidth: true, loading: saving, action: create).disabled(clean.isEmpty || chosen.isEmpty)
            }
            .interactiveDismissDisabled(saving)
        }
    }

    private var clean: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)) }
    private var chosen: String { workspace ?? engine.state.currentWorkspaceId ?? "" }

    private func create() {
        guard !saving, !clean.isEmpty, !chosen.isEmpty else { return }
        saving = true
        error = nil
        Task {
            do {
                let r = try await engine.settingsCall(.mutation, "rest:createToken", ["wsId": .string(chosen), "name": .string(clean), "scope": .string(scope)])
                guard let t = r["token"].string else { throw KitClient.Failure.server("") }
                token = t
            } catch { self.error = Engine.errorText(error) }
            saving = false
        }
    }
}
