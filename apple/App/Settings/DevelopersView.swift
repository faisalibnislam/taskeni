import SwiftUI
import TaskeniKit

/// API and agents: the MCP connector for AI agents, personal API tokens, and outgoing webhooks
/// (the web app's Settings → API and agents, and the webhooks from Settings → Integrations).
struct DevelopersView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var site = ""
    @State private var connections: [JSONValue]?
    @State private var tokens: [JSONValue]?
    @State private var hooks: JSONValue?
    @State private var creatingKey = false
    @State private var creatingToken = false
    @State private var addingHook = false
    @State private var revokeToken: JSONValue?
    @State private var disconnectAgent: JSONValue?
    @State private var error: String?

    private var client: ConvexClient? { AppState.shared.session.convex() }
    private var mcpURL: String { site + "/mcp" }
    private var apiBase: String { site + "/api/v1" }

    /// Tokens the apps made when someone signed in on a device (the server marks them; older servers: by name).
    private static func isDevice(_ t: JSONValue) -> Bool {
        if let device = t["device"].bool { return device }
        let name = t["name"].string ?? ""
        return name.hasSuffix(" · iPhone/iPad app") || name.hasSuffix(" · Mac app")
    }

    /// This device's own token (same 9-character prefix as the one in the Keychain).
    private func isThisDevice(_ t: JSONValue) -> Bool {
        guard let mine = AppState.shared.session.token else { return false }
        return t["prefix"].string == String(mine.prefix(9))
    }

    var body: some View {
        Form {
            agents
            apiTokens
            devices
            webhooks
            reference
        }
        .settingsPage("API and agents")
        .tkPageCover(isPresented: $creatingKey) { AgentKeySheet(mcpURL: mcpURL) { await load() } }
        .tkPageCover(isPresented: $creatingToken) { TokenSheet { await load() } }
        .tkPageCover(isPresented: $addingHook) {
            AddWebhookSheet(events: hooks?["events"].array.compactMap(\.string) ?? []) { await load() }
        }
        .tkConfirm(isPresented: Binding(get: { revokeToken != nil }, set: { if !$0 { revokeToken = nil } }),
                   title: "Revoke \(revokeToken?["name"].string ?? "this token")?",
                   message: revokeToken.map { Self.isDevice($0) ? "The app on that device signs out and stops getting notifications." : "Anything using this token stops working right away. This can't be undone." },
                   confirmTitle: revokeToken.map { Self.isDevice($0) ? "Sign that device out" : "Revoke token" } ?? "Revoke", destructive: true) {
            guard let t = revokeToken else { return }
            run {
                try await requireClient().mutation("rest:revokeToken", ["id": t["id"]])
                AppState.shared.toast = ToastMessage(text: Self.isDevice(t) ? "Device signed out" : "Token revoked")
                await load()
            }
        }
        .tkConfirm(isPresented: Binding(get: { disconnectAgent != nil }, set: { if !$0 { disconnectAgent = nil } }),
                   title: "Disconnect \(disconnectAgent?["name"].string ?? "this agent")?",
                   message: "It loses access to Taskeni right away. You can connect it again later.", confirmTitle: "Disconnect", destructive: true) {
            guard let c = disconnectAgent else { return }
            run {
                try await requireClient().mutation("mcp:revokeConnection", ["id": c["id"]])
                AppState.shared.toast = ToastMessage(text: "Agent disconnected")
                await load()
            }
        }
        .errorAlert($error)
        .task { await load() }
        .refreshable { await load() }
    }

    // MARK: agents (MCP)

    private var agents: some View {
        Section {
            if site.isEmpty {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity)
            } else {
                IntegrationCopyRow(label: "MCP server URL", value: mcpURL)
                TKDisclosure("Claude") {
                    IntegrationSteps(steps: ["Open Settings → Connectors → Add custom connector.", "Name it Taskeni and paste the server URL.", "Connect, then approve it in Taskeni."])
                }
                TKDisclosure("ChatGPT") {
                    IntegrationSteps(steps: ["Turn on developer mode in ChatGPT's settings.", "Create a connector and paste the server URL.", "ChatGPT opens Taskeni so you can approve it."])
                }
                TKDisclosure("Claude Code") {
                    IntegrationCopyRow(label: "Run", value: "claude mcp add --transport http taskeni \(mcpURL)")
                    Text("Run /mcp in Claude Code to sign in through your browser, or use an agent API key.")
                        .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                }
                TKDisclosure("Cursor") {
                    IntegrationCopyRow(label: "Add to .cursor/mcp.json", value: "{\n  \"mcpServers\": {\n    \"taskeni\": {\n      \"url\": \"\(mcpURL)\"\n    }\n  }\n}")
                }
            }
            if let connections {
                if connections.isEmpty {
                    Text("No agents connected yet.").foregroundStyle(Theme.ink3)
                }
                ForEach(connections, id: \.self) { c in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c["name"].string ?? (c["kind"].string == "apiKey" ? "API key" : "Agent")).foregroundStyle(Theme.ink)
                            Text((c["kind"].string == "apiKey" ? "API key" : "Signed in") + " · last used \(IntegrationDates.relative(c["lastUsedAt"].double))")
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                        Spacer()
                        let write = c["scopes"].array.contains("tasks:write")
                        IntegrationTag(text: write ? "Read & write" : "Read", tone: write ? "peach" : "blue")
                    }
                    .contentShape(Rectangle())
                    .tkSwipe(trailing: [TKSwipeAction(title: "Disconnect", icon: "x", fill: TK.stateDanger, ink: TK.inkFixed) { disconnectAgent = c }])
                }
            }
            Button { creatingKey = true } label: { TKLabel("Create agent API key", icon: "key") }
        } header: {
            Text("Agents (MCP)")
        } footer: {
            Text("Let Claude, ChatGPT, Cursor or Claude Code read and update your tasks. Agents act as you, see only what you can see, and can't delete anything. When one connects, Taskeni asks you to approve it.")
        }
    }

    // MARK: API tokens

    private var apiTokens: some View {
        Section {
            if let tokens {
                let personal = tokens.filter { !Self.isDevice($0) }
                if personal.isEmpty { Text("No tokens yet.").foregroundStyle(Theme.ink3) }
                ForEach(personal, id: \.self) { t in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t["name"].string ?? "API token").foregroundStyle(Theme.ink)
                            Text(tokenMeta(t)).font(.geist(.footnote)).foregroundStyle(Theme.ink3).lineLimit(2)
                        }
                        Spacer()
                        IntegrationTag(text: t["scope"].string == "write" ? "Read & write" : "Read", tone: t["scope"].string == "write" ? "peach" : "blue")
                    }
                    .contentShape(Rectangle())
                    .tkSwipe(trailing: [
                        TKSwipeAction(title: "Revoke", icon: "x", fill: TK.stateDanger, ink: TK.inkFixed) { revokeToken = t },
                        TKSwipeAction(title: "Copy", icon: "copy", fill: TK.stateInfo, ink: TK.inkFixed) {
                            Clipboard.copy(t["prefix"].string ?? "")
                            AppState.shared.toast = ToastMessage(text: "Token prefix copied", icon: "copy")
                        },
                    ])
                }
            } else {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity)
            }
            Button { creatingToken = true } label: { TKLabel("Create token", icon: "plus") }
        } header: {
            Text("API tokens")
        } footer: {
            Text("Personal tokens for scripts and other tools. A token works in one workspace, acts as you, and follows the same permissions as the app. Swipe one to revoke it.")
        }
    }

    @ViewBuilder
    private var devices: some View {
        let list = (tokens ?? []).filter(Self.isDevice)
        if !list.isEmpty {
            Section {
                ForEach(list, id: \.self) { t in
                    HStack {
                        TKIcon("monitor", size: 16)
                            .foregroundStyle(TK.ink2)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text((t["name"].string ?? "Device").components(separatedBy: " · ").first ?? "Device").foregroundStyle(Theme.ink)
                            Text(isThisDevice(t) ? "This device" : "Last used \(IntegrationDates.relative(t["lastUsedAt"].double))")
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                    }
                    .contentShape(Rectangle())
                    .tkSwipe(trailing: isThisDevice(t) ? [] : [TKSwipeAction(title: "Sign out", icon: "arrow-left", fill: TK.stateDanger, ink: TK.inkFixed) { revokeToken = t }])
                }
            } header: {
                Text("Signed-in devices")
            } footer: {
                Text("The Taskeni apps you're signed in to. Swipe one to sign it out. Sign out of this device from Settings.")
            }
        }
    }

    private func tokenMeta(_ t: JSONValue) -> String {
        let ws = account.workspaces.first { $0.id == t["wsId"].string }?.name ?? "Another workspace"
        return [ws, (t["prefix"].string ?? "") + "…", "last used \(IntegrationDates.relative(t["lastUsedAt"].double))"].joined(separator: " · ")
    }

    // MARK: webhooks

    @ViewBuilder
    private var webhooks: some View {
        Section {
            if !account.canManage {
                Text("Ask an owner or admin to set up webhooks.").foregroundStyle(Theme.ink3)
            } else if let hooks {
                let list = hooks["hooks"].array
                if list.isEmpty { Text("No webhooks yet.").foregroundStyle(Theme.ink3) }
                ForEach(list, id: \.self) { h in
                    NavigationLink {
                        WebhookDetailView(hookId: h["id"].string ?? "", events: hooks["events"].array.compactMap(\.string)) { await load() }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(h["url"].string ?? "").foregroundStyle(Theme.ink).lineLimit(1).truncationMode(.middle)
                            HStack(spacing: 6) {
                                IntegrationTag(text: h["active"].bool == true ? "Active" : "Paused", tone: h["active"].bool == true ? "green" : "gray")
                                Text("\(h["events"].array.count) events").font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                            }
                        }
                    }
                }
                if list.count < 10 {
                    Button { addingHook = true } label: { TKLabel("Add webhook", icon: "plus") }
                }
            } else {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity)
            }
        } header: {
            Text("Webhooks")
        } footer: {
            Text("Send task and comment events to your own service as signed JSON. Failed deliveries retry for about 15 hours.")
        }
    }

    // MARK: REST reference

    @ViewBuilder
    private var reference: some View {
        if !site.isEmpty {
            Section {
                IntegrationCopyRow(label: "Base URL", value: apiBase)
                TKDisclosure("Endpoints") {
                    ForEach(Self.endpoints, id: \.1) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(e.0) \(e.1)").font(.geist(.footnote).monospaced()).foregroundStyle(Theme.ink)
                            Text(e.2).font(.geist(.caption)).foregroundStyle(Theme.ink3)
                        }
                        .textSelection(.enabled)
                    }
                }
                IntegrationCopyRow(label: "Example", value: "curl -H \"Authorization: Bearer tk_…\" \"\(apiBase)/tasks?mine=1&due=today\"")
            } header: {
                Text("REST API")
            } footer: {
                Text("Requests are rate-limited per token. Errors come back as JSON with a message.")
            }
        }
    }

    private static let endpoints: [(String, String, String)] = [
        ("GET", "/me", "You and the token's workspace"),
        ("GET", "/boards", "Boards you can see"),
        ("GET", "/boards/:board/summary", "Lists and task counts"),
        ("GET", "/tasks?mine=1&due=today|week|overdue&board=…&q=…", "Find tasks"),
        ("GET", "/tasks/:task", "One task, by key (TSK-12) or id"),
        ("POST", "/tasks", "{ board, list?, title, description?, assignees?, due_date?, due_time?, priority?, labels? }"),
        ("PATCH", "/tasks/:task", "{ title?, description?, assignees?, due_date?, due_time?, priority?, labels?, done?, list?, board? }"),
        ("POST", "/tasks/:task/comments", "{ body }"),
    ]

    // MARK: data

    private func requireClient() throws -> ConvexClient {
        guard let client else { throw ConvexClient.Failure.signedOut }
        return client
    }

    private func load() async {
        guard let client, let wsId = account.wsId else { return }
        async let status = try? client.query("slack:status", ["wsId": .string(wsId)])
        async let conns = try? client.query("mcp:listConnections")
        async let toks = try? client.query("rest:listTokens")
        let manage = account.canManage
        async let wh: JSONValue? = manage ? (try? await client.query("webhooks:list", ["wsId": .string(wsId)])) : nil
        if let s = await status?["siteUrl"].string { site = s.hasSuffix("/") ? String(s.dropLast()) : s }
        connections = await conns?.array ?? connections ?? []
        tokens = (await toks?.array ?? tokens ?? []).sorted { ($0["createdAt"].double ?? 0) > ($1["createdAt"].double ?? 0) }
        hooks = await wh
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

/// A new agent API key, for agents that can't sign in through a browser. Shown once.
private struct AgentKeySheet: View {
    let mcpURL: String
    let created: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var write = false
    @State private var working = false
    @State private var made: JSONValue?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let made, let key = made["apiKey"].string {
                    Section {
                        IntegrationCopyRow(label: "API key", value: key)
                        IntegrationCopyRow(label: "Claude Code", value: "claude mcp add --transport http taskeni \(made["url"].string ?? mcpURL) --header \"Authorization: Bearer \(key)\"")
                    } footer: {
                        Text("Copy the key now. It isn't shown again. Anyone with it can act as you within its access; disconnect it if it leaks.")
                    }
                } else {
                    Section {
                        TextField("Claude Code on my laptop", text: $name)
                        WebPicker("Access", selection: $write) {
                            Text("Read only").tag(false)
                            Text("Read & write").tag(true)
                        }
                    } footer: {
                        Text("For agents that can't sign in through a browser.")
                    }
                }
            }
            .settingsPage(made == nil ? "Agent API key" : "Key created")
            .settingsActions {
                if made == nil {
                    SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                    SettingsAction(.confirmationAction) {
                        if working { TKSpinner().foregroundStyle(TK.ink3) } else { Button("Create", action: create) }
                    }
                } else {
                    SettingsAction(.confirmationAction) { Button("Done") { dismiss() } }
                }
            }
            .errorAlert($error)
        }
        .interactiveDismissDisabled(made != nil)
    }

    private func create() {
        guard let client = AppState.shared.session.convex() else { return }
        working = true
        Task {
            defer { working = false }
            do {
                let scopes: [JSONValue] = write ? ["tasks:read", "tasks:write"] : ["tasks:read"]
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                made = try await client.action("mcp:createApiKey", ["name": .string(trimmed.isEmpty ? "Agent key" : trimmed), "scopes": .array(scopes)])
                await created()
            } catch { self.error = errorText(error) }
        }
    }
}

/// A new personal API token. Shown once.
private struct TokenSheet: View {
    let created: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var wsId = AccountStore.shared.wsId ?? ""
    @State private var write = false
    @State private var working = false
    @State private var token: String?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let token {
                    Section {
                        IntegrationCopyRow(label: "API token", value: token)
                    } footer: {
                        Text("Copy it now. It isn't shown again. Use it as a header: Authorization: Bearer <token>.")
                    }
                } else {
                    Section {
                        TextField("Weekly report script", text: $name)
                        WebPicker("Workspace", selection: $wsId) {
                            ForEach(AccountStore.shared.memberWorkspaces) { Text($0.name).tag($0.id) }
                        }
                        WebPicker("Access", selection: $write) {
                            Text("Read").tag(false)
                            Text("Read & write").tag(true)
                        }
                    }
                }
            }
            .settingsPage(token == nil ? "Create token" : "Token created")
            .settingsActions {
                if token == nil {
                    SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                    SettingsAction(.confirmationAction) {
                        if working { TKSpinner().foregroundStyle(TK.ink3) } else {
                            Button("Create", action: create).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || wsId.isEmpty)
                        }
                    }
                } else {
                    SettingsAction(.confirmationAction) { Button("Done") { dismiss() } }
                }
            }
            .errorAlert($error)
        }
        .interactiveDismissDisabled(token != nil)
    }

    private func create() {
        guard let client = AppState.shared.session.convex() else { return }
        working = true
        Task {
            defer { working = false }
            do {
                let r = try await client.mutation("rest:createToken", [
                    "wsId": .string(wsId), "name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "scope": write ? "write" : "read",
                ])
                token = r["token"].string
                await created()
            } catch { self.error = errorText(error) }
        }
    }
}

private struct AddWebhookSheet: View {
    let events: [String]
    let created: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var chosen: Set<String>?
    @State private var working = false
    @State private var secret: String?
    @State private var error: String?

    private var picked: Set<String> { chosen ?? Set(events) }

    var body: some View {
        NavigationStack {
            Form {
                if let secret {
                    Section {
                        IntegrationCopyRow(label: "Signing secret", value: secret)
                    } footer: {
                        Text("Copy it now. It isn't shown again.")
                    }
                    Section {
                        IntegrationCopyRow(label: "Header", value: "Taskeni-Signature: t=<unix>,v1=<hex HMAC-SHA256 of \"<t>.<body>\">")
                    } header: {
                        Text("Checking deliveries")
                    } footer: {
                        Text("Each request carries this header. Compute the HMAC with your secret over the timestamp, a dot and the raw body, compare it with v1, and reject old timestamps.")
                    }
                } else {
                    Section {
                        TextField("https://example.com/taskeni", text: $url)
                            .keyboard(.url)
                            .noAutocapitalization()
                            .autocorrectionDisabled()
                    } header: {
                        Text("Endpoint URL")
                    } footer: {
                        Text("Taskeni sends a POST request here for each event you pick. It must use https://.")
                    }
                    Section("Events") {
                        ForEach(events, id: \.self) { e in
                            Toggle(e, isOn: Binding(get: { picked.contains(e) }, set: { on in
                                var next = picked
                                if on { next.insert(e) } else { next.remove(e) }
                                chosen = next
                            }))
                            .font(.geist(.body).monospaced())
                            .tint(Theme.success)
                        }
                    }
                }
            }
            .settingsPage(secret == nil ? "Add webhook" : "Webhook added")
            .settingsActions {
                if secret == nil {
                    SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                    SettingsAction(.confirmationAction) {
                        if working { TKSpinner().foregroundStyle(TK.ink3) } else {
                            Button("Add", action: add).disabled(url.trimmingCharacters(in: .whitespaces).isEmpty || picked.isEmpty)
                        }
                    }
                } else {
                    SettingsAction(.confirmationAction) { Button("Done") { dismiss() } }
                }
            }
            .errorAlert($error)
        }
        .interactiveDismissDisabled(secret != nil)
    }

    private func add() {
        guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { return }
        working = true
        Task {
            defer { working = false }
            do {
                let r = try await client.mutation("webhooks:create", [
                    "wsId": .string(wsId), "url": .string(url.trimmingCharacters(in: .whitespaces)),
                    "events": .array(events.filter(picked.contains).map { .string($0) }),
                ])
                secret = r["secret"].string
                await created()
            } catch { self.error = errorText(error) }
        }
    }
}

/// One webhook: on or paused, its events, a test ping, recent deliveries, delete.
private struct WebhookDetailView: View {
    let hookId: String
    let events: [String]
    let changed: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var hook: JSONValue?
    @State private var testing = false
    @State private var confirmDelete = false
    @State private var error: String?

    private var client: ConvexClient? { AppState.shared.session.convex() }

    var body: some View {
        Form {
            if let hook {
                Section {
                    IntegrationCopyRow(label: "URL", value: hook["url"].string ?? "")
                    LabeledContent("Signing secret", value: hook["secretHint"].string ?? "")
                    Toggle("Active", isOn: Binding(get: { hook["active"].bool ?? false }, set: { on in update(["active": .bool(on)]) }))
                        .tint(Theme.success)
                }
                Section("Events") {
                    let on = Set(hook["events"].array.compactMap(\.string))
                    ForEach(events, id: \.self) { e in
                        Toggle(e, isOn: Binding(get: { on.contains(e) }, set: { yes in
                            var next = on
                            if yes { next.insert(e) } else { next.remove(e) }
                            guard !next.isEmpty else { error = "Keep at least one event, or pause the webhook."; return }
                            update(["events": .array(events.filter(next.contains).map { .string($0) })])
                        }))
                        .font(.geist(.body).monospaced())
                        .tint(Theme.success)
                    }
                }
                Section {
                    Button {
                        testing = true
                        Task {
                            defer { testing = false }
                            do {
                                try await client?.mutation("webhooks:test", ["id": .string(hookId)])
                                AppState.shared.toast = ToastMessage(text: "Test event sent", icon: "paperplane.fill")
                                try? await Task.sleep(for: .seconds(2))
                                await reload()
                            } catch { self.error = errorText(error) }
                        }
                    } label: {
                        HStack {
                            TKLabel("Send a test event", icon: "paperplane")
                            if testing { Spacer(); TKSpinner().foregroundStyle(TK.ink3) }
                        }
                    }
                    .disabled(hook["active"].bool != true || testing)
                }
                Section("Recent deliveries") {
                    let deliveries = hook["deliveries"].array
                    if deliveries.isEmpty { Text("None yet. Send a test to check your endpoint.").foregroundStyle(Theme.ink3) }
                    ForEach(deliveries, id: \.self) { d in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                IntegrationTag(text: d["status"].string ?? "", tone: ["ok": "green", "pending": "amber", "failed": "danger"][d["status"].string ?? ""] ?? "gray")
                                Text(d["event"].string ?? "").font(.geist(.footnote).monospaced()).foregroundStyle(Theme.ink)
                            }
                            Text([d["responseCode"].int.map { "HTTP \($0)" }, d["attempts"].int.map { "\($0) \($0 == 1 ? "attempt" : "attempts")" }, IntegrationDates.relative(d["at"].double)]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.geist(.caption)).foregroundStyle(Theme.ink3)
                            if let err = d["lastError"].string, d["status"].string != "ok" {
                                Text(err).font(.geist(.caption)).foregroundStyle(Theme.ink3).lineLimit(3)
                            }
                        }
                    }
                }
                Section {
                    Button("Delete webhook", role: .destructive) { confirmDelete = true }
                }
            } else {
                Section { TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity) }
            }
        }
        .settingsPage("Webhook")
        .tkConfirm(isPresented: $confirmDelete, title: "Delete this webhook?",
                   message: "Deliveries to \(hook?["url"].string ?? "this URL") stop, and its delivery log is removed.",
                   confirmTitle: "Delete webhook", destructive: true) {
            Task {
                do {
                    try await client?.mutation("webhooks:remove", ["id": .string(hookId)])
                    await changed()
                    AppState.shared.toast = ToastMessage(text: "Webhook deleted")
                    dismiss()
                } catch { self.error = errorText(error) }
            }
        }
        .errorAlert($error)
        .task { await reload() }
        .refreshable { await reload() }
    }

    private func reload() async {
        guard let client, let wsId = AccountStore.shared.wsId,
              let list = try? await client.query("webhooks:list", ["wsId": .string(wsId)]) else { return }
        hook = list["hooks"].array.first { $0["id"].string == hookId }
    }

    private func update(_ fields: [String: JSONValue]) {
        Task {
            do {
                var args = fields
                args["id"] = .string(hookId)
                try await client?.mutation("webhooks:update", args)
                await reload()
                await changed()
            } catch { self.error = errorText(error) }
        }
    }
}
