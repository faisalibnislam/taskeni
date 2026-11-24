import SwiftUI
import TaskeniKit

// MARK: - Inbox

/// The Inbox's first five cards (unread first), with Open Inbox.
struct HomeInboxCard: View {
    let digest: AppState.HomeInboxDigest
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HomeCardHeader(String(localized: "Inbox")) {
                HStack(spacing: 8) {
                    if digest.unread > 0 {
                        HomeTag(text: String(localized: "\(digest.unread) unread"), ink: Palette.danger, fill: Palette.dangerFill)
                    }
                    Button("Open Inbox") { router.go(.inbox) }
                        .buttonStyle(.cardLink)
                        .accessibilityIdentifier("home.inbox.open")
                }
            }
            if !digest.loaded {
                ForEach(0..<3, id: \.self) { _ in
                    Text("Someone commented on a task").font(.subheadline).frame(minHeight: 36)
                }
                .redacted(reason: .placeholder)
            } else if digest.count == 0 {
                Label {
                    Text("You're all caught up").font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
                } icon: {
                    Icon("circle-check", size: 16).foregroundStyle(Palette.success)
                }
                .frame(minHeight: 48)
            } else {
                HomeRows(data: digest.top) { g in
                    HomeLinkRow(selected: g.task.map { router.inspectedTask == ($0.key.isEmpty ? $0.id : $0.key) } ?? false,
                                action: { HomeInboxActions.open(g, router: router) },
                                open: { if let t = g.task { router.openTaskPage(t.key.isEmpty ? t.id : t.key) } }) {
                        HomeInboxRow(group: g)
                    }
                    .accessibilityIdentifier("home.inbox.row")
                }
                if digest.count > digest.top.count {
                    Button(String(localized: "Show \(digest.count - digest.top.count) More in Inbox")) { router.go(.inbox) }
                        .buttonStyle(.cardLink)
                }
            }
        }
        .homeCard()
        .homeCardID("home.inbox")
    }
}

private struct HomeInboxRow: View {
    let group: InboxGroup

    var body: some View {
        let n = group.items.first { !$0.read } ?? group.newest
        HStack(alignment: .top, spacing: 10) {
            if let actor = n.actor {
                Avatar(name: actor.name, color: actor.color, image: actor.avatar, size: 24)
            } else {
                Icon(InboxModel.kind(of: n.kind)?.icon ?? "bell", size: 14)
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 24, height: 24)
                    .background(Palette.raised, in: Circle())
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(group.task?.title ?? HomeInboxActions.line(n))
                    .font(.taskNameSmall)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Text("\(HomeInboxActions.line(n)) · \(RelTime.text(n.at))")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if group.unread {
                Circle().fill(Palette.unread).frame(width: 7, height: 7).padding(.top, 5)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(group.unread ? Text("Unread") : Text(""))
    }
}

// MARK: - Notifications prompt

/// "Know when someone needs you": shown until notifications are decided or the card is dismissed.
struct HomeNotificationsCard: View {
    let turnedOn: () -> Void
    @AppStorage("notifCardDismissed") private var dismissed = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Icon("bell", size: 20, relativeTo: .headline).foregroundStyle(Palette.ink)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Know when someone needs you").font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
                Text("Only mentions, assignments and reminders.").font(.subheadline).foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 12)
            Button("Not Now") { Motion.perform { dismissed = true } }
                .buttonStyle(.bordered)
            Button("Turn On") {
                Task {
                    _ = await PushRegistrar.shared.enable()
                    turnedOn()
                }
            }
            .buttonStyle(.prominent)
        }
        .homeCard()
        .homeCardID("home.notifications")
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
                    .font(.body.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                ForEach(pending) { item in
                    HomePendingRow(item: item, retry: { Task { await AppState.shared.retryPending(item.id) } },
                                   recover: { recovering = item }, remove: { removing = item })
                }
            }
        }
        .homeCard()
        .homeCardID("home.pending")
        .modifier(HomePendingAlerts(removing: $removing, recovering: $recovering))
    }
}

/// The confirmations for removing or sending a saved task (Home and Quick add).
struct HomePendingAlerts: ViewModifier {
    @Binding var removing: PendingTask?
    @Binding var recovering: PendingTask?

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Remove this task?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { item in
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
            Icon(item.failure == nil ? "clock" : "circle-alert", size: 15)
                .foregroundStyle(item.failure == nil ? Palette.secondary : Palette.danger)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                Text(status).font(.subheadline).foregroundStyle(item.failure == nil ? Palette.secondary : Palette.danger)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.owner == nil {
                Button("Send…", action: recover).controlSize(.small)
            } else if item.failure != nil {
                Button("Try Again", action: retry).controlSize(.small)
            }
            Button(action: remove) { Image(lucide: "trash", size: 14) }
                .buttonStyle(.borderless)
                .help("Remove")
                .accessibilityLabel("Remove \(item.title)")
        }
        .accessibilityElement(children: .contain)
        .contextMenu {
            if item.owner == nil {
                Button { recover() } label: { Label("Send with This Account", lucide: "send") }
            } else if item.failure != nil {
                Button { retry() } label: { Label("Try Again", lucide: "rotate-ccw") }
            }
            Button(role: .destructive) { remove() } label: { Label("Remove", lucide: "trash") }
        }
    }

    private var status: String {
        if item.owner == nil { return String(localized: "Saved by an older version. Confirm the account before sending.") }
        if let f = item.failure { return f }
        return String(localized: "\(item.boardName ?? String(localized: "Board")) · sends when you're online")
    }
}
