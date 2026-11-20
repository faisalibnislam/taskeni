import SwiftUI
import TaskeniKit

/// Search tasks and comments across the boards you can see.
struct SearchView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @State private var query = ""
    @State private var results: [TaskSummary] = []
    @State private var searching = false
    @State private var error: String?
    @State private var searched = ""
    @AppStorage("recentSearches") private var recentRaw = ""

    private var recents: [String] { recentRaw.split(separator: "\n").map(String.init) }

    @FocusState private var focused: Bool
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        // A system list: Recent, Boards and Tasks as inset-grouped sections.
        List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if !recents.isEmpty {
                        panel("Recent") {
                            ForEach(recents, id: \.self) { r in
                                row { query = r } label: {
                                    TKIcon("clock", size: 15).foregroundStyle(TK.ink3)
                                    Text(r).font(TK.Font.body).foregroundStyle(TK.ink)
                                }
                            }
                            row { recentRaw = "" } label: {
                                Text("Clear recent searches").font(TK.Font.bodySm).foregroundStyle(TK.danger)
                            }
                        }
                    }
                    if let boards = state.home?.boards, !boards.isEmpty {
                        panel("Boards") {
                            ForEach(boards) { b in
                                row { router.openBoard(b.id) } label: {
                                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 22)
                                    Text(b.name).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(1)
                                    if b.private { TKIcon("lock", size: 12).foregroundStyle(TK.ink3).accessibilityLabel("Private") }
                                }
                            }
                        }
                    }
                } else if let error {
                    HStack(spacing: 8) {
                        TKIcon("triangle-alert", size: 15)
                        Text(error).font(TK.Font.bodySm)
                    }
                    .foregroundStyle(TK.danger)
                } else if results.isEmpty && !searching && searched == query.trimmingCharacters(in: .whitespacesAndNewlines) {
                    TKEmptyState(icon: "search", title: "No results for “\(query)”", message: "Check the spelling, or try a task key such as TSK-12.")
                } else if !results.isEmpty {
                    panel("Tasks · \(results.count)") {
                        ForEach(results) { task in
                            MyTaskRow(task: task, today: state.today, dense: hSize == .regular) { state.toggleDone(task) }
                                .simultaneousGesture(TapGesture().onEnded { remember(query) })
                                .taskActions(task, state: state)
                                .listRowInsets(EdgeInsets())
                        }
                    }
                } else if searching {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 32).listRowBackground(Color.clear)
                }
        }
        .listStyle(.insetGrouped)
        .environment(\.tkInList, true)
        .tkBarScroll()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Search")
        // The system search field, always showing under the title. (iOS didn't treat the Search tab
        // as a search-role tab here, so an automatic field stayed hidden until pulled down.)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Boards, tasks and comments")
        .searchFocused($focused)
        .onSubmit(of: .search) { remember(query) }
        .tkPage()
        .tkRootToolbar()
        .onAppear { if router.usesSidebar { focused = true } }
        .task(id: query) {
            let requested = query.trimmingCharacters(in: .whitespacesAndNewlines)
            results = []
            error = nil
            searched = ""
            searching = requested.count >= 2
            guard searching else { return }
            do {
                try await Task.sleep(for: .milliseconds(280))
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
    }

    /// A titled section of rows.
    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        Section { content() } header: { Text(title) }
    }

    private func row<L: View>(action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Button(action: action) {
            HStack(spacing: 12) { label(); Spacer(minLength: 0) }
                .contentShape(Rectangle())
        }
        .tint(TK.ink)
    }

    private func remember(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { return }
        recentRaw = ([t] + recents.filter { $0 != t }).prefix(8).joined(separator: "\n")
    }
}
