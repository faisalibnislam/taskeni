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

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                if !recents.isEmpty {
                    Section {
                        ForEach(recents, id: \.self) { r in
                            Button { query = r } label: {
                                Label(r, systemImage: "clock.arrow.circlepath").foregroundStyle(Theme.ink)
                            }
                        }
                        Button("Clear recent searches", role: .destructive) { recentRaw = "" }
                            .font(.geist(.subheadline))
                    } header: { SectionLabel(title: "Recent", count: nil, color: Theme.ink3) }
                }
                if let boards = state.home?.boards, !boards.isEmpty {
                    Section {
                        ForEach(boards) { b in
                            Button { router.openBoard(b.id) } label: {
                                HStack(spacing: 12) {
                                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 28)
                                    Text(b.name).foregroundStyle(Theme.ink)
                                    if b.private { Image(systemName: "lock.fill").font(.geist(.caption2)).foregroundStyle(Theme.ink3).accessibilityLabel("Private") }
                                }
                            }
                        }
                    } header: { SectionLabel(title: "Boards", count: nil, color: Theme.ink3) }
                }
            } else if let error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.danger).font(.geist(.subheadline))
            } else if results.isEmpty && !searching && searched == query {
                ContentUnavailableView.search(text: query)
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(results) { task in
                        Button {
                            remember(query)
                            router.openTask(task.key)
                        } label: {
                            TaskRow(task: task, today: state.today) { state.toggleDone(task) }
                        }
                        .buttonStyle(.plain)
                        .cardRow()
                        .taskActions(task, state: state)
                    }
                } header: {
                    if !results.isEmpty { SectionLabel(title: "Tasks", count: results.count, color: Theme.ink3) }
                }
            }
        }
        .groupedList()
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Search")
        .searchable(text: $query, placement: .alwaysVisibleSearch, prompt: "Tasks, comments, or TSK-12")
        .onSubmit(of: .search) { remember(query) }
        .overlay { if searching && results.isEmpty { ProgressView() } }
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces)
            guard q.count >= 2 else { results = []; error = nil; searched = ""; return }
            try? await Task.sleep(for: .milliseconds(280)) // debounce typing
            if Task.isCancelled { return }
            searching = true
            defer { searching = false }
            do {
                let r = try await state.search(q)
                if !Task.isCancelled { results = r; error = nil; searched = query }
            } catch {
                if !Task.isCancelled { self.error = state.message(for: error) }
            }
        }
    }

    private func remember(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { return }
        recentRaw = ([t] + recents.filter { $0 != t }).prefix(8).joined(separator: "\n")
    }
}
