import SwiftUI
import TaskeniKit

/// Slack, GitHub and the calendar feed (the web app's Settings → Integrations, plus the
/// calendar link from Settings → Notifications).
struct IntegrationsView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var status: JSONValue?
    @State private var ical: JSONValue?
    @State private var boards: [IntegrationBoard] = []
    @State private var working: String?
    @State private var githubSetup: GitHubSetup?
    @State private var feedURL: FeedLink?
    @State private var confirm: Confirm?
    @State private var error: String?

    private enum Confirm: String, Identifiable {
        case disconnectSlack, reconnectGitHub, disconnectGitHub, newFeed, feedOff
        var id: String { rawValue }
    }

    private var client: ConvexClient? { AppState.shared.session.convex() }

    var body: some View {
        Form {
            slack
            github
            calendar
        }
        .settingsPage("Integrations")
        .tkPageCover(item: $githubSetup) { GitHubSetupSheet(setup: $0) }
        .tkPageCover(item: $feedURL) { CalendarFeedSheet(url: $0.url) }
        .tkConfirm(isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), title: confirmTitle,
                   message: confirm.map(confirmMessage),
                   confirmTitle: { switch confirm {
                   case .disconnectSlack: return "Disconnect Slack"
                   case .reconnectGitHub: return "Make a new secret"
                   case .disconnectGitHub: return "Disconnect GitHub"
                   case .newFeed: return "Get a new link"
                   case .feedOff: return "Turn off the link"
                   case nil: return "OK"
                   } }(),
                   destructive: confirm == .disconnectSlack || confirm == .disconnectGitHub || confirm == .feedOff) {
            switch confirm {
            case .disconnectSlack: run("slack") { try await disconnect("slack") }
            case .reconnectGitHub: connectGitHub()
            case .disconnectGitHub: run("github") { try await disconnect("github") }
            case .newFeed: createFeed()
            case .feedOff:
                run("feed") {
                    try await requireClient().mutation("platform:revokeIcalFeed")
                    AppState.shared.toast = ToastMessage(text: "Calendar link turned off")
                    await load()
                }
            case nil: break
            }
        }
        .errorAlert($error)
        .task { await load() }
        .refreshable { await load() }
    }

    // MARK: Slack

    @ViewBuilder
    private var slack: some View {
        Section {
            if let status {
                if status["slackAvailable"].bool != true {
                    Text("Slack isn't set up on this server yet.").foregroundStyle(Theme.ink3)
                } else if status["slack"].isNull {
                    if account.canManage {
                        Button { connectSlack() } label: {
                            HStack {
                                TKLabel("Connect Slack", icon: "link")
                                if working == "slack" { Spacer(); TKSpinner().foregroundStyle(TK.ink3) }
                            }
                        }
                        .disabled(working != nil)
                    } else {
                        Text("Slack isn't connected. Ask an owner or admin to connect it.").foregroundStyle(Theme.ink3)
                    }
                } else {
                    let s = status["slack"]
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Connected to \(s["teamName"].string ?? "Slack")").foregroundStyle(Theme.ink)
                            Text("Posts to #\((s["channelName"].string ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "#"))) · connected \(IntegrationDates.relative(s["connectedAt"].double))")
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                        Spacer()
                        IntegrationTag(text: "Connected", tone: "green")
                    }
                    NavigationLink {
                        SlackConfigView(slack: s, events: status["slackEvents"].array.compactMap(\.string), boards: boards, canManage: account.canManage) {
                            await load()
                        }
                    } label: {
                        LabeledContent("What gets posted", value: summary(s))
                    }
                    if account.canManage {
                        Button("Disconnect Slack", role: .destructive) { confirm = .disconnectSlack }
                    }
                }
            } else {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity)
            }
        } header: {
            Text("Slack")
        } footer: {
            Text("Post task updates to a Slack channel, show previews of task links, and turn a message into a task with the “Create task in Taskeni” shortcut.")
        }
    }

    private func summary(_ s: JSONValue) -> String {
        let n = s["events"].array.count
        let b = s["boardIds"].array.count
        return "\(n) \(n == 1 ? "event" : "events") · " + (b == 0 ? "all shared boards" : "\(b) \(b == 1 ? "board" : "boards")")
    }

    private func connectSlack() {
        run("slack") {
            guard let wsId = account.wsId else { return }
            let r = try await requireClient().mutation("slack:startInstall", ["wsId": .string(wsId), "app": true])
            guard let s = r["url"].string, let url = URL(string: s) else { throw ConvexClient.Failure.server("") }
            let result = await IntegrationAuth.shared.run(url)
            switch result {
            case "connected": AppState.shared.toast = ToastMessage(text: "Slack connected. Pick what gets posted.", icon: "checkmark.circle.fill")
            case "cancelled": break
            case "expired": throw ConvexClient.Failure.function("The request expired. Start again from here.")
            default: throw ConvexClient.Failure.function("Slack didn't connect. Try again.")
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
                        Button { connectGitHub() } label: {
                            HStack {
                                TKLabel("Connect GitHub", icon: "link")
                                if working == "github" { Spacer(); TKSpinner().foregroundStyle(TK.ink3) }
                            }
                        }
                        .disabled(working != nil)
                    } else {
                        Text("GitHub isn't connected. Ask an owner or admin to connect it.").foregroundStyle(Theme.ink3)
                    }
                } else {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Webhook connected").foregroundStyle(Theme.ink)
                            Text("Since \(IntegrationDates.relative(gh["connectedAt"].double))").font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                        Spacer()
                        IntegrationTag(text: "Connected", tone: "green")
                    }
                    Toggle(isOn: Binding(get: { gh["autoComplete"].bool ?? false }, set: { on in
                        run("github") {
                            guard let wsId = account.wsId else { return }
                            try await requireClient().mutation("github:configure", ["wsId": .string(wsId), "autoComplete": .bool(on)])
                            await load()
                        }
                    })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Complete tasks when a linked PR merges")
                            Text("Moves the task to the board's completion list, acting as the person who connected GitHub.")
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                    }
                    .tint(Theme.success)
                    .disabled(!account.canManage)
                    if let url = gh["webhookUrl"].string { IntegrationCopyRow(label: "Payload URL", value: url) }
                    if account.canManage {
                        Button("Make a new secret") { confirm = .reconnectGitHub }
                        Button("Disconnect GitHub", role: .destructive) { confirm = .disconnectGitHub }
                    }
                }
            } else {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity)
            }
        } header: {
            Text("GitHub")
        } footer: {
            Text("Mention a task key like TSK-12 in a pull request's title, branch or description, and the pull request shows on that task with its state.")
        }
    }

    private func connectGitHub() {
        run("github") {
            guard let wsId = account.wsId else { return }
            let r = try await requireClient().mutation("github:connect", ["wsId": .string(wsId)])
            githubSetup = GitHubSetup(url: r["webhookUrl"].string ?? "", secret: r["secret"].string ?? "")
            await load()
        }
    }

    // MARK: calendar feed

    @ViewBuilder
    private var calendar: some View {
        Section {
            if let ical {
                if ical["enabled"].bool == true {
                    LabeledContent("Calendar link") { IntegrationTag(text: "On", tone: "green") }
                    Button("Get a new link") { confirm = .newFeed }.disabled(working != nil)
                    Button("Turn off", role: .destructive) { confirm = .feedOff }
                } else {
                    Button { createFeed() } label: {
                        HStack {
                            TKLabel("Create calendar link", icon: "calendar.badge.plus")
                            if working == "feed" { Spacer(); TKSpinner().foregroundStyle(TK.ink3) }
                        }
                    }
                    .disabled(working != nil)
                }
            } else {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity)
            }
        } header: {
            Text("Calendar feed")
        } footer: {
            Text(ical?["enabled"].bool == true
                 ? "The link is shown only when it's made. Get a new one if you've lost it; the old one stops working."
                 : "See the tasks assigned to you, by due date, in Apple Calendar, Google Calendar or Outlook. Calendars refresh on their own schedule, often every few hours.")
        }
    }

    private func createFeed() {
        run("feed") {
            let r = try await requireClient().mutation("platform:createIcalFeed")
            if let s = r["url"].string, let url = URL(string: s) { feedURL = FeedLink(url: url) }
            await load()
        }
    }

    // MARK: confirmations

    private var confirmTitle: String {
        switch confirm {
        case .disconnectSlack: return "Disconnect Slack?"
        case .reconnectGitHub: return "Make a new webhook secret?"
        case .disconnectGitHub: return "Disconnect GitHub?"
        case .newFeed: return "Get a new calendar link?"
        case .feedOff: return "Turn off the calendar link?"
        case nil: return ""
        }
    }

    private func confirmMessage(_ c: Confirm) -> String {
        switch c {
        case .disconnectSlack:
            let channel = (status?["slack"]["channelName"].string ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            return "Taskeni stops posting to #\(channel.isEmpty ? "the channel" : channel), link previews stop, and the message shortcut stops working."
        case .reconnectGitHub: return "The current secret stops working right away. Paste the new one into GitHub's webhook settings."
        case .disconnectGitHub: return "New pull requests stop linking to tasks. Links already on tasks stay. Remove the webhook in GitHub too."
        case .newFeed: return "The old link stops working. Calendars subscribed to it stop updating until you subscribe to the new one."
        case .feedOff: return "The link stops working and subscribed calendars stop updating."
        }
    }

    // MARK: data

    private func requireClient() throws -> ConvexClient {
        guard let client else { throw ConvexClient.Failure.signedOut }
        return client
    }

    private func load() async {
        guard let client, let wsId = account.wsId else { return }
        async let s = try? client.query("slack:status", ["wsId": .string(wsId)])
        async let i = try? client.query("platform:icalStatus")
        async let core = try? client.query("app:workspaceCore", ["wsId": .string(wsId)])
        status = await s
        ical = await i
        boards = (await core)?["boards"].array.compactMap { b in
            guard let id = b["id"].string, b["archived"].bool != true else { return nil }
            return IntegrationBoard(id: id, name: b["name"].string ?? "Board", isPrivate: b["visibility"].string == "private")
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? boards
    }

    private func disconnect(_ kind: String) async throws {
        guard let wsId = account.wsId else { return }
        try await requireClient().mutation("\(kind):disconnect", ["wsId": .string(wsId)])
        AppState.shared.toast = ToastMessage(text: kind == "slack" ? "Slack disconnected" : "GitHub disconnected")
        await load()
    }

    private func run(_ id: String, _ work: @escaping () async throws -> Void) {
        working = id
        Task {
            defer { working = nil }
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

struct IntegrationBoard: Identifiable, Hashable {
    let id: String
    let name: String
    let isPrivate: Bool
}

private struct GitHubSetup: Identifiable {
    let url: String
    let secret: String
    var id: String { secret }
}

private struct FeedLink: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Which Slack events get posted, from which boards, and where "Create task from Slack" files tasks.
private struct SlackConfigView: View {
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

    static let eventLabels = ["task.created": "New tasks", "task.moved": "Tasks moved", "task.completed": "Completed", "comment.created": "Comments"]

    var body: some View {
        Form {
            Section("Post these events") {
                ForEach(events, id: \.self) { e in
                    Toggle(Self.eventLabels[e] ?? e, isOn: Binding(get: { chosen.contains(e) }, set: { on in
                        if on { chosen.insert(e) } else { chosen.remove(e) }
                    }))
                    .tint(Theme.success)
                }
            }
            Section {
                Toggle("All boards everyone can see", isOn: Binding(get: { allBoards }, set: { on in
                    allBoards = on
                    if !on && boardIds.isEmpty { boardIds = Set(boards.filter { !$0.isPrivate }.map(\.id)) }
                }))
                .tint(Theme.success)
                if !allBoards {
                    ForEach(boards) { b in
                        Button {
                            if boardIds.contains(b.id) { boardIds.remove(b.id) } else { boardIds.insert(b.id) }
                        } label: {
                            HStack {
                                Text(b.name).foregroundStyle(Theme.ink)
                                if b.isPrivate { Image(systemName: "lock.fill").font(.geist(.caption2)).foregroundStyle(Theme.ink3).accessibilityLabel("Private") }
                                Spacer()
                                if boardIds.contains(b.id) { Image(systemName: "checkmark").foregroundStyle(Theme.ink).accessibilityLabel("Posted") }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } header: {
                Text("From these boards")
            } footer: {
                if !allBoards && boardIds.isEmpty {
                    Text("Pick at least one board, or post from all boards.").foregroundStyle(Theme.danger)
                } else {
                    Text("Private boards are never posted unless you pick them.")
                }
            }
            Section {
                WebPicker("Add tasks to", selection: $defaultBoard) {
                    Text("Starred or first board").tag("")
                    ForEach(boards) { Text($0.name).tag($0.id) }
                }
            } header: {
                Text("“Create task from Slack”")
            } footer: {
                Text("The task is created as the Taskeni member with the same email as the Slack user.")
            }
        }
        .disabled(!canManage)
        .settingsPage("Slack")
        .settingsActions {
            if canManage {
                SettingsAction(.confirmationAction) {
                    if saving { TKSpinner().foregroundStyle(TK.ink3) } else {
                        Button("Save", action: save).disabled(!allBoards && boardIds.isEmpty)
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
        .errorAlert($error)
    }

    private func save() {
        guard let wsId = AccountStore.shared.wsId, let client = AppState.shared.session.convex() else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                try await client.mutation("slack:configure", [
                    "wsId": .string(wsId),
                    "events": .array(events.filter(chosen.contains).map { .string($0) }),
                    "boardIds": .array(allBoards ? [] : boards.map(\.id).filter(boardIds.contains).map { .string($0) }),
                    "defaultBoardId": defaultBoard.isEmpty ? .null : .string(defaultBoard),
                ])
                await saved()
                AppState.shared.toast = ToastMessage(text: "Slack settings saved")
                dismiss()
            } catch { self.error = errorText(error) }
        }
    }
}

/// The payload URL and secret, shown once right after connecting GitHub.
private struct GitHubSetupSheet: View {
    let setup: GitHubSetup
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TKLabel("Copy the secret now. It isn't shown again; make a new one if you lose it.", icon: "exclamationmark.triangle.fill")
                        .font(.geist(.footnote))
                        .foregroundStyle(Theme.warning)
                }
                Section("In GitHub") {
                    IntegrationSteps(steps: [
                        "Open the repository (or organization) → **Settings** → **Webhooks** → **Add webhook**.",
                        "Payload URL: paste the URL below.",
                        "Content type: **application/json**.",
                        "Secret: paste the secret below.",
                        "Under “Which events”, choose “Let me select individual events” and tick **Pull requests**.",
                        "Save. GitHub sends a ping, and new pull requests that mention a task key link to it.",
                    ])
                }
                Section {
                    IntegrationCopyRow(label: "Payload URL", value: setup.url)
                    IntegrationCopyRow(label: "Secret", value: setup.secret)
                }
            }
            .settingsPage("Connect GitHub")
            .settingsActions { SettingsAction(.confirmationAction) { Button("Done") { dismiss() } } }
        }
        .interactiveDismissDisabled()
    }
}

/// The new calendar link: subscribe in Calendar on this device, or copy it for another app.
private struct CalendarFeedSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    /// The same feed as webcal://, which Calendar on iPhone and iPad offers to subscribe to.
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
                        Button { openURL(webcal) } label: { TKLabel("Subscribe in Calendar", icon: "calendar.badge.plus") }
                    }
                    IntegrationCopyRow(label: "Calendar link", value: url.absoluteString)
                    ShareLink(item: url) { TKLabel("Share link", icon: "square.and.arrow.up") }
                } footer: {
                    Text("Copy the link now. It isn't shown again. Anyone with it can see your assigned tasks, so keep it private.")
                }
                Section("Other calendars") {
                    IntegrationSteps(steps: [
                        "**Google Calendar** (on the web): Other calendars → + → From URL, then paste the link.",
                        "**Outlook**: Add calendar → Subscribe from web, then paste the link.",
                        "**Calendar on a Mac**: File → New Calendar Subscription, then paste the link.",
                    ])
                }
            }
            .settingsPage("Calendar link")
            .settingsActions { SettingsAction(.confirmationAction) { Button("Done") { dismiss() } } }
        }
        .interactiveDismissDisabled()
    }
}
