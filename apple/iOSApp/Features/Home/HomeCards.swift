import SwiftUI
import TaskeniKit
import UserNotifications

// MARK: - Your tasks

/// Your tasks: All, Overdue, Due Soon and No Date, as task rows; See All opens My Tasks.
struct HomeTasksCard: View {
    let home: HomeData?
    @AppStorage("homeDueTab") private var tab = "all"

    private static let tabs: [(value: String, label: LocalizedStringKey)] = [("all", "All"), ("overdue", "Overdue"), ("soon", "Due Soon"), ("none", "No Date")]
    private static let shownCount = 5

    var body: some View {
        let list = home.map { HomeFormat.tasks($0, tab: tab) } ?? []
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(String(localized: "Your Tasks")) {
                Button("See All") { AppState.shared.router.openMyTasks() }
                    .buttonStyle(.cardAction)
                    .accessibilityIdentifier("home.tasks.seeAll")
            }
            picker
            if home == nil {
                ForEach(0..<3, id: \.self) { _ in
                    TaskRowContent(title: "Loading a task title", done: false, board: "Board")
                }
                .redacted(reason: .placeholder)
            } else if list.isEmpty {
                empty
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(list.prefix(Self.shownCount)) { t in
                        if t.id != list.first?.id { Divider() }
                        TaskRow(task: t)
                    }
                }
                .buttonStyle(.plain)
                if list.count > Self.shownCount {
                    Button(String(localized: "See \(list.count - Self.shownCount) More")) { AppState.shared.router.openMyTasks() }
                        .buttonStyle(.borderless)
                        .frame(minHeight: Metrics.touch)
                }
            }
        }
        .card()
        .homeCardID("home.tasks")
    }

    private var picker: some View {
        CardSegmentedPicker("Show", selection: $tab.motion()) {
            ForEach(Self.tabs, id: \.value) { Text($0.label).tag($0.value) }
        }
    }

    private var empty: some View {
        let copy: (String, String?) = switch tab {
        case "overdue": (String(localized: "Nothing overdue"), String(localized: "Every task assigned to you is still inside its due date."))
        case "soon": (String(localized: "Nothing due this week"), nil)
        case "none": (String(localized: "Everything has a date"), String(localized: "Every open task assigned to you carries a due date."))
        default: (String(localized: "Nothing assigned to you"), String(localized: "Tasks assigned to you show up here, overdue first."))
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text(copy.0).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
            if let m = copy.1 { Text(m).font(.subheadline).foregroundStyle(Palette.secondary) }
        }
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Inbox

/// The Inbox's first five cards (unread first), with Open Inbox.
struct HomeInboxCard: View {
    let digest: AppState.HomeInboxDigest

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardHeader(String(localized: "Inbox")) {
                HStack(spacing: 8) {
                    if digest.unread > 0 {
                        HomeTag(text: String(localized: "\(digest.unread) unread"), ink: Palette.danger, fill: Palette.dangerFill)
                    }
                    Button("Open Inbox") { AppState.shared.router.go(.inbox) }
                        .buttonStyle(.cardAction)
                        .accessibilityIdentifier("home.inbox.open")
                }
            }
            if !digest.loaded {
                ForEach(0..<3, id: \.self) { _ in
                    Text("Someone commented on a task").font(.subheadline).frame(minHeight: 44)
                }
                .redacted(reason: .placeholder)
            } else if digest.count == 0 {
                Label {
                    Text("You're all caught up").font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
                } icon: {
                    Icon("circle-check", size: 20).foregroundStyle(Palette.success)
                }
                .frame(minHeight: 60)
            } else {
                HomeRows(data: digest.top) { g in
                    HomeLinkRow(action: { InboxActions.open(g) }) { HomeInboxRow(group: g) }
                        .accessibilityIdentifier("home.inbox.row")
                }
                if digest.count > digest.top.count {
                    Button(String(localized: "\(digest.count - digest.top.count) more in your Inbox")) { AppState.shared.router.go(.inbox) }
                        .buttonStyle(.borderless)
                        .frame(minHeight: Metrics.touch)
                }
            }
        }
        .card()
        .homeCardID("home.inbox")
    }
}

private struct HomeInboxRow: View {
    let group: InboxGroup

    var body: some View {
        let n = group.items.first { !$0.read } ?? group.newest
        HStack(alignment: .top, spacing: 10) {
            if let actor = n.actor {
                Avatar(name: actor.name, color: actor.color, image: actor.avatar, size: 28)
            } else {
                Icon(InboxModel.kind(of: n.kind)?.icon ?? "bell", size: 18)
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 28, height: 28)
                    .background(Palette.raised, in: Circle())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(group.task?.title ?? InboxActions.line(n))
                    .font(.taskNameSmall)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                Text("\(InboxActions.line(n)) · \(RelTime.text(n.at))")
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if group.unread {
                Circle().fill(Palette.unread).frame(width: 8, height: 8).padding(.top, 6)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityValue(group.unread ? Text("Unread") : Text(""))
    }
}

// MARK: - Notifications prompt

/// "Know when someone needs you": shown until notifications are decided or the card is dismissed.
struct HomeNotificationsCard: View {
    let turnedOn: () -> Void
    @AppStorage("notifCardDismissed") private var dismissed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Know when someone needs you").font(.headline).foregroundStyle(Palette.ink)
                    Text("Only mentions, assignments and reminders.").font(.subheadline).foregroundStyle(Palette.secondary)
                }
            } icon: {
                if !typeSize.isAccessibilitySize {
                    Icon("bell", size: 22, relativeTo: .headline).foregroundStyle(Palette.ink)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { buttons }
                VStack(alignment: .leading, spacing: 8) { buttons }
            }
        }
        .card()
        .homeCardID("home.notifications")
    }

    @ViewBuilder private var buttons: some View {
        Button {
            Task {
                _ = await PushRegistrar.shared.enable()
                turnedOn()
            }
        } label: {
            Text("Turn On").frame(minWidth: 88)
        }
        .buttonStyle(.prominent)
                .foregroundStyle(Palette.onAccent)
        .controlSize(.large)
        Button {
            Motion.perform { dismissed = true }
        } label: {
            Text("Not Now").frame(minWidth: 88)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}

// MARK: - Offline queue

/// Tasks added while offline, waiting to be sent: each can be retried or removed.
struct HomePendingCard: View {
    let pending: [PendingTask]
    let online: Bool
    @State private var removing: PendingTask?
    @State private var recovering: PendingTask?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !online { OfflineNotice(pending: pending.count) }
            if !pending.isEmpty {
                if !online { Divider() }
                Text(pending.count == 1 ? String(localized: "Waiting to send 1 task") : String(localized: "Waiting to send \(pending.count) tasks"))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ForEach(pending) { item in
                    HomePendingRow(item: item, retry: { Task { await AppState.shared.retryPending(item.id) } },
                                   recover: { recovering = item }, remove: { removing = item })
                }
            }
        }
        .card()
        .homeCardID("home.pending")
        .alert("Remove this task?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { item in
            Button("Remove", role: .destructive) { Task { await AppState.shared.removePending(item.id) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It hasn't been sent yet, so it will be lost.")
        }
        .alert("Send this saved task?", isPresented: Binding(get: { recovering != nil }, set: { if !$0 { recovering = nil } }), presenting: recovering) { item in
            Button("Send") { Task { await AppState.shared.recoverLegacyPending(item.id) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It was saved by an older version of Taskeni. It will be added with the account you're signed in to now.")
        }
    }
}

/// One task waiting to be sent: what it is, why it's waiting, and its actions.
struct HomePendingRow: View {
    let item: PendingTask
    let retry: () -> Void
    let recover: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Icon(item.failure == nil ? "clock" : "circle-alert", size: 18)
                .foregroundStyle(item.failure == nil ? Palette.secondary : Palette.danger)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                Text(status).font(.footnote).foregroundStyle(item.failure == nil ? Palette.secondary : Palette.danger)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                if item.owner == nil {
                    Button { recover() } label: { Label("Send with This Account", lucide: "send") }
                } else if item.failure != nil {
                    Button { retry() } label: { Label("Try Again", lucide: "rotate-ccw") }
                }
                Button(role: .destructive) { remove() } label: { Label("Remove", lucide: "trash") }
            } label: {
                Image(lucide: "ellipsis", size: 20)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Actions for \(item.title)")
        }
        .accessibilityElement(children: .contain)
    }

    private var status: String {
        if item.owner == nil { return String(localized: "Saved by an older version. Confirm the account before sending.") }
        if let f = item.failure { return f }
        return String(localized: "\(item.boardName ?? String(localized: "Board")) · sends when you're online")
    }
}

// MARK: - Workspace (iPhone)

/// iPhone only: Team, Reports, Activity and Analytics, then the workspace's admin pages (Workspace
/// Settings, Members, Plan, Integrations, API and Agents, Data and Trash). On iPad they're sidebar
/// tabs.
struct HomeWorkspaceCard: View {
    private struct Page: Identifiable {
        let section: AppSection
        let title: String
        let icon: String
        let id: String
    }

    private static var pages: [Page] {
        [Page(section: .team, title: String(localized: "Team"), icon: "users", id: "team"),
         Page(section: .reports, title: String(localized: "Reports"), icon: "chart-column", id: "reports"),
         Page(section: .activity, title: String(localized: "Activity"), icon: "activity", id: "activity"),
         Page(section: .analytics, title: String(localized: "Analytics"), icon: "gauge", id: "analytics")]
            + SettingsPage.workspaceEntries.map { Page(section: .admin($0), title: $0.workspaceTitle, icon: $0.workspaceIcon, id: $0.rawValue) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Workspace").font(.headline).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Self.pages) { p in
                    if p.id != "team" { Divider().padding(.leading, 40) }
                    HomeLinkRow(action: { AppState.shared.router.go(p.section) }) {
                        Label { Text(p.title).foregroundStyle(Palette.ink) } icon: {
                            Icon(p.icon, size: 20).foregroundStyle(Palette.secondary)
                        }
                    }
                    .accessibilityIdentifier("home.workspace.\(p.id)")
                }
            }
        }
        .card()
    }
}

/// Reads whether notifications are still undecided (the prompt card shows only then).
enum HomeNotifications {
    static func undecided() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }
}
