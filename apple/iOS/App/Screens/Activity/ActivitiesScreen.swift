import SwiftUI
import TaskeniKit

/// Activities (features/activity/ActivityPage.jsx): every update on the boards I can open, newest
/// first, by day; filters by person, board, scope and kind; search.
struct ActivitiesScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var q = ""
    @State private var person = "all"
    @State private var board = "all"
    @State private var scope = "all"
    @State private var kinds: [String] = []
    @State private var limit = 150

    struct Item: Identifiable { let id: String; let at: Double; let who: String; let text: String; let kind: String; let task: Doc; let comment: Bool }

    static let kinds: [(String, String, String)] = [("done", "Finished", "circle-check"), ("moved", "Moved", "arrow-right"), ("comment", "Comments", "message-square"),
                                                    ("assigned", "Assigned", "user"), ("due", "Due dates", "calendar"), ("created", "Created", "plus"), ("other", "Other", "pencil")]

    static func kind(_ text: String) -> String {
        let t = text.lowercased()
        if t.contains("complete") || t.contains("finished") { return "done" }
        if t.hasPrefix("moved this") { return "moved" }
        if t.contains("assign") { return "assigned" }
        if t.contains("due date") { return "due" }
        if t.contains("created") || t.contains("duplicated") { return "created" }
        return "other"
    }

    var body: some View {
        let s = engine.state
        let me = s.userId
        let visible = Set(T.visibleBoards(s, me).map(\.id))
        let start = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date()))!.timeIntervalSince1970 * 1000
        var all: [Item] = []
        for (tid, list) in s.activity {
            guard let t = s.tasks[tid], visible.contains(t.string("boardId")) else { continue }
            for a in list { all.append(Item(id: a.id, at: a.num("at") ?? 0, who: a.string("userId"), text: a.string("text"), kind: Self.kind(a.string("text")), task: t, comment: false)) }
        }
        for (tid, list) in s.comments {
            guard let t = s.tasks[tid], visible.contains(t.string("boardId")) else { continue }
            for c in list { all.append(Item(id: c.id, at: c.num("createdAt") ?? 0, who: c.string("authorId"), text: c.string("body"), kind: "comment", task: t, comment: true)) }
        }
        let inRange = all.filter { $0.at >= start }
        let words = q.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let shown = inRange.filter { i in
            if person != "all" && i.who != person { return false }
            if board != "all" && i.task.str("boardId") != board { return false }
            if scope == "mine" && !i.task.strings("assigneeIds").contains(me) { return false }
            if scope == "following" && !i.task.strings("followers").contains(me) { return false }
            if !kinds.isEmpty && !kinds.contains(i.kind) { return false }
            if !words.isEmpty {
                let hay = [i.task.string("title"), i.task.string("key"), s.users[i.who]?.string("name") ?? "", s.boards[i.task.string("boardId")]?.string("name") ?? "", i.text].joined(separator: " ").lowercased()
                if !words.allSatisfy(hay.contains) { return false }
            }
            return true
        }.sorted { $0.at > $1.at }
        let counts = Dictionary(grouping: inRange, by: \.kind).mapValues(\.count)
        let days = Dictionary(grouping: shown.prefix(limit), by: { T.toISO(Date(timeIntervalSince1970: $0.at / 1000)) })
        return Page {
            Text("Activities").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary)
            Text("This month · \(T.monLong[Calendar.current.component(.month, from: Date()) - 1])").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                .padding(.top, 8).padding(.bottom, 16)
            FlowRow(spacing: 8) {
                TKSearchField(placeholder: "Search tasks, people, comments", text: $q).frame(width: max(240, width - 2 * TKSpace.pagePadX(width: width)))
                TKSelect(options: [("all", "Everyone")] + Set(inRange.map(\.who)).compactMap { id in s.users[id].map { (id, $0.string("name")) } }.sorted { $0.1 < $1.1 },
                         selection: $person).frame(width: 170)
                TKSelect(options: [("all", "All boards")] + T.visibleBoards(s, me).map { ($0.id, $0.string("name")) }, selection: $board).frame(width: 180)
                TKSegmented(options: [("all", "All", nil), ("mine", "My tasks", nil), ("following", "Following", nil)], selection: $scope, size: .sm)
            }
            .padding(.bottom, 12)
            FlowRow(spacing: 8) {
                ForEach(Self.kinds, id: \.0) { id, label, icon in
                    let on = kinds.contains(id)
                    Button { if on { kinds.removeAll { $0 == id } } else { kinds.append(id) } } label: {
                        HStack(spacing: 6) { TKIcon(icon, size: 13); Text("\(label) \(counts[id] ?? 0)") }
                            .tkFont(.control(12)).foregroundStyle(on ? TK.textInverse : TK.textSecondary)
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(on ? TK.textPrimary : TK.surfaceDefault, in: .capsule)
                            .overlay(Capsule().strokeBorder(on ? TK.textPrimary : TK.borderDefault, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
            if shown.isEmpty {
                TKEmptyState(icon: "message-square", title: "Nothing here", description: "No updates match. Try another filter or range.", big: true)
            }
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(days.keys.sorted(by: >), id: \.self) { day in
                    let items = days[day] ?? []
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(day == T.todayISO() ? "Today" : T.fmtWeekdayLong(day)).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary)
                            Text(summary(items)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                        }
                        VStack(spacing: 0) {
                            ForEach(items) { i in line(i, s) }
                        }
                        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
                        .clipShape(.rect(cornerRadius: 8))
                    }
                }
                if shown.count > limit { TKButton("Show more", size: .sm) { limit += 150 } }
            }
        }
    }

    private func summary(_ items: [Item]) -> String {
        let c = Dictionary(grouping: items, by: \.kind).mapValues(\.count)
        return [("done", "finished"), ("moved", "moved"), ("comment", "comments"), ("created", "new"), ("assigned", "reassigned"), ("due", "due dates")]
            .compactMap { k, w in c[k].map { "\($0) \(w)" } }.joined(separator: " · ")
    }

    private func line(_ i: Item, _ s: AppState) -> some View {
        let u = s.users[i.who]
        return Button { router.go(.task(i.task.id)) } label: {
            HStack(alignment: .top, spacing: 12) {
                TKAvatar(name: u?.string("name") ?? "Someone", src: u?.str("avatar"), color: u?.str("color"), size: .sm)
                VStack(alignment: .leading, spacing: 3) {
                    Text(i.task.string("title")).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary).lineLimit(1)
                    if i.comment {
                        Text(i.text).tkFont(.bodySm).foregroundStyle(TK.textSecondary).lineLimit(3)
                            .padding(.vertical, 6).padding(.horizontal, 10).background(TK.surfacePage, in: .rect(cornerRadius: 5))
                    } else {
                        (Text(String(u?.string("name").split(separator: " ").first ?? "Someone")).font(.custom("Geist-Medium", size: 12, relativeTo: .caption))
                         + Text(" " + i.text).font(.custom("Geist-Regular", size: 12, relativeTo: .caption)))
                            .foregroundStyle(TK.textSecondary).lineLimit(2)
                    }
                    Text((s.boards[i.task.string("boardId")]?.string("name") ?? "") + " · " + T.relTime(i.at)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
                Spacer(minLength: 0)
                TKIcon(Self.kinds.first { $0.0 == i.kind }?.2 ?? "pencil", size: 13).foregroundStyle(TK.textTertiary)
            }
            .padding(12)
            .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
