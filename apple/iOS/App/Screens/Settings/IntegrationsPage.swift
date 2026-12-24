import SwiftUI
import TaskeniKit

/// Settings › Integrations: Slack, GitHub, email to task, the calendar feed.
struct IntegrationsPage: View {
    @Environment(Engine.self) private var engine
    @State private var status = ServerValue()

    var body: some View {
        SlackSection(status: status)
        GitHubSection(status: status)
        SettingsSection("Email to task", description: "Forward an email to a board to make a task.") {
            TKNote("Each board can have its own private address. Set it from the board’s menu. Only members who can see the board can send to it.")
        }
        CalendarFeedSection()
            .loads(status, engine, "slack:status", engine.state.currentWorkspaceId.map { ["wsId": .string($0)] })
    }
}

// MARK: Slack

private struct SlackSection: View {
    let status: ServerValue
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var busy = false
    @State private var ask: SettingsAsk?

    private static let about = "Post task updates to a Slack channel, unfurl task links, and turn a message into a task with the “Create task in Taskeni” shortcut."
    static let events: [(value: String, label: String)] = [("task.created", "New tasks"), ("task.moved", "Tasks moved"), ("task.completed", "Completed"), ("comment.created", "Comments")]

    var body: some View {
        let manages = Engine.canManageWorkspace(engine.state)
        Group {
            switch status.phase {
            case .loading: SettingsSection("Slack", description: Self.about, mark: .slack) { SettingsLoading() }
            case .failed(let why): SettingsLoadError(title: "Slack", reason: why) { status.retry() }
            case .ready(.null): SettingsLoadError(title: "Slack") { status.retry() }
            case .ready(let v):
                let slack = v["slack"].object
                if v["slackAvailable"].bool != true {
                    SettingsSection("Slack", description: Self.about, mark: .slack) { TKNote("The Slack app isn’t configured on this server yet.") }
                } else if slack.isEmpty {
                    if manages {
                        SettingsSection("Slack", description: Self.about, mark: .slack) { EmptyView() } actions: {
                            TKButton("Connect Slack", variant: .primary, size: .sm, loading: busy, action: connect)
                        }
                    } else {
                        SettingsSection("Slack", description: Self.about, mark: .slack) { TKNote("Slack isn’t connected. Ask an owner or admin to connect it.") }
                    }
                } else { connected(slack, v["slackEvents"].array.compactMap(\.string), manages) }
            }
        }
        .settingsAsk($ask)
    }

    static func channel(_ s: Doc) -> String { s.string("channelName").replacing(/^#/, with: "") }

    @ViewBuilder private func connected(_ slack: Doc, _ events: [String], _ manages: Bool) -> some View {
        SettingsSection("Slack", description: Self.about, mark: .slack) {
            SettingsListRow("Connected to " + slack.string("teamName", "Slack"), meta: "Posts to #\(Self.channel(slack)) · connected \(settingsRelDate(slack.num("connectedAt")))", first: true) {
                TKTag(text: "Connected", tone: "green", size: .sm, dot: true)
            }
            if manages { SlackForm(slack: slack, events: events) { status.attempt += 1 }.id(slack.num("connectedAt")) } else { readOnly(slack) }
        } actions: {
            if manages {
                TKButton("Disconnect", variant: .destructiveSubtle, size: .sm) {
                    let name = Self.channel(slack)
                    ask = SettingsAsk(title: "Disconnect Slack?", message: "Taskeni stops posting to #\(name.isEmpty ? "the channel" : name).", action: "Disconnect") {
                        do {
                            try await engine.settingsCall(.mutation, "slack:disconnect", ["wsId": .string(engine.state.currentWorkspaceId ?? "")])
                            toasts.push(Toast(tone: .success, title: "Slack disconnected"))
                            status.attempt += 1
                            return nil
                        } catch { return Engine.errorText(error) }
                    }
                }
            }
        }
    }

    private func readOnly(_ slack: Doc) -> some View {
        let s = engine.state
        let names = slack.strings("boardIds").compactMap { id in T.visibleBoards(s, s.userId).first { $0.id == id }?.string("name") }
        let events = slack.strings("events")
        return VStack(alignment: .leading, spacing: 12) {
            SettingsEyebrow("Posts about")
            if events.isEmpty { SettingsMeta("Nothing yet") } else {
                FlowRow(spacing: 8) { ForEach(events, id: \.self) { e in TKTag(text: Self.events.first { $0.value == e }?.label ?? e, size: .sm) } }
            }
            SettingsMeta(names.isEmpty ? "All boards everyone in the workspace can see." : "Boards: " + names.joined(separator: ", "))
            TKNote("Ask an owner or admin to change what gets posted.")
        }
        .padding(.top, 8)
    }

    /// Slack's own consent page in the system sign-in sheet; it comes back to
    /// `taskeni://integration-done?kind=slack&result=…` (convex/slack.ts `slackResult`).
    private func connect() {
        guard let ws = engine.state.currentWorkspaceId else { return }
        busy = true
        Task {
            await toasts.run(fail: "Couldn’t start the Slack connection") {
                let r = try await engine.settingsCall(.mutation, "slack:startInstall", ["wsId": .string(ws), "app": true])
                guard let url = r["url"].string.flatMap(URL.init(string:)) else { throw KitClient.Failure.server("") }
                toasts.push(SlackResult.toast(try await OAuthSheet.run(url: url)))
                status.attempt += 1
                return .null
            }
            busy = false
        }
    }
}

enum SlackResult {
    @MainActor static func toast(_ callback: URL) -> Toast {
        switch URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "result" })?.value {
        case "connected": Toast(tone: .success, title: "Slack connected", description: "Pick the events and boards to post below.")
        case "expired": Toast(tone: .error, title: "Slack didn’t connect", description: "The request expired. Start again from this page.")
        case "cancelled": Toast(title: "Slack connection cancelled")
        default: Toast(tone: .error, title: "Slack didn’t connect", description: "Slack returned an error. Try again.")
        }
    }
}

private struct SlackForm: View {
    let events: [String]
    let saved: () -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var chosen: [String]
    @State private var all: Bool
    @State private var boardIds: [String]
    @State private var board: String
    @State private var saving = false

    init(slack: Doc, events: [String], saved: @escaping () -> Void) {
        self.events = events.isEmpty ? SlackSection.events.map(\.value) : events
        self.saved = saved
        _chosen = State(initialValue: slack.strings("events"))
        _all = State(initialValue: slack.strings("boardIds").isEmpty)
        _boardIds = State(initialValue: slack.strings("boardIds"))
        _board = State(initialValue: slack.string("defaultBoardId"))
    }

    var body: some View {
        let s = engine.state
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let none = !all && boardIds.isEmpty
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                SettingsEyebrow("Post these events")
                FlowRow(spacing: 20, lineSpacing: 12) {
                    ForEach(events, id: \.self) { e in
                        SettingsCheck(SlackSection.events.first { $0.value == e }?.label ?? e, on: chosen.contains(e)) {
                            if let i = chosen.firstIndex(of: e) { chosen.remove(at: i) } else { chosen.append(e) }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                SettingsEyebrow("From these boards").padding(.bottom, -8)
                SettingsCheck("All boards everyone can see", note: "Private boards are never posted unless you pick them.", on: all) {
                    all.toggle()
                    if !all && boardIds.isEmpty { boardIds = boards.filter { $0.str("visibility") != "private" }.map(\.id) }
                }
                if !all {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Boards").tkFont(.label).foregroundStyle(TK.textSecondary)
                        TKMultiSelect(placeholder: "Pick boards", options: boards.map { ($0.id, $0.string("name") + ($0.str("visibility") == "private" ? " (private)" : "")) }, selection: $boardIds)
                            .frame(maxWidth: 300)
                    }
                }
                if none { SettingsMeta("Pick at least one board, or post from all boards.", color: TK.textDanger) }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("“Create task from Slack” adds to").tkFont(.label).foregroundStyle(TK.textSecondary)
                TKSelect(options: [("", "Starred or first board")] + boards.map { ($0.id, $0.string("name")) }, selection: $board).frame(maxWidth: 260)
                SettingsMeta("The task is created as the Taskeni member with the same email as the Slack user.")
            }
            TKButton("Save", variant: .primary, size: .sm, loading: saving, action: save).disabled(none)
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { SettingsLine() }
    }

    private func save() {
        saving = true
        Task {
            await toasts.run(ok: "Slack settings saved", fail: "Couldn’t save Slack settings") {
                try await engine.settingsCall(.mutation, "slack:configure", [
                    "wsId": .string(engine.state.currentWorkspaceId ?? ""), "events": .strings(chosen), "boardIds": .strings(all ? [] : boardIds),
                    "defaultBoardId": board.isEmpty ? .null : .string(board),
                ])
            }
            saving = false
            saved()
        }
    }
}

/// `DS.Checkbox` with its label (and a note), all of it tappable.
struct SettingsCheck: View {
    let label: String
    var note: String?
    let on: Bool
    let toggle: () -> Void

    init(_ label: String, note: String? = nil, on: Bool, toggle: @escaping () -> Void) { self.label = label; self.note = note; self.on = on; self.toggle = toggle }

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: note == nil ? .center : .top, spacing: 8) {
                TKCheckbox(checked: on, size: 18, label: label) {}.allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                    if let note { SettingsMeta(note) }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityRepresentation { Toggle(isOn: Binding(get: { on }, set: { _ in toggle() })) { Text(label + (note.map { ". " + $0 } ?? "")) } }
    }
}

// MARK: GitHub

private struct GitHubSection: View {
    let status: ServerValue
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var setup: (url: String, secret: String)?
    @State private var busy = false
    @State private var pending: Bool?
    @State private var ask: SettingsAsk?

    private static let about = "Mention a task key like TSK-12 in a pull request’s title, branch, or description. The pull request then shows on that task with its state."

    var body: some View {
        let manages = Engine.canManageWorkspace(engine.state)
        Group {
            switch status.phase {
            case .loading: SettingsSection("GitHub", description: Self.about, mark: .github) { SettingsLoading() }
            case .failed(let why): SettingsLoadError(title: "GitHub", reason: why) { status.retry() }
            case .ready(.null): SettingsLoadError(title: "GitHub") { status.retry() }
            case .ready(let v):
                let gh = v["github"].object
                if let setup { SettingsSection("GitHub", description: Self.about, mark: .github) { steps(setup) } }
                else if !gh.isEmpty { connected(gh, manages) }
                else if manages {
                    SettingsSection("GitHub", description: Self.about, mark: .github) { EmptyView() } actions: {
                        TKButton("Connect GitHub", variant: .primary, size: .sm, loading: busy) { Task { await connect() } }
                    }
                } else { SettingsSection("GitHub", description: Self.about, mark: .github) { TKNote("GitHub isn’t connected. Ask an owner or admin to connect it.") } }
            }
        }
        .settingsAsk($ask)
    }

    private func steps(_ x: (url: String, secret: String)) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            TKNote("Copy the secret now. It isn’t shown again; reconnect to get a new one.", warning: true)
            SettingsSteps(items: [
                "In GitHub, open the repository (or organization) → Settings → Webhooks → Add webhook.", "Payload URL: paste the URL below.",
                "Content type: **application/json**.", "Secret: paste the secret below.",
                "Under “Which events”, choose “Let me select individual events” and tick **Pull requests**.",
                "Save. GitHub sends a ping, and new pull requests that mention a task key link to it.",
            ])
            TKSecretBox(label: "Payload URL", value: x.url) { toasts.push(Toast(title: "Copied")) }
            TKSecretBox(label: "Secret", value: x.secret) { toasts.push(Toast(title: "Copied")) }
            TKButton("Done", variant: .primary, size: .sm) { setup = nil }
        }
    }

    @ViewBuilder private func connected(_ gh: Doc, _ manages: Bool) -> some View {
        SettingsSection("GitHub", description: Self.about, mark: .github) {
            SettingsListRow("Webhook connected", meta: "Since " + settingsRelDate(gh.num("connectedAt")), first: true) { TKTag(text: "Connected", tone: "green", size: .sm, dot: true) }
            TKSwitch(label: "Mark tasks done when a linked PR merges", isOn: Binding(get: { pending ?? gh.bool("autoComplete") }, set: configure),
                     description: "Moves the task to the completion list.")
                .disabled(!manages || pending != nil)
                .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .top) { SettingsLine() }
            TKSecretBox(label: "Payload URL", value: gh.string("webhookUrl")) { toasts.push(Toast(title: "Copied")) }
                .padding(.top, 12).overlay(alignment: .top) { SettingsLine() }
            if !manages { TKNote("Ask an owner or admin to change GitHub settings.").padding(.top, 12) }
        } actions: {
            if manages {
                TKButton("Reconnect", size: .sm, loading: busy) {
                    ask = SettingsAsk(title: "Create a new webhook secret?", message: "Paste the new one into GitHub.", action: "New secret") { await connect(); return nil }
                }
                TKButton("Disconnect", variant: .destructiveSubtle, size: .sm) {
                    ask = SettingsAsk(title: "Disconnect GitHub?", message: "Remove the webhook in GitHub too.", action: "Disconnect") {
                        do {
                            try await engine.settingsCall(.mutation, "github:disconnect", ws)
                            toasts.push(Toast(tone: .success, title: "GitHub disconnected"))
                            status.attempt += 1
                            return nil
                        } catch { return Engine.errorText(error) }
                    }
                }
            }
        }
    }

    private var ws: [String: JSONValue] { ["wsId": .string(engine.state.currentWorkspaceId ?? "")] }

    private func connect() async {
        busy = true
        if let r = await toasts.run(fail: "Couldn’t connect GitHub", { try await engine.settingsCall(.mutation, "github:connect", ws) }),
           let url = r["webhookUrl"].string, let secret = r["secret"].string {
            setup = (url, secret)
            status.attempt += 1
        }
        busy = false
    }

    private func configure(_ on: Bool) {
        pending = on
        Task {
            await toasts.run(fail: "Couldn’t save") {
                let r = try await engine.settingsCall(.mutation, "github:configure", ws.merging(["autoComplete": .bool(on)]) { a, _ in a })
                status.attempt += 1
                try? await Task.sleep(for: .milliseconds(600))
                return r
            }
            pending = nil
        }
    }
}

// MARK: calendar feed

private struct CalendarFeedSection: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.openURL) private var openURL
    @State private var status = ServerValue()
    @State private var link: String?
    @State private var busy = false
    @State private var ask: SettingsAsk?

    private static let about = "Subscribe to the tasks assigned to you, by due date, in Apple Calendar, Google Calendar, or Outlook. Calendars refresh on their own schedule, often every few hours."

    var body: some View {
        Group {
            switch status.phase {
            case .failed(let why): SettingsLoadError(title: "Calendar feed", reason: why) { status.retry() }
            case .ready(.null): SettingsLoadError(title: "Calendar feed") { status.retry() }
            default:
                SettingsSection("Calendar feed", description: Self.about, mark: .calendar) {
                    if let link { made(link) }
                    else if status.value == nil { SettingsLoading() }
                    else if status.value?["enabled"].bool == true {
                        SettingsListRow("Calendar link is on", meta: "The link is shown only when it’s created. Get a new one if you’ve lost it.", first: true) {
                            TKButton("New link", size: .sm, loading: busy) {
                                ask = SettingsAsk(title: "Get a new calendar link?", message: "Calendars using the old link stop updating.", action: "New link") { await create(); return nil }
                            }
                            TKButton("Turn off", variant: .destructiveSubtle, size: .sm, action: turnOff)
                        }
                    } else { TKButton("Create calendar link", icon: "calendar", size: .sm, loading: busy) { Task { await create() } } }
                }
            }
        }
        .loads(status, engine, "platform:icalStatus", [:])
        .settingsAsk($ask)
    }

    private func made(_ url: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            TKNote("Copy the link now. It isn’t shown again. Anyone with it can see your assigned tasks, so keep it private.", warning: true)
            TKSecretBox(label: "Calendar link", value: url) { toasts.push(Toast(title: "Copied")) }
            // On this device the Calendar app can subscribe by itself.
            if let subscribe = CalendarFeed.webcal(url) { TKButton("Add to Apple Calendar", icon: "calendar", size: .sm) { openURL(subscribe) } }
            SettingsSteps(items: [
                "**Apple Calendar:** File → New Calendar Subscription, then paste the link.", "**Google Calendar:** Other calendars → + → From URL, then paste the link.",
                "**Outlook:** Add calendar → Subscribe from web, then paste the link.",
            ])
            TKButton("Done", variant: .primary, size: .sm) { link = nil }
        }
    }

    private func create() async {
        busy = true
        if let r = await toasts.run(fail: "Couldn’t create the calendar link", { try await engine.settingsCall(.mutation, "platform:createIcalFeed") }) {
            link = r["url"].string
            status.attempt += 1
        }
        busy = false
    }

    private func turnOff() {
        ask = SettingsAsk(title: "Turn off the calendar link?", message: "The link stops working and subscribed calendars stop updating.", action: "Turn off") {
            do {
                try await engine.settingsCall(.mutation, "platform:revokeIcalFeed")
                toasts.push(Toast(tone: .success, title: "Calendar link turned off"))
                status.attempt += 1
                return nil
            } catch { return Engine.errorText(error) }
        }
    }
}

enum CalendarFeed {
    /// The link as a subscription the Calendar app opens.
    static func webcal(_ url: String) -> URL? {
        guard var c = URLComponents(string: url), c.scheme == "https" else { return nil }
        c.scheme = "webcal"
        return c.url
    }
}
