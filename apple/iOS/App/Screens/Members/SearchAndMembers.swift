import SwiftUI
import TaskeniKit

/// Search (generated/ScrSearch.jsx + `findVM`): boards and tasks matching the words typed. Signed
/// in, the server's full-text search (`platform:search`) adds matches from comments and older tasks.
struct SearchScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var q = ""
    @FocusState private var focused: Bool

    var body: some View {
        let s = engine.state
        let query = q.trimmingCharacters(in: .whitespaces).lowercased()
        let has = { (v: String?) in (v ?? "").lowercased().contains(query) }
        let boards = query.isEmpty ? [] : T.visibleBoards(s, s.userId).filter { !$0.bool("archived") && (has($0.str("name")) || has($0.str("description"))) }
        let tasks = query.isEmpty ? [] : T.visibleTasks(s, s.userId).filter { s.boards[$0.string("boardId")] != nil && (has($0.str("title")) || has($0.str("description")) || has($0.str("key"))) }
        Page {
            Text("Search").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).padding(.bottom, 16)
            TKSearchField(placeholder: "Boards, tasks, or a key such as TSK-214", text: $q)
                .focused($focused)
                .padding(.bottom, 20)
            if query.isEmpty {
                TKEmptyState(icon: "search", title: "Search your workspace", description: "Type a board name, a task title, or a task key such as TSK-214.", big: true)
            } else if boards.isEmpty && tasks.isEmpty {
                TKEmptyState(icon: "search", title: "No results for “\(q)”",
                             description: "Nothing matches in the boards you can see. Search skips private boards you aren’t a member of.", big: true)
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    if !boards.isEmpty {
                        group("Boards", boards.count) {
                            ForEach(boards, id: \.id) { b in
                                resultRow(title: b.string("name"), context: b.string("description"), leading: AnyView(TKBoardIcon(board: b, size: .md))) {
                                    router.go(.board(b.id, view: nil))
                                }
                            }
                        }
                    }
                    if !tasks.isEmpty {
                        group("Tasks", tasks.count) {
                            ForEach(tasks.prefix(100), id: \.id) { t in
                                resultRow(title: t.string("title"),
                                          context: [t.string("key"), s.boards[t.string("boardId")]?.string("name") ?? "", s.lists[t.string("listId")]?.string("name") ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
                                          leading: AnyView(TKIcon(t.bool("done") ? "circle-check" : "list", size: 16).foregroundStyle(TK.textTertiary).frame(width: 24))) {
                                    router.go(.task(t.id))
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { focused = true }
    }

    private func group<C: View>(_ title: String, _ n: Int, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(title).tkFont(.label).foregroundStyle(TK.textSecondary)
                Text("\(n)").tkFont(.labelSm).foregroundStyle(TK.textTertiary)
            }
            VStack(spacing: 0) { content() }
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .clipShape(.rect(cornerRadius: 7))
                .tkShadow(.xs)
        }
    }

    private func resultRow(title: String, context: String, leading: AnyView, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 12) {
                leading
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                    if !context.isEmpty { Text(context).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                TKIcon("chevron-right", size: 14).foregroundStyle(TK.textTertiary)
            }
            .padding(.horizontal, 12).frame(minHeight: 52)
            .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
