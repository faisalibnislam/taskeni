import SwiftUI

/// The Inbox (features/inbox/InboxPage.jsx): what people did that concerns me, one card per task,
/// with tabs, search and filters.
struct InboxScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var ui = WorkUI.shared
    @State private var menus = WorkMenuState()
    @State private var reminders: [String: InboxReminder] = [:]
    @State private var picking: Picking?

    private struct Picking: Identifiable { let id: String }

    var body: some View {
        let s = engine.state
        let f = ui.inbox
        let m = InboxPageModel(s, f)
        Page {
            header(m)
            TKTabs(items: InboxModel.tabs.map { k, label in (k, label, (m.counts[k] ?? 0) > 0 ? m.counts[k] : nil) }, selection: filter(\.tab))
                .padding(.bottom, 16)
            FlexWrap(spacing: 8) {
                TKSearchField(placeholder: "Search tasks, people, comments", text: filter(\.q)).flex(1, basis: 240)
                TKSwitch(label: "Unread only", isOn: filter(\.unread), size: .sm)
                FilterSelect(label: "Person", options: m.people, value: f.person, search: "Search people", width: 170) { set(\.person, $0) }
                FilterSelect(label: "Board", options: m.boards, value: f.board, width: 180) { set(\.board, $0) }
            }
            .padding(.bottom, 12)
            FlexWrap(spacing: 8) {
                ForEach(InboxModel.kinds, id: \.value) { k in
                    let on = f.kinds.contains(k.value)
                    KindChip(icon: k.icon, label: k.label, on: on) { set(\.kinds, on ? f.kinds.filter { $0 != k.value } : f.kinds + [k.value]) }.flex(1)
                }
                if m.filtered { TKButton("Clear filters", variant: .subtle, size: .sm) { ui.inbox.clear() } }
            }
            .padding(.bottom, 20)
            .accessibilityElement(children: .contain).accessibilityLabel(Text("Kinds of update"))

            if m.groups.isEmpty {
                let e = InboxPageModel.empty(f.tab)
                DashedEmpty(title: m.filtered ? "Nothing matches" : e.title, text: m.filtered ? "Try fewer filters or another search." : e.text)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(m.groups.prefix(f.limit)) { g in
                        InboxCard(g: g, archived: f.tab == "archive", reminder: g.task.flatMap { reminders[$0.id] }) {
                            withAnimation(TKMotion.normal) { engine.inboxArchive([g], back: f.tab == "archive", toasts: toasts) }
                        } pickTime: { if let t = g.task { picking = Picking(id: t.id) } }
                    }
                    if m.groups.count > f.limit { TKButton("Show more", size: .sm) { ui.inbox.limit += 40 }.padding(.top, 8) }
                }
            }
        }
        .workMenus(menus)
        .sheet(item: $picking) { p in RemindDialog { at in Task { await engine.inboxSetReminder(p.id, at: at, toasts: toasts) } } }
        .onAppear { ui.bind(s) }
        // My pending reminders, live: a set one shows on its card, a fired one leaves it.
        .task {
            guard !engine.isDemo else { return }
            for await rows in engine.watch("inbox:reminders", [:]) { reminders = Engine.inboxReminders(rows) }
        }
    }

    private func header(_ m: InboxPageModel) -> some View {
        let back = ui.inbox.tab == "archive"
        let n = m.groups.count, tasks = "\(n) \(n == 1 ? "task" : "tasks")"
        return FlexWrap(spacing: 12, align: .bottom) {
            Text("Inbox").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading).flex(1, basis: 200)
            TKButton("Mark all read", icon: "check", variant: .subtle, size: .sm) {
                menus.confirm = TKConfirm(title: "Mark \(m.unread) unread \(m.unread == 1 ? "update" : "updates") as read?",
                                          message: m.filtered || ui.inbox.tab != "activity" ? "Only the ones in this tab and filter." : "Everything unread in your inbox.",
                                          action: "Mark all read", danger: false) { engine.inboxMarkAllRead(m.groups, toasts: toasts) }
            }
            .disabled(m.unread == 0)
            TKButton((back ? "Move all to inbox" : "Archive all") + (n > 0 ? " (\(n))" : ""), icon: back ? "archive-restore" : "archive", size: .sm) {
                menus.confirm = TKConfirm(title: back ? "Move \(tasks) back to your inbox?" : "Archive \(tasks)?",
                                          message: back ? "They return to Activity." : "New updates bring them back.",
                                          action: back ? "Move all to inbox" : "Archive all", danger: false) { engine.inboxArchive(m.groups, back: back, toasts: toasts) }
            }
            .disabled(n == 0)
        }
        .padding(.bottom, 16)
    }

    /// Changing a filter starts the list from the top again.
    private func set<V>(_ key: WritableKeyPath<WorkUI.Inbox, V>, _ v: V) { ui.inbox[keyPath: key] = v; ui.inbox.limit = 40 }

    private func filter<V>(_ key: WritableKeyPath<WorkUI.Inbox, V>) -> Binding<V> { Binding { ui.inbox[keyPath: key] } set: { set(key, $0) } }
}
