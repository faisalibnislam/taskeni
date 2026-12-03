import SwiftUI
import TaskeniKit

// The native list screens (docs/IOS_HYBRID_PLAN.md, Phase 2). Their data comes from the page's
// engine (`Engine`), worked out with the same helpers as the web's own Home, My tasks and Inbox,
// and every change goes back through it. Boards and tasks open as web pages (`WebScreen`).

// MARK: - Home

struct HomeScreen: View {
    @Bindable var model: ShellModel
    let nav: Navigator
    private var feed: HomeFeed? { model.engine.home }

    var body: some View {
        List {
            if let feed {
                Section {
                    CountsRow(counts: feed.counts) { tab in nav.open(tab) }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                .listRowBackground(Color.clear)
                taskSection(String(localized: "Overdue"), feed.overdue)
                taskSection(String(localized: "Due Today"), feed.dueToday)
                taskSection(String(localized: "Next 7 Days"), feed.upcoming)
                if feed.overdue.isEmpty && feed.dueToday.isEmpty && feed.upcoming.isEmpty {
                    Section {
                        Text("Nothing due this week. Enjoy the quiet, or plan what's next on a board.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                if !feed.boards.isEmpty {
                    Section(String(localized: "Boards")) {
                        ForEach(feed.boards) { board in
                            BoardRow(board: board) { nav.push("/b/\(board.id)") }
                        }
                    }
                }
            }
        }
        .overlay { if feed == nil { ProgressView() } }
        .navigationTitle(feed?.greeting ?? String(localized: "Home"))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { AccountMenu(model: model, nav: nav) }
            ToolbarItem(placement: .topBarTrailing) { KeniButton { nav.keniOpen = true } }
            ToolbarItem(placement: .topBarTrailing) {
                Button { model.newTask() } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text("New Task"))
            }
        }
        .onAppear { model.engine.watch("home") }
    }

    @ViewBuilder
    private func taskSection(_ title: String, _ rows: [TaskRowData]) -> some View {
        if !rows.isEmpty {
            Section(title) {
                ForEach(rows) { row in TaskRow(row: row, engine: model.engine) { nav.push(row.path) } }
            }
        }
    }
}

/// Overdue · Today · Open · Unread, each opening its list.
private struct CountsRow: View {
    let counts: HomeFeed.Counts
    let open: (String) -> Void

    var body: some View {
        HStack(spacing: 10) {
            tile(counts.overdue, String(localized: "Overdue"), tint: counts.overdue > 0 ? .red : .secondary, path: "/my")
            tile(counts.today, String(localized: "Today"), tint: .primary, path: "/my")
            tile(counts.open, String(localized: "Open"), tint: .primary, path: "/my")
            tile(counts.unread, String(localized: "Unread"), tint: counts.unread > 0 ? .accentColor : .secondary, path: "/inbox")
        }
    }

    private func tile(_ n: Int, _ label: String, tint: Color, path: String) -> some View {
        Button { open(path) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(n, format: .number).font(.title2.weight(.semibold)).foregroundStyle(tint).monospacedDigit()
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - My tasks

struct MyTasksScreen: View {
    @Bindable var model: ShellModel
    let nav: Navigator
    private var feed: MyTasksFeed? { model.engine.myTasks }

    var body: some View {
        List {
            if let feed {
                if feed.sections.isEmpty {
                    ContentUnavailableView(String(localized: "No Tasks for You"), systemImage: "checkmark.circle",
                                           description: Text("Tasks assigned to you show here."))
                }
                ForEach(feed.sections) { section in
                    Section(section.title) {
                        ForEach(section.rows) { row in TaskRow(row: row, engine: model.engine) { nav.push(row.path) } }
                    }
                }
            }
        }
        .overlay { if feed == nil { ProgressView() } }
        .navigationTitle(String(localized: "My Tasks"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { KeniButton { nav.keniOpen = true } }
            ToolbarItem(placement: .topBarTrailing) {
                Button { model.newTask() } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text("New Task"))
            }
        }
        .onAppear { model.engine.watch("my") }
    }
}

// MARK: - Inbox

struct InboxScreen: View {
    @Bindable var model: ShellModel
    let nav: Navigator
    @State private var tab = "activity"
    private var feed: InboxFeed? { model.engine.inbox?.tab == tab ? model.engine.inbox : nil }

    var body: some View {
        List {
            Section {
                Picker(String(localized: "Show"), selection: $tab) {
                    Text("Activity").tag("activity")
                    Text("Mentions").tag("mentions")
                    Text("Assigned").tag("assigned")
                    Text("Archive").tag("archive")
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            if let feed {
                if feed.cards.isEmpty {
                    ContentUnavailableView(String(localized: "You're All Caught Up"), systemImage: "tray",
                                           description: Text("Comments, mentions and assignments show here."))
                }
                ForEach(feed.cards) { card in
                    InboxRow(card: card)
                        .contentShape(.rect)
                        .onTapGesture { open(card) }
                        .swipeActions(edge: .leading) {
                            Button {
                                model.engine.run("markRead", ["ids": card.ids, "read": card.unread])
                            } label: {
                                Label(card.unread ? String(localized: "Read") : String(localized: "Unread"),
                                      systemImage: card.unread ? "envelope.open" : "envelope.badge")
                            }
                            .tint(.accentColor)
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                model.engine.run("archive", ["ids": card.ids, "archived": !card.archived])
                            } label: {
                                Label(card.archived ? String(localized: "Unarchive") : String(localized: "Archive"),
                                      systemImage: card.archived ? "tray.and.arrow.up" : "archivebox")
                            }
                            .tint(.gray)
                        }
                }
            }
        }
        .overlay { if feed == nil { ProgressView() } }
        .navigationTitle(String(localized: "Inbox"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { KeniButton { nav.keniOpen = true } }
        }
        .onAppear { model.engine.watch("inbox", ["tab": tab]) }
        .onChange(of: tab) { _, tab in model.engine.watch("inbox", ["tab": tab]) }
    }

    private func open(_ card: InboxFeed.Card) {
        if card.unread { model.engine.run("markRead", ["ids": card.ids, "read": true]) }
        if let path = card.path { nav.push(path) }
    }
}

private struct InboxRow: View {
    let card: InboxFeed.Card

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarView(person: card.actor, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(card.title)
                        .font(.body.weight(card.unread ? .semibold : .regular))
                        .lineLimit(2)
                        .strikethrough(card.done, color: .secondary)
                    Spacer(minLength: 4)
                    Text(card.date, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                if let board = card.board {
                    BoardLabel(name: board.name, colorHex: board.color)
                }
            }
            if card.unread {
                Circle().fill(Color.accentColor).frame(width: 9, height: 9).padding(.top, 6)
                    .accessibilityLabel(Text("Unread"))
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    /// "Priya Nair mentioned you", "Avery Ortiz assigned you"; a notice without a person shows its text.
    private var line: String {
        let more = card.count > 1 ? " · " + String(localized: "\(card.count) updates") : ""
        let personal = ["comment", "mention", "assigned", "nudge"]
        if let who = card.actor?.name, personal.contains(card.kind) { return who + " " + card.verb + more }
        if let text = card.text, !text.isEmpty { return text + more }
        return card.verb + more
    }
}

// MARK: - Boards

struct BoardsScreen: View {
    @Bindable var model: ShellModel
    let nav: Navigator
    private var feed: BoardsFeed? { model.engine.boards }

    var body: some View {
        List {
            if let feed {
                if feed.sections.isEmpty {
                    ContentUnavailableView(String(localized: "No Boards Yet"), systemImage: "square.grid.2x2",
                                           description: Text("Make a board to start planning work."))
                }
                ForEach(feed.sections) { section in
                    Section(section.title) {
                        ForEach(section.boards) { board in
                            BoardRow(board: board) { nav.push("/b/\(board.id)") }
                                .swipeActions {
                                    Button {
                                        model.engine.run("star", ["boardId": board.id])
                                    } label: {
                                        Label(board.starred == true ? String(localized: "Unstar") : String(localized: "Star"),
                                              systemImage: board.starred == true ? "star.slash" : "star")
                                    }
                                    .tint(.yellow)
                                }
                        }
                    }
                }
            }
        }
        .overlay { if feed == nil { ProgressView() } }
        .navigationTitle(feed?.workspace.isEmpty == false ? feed!.workspace : String(localized: "Boards"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { KeniButton { nav.keniOpen = true } }
            ToolbarItem(placement: .topBarTrailing) {
                Button { nav.push("/boards") } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text("New Board"))
            }
        }
        .onAppear { model.engine.watch("boards") }
    }
}

// MARK: - Search

struct SearchScreen: View {
    @Bindable var model: ShellModel
    let nav: Navigator
    @State private var query = ""
    private var feed: SearchFeed? { model.engine.search }

    var body: some View {
        List {
            if let feed, !query.isEmpty {
                if feed.boards.isEmpty && feed.tasks.isEmpty && feed.q == query {
                    ContentUnavailableView.search(text: query)
                }
                if !feed.boards.isEmpty {
                    Section(String(localized: "Boards")) {
                        ForEach(feed.boards) { board in BoardRow(board: board) { nav.push("/b/\(board.id)") } }
                    }
                }
                if !feed.tasks.isEmpty {
                    Section(String(localized: "Tasks")) {
                        ForEach(feed.tasks) { row in TaskRow(row: row, engine: model.engine) { nav.push(row.path) } }
                    }
                }
            } else {
                ContentUnavailableView(String(localized: "Search Taskeni"), systemImage: "magnifyingglass",
                                       description: Text("Find tasks by title or key, and boards by name."))
            }
        }
        .navigationTitle(String(localized: "Search"))
        .searchable(text: $query, prompt: Text("Tasks and boards"))
        .task(id: query) {
            // A short pause, so typing doesn't search on every key.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            model.engine.watch("search", ["q": query])
        }
    }
}

// MARK: - account

/// The workspace and account: the web app's pages for settings, people and reports, and sign out.
struct AccountMenu: View {
    @Bindable var model: ShellModel
    let nav: Navigator
    @State private var confirmSignOut = false

    var body: some View {
        Menu {
            Section(model.engine.workspace?.name ?? "") {
                Button { nav.push("/settings") } label: { Label(String(localized: "Settings"), systemImage: "gearshape") }
                Button { nav.push("/members") } label: { Label(String(localized: "Members"), systemImage: "person.2") }
                Button { nav.push("/team") } label: { Label(String(localized: "Team Monitoring"), systemImage: "chart.bar.xaxis") }
                Button { nav.push("/reports") } label: { Label(String(localized: "Reports"), systemImage: "chart.line.uptrend.xyaxis") }
                Button { nav.push("/activity") } label: { Label(String(localized: "Activity"), systemImage: "clock.arrow.circlepath") }
            }
            Button(role: .destructive) { confirmSignOut = true } label: {
                Label(String(localized: "Sign Out"), systemImage: "rectangle.portrait.and.arrow.right")
            }
        } label: {
            AvatarView(person: model.engine.me, size: 30)
        }
        .accessibilityLabel(Text("Account"))
        .confirmationDialog(String(localized: "Sign out of Taskeni on this device?"), isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button(String(localized: "Sign Out"), role: .destructive) { model.engine.run("signOut") }
        }
    }
}

// MARK: - rows

/// A task as the lists show it: a check circle, the title, and key · board · when it's due.
struct TaskRow: View {
    let row: TaskRowData
    let engine: Engine
    let open: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                engine.run("toggleDone", ["taskId": row.id])
            } label: {
                Image(systemName: row.done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(row.done ? Color.green : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(row.done ? "Mark Not Done" : "Mark Done"))

            VStack(alignment: .leading, spacing: 4) {
                Text(row.title)
                    .lineLimit(2)
                    .strikethrough(row.done, color: .secondary)
                    .foregroundStyle(row.done ? .secondary : .primary)
                HStack(spacing: 6) {
                    BoardLabel(name: row.boardName, colorHex: row.boardColor)
                    if let key = row.key { Text(key).foregroundStyle(.secondary) }
                    if let due = row.dueLabel {
                        Text("·").foregroundStyle(.tertiary)
                        Text(due).foregroundStyle(dueColor)
                    }
                }
                .font(.caption)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let first = row.assignees.first, row.assignees.count > 0 {
                AvatarView(person: first, size: 24)
            }
        }
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .swipeActions(edge: .leading) {
            Button { engine.run("toggleDone", ["taskId": row.id]) } label: {
                Label(row.done ? String(localized: "Reopen") : String(localized: "Done"), systemImage: row.done ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(.green)
        }
        .accessibilityElement(children: .contain)
    }

    private var dueColor: Color {
        switch row.dueStatus {
        case "overdue": .red
        case "today": .orange
        default: .secondary
        }
    }
}

struct BoardRow: View {
    let board: EngineBoard
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                BoardTile(icon: board.icon, colorHex: board.color, size: 32)
                Text(board.name).foregroundStyle(.primary)
                if board.isPrivate == true {
                    Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                        .accessibilityLabel(Text("Private"))
                }
                Spacer()
                if let open = board.open, open > 0 {
                    Text(open, format: .number).foregroundStyle(.secondary).monospacedDigit()
                }
                if board.starred == true {
                    Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow)
                        .accessibilityLabel(Text("Starred"))
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// The board's colour tile with its icon (the web app's tile: near-black icon on a pastel).
struct BoardTile: View {
    let icon: String
    let colorHex: String
    var size: CGFloat = 28

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(Color(hex: colorHex) ?? .gray.opacity(0.3))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: BoardStyle.symbol(icon))
                    .font(.system(size: size * 0.5, weight: .medium))
                    .foregroundStyle(Color(red: 0x1E / 255, green: 0x21 / 255, blue: 0x20 / 255))
            }
            .accessibilityHidden(true)
    }
}

struct BoardLabel: View {
    let name: String
    let colorHex: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(Color(hex: colorHex) ?? .gray).frame(width: 7, height: 7)
            Text(name).foregroundStyle(.secondary)
        }
        .font(.caption)
    }
}

struct AvatarView: View {
    let person: EnginePerson?
    var size: CGFloat = 28

    var body: some View {
        Group {
            if let avatar = person?.avatar, let url = URL(string: avatar), url.scheme == "https" {
                AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { initials }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityLabel(Text(person?.name ?? ""))
    }

    private var initials: some View {
        Circle()
            .fill(Color.accentColor.opacity(0.18))
            .overlay {
                Text(person?.initials ?? "?")
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(Color.primary)
            }
    }
}

extension Color {
    /// "#RRGGBB".
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
