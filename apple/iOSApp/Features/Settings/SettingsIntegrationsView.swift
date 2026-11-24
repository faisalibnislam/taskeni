import SwiftUI
import TaskeniKit

/// A board an integration can post from or add to.
struct SettingsIntegrationBoard: Identifiable, Hashable {
    let id: String
    let name: String
    let isPrivate: Bool
}

/// Settings › Integrations: Slack, GitHub and the calendar feed. Owners and admins connect and
/// configure them; everyone else sees their state.
struct SettingsIntegrationsView: View {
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
    @State private var status: JSONValue?
    @State private var ical: JSONValue?
    @State private var boards: [SettingsIntegrationBoard] = []
    @State private var working: String?
    @State private var githubSetup: GitHubSetup?
    @State private var feed: FeedLink?
    @State private var confirm: SettingsConfirm?
    @State private var error: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    private var client: ConvexClient? { AppState.shared.session.convex() }

    var body: some View {
        Form {
            slack
            github
            calendar
        }
        .settingsPage(String(localized: "Integrations"))
        .task {
            await SettingsLoader.load()
            await load()
        }
        .refreshable { await load() }
        .sheet(item: $githubSetup) { s in SettingsGitHubSetupSheet(url: s.url, secret: s.secret) }
        .sheet(item: $feed) { f in SettingsCalendarFeedSheet(url: f.url) }
        .settingsConfirm($confirm)
        .settingsError($error)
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
                        SettingsActionButton(title: String(localized: "Connect Slack"), icon: "link", working: working == "slack") { connectSlack() }
                            .disabled(working != nil)
                    } else {
                        Text("Slack isn't connected. Ask an owner or admin to connect it.").foregroundStyle(Palette.secondary)
                    }
                } else {
                    connected(String(localized: "Connected to \(s["teamName"].string ?? "Slack")"),
                              detail: String(localized: "Posts to #\(Self.channel(s)) · connected \(SettingsDates.relative(s["connectedAt"].double))"))
                    NavigationLink {
                        SettingsSlackConfigView(slack: s, events: status["slackEvents"].array.compactMap(\.string), boards: boards, canManage: account.canManage) { await load() }
                            .toastHost()
                    } label: {
                        LabeledContent("What Gets Posted", value: Self.summary(s))
                    }
                    if account.canManage {
                        Button("Disconnect Slack", role: .destructive) {
                            confirm = SettingsConfirm(title: String(localized: "Disconnect Slack?"),
                                                      message: String(localized: "Taskeni stops posting to #\(Self.channel(s))."),
                                                      action: String(localized: "Disconnect")) { _ in disconnect("slack") }
                        }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            Label { Text("Slack") } icon: { SettingsTile(icon: "message-square", tone: "lavender") }
        } footer: {
            Text("Post updates, preview links, and make tasks from messages.")
        }
        .cellBackground()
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

    private func connected(_ title: String, detail: String) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            SettingsTwoLine(title, detail: detail)
                .frame(maxWidth: typeSize.isAccessibilitySize ? nil : .infinity, alignment: .leading)
            SettingsTag(text: String(localized: "Connected"), tone: "green")
        }
        .accessibilityElement(children: .combine)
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
                        SettingsActionButton(title: String(localized: "Connect GitHub"), icon: "link", working: working == "github") { connectGitHub() }
                            .disabled(working != nil)
                    } else {
                        Text("GitHub isn't connected. Ask an owner or admin to connect it.").foregroundStyle(Palette.secondary)
                    }
                } else {
                    connected(String(localized: "Webhook connected"), detail: String(localized: "Since \(SettingsDates.relative(gh["connectedAt"].double))"))
                    Toggle(isOn: Binding(get: { gh["autoComplete"].bool ?? false }, set: { setAutoComplete($0) })) {
                        SettingsTwoLine(String(localized: "Complete Tasks When a Linked PR Merges"), detail: String(localized: "Moves the task to the completion list."))
                    }.toggleStyle(TaskeniSwitchStyle())
                    .disabled(!account.canManage || working != nil)
                    if let url = gh["webhookUrl"].string { SettingsCopyRow(label: String(localized: "Payload URL"), value: url) }
                    if account.canManage {
                        Button("Make a New Secret") {
                            confirm = SettingsConfirm(title: String(localized: "Make a New Webhook Secret?"), message: String(localized: "Paste the new one into GitHub."),
                                                      action: String(localized: "Make a New Secret"), destructive: false) { _ in connectGitHub() }
                        }
                        Button("Disconnect GitHub", role: .destructive) {
                            confirm = SettingsConfirm(title: String(localized: "Disconnect GitHub?"), message: String(localized: "Remove the webhook in GitHub too."),
                                                      action: String(localized: "Disconnect")) { _ in disconnect("github") }
                        }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            Label { Text("GitHub") } icon: { SettingsTile(icon: "git-pull-request", tone: "gray") }
        } footer: {
            Text("Mention a task key like TSK-12 in a pull request to link it.")
        }
        .cellBackground()
    }

    private func connectGitHub() {
        run("github") {
            guard let wsId = account.wsId else { return }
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
                    Button("Get a New Link") {
                        confirm = SettingsConfirm(title: String(localized: "Get a New Calendar Link?"), message: String(localized: "Calendars using the old link stop updating."),
                                                  action: String(localized: "Get a New Link")) { _ in createFeed() }
                    }
                    .disabled(working != nil)
                    Button("Turn Off", role: .destructive) {
                        confirm = SettingsConfirm(title: String(localized: "Turn Off the Calendar Link?"), message: String(localized: "The link stops working and subscribed calendars stop updating."),
                                                  action: String(localized: "Turn Off")) { _ in feedOff() }
                    }
                } else {
                    SettingsActionButton(title: String(localized: "Create Calendar Link"), icon: "calendar", working: working == "feed") { createFeed() }
                        .disabled(working != nil)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            Label { Text("Calendar Feed") } icon: { SettingsTile(icon: "calendar-days", tone: "red") }
        } footer: {
            Text(ical?["enabled"].bool == true ? "Lost the link? Get a new one." : "Your assigned tasks in your calendar app.")
        }
        .cellBackground()
    }

    private func createFeed() {
        run("feed") {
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
            boards = SettingsFixtures.boards.map { SettingsIntegrationBoard(id: $0.id, name: $0.name, isPrivate: $0.isPrivate) }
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
                return SettingsIntegrationBoard(id: id, name: b["name"].string ?? String(localized: "Board"), isPrivate: b["visibility"].string == "private")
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

private struct SettingsSlackConfigView: View {
    let slack: JSONValue
    let events: [String]
    let boards: [SettingsIntegrationBoard]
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
        Form {
            Section("Post These Events") {
                ForEach(events, id: \.self) { e in
                    Toggle(Self.labels[e] ?? e, isOn: Binding(get: { chosen.contains(e) }, set: { on in
                        if on { chosen.insert(e) } else { chosen.remove(e) }
                    })).toggleStyle(TaskeniSwitchStyle())
                }
            }
            .cellBackground()
            Section {
                Toggle("All Boards Everyone Can See", isOn: Binding(get: { allBoards }, set: { on in
                    allBoards = on
                    if !on, boardIds.isEmpty { boardIds = Set(boards.filter { !$0.isPrivate }.map(\.id)) }
                })).toggleStyle(TaskeniSwitchStyle())
                if !allBoards {
                    ForEach(boards) { b in
                        Button {
                            if boardIds.contains(b.id) { boardIds.remove(b.id) } else { boardIds.insert(b.id) }
                        } label: {
                            HStack {
                                Text(b.name).foregroundStyle(Palette.ink)
                                if b.isPrivate { Icon("lock", size: 14, label: String(localized: "Private")).foregroundStyle(Palette.secondary) }
                                Spacer()
                                if boardIds.contains(b.id) { Image(lucide: "check").foregroundStyle(Palette.accent) }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(boardIds.contains(b.id) ? .isSelected : [])
                    }
                }
            } header: {
                Text("From These Boards")
            } footer: {
                if !allBoards, boardIds.isEmpty {
                    Text("Pick at least one board, or post from all boards.").foregroundStyle(Palette.danger)
                } else {
                    Text("Private boards are never posted unless you pick them.")
                }
            }
            .cellBackground()
            Section {
                Picker("Add Tasks To", selection: $defaultBoard) {
                    Text("Starred or First Board").tag("")
                    ForEach(boards) { Text($0.name).tag($0.id) }
                }
            } header: {
                Text("Create Task from Slack")
            } footer: {
                Text("Created as the member with the Slack user's email.")
            }
            .cellBackground()
        }
        .disabled(!canManage)
        .settingsPage(String(localized: "Slack"))
        .toolbar {
            if canManage {
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button("Save", role: .confirm) { save() }.disabled(!allBoards && boardIds.isEmpty)
                    }
                }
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

private struct SettingsGitHubSetupSheet: View {
    let url: String
    let secret: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label {
                        Text("Copy the secret now. It isn't shown again; make a new one if you lose it.").foregroundStyle(Palette.warning)
                    } icon: {
                        Icon("triangle-alert", size: 18).foregroundStyle(Palette.warning)
                    }
                    .font(.subheadline)
                }
                .cellBackground()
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
                .cellBackground()
                Section {
                    SettingsCopyRow(label: String(localized: "Payload URL"), value: url)
                    SettingsCopyRow(label: String(localized: "Secret"), value: secret)
                }
                .cellBackground()
            }
            .settingsPage(String(localized: "Connect GitHub"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } } }
        }
        .interactiveDismissDisabled()
    }
}

// MARK: - Calendar feed

private struct SettingsCalendarFeedSheet: View {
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
        NavigationStack {
            Form {
                Section {
                    if let webcal {
                        Button { openURL(webcal) } label: { Label("Subscribe in Calendar", lucide: "calendar") }
                    }
                    SettingsCopyRow(label: String(localized: "Calendar Link"), value: url.absoluteString)
                    ShareLink(item: url) { Label("Share Link", lucide: "share-2") }
                } footer: {
                    Text("Copy it now and keep it private.")
                }
                .cellBackground()
                Section("Other Calendars") {
                    SettingsSteps(steps: [
                        String(localized: "**Google Calendar** (on the web): Other calendars → + → From URL, then paste the link."),
                        String(localized: "**Outlook**: Add calendar → Subscribe from web, then paste the link."),
                        String(localized: "**Calendar on a Mac**: File → New Calendar Subscription, then paste the link."),
                    ])
                }
                .cellBackground()
            }
            .settingsPage(String(localized: "Calendar Link"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } } }
        }
        .interactiveDismissDisabled()
    }
}
