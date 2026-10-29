import SwiftUI
import TaskeniKit

/// Notifications: mentions, assignments, comments, deadlines, nudges, and (owners and admins) Team
/// alerts and the Monday digest. Tap opens the task, or for a Team alert the person or Team page.
struct InboxView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @State private var unreadOnly = false

    private var items: [NotificationItem] {
        // Newest first, so Today leads.
        let all = (state.inbox?.items ?? []).sorted { $0.date > $1.date }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if state.inbox == nil && state.inboxError == nil {
                    VStack(spacing: 8) {
                        ForEach(0..<5, id: \.self) { _ in
                            HStack(alignment: .top, spacing: 12) {
                                TKSkeleton(width: 32, height: 32, radius: 16)
                                VStack(alignment: .leading, spacing: 8) {
                                    TKSkeleton(height: 12)
                                    TKSkeleton(width: 120, height: 10)
                                }
                            }
                            .padding(14)
                            .tkCard(padding: 0)
                        }
                    }
                } else if items.isEmpty {
                    TKEmptyState(icon: unreadOnly ? "circle-check" : "inbox",
                                 title: unreadOnly ? "You're all caught up" : "Nothing new",
                                 message: unreadOnly ? "Nothing unread. Older notifications are under All." : "Assignments, mentions, comments on tasks you follow, and deadlines land here.")
                        .padding(.vertical, 12)
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(groups, id: \.0) { title, rows in
                        Text(title)
                            .font(TK.Font.label)
                            .foregroundStyle(TK.ink2)
                            .padding(.top, 14)
                            .padding(.bottom, 2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(rows) { n in row(n) }
                    }
                }
                if let error = state.inboxError {
                    HStack(spacing: 8) {
                        TKIcon("triangle-alert", size: 15)
                        Text(error).font(TK.Font.bodySm)
                    }
                    .foregroundStyle(TK.danger)
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, router.usesSidebar ? 32 : TK.pagePad)
            .padding(.top, router.usesSidebar ? 20 : 4)
            .padding(.bottom, 120)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .refreshable { await state.refreshInbox() }
        .tkPage()
        .tkTopBar(if: !router.usesSidebar)
        .task { await state.refreshInbox() }
    }

    /// The web's page head: the title and Mark all read, then All / Unread.
    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text("Notifications")
                    .font(router.usesSidebar ? TK.Font.of(30, .light, .title) : TK.Font.titleLg)
                    .tracking(router.usesSidebar ? -1.1 : -0.6)
                    .foregroundStyle(TK.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                TKButton("Mark all read", icon: "check", variant: .secondary, size: .sm) {
                    Haptics.success()
                    state.markRead(all: true)
                }
                .disabled(state.unread == 0)
            }
            TKSegmented(options: [(false, "All"), (true, "Unread")], selection: $unreadOnly, size: .sm)
        }
        .padding(.bottom, 8)
    }

    /// One notification as the web's card: who or what, the line, where and when, the unread dot.
    /// Unread cards sit on the accent tint. Swipe to mark read or unread.
    private func row(_ n: NotificationItem) -> some View {
        let shape = RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous)
        return Button {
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
                        Avatar(name: a.name, color: a.color, image: a.avatar, size: 32)
                    } else {
                        TKIcon(icon(n.kind), size: 16)
                            .foregroundStyle(color(n.kind))
                            .frame(width: 32, height: 32)
                            .background(TK.muted, in: Circle())
                    }
                    if n.actor != nil {
                        TKIcon(icon(n.kind), size: 10, weight: 2)
                            .foregroundStyle(TK.inkFixed)
                            .frame(width: 17, height: 17)
                            .background(badge(n.kind), in: Circle())
                            .overlay(Circle().strokeBorder(TK.surface, lineWidth: 1.5))
                            .offset(x: 4, y: 4)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(sentence(n))
                        .font(TK.Font.bodySm)
                        .foregroundStyle(TK.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let t = n.task {
                        Text("\(t.key) · \(t.board)").font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !n.read {
                    Circle().fill(TK.danger).frame(width: 8, height: 8).padding(.top, 5)
                        .accessibilityLabel("Unread")
                }
                Text(n.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1).fixedSize()
            }
            .padding(14)
            .background(n.read ? TK.surface : TK.accentSubtle, in: shape)
            .overlay(shape.strokeBorder(TK.borderSubtle))
            .contentShape(shape)
        }
        .buttonStyle(TKPressStyle())
        .tkShadow(.xs)
        .tkSwipe(leading: [TKSwipeAction(title: n.read ? "Unread" : "Read", icon: n.read ? "mail" : "check", fill: TK.stateInfo, ink: TK.inkFixed) {
            Haptics.tap()
            state.markRead([n.id], read: !n.read)
        }], radius: TK.R.xxl)
        .accessibilityElement(children: .combine)
    }

    private func sentence(_ n: NotificationItem) -> AttributedString {
        // Reminders have no person: "Record the product tour is due tomorrow".
        if n.actor == nil, let t = n.task {
            var title = AttributedString(t.title)
            title.font = TK.Font.of(13, .medium, .subheadline)
            return title + AttributedString(" " + n.text.trimmingCharacters(in: CharacterSet(charactersIn: ": ")))
        }
        var s = AttributedString()
        if let a = n.actor {
            var name = AttributedString(a.name)
            name.font = TK.Font.of(13, .medium, .subheadline)
            s += name + AttributedString(" ")
        }
        s += AttributedString(n.text)
        if let t = n.task {
            var title = AttributedString(" " + t.title)
            title.font = TK.Font.of(13, .medium, .subheadline)
            s += title
        }
        return s
    }

    private func icon(_ kind: String) -> String {
        switch kind {
        case "mention": return "message-square"
        case "assigned": return "user"
        case "comment": return "message-square"
        case "deadline", "reminder": return "clock"
        case "automation": return "zap"
        case "team": return "users"
        case "nudge": return "bell"
        default: return "bell"
        }
    }

    /// The glyph's colour on a muted circle (no person): deeper tones that read on the tile.
    private func color(_ kind: String) -> Color {
        switch kind {
        case "deadline", "reminder", "nudge": return TK.danger
        case "team", "mention": return TK.info
        case "assigned": return TK.success
        default: return TK.ink2
        }
    }

    /// The small badge on a person's photo: the pastel state colours with dark ink.
    private func badge(_ kind: String) -> Color {
        switch kind {
        case "mention", "team": return TK.stateInfo
        case "assigned": return TK.stateSuccess
        case "deadline", "reminder", "nudge": return TK.stateDanger
        default: return TK.data[5]
        }
    }
}
