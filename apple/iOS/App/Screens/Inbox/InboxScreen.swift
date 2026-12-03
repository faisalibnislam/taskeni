import SwiftUI
import TaskeniKit

/// The Inbox (features/inbox/InboxPage.jsx): tabs, search and filters, one card per task.
struct InboxScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var tab = "activity"
    @State private var q = ""
    @State private var unreadOnly = false
    @State private var kinds: [String] = []
    @State private var person = "all"
    @State private var board = "all"
    @State private var limit = 40
    @State private var confirm: (title: String, body: String, label: String, run: () -> Void)?
    @State private var reminders: [String: (id: String, at: Double)] = [:]

    var body: some View {
        let s = engine.state
        let mine = InboxModel.mine(s)
        let words = q.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let pass = { (n: Doc) -> Bool in
            guard InboxModel.inTab(tab, n) else { return false }
            if !kinds.isEmpty, !kinds.contains(InboxModel.kind(of: n.string("kind"))?.value ?? "") { return false }
            if person != "all", n.str("actorId") != person { return false }
            let t = n.str("taskId").flatMap { s.tasks[$0] }
            if board != "all", (t?.str("boardId") ?? n.str("boardId")) != board { return false }
            if !words.isEmpty {
                let c = InboxModel.comment(for: n, in: s)
                let hay = [t?.str("title"), t?.str("key"), t.flatMap { s.boards[$0.string("boardId")]?.str("name") },
                           n.str("actorId").flatMap { s.users[$0]?.str("name") }, n.str("text"), c?.str("body")]
                    .compactMap { $0 }.joined(separator: " ").lowercased()
                if !words.allSatisfy(hay.contains) { return false }
            }
            return true
        }
        var groups = InboxModel.groups(mine.filter(pass), in: s).sorted { ($0.items[0].num("at") ?? 0) > ($1.items[0].num("at") ?? 0) }
        if unreadOnly { groups = groups.filter(\.unread) }
        let unreadCount = groups.reduce(0) { $0 + $1.items.filter { !$0.bool("read") }.count }
        let filtered = unreadOnly || !kinds.isEmpty || person != "all" || board != "all" || !words.isEmpty
        let tabCount = { (k: String) -> Int? in
            let rows = mine.filter { InboxModel.inTab(k, $0) }
            let n = Set(rows.filter { k == "archive" || k == "bookmarks" || !$0.bool("read") }.map { $0.str("taskId") ?? $0.id }).count
            return n > 0 ? n : nil
        }

        return Page {
            FlowRow(spacing: 12) {
                Text("Inbox").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary)
                    .frame(width: width < TKSize.compactMax ? width - 2 * TKSpace.pagePadX(width: width) : 200, alignment: .leading)
                TKButton("Mark all read", icon: "check", variant: .subtle, size: .sm) {
                    confirm = ("Mark \(unreadCount) unread \(unreadCount == 1 ? "update" : "updates") as read?",
                               filtered || tab != "activity" ? "Only the ones in this tab and filter." : "Everything unread in your inbox.",
                               "Mark all read", { markAll(groups) })
                }
                .disabled(unreadCount == 0)
                TKButton((tab == "archive" ? "Move all to inbox" : "Archive all") + (groups.isEmpty ? "" : " (\(groups.count))"),
                         icon: tab == "archive" ? "archive-restore" : "archive", size: .sm) {
                    confirm = (tab == "archive" ? "Move \(groups.count) \(groups.count == 1 ? "task" : "tasks") back to your inbox?" : "Archive \(groups.count) \(groups.count == 1 ? "task" : "tasks")?",
                               tab == "archive" ? "They return to Activity." : "New updates bring them back.",
                               tab == "archive" ? "Move all to inbox" : "Archive all", { archive(groups) })
                }
                .disabled(groups.isEmpty)
            }
            .padding(.bottom, 16)

            TKTabs(items: InboxModel.tabs.map { ($0.0, $0.1, tabCount($0.0)) }, selection: Binding(get: { tab }, set: { tab = $0; limit = 40 }))
                .padding(.bottom, 16)

            FlowRow(spacing: 8) {
                TKSearchField(placeholder: "Search tasks, people, comments", text: $q).frame(width: max(240, width - 2 * TKSpace.pagePadX(width: width)))
                TKSwitch(label: "Unread only", isOn: $unreadOnly).frame(height: 36)
                TKSelect(options: people(mine, s), selection: $person).frame(width: 170)
                TKSelect(options: boards(mine, s), selection: $board).frame(width: 180)
            }
            .padding(.bottom, 12)

            FlowRow(spacing: 8) {
                ForEach(InboxModel.kinds, id: \.value) { k in
                    let on = kinds.contains(k.value)
                    Button { if on { kinds.removeAll { $0 == k.value } } else { kinds.append(k.value) } } label: {
                        HStack(spacing: 8) { TKIcon(k.icon, size: 13); Text(k.label) }
                            .tkFont(.control(12))
                            .foregroundStyle(on ? TK.textInverse : TK.textSecondary)
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(on ? TK.textPrimary : TK.surfaceDefault, in: .capsule)
                            .overlay(Capsule().strokeBorder(on ? TK.textPrimary : TK.borderDefault, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
                if filtered {
                    TKButton("Clear filters", variant: .subtle, size: .sm) { q = ""; unreadOnly = false; kinds = []; person = "all"; board = "all" }
                }
            }
            .padding(.bottom, 20)

            if groups.isEmpty {
                let e = empty
                TKEmptyState(icon: "inbox", title: filtered ? "Nothing matches" : e.0, description: filtered ? "Try fewer filters or another search." : e.1, big: true)
                    .padding(.vertical, 40).padding(.horizontal, 20)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(groups.prefix(limit)) { g in
                        InboxCard(g: g, tab: tab, reminder: g.task.flatMap { reminders[$0.id]?.at }) { archive([g]) } remind: { at in remind(g, at) }
                    }
                    if groups.count > limit { TKButton("Show more", size: .sm) { limit += 40 }.padding(.top, 8) }
                }
            }
        }
        .task { await loadReminders() }
        .alert(confirm?.title ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button("Cancel", role: .cancel) {}
            Button(confirm?.label ?? "OK") { confirm?.run() }
        } message: { Text(confirm?.body ?? "") }
    }

    private var empty: (String, String) {
        switch tab {
        case "bookmarks": ("No bookmarks yet", "Bookmark a card to keep it here, whatever else you archive.")
        case "mentions": ("No mentions", "When someone tags you with @, it shows here.")
        case "assigned": ("Nothing newly assigned", "Tasks people assign to you show here.")
        case "archive": ("Nothing archived", "Archive cards you’ve dealt with. New updates bring them back.")
        default: ("You’re all caught up", "Assignments, mentions, comments on tasks you follow, and reminders land here.")
        }
    }

    private func people(_ mine: [Doc], _ s: AppState) -> [(value: String, label: String)] {
        let ids = Set(mine.compactMap { $0.str("actorId") }).filter { s.users[$0] != nil }
        return [("all", "From anyone")] + ids.map { ($0, s.users[$0]!.string("name")) }.sorted { $0.1 < $1.1 }
    }

    private func boards(_ mine: [Doc], _ s: AppState) -> [(value: String, label: String)] {
        let ids = Set(mine.compactMap { $0.str("taskId").flatMap { s.tasks[$0]?.str("boardId") } }).filter { s.boards[$0] != nil }
        return [("all", "All boards")] + ids.map { ($0, s.boards[$0]!.string("name")) }.sorted { $0.1 < $1.1 }
    }

    private func archive(_ gs: [InboxModel.Group]) {
        let back = tab == "archive"
        let ids = Set(gs.flatMap { $0.items.map(\.id) })
        let before = Dictionary(uniqueKeysWithValues: gs.flatMap(\.items).map { ($0.id, ($0.bool("archived"), $0.bool("read"))) })
        engine.setNotifications(ids) { n in n["archived"] = .bool(!back); if !back { n["read"] = true } }
        let title = back ? (gs.count == 1 ? "Moved back to your inbox" : "\(gs.count) moved back to your inbox") : (gs.count == 1 ? "Archived" : "\(gs.count) archived")
        toasts.push(Toast(title: title, actionLabel: "Undo") {
            engine.setNotifications(ids) { n in if let b = before[n.id] { n["archived"] = .bool(b.0); n["read"] = .bool(b.1) } }
        })
    }

    private func markAll(_ gs: [InboxModel.Group]) {
        let ids = Set(gs.flatMap(\.items).filter { !$0.bool("read") }.map(\.id))
        engine.setNotifications(ids) { $0["read"] = true }
        toasts.push(Toast(title: "\(ids.count) marked read", actionLabel: "Undo") { engine.setNotifications(ids) { $0["read"] = false } })
    }

    private func remind(_ g: InboxModel.Group, _ at: Double?) {
        guard let t = g.task, !engine.isDemo else {
            toasts.push(Toast(tone: .info, title: "Reminders need you signed in"))
            return
        }
        Task {
            do {
                if let at {
                    try await engine.mutation("inbox:setReminder", ["taskId": .string(t.id), "at": .number(at)])
                    await loadReminders()
                    toasts.push(Toast(tone: .success, title: "Reminder set for " + InboxCard.fmtWhen(at)))
                } else {
                    guard let id = reminders[t.id]?.id else { return }
                    try await engine.mutation("inbox:clearReminder", ["id": .string(id)])
                    reminders[t.id] = nil
                    toasts.push(Toast(title: "Reminder cancelled"))
                }
            } catch {
                toasts.push(Toast(tone: .error, title: "Couldn’t set the reminder", description: error.localizedDescription))
            }
        }
    }

    private func loadReminders() async {
        guard !engine.isDemo, let rows = try? await engine.query("inbox:reminders") else { return }
        var out: [String: (id: String, at: Double)] = [:]
        for r in rows.array { if let t = r["taskId"].string, let at = r["at"].double { out[t] = (r["id"].string ?? "", at) } }
        reminders = out
    }
}

/// One Inbox card (InboxPage.jsx `Card`).
struct InboxCard: View {
    let g: InboxModel.Group
    let tab: String
    let reminder: Double?
    let archive: () -> Void
    let remind: (Double?) -> Void
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var more = false
    @State private var replying = false
    @State private var draft = ""
    @State private var picking = false
    @State private var pickDate = Date().addingTimeInterval(86_400)

    var body: some View {
        let s = engine.state
        let t = g.task
        let board = t.flatMap { s.boards[$0.string("boardId")] }
        let list = t.flatMap { s.lists[$0.string("listId")] }
        let unread = g.unread
        let bookmarked = g.items.contains { $0.bool("bookmarked") }
        let mine = t?.strings("assigneeIds").contains(s.userId) ?? false
        VStack(alignment: .leading, spacing: 12) {
            if let t {
                HStack(alignment: .top, spacing: 12) {
                    if let board { TKBoardIcon(board: board, size: .sm) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.string("title"))
                            .font(.custom(unread ? "Geist-SemiBold" : "Geist-Medium", size: 14, relativeTo: .body))
                            .foregroundStyle(t.bool("done") ? TK.textTertiary : TK.textPrimary)
                            .strikethrough(t.bool("done")).lineLimit(1)
                        Text([t.string("key"), board?.string("name") ?? "", list?.string("name") ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if t.bool("done") {
                        Text("Done").tkFont(.labelSm).foregroundStyle(TK.textSuccess).padding(.horizontal, 8).padding(.vertical, 2)
                            .background(TK.surfaceSuccessSubtle, in: .rect(cornerRadius: 4))
                    } else if let due = dueInfo(t) {
                        TKDueBadge(date: due.label, status: due.status, size: .sm)
                    }
                    let people = t.strings("assigneeIds").compactMap { s.users[$0] }
                    if !people.isEmpty { TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 3, size: .xs) }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(more ? g.items : Array(g.items.prefix(3)), id: \.id) { n in
                    InboxUpdate(n: n, task: t, compact: false)
                }
                if g.items.count > 3 {
                    Button(more ? "Show fewer" : "Show \(g.items.count - 3) earlier \(g.items.count - 3 == 1 ? "update" : "updates")") { more.toggle() }
                        .buttonStyle(.plain).tkFont(.meta).foregroundStyle(TK.textSecondary).padding(.leading, 40)
                }
            }
            if let reminder {
                HStack(spacing: 8) {
                    TKIcon("alarm-clock", size: 13)
                    Text("Reminder " + Self.fmtWhen(reminder))
                    Button { remind(nil) } label: { TKIcon("x", size: 12) }.buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Cancel the reminder"))
                }
                .tkFont(.labelSm).foregroundStyle(TK.textWarning)
                .padding(.vertical, 3).padding(.leading, 8).padding(.trailing, 4)
                .background(TK.surfaceWarningSubtle, in: .rect(cornerRadius: 4))
            }
            if replying, let t {
                VStack(alignment: .trailing, spacing: 8) {
                    TextField("Reply", text: $draft, prompt: Text("Reply on “\(t.string("title"))”. Type @ and a first name to mention someone.").foregroundStyle(TK.textPlaceholder), axis: .vertical)
                        .lineLimit(3...6)
                        .tkFont(.bodySm)
                        .padding(10)
                        .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
                    HStack(spacing: 8) {
                        TKButton("Cancel", variant: .subtle, size: .sm) { replying = false }
                        TKButton("Post reply", variant: .primary, size: .sm) { post(t) }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            FlowRow(spacing: 8) {
                if t != nil { action("message-square", "Reply", on: replying) { replying.toggle() } }
                if let t, mine, !t.bool("done") { action("check", "Mark done") { engine.toggleDone(t.id, toasts: toasts) } }
                action("bookmark", bookmarked ? "Bookmarked" : "Bookmark", on: bookmarked) {
                    engine.setNotifications(Set(g.items.map(\.id))) { $0["bookmarked"] = .bool(!bookmarked) }
                }
                if t != nil {
                    Menu {
                        ForEach(Self.remindTimes(), id: \.0) { label, at in
                            Button("\(label), \(Self.fmtTime(at))", systemImage: "clock") { remind(at) }
                        }
                        Divider()
                        Button("Pick a date and time…", systemImage: "calendar") { picking = true }
                    } label: { actionLabel("alarm-clock", "Remind me", on: reminder != nil) }
                }
                action(unread ? "check" : "circle", unread ? "Mark read" : "Mark unread") {
                    let ids = Set(g.items.map(\.id)), newest = g.items.first?.id
                    engine.setNotifications(ids) { n in if unread { n["read"] = true } else if n.id == newest { n["read"] = false } }
                }
                action(tab == "archive" ? "archive-restore" : "archive", tab == "archive" ? "Move to inbox" : "Archive", run: archive)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(unread ? TK.surfaceDefault : TK.surfaceDefault.opacity(0.75), in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .contentShape(.rect)
        .onTapGesture { InboxModel.open(g, engine: engine, router: router) }
        .swipeActions(edge: .trailing) { Button("Archive", systemImage: "archivebox", action: archive) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text((t?.string("title") ?? "Update") + (unread ? ", unread" : "")))
        .sheet(isPresented: $picking) {
            NavigationStack {
                DatePicker("Date and time", selection: $pickDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical).padding()
                    .navigationTitle("Remind me").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { picking = false } }
                        ToolbarItem(placement: .confirmationAction) { Button("Set reminder") { picking = false; remind(pickDate.timeIntervalSince1970 * 1000) } }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func post(_ t: Doc) {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        engine.addComment(t.id, body, toasts: toasts)
        engine.setNotifications(Set(g.items.map(\.id))) { $0["read"] = true }
        draft = ""
        replying = false
    }

    private func action(_ icon: String, _ label: String, on: Bool = false, run: @escaping () -> Void) -> some View {
        Button(action: run) { actionLabel(icon, label, on: on) }.buttonStyle(.plain)
    }

    private func actionLabel(_ icon: String, _ label: String, on: Bool) -> some View {
        HStack(spacing: 8) { TKIcon(icon, size: 13); Text(label) }
            .tkFont(.control(12))
            .foregroundStyle(TK.textPrimary)
            .padding(.horizontal, 8).frame(height: 28)
            .background(on ? TK.hero : TK.surfaceDefault, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .tkHitSlop()
    }

    /// `remindTimes`: later today (3 h, on the quarter hour), tomorrow 9:00, next Monday 9:00.
    static func remindTimes(now: Date = Date()) -> [(String, Double)] {
        let cal = Calendar.current
        let at = { (d: Date, h: Int) in cal.date(bySettingHour: h, minute: 0, second: 0, of: d)!.timeIntervalSince1970 * 1000 }
        let nowMs = now.timeIntervalSince1970 * 1000
        let later = (((nowMs + 3 * 3_600_000) / 900_000).rounded(.up)) * 900_000
        var out: [(String, Double)] = []
        if cal.isDate(Date(timeIntervalSince1970: later / 1000), inSameDayAs: now) { out.append(("Later today", later)) }
        out.append(("Tomorrow", at(now.addingTimeInterval(86_400), 9)))
        let wd = cal.component(.weekday, from: now) - 1
        let ahead = ((8 - wd) % 7 == 0) ? 7 : (8 - wd) % 7
        out.append(("Next Monday", at(now.addingTimeInterval(Double(ahead) * 86_400), 9)))
        return out
    }

    static func fmtTime(_ ms: Double) -> String {
        Date(timeIntervalSince1970: ms / 1000).formatted(date: .omitted, time: .shortened)
    }

    static func fmtWhen(_ ms: Double) -> String {
        Date(timeIntervalSince1970: ms / 1000).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }
}
