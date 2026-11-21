import SwiftUI
import TaskeniKit

/// Search on a phone, opened from the top bar: a full-height sheet in the spirit of Spotlight.
/// One field at the top (focused on open), Close beside it, and swipe down to put it away.
/// Before typing it shows recent tasks and searches; while typing, pages and actions, boards,
/// people (for owners and admins), matching tasks, and a last row that hands the words to Keni AI.
/// Return opens the top result.
struct SearchSheet: View {
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Bindable var state: AppState
    @State private var query = ""
    @State private var results: [TaskSummary] = []
    @State private var searching = false
    @State private var error: String?
    @State private var searched = ""
    @AppStorage("recentSearches") private var recentRaw = ""
    @FocusState private var focused: Bool

    private var recents: [String] { recentRaw.split(separator: "\n").map(String.init) }
    private var q: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if q.isEmpty { start } else { found }
            }
            .padding(.horizontal, TK.pagePad)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .tkPage()
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .onAppear { focused = true }
        .task(id: query) {
            let requested = query.trimmingCharacters(in: .whitespacesAndNewlines)
            results = []
            error = nil
            searched = ""
            searching = requested.count >= 2
            guard searching else { return }
            do {
                try await Task.sleep(for: .milliseconds(250))
                let found = try await state.search(requested)
                guard !Task.isCancelled, requested == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
                results = found
                searched = requested
                searching = false
            } catch {
                guard !Task.isCancelled, requested == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
                searching = false
                self.error = state.message(for: error)
            }
        }
        .task { if AccountStore.shared.canManage { await state.loadPeople() } }
    }

    // MARK: header

    /// The field, as large as Keni AI's head, with Close beside it.
    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                TKIcon("search", size: 18).foregroundStyle(TK.ink2)
                TextField("", text: $query, prompt: Text("Search tasks, boards, people…").foregroundStyle(TK.placeholder))
                    .accessibilityIdentifier("search.field")
                    .font(TK.Font.headline)
                    .foregroundStyle(TK.ink)
                    .focused($focused)
                    .submitLabel(.go)
                    .autocorrectionDisabled()
                    .noAutocapitalization()
                    .onSubmit(openTop)
                if searching {
                    TKSpinner(size: 14).foregroundStyle(TK.ink3)
                } else if !query.isEmpty {
                    Button { query = ""; focused = true } label: {
                        TKIcon("x", size: 12).foregroundStyle(TK.surface)
                            .frame(width: 20, height: 20)
                            .background(TK.ink3, in: Circle())
                            .tkHitArea(12)
                    }
                    .buttonStyle(TKPressStyle())
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.field(height: 44), style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: TK.R.field(height: 44), style: .continuous).strokeBorder(focused ? TK.focus : TK.border) }
            .tkAnimation(TK.Motion.fast, value: focused)
            TKIconButton(icon: "x", label: "Close search", variant: .secondary, size: .md) { dismiss() }
        }
        .padding(.horizontal, TK.pagePad)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(TK.page)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
    }

    // MARK: before typing

    @ViewBuilder
    private var start: some View {
        let tasks = RecentTasks.list
        if !tasks.isEmpty {
            panel("Recent tasks") {
                ForEach(tasks, id: \.key) { t in
                    row(icon: "file-text", title: t.title, detail: t.detail) { open { router.openTask(t.key) } }
                }
            }
        }
        if !recents.isEmpty {
            panel("Recent searches", trailing: ("Clear", { recentRaw = "" })) {
                ForEach(recents, id: \.self) { r in
                    row(icon: "clock", title: r) { query = r }
                }
            }
        }
        panel("Go to") {
            ForEach(Self.places.prefix(5)) { p in
                row(icon: p.icon, title: p.title) { go(p) }
            }
        }
    }

    // MARK: while typing

    @ViewBuilder
    private var found: some View {
        let places = matchingPlaces
        let boards = matchingBoards
        let people = matchingPeople
        if !places.isEmpty {
            panel("Go to") {
                ForEach(places) { p in row(icon: p.icon, title: p.title) { go(p) } }
            }
        }
        if !boards.isEmpty {
            panel("Boards") {
                ForEach(boards) { b in
                    row(title: b.name, detail: b.private ? "Private" : nil) { open { router.openBoard(b.id) } } leading: {
                        BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 24)
                    }
                }
            }
        }
        if !people.isEmpty {
            panel("People") {
                ForEach(people) { p in
                    row(title: p.name, detail: p.role?.capitalized) { open { router.openPerson(p.id) } } leading: {
                        Avatar(name: p.name, color: p.color, image: p.avatar, size: 24)
                    }
                }
            }
        }
        if let error {
            HStack(spacing: 8) {
                TKIcon("triangle-alert", size: 15)
                Text(error).font(TK.Font.bodySm)
            }
            .foregroundStyle(TK.danger)
        } else if !results.isEmpty {
            panel("Tasks · \(results.count)") {
                ForEach(results) { t in
                    row(icon: t.done ? "circle-check" : "circle", title: t.title, detail: t.parent.map { "in \($0.title)" } ?? "\(t.key) · \(t.board)") {
                        remember()
                        open { router.openTask(t.key) }
                    }
                }
            }
        } else if q.count >= 2, searched == q, places.isEmpty, boards.isEmpty, people.isEmpty {
            Text("No tasks match “\(q)”").font(TK.Font.body).foregroundStyle(TK.ink2)
                .frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        // Spotlight's "search the web", here: ask Keni AI.
        Button {
            remember()
            let words = q
            open {
                router.assistantQuestion = words
                router.showAssistant = true
            }
        } label: {
            HStack(spacing: 12) {
                KeniMark(size: 24)
                Text("Ask Keni AI about “\(q)”").font(TK.Font.bodyMedium).foregroundStyle(TK.ink).lineLimit(2)
                Spacer(minLength: 8)
                TKIcon("arrow-up-right", size: 15).foregroundStyle(TK.ink3)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle(radius: TK.R.list))
        .tkCard(padding: 0, radius: TK.R.list)
    }

    // MARK: matching

    private var matchingPlaces: [Place] {
        Self.places.filter { p in p.manage == false || AccountStore.shared.canManage }
            // The name anywhere; the hidden keywords only from the start of a word ("sum" finds summary).
            .filter { p in
                p.title.localizedStandardContains(q)
                    || p.words.contains { w in w.split(separator: " ").contains { $0.lowercased().hasPrefix(q.lowercased()) } }
            }
    }

    private var matchingBoards: [HomeData.BoardGlance] {
        Array((state.home?.boards ?? []).filter { $0.name.localizedStandardContains(q) }.prefix(5))
    }

    private var matchingPeople: [Person] {
        guard AccountStore.shared.canManage else { return [] }
        return Array(state.people.filter { $0.name.localizedStandardContains(q) || ($0.email ?? "").localizedStandardContains(q) }.prefix(5))
    }

    /// Return: the first thing on screen, in the order shown.
    private func openTop() {
        guard !q.isEmpty else { return }
        if let p = matchingPlaces.first { go(p) }
        else if let b = matchingBoards.first { open { router.openBoard(b.id) } }
        else if let p = matchingPeople.first { open { router.openPerson(p.id) } }
        else if let t = results.first { remember(); open { router.openTask(t.key) } }
        else { remember() }
    }

    // MARK: places and actions

    struct Place: Identifiable {
        var id: String { title }
        let title: String
        let icon: String
        var words: [String] = []
        var manage = false
        let run: @MainActor (Router) -> Void
    }

    private static let places: [Place] = [
        Place(title: "New task", icon: "plus", words: ["add", "create", "task"]) { $0.showQuickAdd = true },
        Place(title: "My tasks", icon: "circle-check", words: ["assigned", "mine", "todo"]) { $0.openMyTasks() },
        Place(title: "Inbox", icon: "inbox", words: ["notifications", "mentions", "activity"]) { $0.go(.inbox) },
        Place(title: "Boards", icon: "columns-3", words: ["projects", "all boards"]) { $0.go(.boards) },
        Place(title: "Settings", icon: "settings", words: ["profile", "account", "preferences", "notifications"]) { $0.showSettings = true },
        Place(title: "Home", icon: "house", words: ["dashboard", "glance"]) { $0.go(.home) },
        Place(title: "Catch me up", icon: "keni-ai", words: ["keni", "ai", "summary", "what changed"]) {
            $0.assistantQuestion = "Catch me up: what changed on my boards since I last looked?"
            $0.showAssistant = true
        },
        Place(title: "Ask Keni AI", icon: "keni-ai", words: ["keni", "ai", "assistant", "chat"]) { $0.showAssistant = true },
        Place(title: "Team monitoring", icon: "users", words: ["team", "people", "workload"], manage: true) { $0.go(.team) },
        Place(title: "Activities", icon: "message-square", words: ["activity", "history", "log"]) { $0.go(.activity) },
        Place(title: "Reports", icon: "chart-column", words: ["analytics", "stats", "insights"]) { $0.go(.reports) },
        Place(title: "Members", icon: "user", words: ["people", "invite", "team"]) { $0.go(.members) },
    ]

    private func go(_ p: Place) {
        if !q.isEmpty { remember() }
        open { p.run(router) }
    }

    /// Closes the sheet, then goes there (the sheet's slide down and the move happen together).
    private func open(_ action: @escaping @MainActor () -> Void) {
        Haptics.tap()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { action() }
    }

    private func remember() {
        guard q.count >= 2 else { return }
        recentRaw = ([q] + recents.filter { $0 != q }).prefix(6).joined(separator: "\n")
    }

    // MARK: pieces

    /// A titled white panel of rows split by hairlines; an optional small action at the right.
    private func panel<Content: View>(_ title: String, trailing: (String, () -> Void)? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(TK.Font.label).foregroundStyle(TK.ink2).accessibilityAddTraits(.isHeader)
                Spacer()
                if let trailing {
                    Button(trailing.0, action: trailing.1).font(TK.Font.label).foregroundStyle(TK.ink2).buttonStyle(.plain).tkHitArea(8)
                }
            }
            VStack(spacing: 0) {
                Group(subviews: content()) { rows in
                    ForEach(rows) { r in
                        r
                        if r.id != rows.last?.id { Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.leading, 52) }
                    }
                }
            }
            .tkCard(padding: 0, radius: TK.R.list)
            .clipShape(RoundedRectangle(cornerRadius: TK.R.list, style: .continuous))
        }
    }

    private func row(icon: String, title: String, detail: String? = nil, action: @escaping () -> Void) -> some View {
        row(title: title, detail: detail, action: action) {
            TKIcon(icon, size: 16).foregroundStyle(TK.ink2)
                .frame(width: 24, height: 24)
        }
    }

    private func row<L: View>(title: String, detail: String? = nil, action: @escaping () -> Void, @ViewBuilder leading: () -> L) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                leading()
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(2)
                    if let detail { Text(detail).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1) }
                }
                Spacer(minLength: 8)
                TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle(radius: 0))
    }
}

/// The last few tasks you opened, newest first, for search's start screen. Kept on this device.
enum RecentTasks {
    /// `detail` is the grey line: "TSK-12 · Marketing", or "in Social Media Creation" for a subtask.
    struct Entry { let key: String; let title: String; let detail: String }
    private static let storeKey = "recentTasks.v2"

    static var list: [Entry] {
        (UserDefaults.standard.string(forKey: storeKey) ?? "").split(separator: "\n").compactMap { line in
            let p = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            return p.count == 3 ? Entry(key: p[0], title: p[2], detail: p[1]) : nil
        }
    }

    static func add(key: String, title: String, detail: String) {
        guard !key.isEmpty else { return }
        let clean = { (s: String) in s.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }
        let line = [key, clean(detail), clean(title)].joined(separator: "\t")
        let rest = list.filter { $0.key != key }.map { [$0.key, $0.detail, $0.title].joined(separator: "\t") }
        UserDefaults.standard.set(([line] + rest).prefix(5).joined(separator: "\n"), forKey: storeKey)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: storeKey) }
}
