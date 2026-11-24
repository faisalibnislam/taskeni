import SwiftUI
import TaskeniKit

/// Settings › API and Agents: the MCP server for AI agents, personal API tokens, signed-in
/// devices, webhooks (owners and admins) and the REST API reference.
struct SettingsDevelopersView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var site = ""
    @State private var connections: [JSONValue]?
    @State private var tokens: [JSONValue]?
    @State private var hooks: JSONValue?
    @State private var makingAgentKey = false
    @State private var makingToken = false
    @State private var addingHook = false
    @State private var confirm: SettingsConfirm?
    @State private var error: String?
    private var client: ConvexClient? { AppState.shared.session.convex() }

    private var mcpURL: String { site + "/mcp" }
    private var apiBase: String { site + "/api/v1" }

    /// Tokens the apps made when someone signed in on a device (the server marks them; older
    /// servers: by name).
    private static func isDevice(_ t: JSONValue) -> Bool {
        if let device = t["device"].bool { return device }
        let name = t["name"].string ?? ""
        return name.hasSuffix(" · iPhone/iPad app") || name.hasSuffix(" · Mac app")
    }

    /// This device's own token (the same 9-character prefix as the one in the Keychain).
    private func isThisDevice(_ t: JSONValue) -> Bool {
        if SettingsDemo.isOn { return t["prefix"].string == "tk_demo00" }
        guard let mine = AppState.shared.session.token else { return false }
        return t["prefix"].string == String(mine.prefix(9))
    }

    var body: some View {
        List {
            agents
            apiTokens
            devices
            webhooks
            reference
        }
        .listStyle(.insetGrouped)
        .settingsPage(String(localized: "API and Agents"))
        .task {
            await SettingsLoader.load()
            await load()
        }
        .refreshable { await load() }
        .sheet(isPresented: $makingAgentKey) { SettingsAgentKeySheet(mcpURL: mcpURL) { await load() } }
        .sheet(isPresented: $makingToken) { SettingsTokenSheet { await load() } }
        .sheet(isPresented: $addingHook) {
            SettingsAddWebhookSheet(events: hooks?["events"].array.compactMap(\.string) ?? []) { await load() }
        }
        .settingsConfirm($confirm)
        .settingsError($error)
    }

    // MARK: agents (MCP)

    private var agents: some View {
        Section {
            if site.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                SettingsCopyRow(label: String(localized: "MCP Server URL"), value: mcpURL)
                DisclosureGroup("Claude") {
                    SettingsSteps(steps: [String(localized: "Open Settings → Connectors → Add custom connector."), String(localized: "Name it Taskeni and paste the server URL."), String(localized: "Connect, then approve it in Taskeni.")])
                }
                DisclosureGroup("ChatGPT") {
                    SettingsSteps(steps: [String(localized: "Turn on developer mode in ChatGPT's settings."), String(localized: "Create a connector and paste the server URL."), String(localized: "ChatGPT opens Taskeni so you can approve it.")])
                }
                DisclosureGroup("Claude Code") {
                    SettingsCopyRow(label: String(localized: "Run"), value: "claude mcp add --transport http taskeni \(mcpURL)")
                    Text("Run /mcp in Claude Code to sign in through your browser, or use an agent API key.")
                        .font(.footnote).foregroundStyle(Palette.secondary)
                }
                DisclosureGroup("Cursor") {
                    SettingsCopyRow(label: String(localized: "Add to .cursor/mcp.json"), value: "{\n  \"mcpServers\": {\n    \"taskeni\": {\n      \"url\": \"\(mcpURL)\"\n    }\n  }\n}")
                }
            }
            if let connections {
                if connections.isEmpty {
                    Text("No agents connected yet.").foregroundStyle(Palette.secondary)
                }
                ForEach(connections, id: \.rowID) { c in
                    let name = c["name"].string ?? (c["kind"].string == "apiKey" ? String(localized: "API key") : String(localized: "Agent"))
                    let write = c["scopes"].array.contains("tasks:write")
                    HStack {
                        SettingsTwoLine(name, detail: (c["kind"].string == "apiKey" ? String(localized: "API key") : String(localized: "Signed in")) + " · " + String(localized: "last used \(SettingsDates.relative(c["lastUsedAt"].double))"))
                        Spacer(minLength: 8)
                        SettingsTag(text: write ? String(localized: "Read & write") : String(localized: "Read"), tone: write ? "peach" : "blue")
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { askDisconnect(c, name: name) } label: { Label("Disconnect", lucide: "x") }
                    }
                    .accessibilityAction(named: "Disconnect") { askDisconnect(c, name: name) }
                }
            }
            Button { makingAgentKey = true } label: { Label("Create Agent API Key", lucide: "key-round") }
                .disabled(site.isEmpty)
        } header: {
            Text("Agents (MCP)")
        } footer: {
            Text("Let Claude, ChatGPT and other AI agents read and update your tasks.")
        }
        .cellBackground()
    }

    private func askDisconnect(_ c: JSONValue, name: String) {
        confirm = SettingsConfirm(title: String(localized: "Disconnect \(name)?"), message: String(localized: "It loses access right away."), action: String(localized: "Disconnect")) { _ in
            run(ok: String(localized: "Agent disconnected")) { try await $0.mutation("mcp:revokeConnection", ["id": c["id"]]) }
        }
    }

    // MARK: API tokens

    private var apiTokens: some View {
        Section {
            if let tokens {
                let personal = tokens.filter { !Self.isDevice($0) }
                if personal.isEmpty { Text("No tokens yet.").foregroundStyle(Palette.secondary) }
                ForEach(personal, id: \.rowID) { t in
                    let name = t["name"].string ?? String(localized: "API token")
                    let write = t["scope"].string == "write"
                    HStack {
                        SettingsTwoLine(name, detail: tokenDetail(t))
                        Spacer(minLength: 8)
                        SettingsTag(text: write ? String(localized: "Read & write") : String(localized: "Read"), tone: write ? "peach" : "blue")
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { askRevoke(t, name: name) } label: { Label("Revoke", lucide: "x") }
                        Button { copyPrefix(t) } label: { Label("Copy Prefix", lucide: "copy") }.tint(Palette.swipeInfo)
                    }
                    .contextMenu {
                        Button { copyPrefix(t) } label: { Label("Copy Prefix", lucide: "copy") }
                        Button(role: .destructive) { askRevoke(t, name: name) } label: { Label("Revoke", lucide: "x") }
                    }
                    .accessibilityAction(named: "Revoke") { askRevoke(t, name: name) }
                    .accessibilityAction(named: "Copy Prefix") { copyPrefix(t) }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Button { makingToken = true } label: { Label("Create Token", lucide: "plus") }
                .accessibilityIdentifier("settings.developers.newToken")
        } header: {
            Text("API Tokens")
        } footer: {
            Text("For scripts and other apps that use the REST API.")
        }
        .cellBackground()
    }

    private func tokenDetail(_ t: JSONValue) -> String {
        let ws = account.workspaces.first { $0.id == t["wsId"].string }?.name ?? String(localized: "Another workspace")
        return [ws, (t["prefix"].string ?? "") + "…", String(localized: "last used \(SettingsDates.relative(t["lastUsedAt"].double))")].joined(separator: " · ")
    }

    private func copyPrefix(_ t: JSONValue) {
        Clipboard.copy(t["prefix"].string ?? "")
        SettingsDemo.toast(String(localized: "Token prefix copied"))
    }

    private func askRevoke(_ t: JSONValue, name: String) {
        confirm = SettingsConfirm(title: String(localized: "Revoke \(name)?"), message: String(localized: "Anything using it stops working right away."), action: String(localized: "Revoke Token")) { _ in
            run(ok: String(localized: "Token revoked")) { try await $0.mutation("rest:revokeToken", ["id": t["id"]]) }
        }
    }

    // MARK: devices

    @ViewBuilder
    private var devices: some View {
        let list = (tokens ?? []).filter(Self.isDevice)
        if !list.isEmpty {
            Section {
                ForEach(list, id: \.rowID) { t in
                    let name = (t["name"].string ?? String(localized: "Device")).components(separatedBy: " · ").first ?? String(localized: "Device")
                    let mine = isThisDevice(t)
                    HStack(spacing: 12) {
                        Icon(name.localizedCaseInsensitiveContains("mac") ? "monitor" : "smartphone", size: 22).foregroundStyle(Palette.secondary)
                        SettingsTwoLine(name, detail: mine ? String(localized: "This device") : String(localized: "Last used \(SettingsDates.relative(t["lastUsedAt"].double))"))
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions(edge: .trailing) {
                        if !mine {
                            Button(role: .destructive) { askSignOutDevice(t, name: name) } label: { Label("Sign Out", lucide: "log-out") }
                        }
                    }
                    .accessibilityActions {
                        if !mine { Button("Sign Out") { askSignOutDevice(t, name: name) } }
                    }
                }
            } header: {
                Text("Signed-In Devices")
            } footer: {
                Text("Swipe a device to sign it out.")
            }
            .cellBackground()
        }
    }

    private func askSignOutDevice(_ t: JSONValue, name: String) {
        confirm = SettingsConfirm(title: String(localized: "Revoke \(name)?"), message: String(localized: "The app on that device signs out and stops getting notifications."),
                                  action: String(localized: "Sign That Device Out")) { _ in
            run(ok: String(localized: "Device signed out")) { try await $0.mutation("rest:revokeToken", ["id": t["id"]]) }
        }
    }

    // MARK: webhooks

    private var webhooks: some View {
        Section {
            if !account.canManage {
                Text("Ask an owner or admin to set up webhooks.").foregroundStyle(Palette.secondary)
            } else if let hooks {
                let list = hooks["hooks"].array
                ForEach(list, id: \.rowID) { h in
                    NavigationLink {
                        SettingsWebhookDetailView(hookId: h["id"].string ?? "", events: hooks["events"].array.compactMap(\.string), initial: h) { await load() }
                            .toastHost()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(h["url"].string ?? "").foregroundStyle(Palette.ink).lineLimit(1).truncationMode(.middle)
                            HStack(spacing: 8) {
                                SettingsTag(text: h["active"].bool == true ? String(localized: "Active") : String(localized: "Paused"), tone: h["active"].bool == true ? "green" : "gray")
                                Text("\(h["events"].array.count) events").font(.subheadline).foregroundStyle(Palette.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if list.count < 10 {
                    Button { addingHook = true } label: { Label("Add Webhook", lucide: "webhook") }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            Text("Webhooks")
        } footer: {
            Text("Taskeni posts task and comment events to your endpoints.")
        }
        .cellBackground()
    }

    // MARK: REST reference

    @ViewBuilder
    private var reference: some View {
        if !site.isEmpty {
            Section {
                SettingsCopyRow(label: String(localized: "Base URL"), value: apiBase)
                DisclosureGroup("Endpoints") {
                    ForEach(Self.endpoints, id: \.1) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(e.0) \(e.1)").font(.footnote.monospaced()).foregroundStyle(Palette.ink)
                            Text(e.2).font(.caption).foregroundStyle(Palette.secondary)
                        }
                        .textSelection(.enabled)
                    }
                }
                SettingsCopyRow(label: String(localized: "Example"), value: "curl -H \"Authorization: Bearer tk_…\" \"\(apiBase)/tasks?mine=1&due=today\"")
            } header: {
                Text("REST API")
            } footer: {
                Text("Rate-limited per token.")
            }
            .cellBackground()
        }
    }

    private static let endpoints: [(String, String, String)] = [
        ("GET", "/me", String(localized: "You and the token's workspace")),
        ("GET", "/boards", String(localized: "Boards you can see")),
        ("GET", "/boards/:board/summary", String(localized: "Lists and task counts")),
        ("GET", "/tasks?mine=1&due=today|week|overdue&board=…&q=…", String(localized: "Find tasks")),
        ("GET", "/tasks/:task", String(localized: "One task, by key (TSK-12) or id")),
        ("POST", "/tasks", "{ board, list?, title, description?, assignees?, due_date?, due_time?, priority?, labels? }"),
        ("PATCH", "/tasks/:task", "{ title?, description?, assignees?, due_date?, due_time?, priority?, labels?, done?, list?, board? }"),
        ("POST", "/tasks/:task/comments", "{ body }"),
    ]

    // MARK: data

    private func load() async {
        #if DEBUG
        if SettingsDemo.isOn {
            site = "https://intent-heron-742.convex.site"
            if connections == nil { connections = SettingsFixtures.connections }
            if tokens == nil { tokens = SettingsFixtures.tokens }
            hooks = SettingsFixtures.webhooks
            return
        }
        #endif
        guard let client, let wsId = account.wsId else { return }
        let manage = account.canManage
        async let status = try? client.query("slack:status", ["wsId": .string(wsId)])
        async let conns = try? client.query("mcp:listConnections")
        async let toks = try? client.query("rest:listTokens")
        async let wh: JSONValue? = manage ? (try? await client.query("webhooks:list", ["wsId": .string(wsId)])) : nil
        if let s = await status?["siteUrl"].string { site = s.hasSuffix("/") ? String(s.dropLast()) : s }
        connections = await conns?.array ?? connections ?? []
        tokens = (await toks?.array ?? tokens ?? []).sorted { ($0["createdAt"].double ?? 0) > ($1["createdAt"].double ?? 0) }
        hooks = await wh ?? hooks
    }

    private func run(ok: String, _ work: @escaping (ConvexClient) async throws -> Void) {
        Task {
            if let e = await SettingsDemo.attempt({
                guard let client else { throw ConvexClient.Failure.signedOut }
                try await work(client)
                SettingsDemo.toast(ok)
                await load()
            }) { error = e }
        }
    }
}

// MARK: - Agent API key

private struct SettingsAgentKeySheet: View {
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
                        SettingsCopyRow(label: String(localized: "API Key"), value: key)
                        SettingsCopyRow(label: String(localized: "Claude Code"), value: "claude mcp add --transport http taskeni \(made["url"].string ?? mcpURL) --header \"Authorization: Bearer \(key)\"")
                    } footer: {
                        Text("Copy it now. It isn't shown again.")
                    }
                    .cellBackground()
                } else {
                    Section {
                        TextField("Name", text: $name, prompt: Text("Claude Code on my laptop"))
                        Picker("Access", selection: $write) {
                            Text("Read Only").tag(false)
                            Text("Read & Write").tag(true)
                        }
                    } footer: {
                        Text("For agents that can't sign in through a browser.")
                    }
                    .cellBackground()
                }
            }
            .groupedPage()
            .navigationTitle("Agent API Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if made == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        if working { ProgressView() } else { Button("Create", role: .confirm) { create() } }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } }
                }
            }
            .settingsError($error)
        }
        .interactiveDismissDisabled(made != nil)
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let scopes: [JSONValue] = write ? ["tasks:read", "tasks:write"] : ["tasks:read"]
        working = true
        Task {
            defer { working = false }
            if SettingsDemo.isOn {
                made = ["apiKey": "tk_mcp_demo_5f2a9c81e7d34b60", "url": .string(mcpURL)]
                return
            }
            do {
                guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                made = try await client.action("mcp:createApiKey", ["name": .string(trimmed.isEmpty ? "Agent key" : trimmed), "scopes": .array(scopes)])
                Haptics.success()
                await created()
            } catch { self.error = errorText(error) }
        }
    }
}

// MARK: - API token

private struct SettingsTokenSheet: View {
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
                        SettingsCopyRow(label: String(localized: "API Token"), value: token)
                    } footer: {
                        Text("Copy it now. It isn't shown again.")
                    }
                    .cellBackground()
                } else {
                    Section {
                        TextField("Name", text: $name, prompt: Text("Weekly report script"))
                            .accessibilityIdentifier("settings.token.name")
                        Picker("Workspace", selection: $wsId) {
                            ForEach(AccountStore.shared.memberWorkspaces) { Text($0.name).tag($0.id) }
                        }
                        Picker("Access", selection: $write) {
                            Text("Read").tag(false)
                            Text("Read & Write").tag(true)
                        }
                    }
                    .cellBackground()
                }
            }
            .groupedPage()
            .navigationTitle("New API Token")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if token == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        if working { ProgressView() } else {
                            Button("Create", role: .confirm) { create() }
                                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || wsId.isEmpty)
                        }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } }
                }
            }
            .settingsError($error)
        }
        .interactiveDismissDisabled(token != nil)
    }

    private func create() {
        working = true
        Task {
            defer { working = false }
            if SettingsDemo.isOn {
                token = "tk_demo_3c9e1f7a0b8d42e6a5"
                return
            }
            do {
                guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                let r = try await client.mutation("rest:createToken", [
                    "wsId": .string(wsId), "name": .string(name.trimmingCharacters(in: .whitespaces)), "scope": .string(write ? "write" : "read"),
                ])
                token = r["token"].string
                Haptics.success()
                await created()
            } catch { self.error = errorText(error) }
        }
    }
}

// MARK: - Webhooks

private struct SettingsAddWebhookSheet: View {
    let events: [String]
    let created: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var picked: Set<String> = []
    @State private var working = false
    @State private var secret: String?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let secret {
                    Section {
                        SettingsCopyRow(label: String(localized: "Signing Secret"), value: secret)
                    } footer: {
                        Text("Copy it now. It isn't shown again.")
                    }
                    .cellBackground()
                    Section {
                        SettingsCopyRow(label: String(localized: "Header"), value: "Taskeni-Signature: t=<unix>,v1=<hex HMAC-SHA256 of \"<t>.<body>\">")
                    } header: {
                        Text("Checking Deliveries")
                    } footer: {
                        Text("HMAC of the timestamp, a dot and the raw body.")
                    }
                    .cellBackground()
                } else {
                    Section {
                        TextField("Endpoint URL", text: $url, prompt: Text(verbatim: "https://example.com/taskeni"))
                            .keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    } header: {
                        Text("Endpoint URL")
                    } footer: {
                        Text("Gets a POST for each event you pick. Must use https://.")
                    }
                    .cellBackground()
                    Section("Events") {
                        ForEach(events, id: \.self) { e in
                            Toggle(e, isOn: Binding(get: { picked.contains(e) }, set: { on in if on { picked.insert(e) } else { picked.remove(e) } })).toggleStyle(TaskeniSwitchStyle())
                                .font(.body.monospaced())
                        }
                    }
                    .cellBackground()
                }
            }
            .groupedPage()
            .navigationTitle("Add Webhook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if secret == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        if working { ProgressView() } else {
                            Button("Add", role: .confirm) { add() }.disabled(url.trimmingCharacters(in: .whitespaces).isEmpty || picked.isEmpty)
                        }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } }
                }
            }
            .onAppear { if picked.isEmpty { picked = Set(events) } }
            .settingsError($error, title: String(localized: "Couldn't Add the Webhook"))
        }
        .interactiveDismissDisabled(secret != nil)
    }

    private func add() {
        working = true
        Task {
            defer { working = false }
            if SettingsDemo.isOn {
                secret = "whsec_demo_9a1c5e7f3b2d"
                return
            }
            do {
                guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { throw ConvexClient.Failure.signedOut }
                let r = try await client.mutation("webhooks:create", [
                    "wsId": .string(wsId), "url": .string(url.trimmingCharacters(in: .whitespaces)),
                    "events": .array(events.filter(picked.contains).map { .string($0) }),
                ])
                secret = r["secret"].string
                Haptics.success()
                await created()
            } catch { self.error = errorText(error) }
        }
    }
}

private struct SettingsWebhookDetailView: View {
    let hookId: String
    let events: [String]
    let initial: JSONValue
    let changed: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var hook: JSONValue?
    @State private var testing = false
    @State private var confirm: SettingsConfirm?
    @State private var error: String?

    var body: some View {
        let h = hook ?? initial
        Form {
            Section {
                SettingsCopyRow(label: String(localized: "URL"), value: h["url"].string ?? "")
                LabeledContent("Signing Secret", value: h["secretHint"].string ?? "")
                Toggle("Active", isOn: Binding(get: { h["active"].bool ?? false }, set: { update(["active": .bool($0)]) })).toggleStyle(TaskeniSwitchStyle())
            }
            .cellBackground()
            Section("Events") {
                let on = Set(h["events"].array.compactMap(\.string))
                ForEach(events, id: \.self) { e in
                    Toggle(e, isOn: Binding(get: { on.contains(e) }, set: { v in
                        var next = on
                        if v { next.insert(e) } else { next.remove(e) }
                        guard !next.isEmpty else {
                            error = String(localized: "Keep at least one event, or pause the webhook.")
                            return
                        }
                        update(["events": .array(events.filter(next.contains).map { .string($0) })])
                    })).toggleStyle(TaskeniSwitchStyle())
                    .font(.body.monospaced())
                }
            }
            .cellBackground()
            Section {
                SettingsActionButton(title: String(localized: "Send a Test Event"), icon: "send", working: testing) { test() }
                    .disabled(h["active"].bool != true || testing)
            }
            .cellBackground()
            Section("Recent Deliveries") {
                let deliveries = h["deliveries"].array
                if deliveries.isEmpty {
                    Text("None yet. Send a test to check your endpoint.").foregroundStyle(Palette.secondary)
                }
                ForEach(deliveries, id: \.rowID) { d in
                    let status = d["status"].string ?? ""
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            SettingsTag(text: status, tone: ["ok": "green", "pending": "yellow", "failed": "red"][status] ?? "gray")
                            Text(d["event"].string ?? "").font(.subheadline.monospaced()).foregroundStyle(Palette.ink)
                        }
                        Text([d["responseCode"].int.map { "HTTP \($0)" }, d["attempts"].int.map { String(localized: "\($0) \($0 == 1 ? "attempt" : "attempts")") }, Optional(SettingsDates.relative(d["at"].double))]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.footnote).foregroundStyle(Palette.secondary)
                        if let err = d["lastError"].string, status != "ok" {
                            Text(err).font(.footnote).foregroundStyle(Palette.danger).lineLimit(3)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .cellBackground()
            Section {
                Button("Delete Webhook", role: .destructive) {
                    confirm = SettingsConfirm(title: String(localized: "Delete This Webhook?"),
                                              message: String(localized: "Deliveries to \(h["url"].string ?? "this URL") stop, and its delivery log is removed."),
                                              action: String(localized: "Delete Webhook")) { _ in remove() }
                }
            }
            .cellBackground()
        }
        .settingsPage(String(localized: "Webhook"))
        .settingsConfirm($confirm)
        .settingsError($error)
    }

    private var client: ConvexClient? { AppState.shared.session.convex() }

    private func reload() async {
        if SettingsDemo.isOn { return }
        guard let client, let wsId = AccountStore.shared.wsId,
              let list = try? await client.query("webhooks:list", ["wsId": .string(wsId)]) else { return }
        hook = list["hooks"].array.first { $0["id"].string == hookId }
    }

    private func update(_ fields: [String: JSONValue]) {
        Task {
            if let e = await SettingsDemo.attempt({
                guard let client else { throw ConvexClient.Failure.signedOut }
                var args = fields
                args["id"] = .string(hookId)
                try await client.mutation("webhooks:update", args)
                await reload()
                await changed()
            }) { error = e }
        }
    }

    private func test() {
        testing = true
        Task {
            defer { testing = false }
            if let e = await SettingsDemo.attempt({
                guard let client else { throw ConvexClient.Failure.signedOut }
                try await client.mutation("webhooks:test", ["id": .string(hookId)])
                SettingsDemo.toast(String(localized: "Test event sent"))
                try? await Task.sleep(for: .seconds(2))
                await reload()
            }) { error = e }
        }
    }

    private func remove() {
        Task {
            if let e = await SettingsDemo.attempt({
                guard let client else { throw ConvexClient.Failure.signedOut }
                try await client.mutation("webhooks:remove", ["id": .string(hookId)])
                SettingsDemo.toast(String(localized: "Webhook deleted"))
                await changed()
            }) { error = e } else if !SettingsDemo.isOn { dismiss() }
        }
    }
}
