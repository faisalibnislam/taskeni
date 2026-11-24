import AppKit
import SwiftUI
import TaskeniKit

/// A board an integration can post from or add to.
struct IntegrationBoard: Identifiable, Hashable {
    let id: String
    let name: String
    let isPrivate: Bool
}

/// Workspace › Integrations: Slack, GitHub, the calendar feed, AI agents over MCP, and the
/// email-to-task note. Owners and admins connect and configure them; everyone else sees their state.
struct WorkspaceIntegrationsPage: View {
    private struct GitHubSetup: Identifiable {
        let url: String
        let secret: String
        var id: String { secret }
    }
    private struct FeedLink: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

    private var account: AccountStore { AccountStore.shared }
    @Environment(\.showWorkspacePage) private var showPage
    @State private var status: JSONValue?
    @State private var ical: JSONValue?
    @State private var boards: [IntegrationBoard] = []
    @State private var working: String?
    @State private var githubSetup: GitHubSetup?
    @State private var feed: FeedLink?
    @State private var configuringSlack = false
    @State private var confirm: SettingsConfirm?
    @State private var error: String?
    private var client: ConvexClient? { AppState.shared.session.convex() }

    private var site: String {
        let s = status?["siteUrl"].string ?? ""
        return s.hasSuffix("/") ? String(s.dropLast()) : s
    }

    var body: some View {
        Form {
            slack
            github
            calendar
            agents
            email
        }
        .workspacePage()
        .task {
            await SettingsLoader.load()
            await load()
        }
        .sheet(item: $githubSetup) { s in GitHubSetupSheet(url: s.url, secret: s.secret) }
        .sheet(item: $feed) { f in CalendarFeedSheet(url: f.url) }
        .sheet(isPresented: $configuringSlack) {
            if let status {
                SlackConfigSheet(slack: status["slack"], events: status["slackEvents"].array.compactMap(\.string), boards: boards,
                                 canManage: account.canManage) { await load() }
            }
        }
        .settingsConfirm($confirm)
        .settingsError($error)
    }

    private func header(_ title: String, icon: String, tone: String) -> some View {
        Label { Text(title) } icon: { SettingsTile(icon: icon, tone: tone) }
    }

    private func connected(_ title: String, detail: String) -> some View {
        HStack(spacing: 8) {
            SettingsTwoLine(title, detail: detail)
                .frame(maxWidth: .infinity, alignment: .leading)
            SettingsTag(text: String(localized: "Connected"), tone: "green")
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Slack

    @ViewBuilder
    private var slack: some View {
        Section {
            if let status {
                let s = status["slack"]
                if status["slackAvailable"].bool != true {
                    Text("Slack isn't set up on this server yet.").foregroundStyle(Palette.secondary)
                } else if s.isNull {
                    if account.canManage {
                        LabeledContent {
                            SettingsActionButton(title: String(localized: "Connect Slack…"), working: working == "slack") { connectSlack() }
                                .disabled(working != nil)
                                .accessibilityIdentifier("workspace.slack.connect")
                        } label: {
                            Text("Not connected").foregroundStyle(Palette.secondary)
                        }
                    } else {
                        Text("Slack isn't connected. Ask an owner or admin to connect it.").foregroundStyle(Palette.secondary)
                    }
                } else {
                    connected(String(localized: "Connected to \(s["teamName"].string ?? "Slack")"),
                              detail: String(localized: "Posts to #\(Self.channel(s)) · connected \(SettingsDates.relative(s["connectedAt"].double))"))
                    LabeledContent("What Gets Posted") {
                        HStack(spacing: 8) {
                            Text(Self.summary(s)).foregroundStyle(Palette.secondary)
                            Button(account.canManage ? "Edit…" : "View…") { configuringSlack = true }
                                .accessibilityIdentifier("workspace.slack.configure")
                        }
                    }
                    if account.canManage {
                        LabeledContent {
                            Button("Disconnect…", role: .destructive) {
                                confirm = SettingsConfirm(title: String(localized: "Disconnect Slack?"),
                                                          message: String(localized: "Taskeni stops posting to #\(Self.channel(s))."),
                                                          action: String(localized: "Disconnect")) { _ in disconnect("slack") }
                            }
                        } label: { Text("Disconnect Slack") }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            header("Slack", icon: "message-square", tone: "lavender")
        } footer: {
            Text("Post updates, preview links, and make tasks from messages.").foregroundStyle(Palette.secondary)
        }
    }

    private static func channel(_ s: JSONValue) -> String {
        let c = (s["channelName"].string ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        return c.isEmpty ? String(localized: "the channel") : c
    }

    private static func summary(_ s: JSONValue) -> String {
        let n = s["events"].array.count
        let b = s["boardIds"].array.count
        let events = String(localized: "\(n) \(n == 1 ? "event" : "events")")
        return events + " · " + (b == 0 ? String(localized: "all shared boards") : String(localized: "\(b) \(b == 1 ? "board" : "boards")"))
    }

    private func connectSlack() {
        run("slack") {
            guard let wsId = account.wsId else { return }
            let r = try await requireClient().mutation("slack:startInstall", ["wsId": .string(wsId), "app": true])
            guard let s = r["url"].string, let url = URL(string: s) else { throw ConvexClient.Failure.server("") }
            let callback = await SystemSignInSheet.shared.run(url)
            let result = callback.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "result" }?.value } ?? "cancelled"
            switch result {
            case "connected": SettingsDemo.toast(String(localized: "Slack connected. Pick what gets posted."))
            case "cancelled": break
            case "expired": throw ConvexClient.Failure.function(String(localized: "The request expired. Start again from here."))
            default: throw ConvexClient.Failure.function(String(localized: "Slack didn't connect. Try again."))
            }
            await load()
        }
    }

    // MARK: GitHub

    @ViewBuilder
    private var github: some View {
        Section {
            if let status {
                let gh = status["github"]
                if gh.isNull {
                    if account.canManage {
                        LabeledContent {
                            SettingsActionButton(title: String(localized: "Connect GitHub…"), working: working == "github") { connectGitHub() }
                                .disabled(working != nil)
                        } label: {
                            Text("Not connected").foregroundStyle(Palette.secondary)
                        }
                    } else {
                        Text("GitHub isn't connected. Ask an owner or admin to connect it.").foregroundStyle(Palette.secondary)
                    }
                } else {
                    connected(String(localized: "Webhook connected"), detail: String(localized: "Since \(SettingsDates.relative(gh["connectedAt"].double))"))
                    Toggle(isOn: Binding(get: { gh["autoComplete"].bool ?? false }, set: { setAutoComplete($0) })) {
                        SettingsTwoLine(String(localized: "Complete Tasks When a Linked PR Merges"), detail: String(localized: "Moves the task to the completion list."))
                    }
                        .toggleStyle(TaskeniSwitchStyle())
                    .disabled(!account.canManage || working != nil)
                    if let url = gh["webhookUrl"].string { SettingsCopyRow(label: String(localized: "Payload URL"), value: url) }
                    if account.canManage {
                        HStack {
                            Button("Make a New Secret…") {
                                confirm = SettingsConfirm(title: String(localized: "Make a New Webhook Secret?"), message: String(localized: "Paste the new one into GitHub."),
                                                          action: String(localized: "Make a New Secret"), destructive: false) { _ in connectGitHub() }
                            }
                            Spacer()
                            Button("Disconnect…", role: .destructive) {
                                confirm = SettingsConfirm(title: String(localized: "Disconnect GitHub?"), message: String(localized: "Remove the webhook in GitHub too."),
                                                          action: String(localized: "Disconnect")) { _ in disconnect("github") }
                            }
                        }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            header("GitHub", icon: "git-pull-request", tone: "gray")
        } footer: {
            Text("Mention a task key like TSK-12 in a pull request to link it.").foregroundStyle(Palette.secondary)
        }
    }

    private func connectGitHub() {
        run("github") {
            guard let wsId = account.wsId else { return }
            if SettingsDemo.isOn { return }
            let r = try await requireClient().mutation("github:connect", ["wsId": .string(wsId)])
            githubSetup = GitHubSetup(url: r["webhookUrl"].string ?? "", secret: r["secret"].string ?? "")
            await load()
        }
    }

    private func setAutoComplete(_ on: Bool) {
        run("github") {
            guard let wsId = account.wsId else { return }
            try await requireClient().mutation("github:configure", ["wsId": .string(wsId), "autoComplete": .bool(on)])
            await load()
        }
    }

    // MARK: Calendar feed

    @ViewBuilder
    private var calendar: some View {
        Section {
            if let ical {
                if ical["enabled"].bool == true {
                    LabeledContent("Calendar Link") { SettingsTag(text: String(localized: "On"), tone: "green") }
                    HStack {
                        Button("Get a New Link…") {
                            confirm = SettingsConfirm(title: String(localized: "Get a New Calendar Link?"), message: String(localized: "Calendars using the old link stop updating."),
                                                      action: String(localized: "Get a New Link")) { _ in createFeed() }
                        }
                        .disabled(working != nil)
                        Spacer()
                        Button("Turn Off…", role: .destructive) {
                            confirm = SettingsConfirm(title: String(localized: "Turn Off the Calendar Link?"), message: String(localized: "The link stops working and subscribed calendars stop updating."),
                                                      action: String(localized: "Turn Off")) { _ in feedOff() }
                        }
                    }
                } else {
                    LabeledContent {
                        SettingsActionButton(title: String(localized: "Create Calendar Link"), working: working == "feed") { createFeed() }
                            .disabled(working != nil)
                    } label: {
                        Text("Off").foregroundStyle(Palette.secondary)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            header(String(localized: "Calendar Feed"), icon: "calendar-days", tone: "red")
        } footer: {
            Text(ical?["enabled"].bool == true ? "Lost the link? Get a new one." : "Your assigned tasks in Calendar or any calendar app.").foregroundStyle(Palette.secondary)
        }
    }

    private func createFeed() {
        run("feed") {
            if SettingsDemo.isOn { return }
            let r = try await requireClient().mutation("platform:createIcalFeed")
            if let s = r["url"].string, let url = URL(string: s) { feed = FeedLink(url: url) }
            await load()
        }
    }

    private func feedOff() {
        run("feed") {
            try await requireClient().mutation("platform:revokeIcalFeed")
            SettingsDemo.toast(String(localized: "Calendar link turned off"))
            await load()
        }
    }

    // MARK: AI agents (MCP)

    @ViewBuilder
    private var agents: some View {
        Section {
            if site.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                SettingsCopyRow(label: String(localized: "MCP Server URL"), value: site + "/mcp")
                LabeledContent {
                    Button("Set Up an Agent…") { showPage(.developers) }
                } label: {
                    SettingsTwoLine(String(localized: "Claude, ChatGPT, Claude Code, Cursor"), detail: String(localized: "Steps for each, connected agents and agent API keys are in API & Agents."))
                }
            }
        } header: {
            header(String(localized: "AI Agents (MCP)"), icon: "bot", tone: "blue")
        } footer: {
            Text("Let AI agents read and update your tasks, with your approval.").foregroundStyle(Palette.secondary)
        }
    }

    // MARK: email to task

    private var email: some View {
        Section {
            Text("Each board can have its own private address. Set it from the board's menu. Only members who can see the board can send to it.")
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            header(String(localized: "Email to Task"), icon: "mail", tone: "green")
        } footer: {
            Text("Forward an email to a board to make a task.").foregroundStyle(Palette.secondary)
        }
    }

    // MARK: data

    private func requireClient() throws -> ConvexClient {
        guard let client else { throw ConvexClient.Failure.signedOut }
        return client
    }

    private func load() async {
        #if DEBUG
        if SettingsDemo.isOn {
            status = SettingsFixtures.integrations
            ical = SettingsFixtures.ical
            boards = SettingsFixtures.boards.map { IntegrationBoard(id: $0.id, name: $0.name, isPrivate: $0.isPrivate) }
            return
        }
        #endif
        guard let client, let wsId = account.wsId else { return }
        async let s = try? client.query("slack:status", ["wsId": .string(wsId)])
        async let i = try? client.query("platform:icalStatus")
        async let core = try? client.query("app:workspaceCore", ["wsId": .string(wsId)])
        status = await s
        ical = await i
        if let list = await core?["boards"].array {
            boards = list.compactMap { b in
                guard let id = b["id"].string, b["archived"].bool != true else { return nil }
                return IntegrationBoard(id: id, name: b["name"].string ?? String(localized: "Board"), isPrivate: b["visibility"].string == "private")
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private func disconnect(_ kind: String) {
        run(kind) {
            guard let wsId = account.wsId else { return }
            try await requireClient().mutation("\(kind):disconnect", ["wsId": .string(wsId)])
            SettingsDemo.toast(kind == "slack" ? String(localized: "Slack disconnected") : String(localized: "GitHub disconnected"))
            await load()
        }
    }

    private func run(_ id: String, _ work: @escaping () async throws -> Void) {
        working = id
        Task {
            defer { working = nil }
            if let e = await SettingsDemo.attempt(work) { error = e }
        }
    }
}

// MARK: - Slack settings

private struct SlackConfigSheet: View {
    let slack: JSONValue
    let events: [String]
    let boards: [IntegrationBoard]
    let canManage: Bool
    let saved: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var allBoards = true
    @State private var boardIds: Set<String> = []
    @State private var defaultBoard = ""
    @State private var saving = false
    @State private var error: String?

    private static let labels = [
        "task.created": String(localized: "New Tasks"), "task.moved": String(localized: "Tasks Moved"),
        "task.completed": String(localized: "Completed"), "comment.created": String(localized: "Comments"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(events, id: \.self) { e in
                        Toggle(Self.labels[e] ?? e, isOn: Binding(get: { chosen.contains(e) }, set: { on in
                            if on { chosen.insert(e) } else { chosen.remove(e) }
                        }))
                            .toggleStyle(TaskeniSwitchStyle())
                    }
                } header: {
                    Text("Slack Settings").font(.headline)
                    Text("Post These Events")
                }
                Section {
                    Toggle("All Boards Everyone Can See", isOn: Binding(get: { allBoards }, set: { on in
                        allBoards = on
                        if !on, boardIds.isEmpty { boardIds = Set(boards.filter { !$0.isPrivate }.map(\.id)) }
                    }))
                        .toggleStyle(TaskeniSwitchStyle())
                    if !allBoards {
                        ForEach(boards) { b in
                            Toggle(isOn: Binding(get: { boardIds.contains(b.id) }, set: { on in
                                if on { boardIds.insert(b.id) } else { boardIds.remove(b.id) }
                            })) {
                                HStack(spacing: 6) {
                                    Text(b.name)
                                    if b.isPrivate { Icon("lock", size: 12, label: String(localized: "Private")).foregroundStyle(Palette.secondary) }
                                }
                            }
                                .toggleStyle(TaskeniSwitchStyle())
                        }
                    }
                } header: {
                    Text("From These Boards")
                } footer: {
                    if !allBoards, boardIds.isEmpty {
                        Text("Pick at least one board, or post from all boards.").foregroundStyle(Palette.danger)
                    } else {
                        Text("Private boards are never posted unless you pick them.").foregroundStyle(Palette.secondary)
                    }
                }
                Section {
                    Picker("Add Tasks To", selection: $defaultBoard) {
                        Text("Starred or First Board").tag("")
                        ForEach(boards) { Text($0.name).tag($0.id) }
                    }
                } header: {
                    Text("Create Task from Slack")
                } footer: {
                    Text("Created as the member with the Slack user's email.").foregroundStyle(Palette.secondary)
                }
            }
            .disabled(!canManage)
            .workspaceSheet(width: 480, minHeight: 420)
            if canManage {
                WorkspaceSheetButtons(confirm: String(localized: "Save"), working: saving, disabled: !allBoards && boardIds.isEmpty,
                                      cancel: { dismiss() }, run: save)
            } else {
                WorkspaceSheetDone { dismiss() }
            }
        }
        .onAppear {
            chosen = Set(slack["events"].array.compactMap(\.string))
            let ids = slack["boardIds"].array.compactMap(\.string)
            allBoards = ids.isEmpty
            boardIds = Set(ids)
            defaultBoard = slack["defaultBoardId"].string ?? ""
        }
        .settingsError($error)
    }

    private func save() {
        saving = true
        let args: [String: JSONValue] = [
            "wsId": .string(AccountStore.shared.wsId ?? ""),
            "events": .array(events.filter(chosen.contains).map { .string($0) }),
            "boardIds": .array(allBoards ? [] : boards.map(\.id).filter(boardIds.contains).map { .string($0) }),
            "defaultBoardId": defaultBoard.isEmpty ? .null : .string(defaultBoard),
        ]
        Task {
            defer { saving = false }
            if let e = await SettingsDemo.attempt({
                guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                try await client.mutation("slack:configure", args)
                await saved()
                SettingsDemo.toast(String(localized: "Slack settings saved"))
            }) {
                error = e
            } else {
                dismiss()
            }
        }
    }
}

// MARK: - GitHub setup

private struct GitHubSetupSheet: View {
    let url: String
    let secret: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Label {
                        Text("Copy the secret now. It isn't shown again; make a new one if you lose it.").foregroundStyle(Palette.warning)
                    } icon: {
                        Icon("triangle-alert", size: 16).foregroundStyle(Palette.warning)
                    }
                } header: {
                    Text("Connect GitHub").font(.headline)
                }
                Section("In GitHub") {
                    SettingsSteps(steps: [
                        String(localized: "Open the repository (or organization) → **Settings** → **Webhooks** → **Add webhook**."),
                        String(localized: "Payload URL: paste the URL below."),
                        String(localized: "Content type: **application/json**."),
                        String(localized: "Secret: paste the secret below."),
                        String(localized: "Under “Which events”, choose “Let me select individual events” and tick **Pull requests**."),
                        String(localized: "Save. GitHub sends a ping, and new pull requests that mention a task key link to it."),
                    ])
                }
                Section {
                    SettingsCopyRow(label: String(localized: "Payload URL"), value: url)
                    SettingsCopyRow(label: String(localized: "Secret"), value: secret)
                }
            }
            .workspaceSheet(width: 520, minHeight: 460)
            WorkspaceSheetDone { dismiss() }
        }
        .interactiveDismissDisabled()
    }
}

// MARK: - Calendar feed

private struct CalendarFeedSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    /// The same feed as webcal://, which Calendar offers to subscribe to.
    private var webcal: URL? {
        var c = URLComponents(url: url, resolvingAgainstBaseURL: false)
        c?.scheme = "webcal"
        return c?.url
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    SettingsCopyRow(label: String(localized: "Calendar Link"), value: url.absoluteString)
                    if let webcal {
                        Button { openURL(webcal) } label: { Label("Subscribe in Calendar", lucide: "calendar") }
                    }
                } header: {
                    Text("Calendar Link").font(.headline)
                } footer: {
                    Text("Copy it now and keep it private.").foregroundStyle(Palette.secondary)
                }
                Section("Other Calendars") {
                    SettingsSteps(steps: [
                        String(localized: "**Google Calendar** (on the web): Other calendars → + → From URL, then paste the link."),
                        String(localized: "**Outlook**: Add calendar → Subscribe from web, then paste the link."),
                    ])
                }
            }
            .workspaceSheet(width: 500, minHeight: 340)
            WorkspaceSheetDone { dismiss() }
        }
        .interactiveDismissDisabled()
    }
}
