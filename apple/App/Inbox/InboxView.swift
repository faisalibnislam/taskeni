import SwiftUI
import TaskeniKit

/// Notifications: mentions, assignments, comments, deadlines, nudges, and (owners and admins) Team
/// alerts and the Monday digest. Tap opens the task, or for a Team alert the person or Team page.
struct InboxView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @State private var unreadOnly = false

    private var items: [NotificationItem] {
        let all = state.inbox?.items ?? []
        return unreadOnly ? all.filter { !$0.read } : all
    }

    private var groups: [(String, [NotificationItem])] {
        let cal = Calendar.current
        var out: [(String, [NotificationItem])] = []
        for item in items {
            let title = cal.isDateInToday(item.date) ? "Today" : cal.isDateInYesterday(item.date) ? "Yesterday"
                : item.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
            if let i = out.firstIndex(where: { $0.0 == title }) { out[i].1.append(item) } else { out.append((title, [item])) }
        }
        return out
    }

    var body: some View {
        List {
            if router.usesSidebar {
                // iPad: the web's controls at the top of the page.
                HStack(spacing: 8) {
                    WebSegmented(options: [(false, "All"), (true, "Unread")], selection: $unreadOnly.animation())
                    Spacer()
                    Button {
                        Haptics.success()
                        state.markRead(all: true)
                    } label: {
                        HStack(spacing: 6) { Image(systemName: "checkmark.circle").font(.system(size: 12)); Text("Mark all read") }
                    }
                    .buttonStyle(WebButtonStyle(kind: .outline, height: 30))
                    .disabled(state.unread == 0)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
            }
            if state.inbox == nil && state.inboxError == nil {
                Section { ForEach(0..<4, id: \.self) { _ in SkeletonRow() } }
            } else if items.isEmpty {
                EmptyState(icon: unreadOnly ? "checkmark.circle" : "bell",
                           title: unreadOnly ? "You're all caught up" : "No notifications yet",
                           message: unreadOnly ? "Nothing unread. Older notifications are under All." : "Mentions, assignments, comments on tasks you follow, and deadlines show up here.")
                    .listRowBackground(Color.clear)
            }
            ForEach(groups, id: \.0) { title, rows in
                Section {
                    ForEach(rows) { n in row(n) }
                } header: {
                    Text(title).font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink2).textCase(.uppercase).tracking(0.6)
                }
            }
            if let error = state.inboxError {
                Label(error, systemImage: "exclamationmark.triangle").font(.geist(.footnote)).foregroundStyle(Theme.danger)
                    .listRowBackground(Color.clear)
            }
        }
        .groupedList()
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .refreshable { await state.refreshInbox() }
        .navigationTitle("Notifications")
        .toolbar {
            if !router.usesSidebar {
                ToolbarItem(placement: .principal) {
                    Picker("Show", selection: $unreadOnly.animation()) {
                        Text("All").tag(false)
                        Text("Unread").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 180)
                }
                ToolbarItem(placement: .trailingBar) {
                    Button {
                        Haptics.success()
                        state.markRead(all: true)
                    } label: { Label("Mark all read", systemImage: "checkmark.circle") }
                    .disabled(state.unread == 0)
                }
            }
        }
        .task { await state.refreshInbox() }
    }

    private func row(_ n: NotificationItem) -> some View {
        Button {
            if !n.read { state.markRead([n.id]) }
            if let t = n.task {
                router.openTask(t.key)
            } else if n.kind == "team" {
                // Team alerts and the Monday digest: the person (a high-load alert's actor), else the Team page.
                if let a = n.actor { router.openPerson(a.id) } else { router.go(.team) }
            }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ZStack(alignment: .bottomTrailing) {
                    if let a = n.actor {
                        Avatar(name: a.name, color: a.color, image: a.avatar, size: 36)
                    } else {
                        Image(systemName: icon(n.kind))
                            .font(.geist(.footnote).weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(Theme.yellowSoft, in: Circle())
                    }
                    Image(systemName: icon(n.kind))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 17, height: 17)
                        .background(color(n.kind), in: Circle())
                        .overlay(Circle().strokeBorder(Theme.card, lineWidth: 1.5))
                        .offset(x: 3, y: 3)
                        .opacity(n.actor == nil ? 0 : 1)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(sentence(n))
                        .font(.geist(.subheadline))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let t = n.task { Text("\(t.key) · \(t.board)").font(.geist(.caption)).foregroundStyle(Theme.ink3) }
                        Text(n.date, format: .relative(presentation: .named)).font(.geist(.caption)).foregroundStyle(Theme.ink3)
                    }
                }
                Spacer(minLength: 4)
                if !n.read {
                    Circle().fill(Theme.danger).frame(width: 9, height: 9).padding(.top, 6)
                        .accessibilityLabel("Unread")
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(n.read ? Theme.card : Theme.yellowSoft.opacity(0.55))
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                state.markRead([n.id], read: !n.read)
            } label: {
                Label(n.read ? "Unread" : "Read", systemImage: n.read ? "envelope.badge" : "envelope.open")
            }
            .tint(Color(platform: PlatformColor(hex: 0x7AB5BA)))
        }
        .accessibilityElement(children: .combine)
    }

    private func sentence(_ n: NotificationItem) -> AttributedString {
        // Reminders have no person: "Record the product tour is due tomorrow".
        if n.actor == nil, let t = n.task {
            var title = AttributedString(t.title)
            title.font = .subheadline.weight(.semibold)
            return title + AttributedString(" " + n.text.trimmingCharacters(in: CharacterSet(charactersIn: ": ")))
        }
        var s = AttributedString()
        if let a = n.actor {
            var name = AttributedString(a.name)
            name.font = .subheadline.weight(.semibold)
            s += name + AttributedString(" ")
        }
        s += AttributedString(n.text)
        if let t = n.task {
            var title = AttributedString(" " + t.title)
            title.font = .subheadline.weight(.medium)
            s += title
        }
        return s
    }

    private func icon(_ kind: String) -> String {
        switch kind {
        case "mention": return "at"
        case "assigned": return "person.fill.badge.plus"
        case "comment": return "bubble.left.fill"
        case "deadline", "reminder": return "clock.fill"
        case "automation": return "bolt.fill"
        case "team": return "person.3.fill"
        case "nudge": return "hand.point.right.fill"
        default: return "bell.fill"
        }
    }

    private func color(_ kind: String) -> Color {
        switch kind {
        case "mention": return Color(platform: PlatformColor(hex: 0x7AB5BA))
        case "assigned": return Color(platform: PlatformColor(hex: 0x92A96B))
        case "deadline", "reminder", "nudge": return Color(platform: PlatformColor(hex: 0xC68577))
        case "team": return Color(platform: PlatformColor(hex: 0x4A8C93))
        default: return Color(platform: PlatformColor(hex: 0x8C80BE))
        }
    }
}
