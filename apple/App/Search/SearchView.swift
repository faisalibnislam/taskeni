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
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                field
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if !recents.isEmpty {
                        panel("Recent") {
                            ForEach(recents, id: \.self) { r in
                                row { query = r } label: {
                                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 13)).foregroundStyle(Theme.ink3)
                                    Text(r).font(.geist(size: 14, relativeTo: .subheadline)).foregroundStyle(Theme.ink)
                                }
                            }
                            row { recentRaw = "" } label: {
                                Text("Clear recent searches").font(.geist(size: 13, relativeTo: .footnote)).foregroundStyle(Theme.danger)
                            }
                        }
                    }
                    if let boards = state.home?.boards, !boards.isEmpty {
                        panel("Boards") {
                            ForEach(boards) { b in
                                row { router.openBoard(b.id) } label: {
                                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 22)
                                    Text(b.name).font(.geist(size: 14, relativeTo: .subheadline)).foregroundStyle(Theme.ink)
                                    if b.private { Image(systemName: "lock").font(.system(size: 10)).foregroundStyle(Theme.ink3).accessibilityLabel("Private") }
                                }
                            }
                        }
                    }
                } else if let error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.danger).font(.geist(.subheadline))
                } else if results.isEmpty && !searching && searched == query {
                    ContentUnavailableView.search(text: query).frame(maxWidth: .infinity)
                } else if !results.isEmpty {
                    panel("Tasks · \(results.count)") {
                        ForEach(results) { task in
                            MyTaskRow(task: task, today: state.today, dense: hSize == .regular) { state.toggleDone(task) }
                                .simultaneousGesture(TapGesture().onEnded { remember(query) })
                                .taskActions(task, state: state)
                        }
                    }
                } else if searching {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        .navigationTitle("Search")
        .inlineTitle()
        .onAppear { if router.usesSidebar { focused = true } }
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

    /// The web's search field: outlined, with the magnifier and a clear button.
    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(Theme.ink3)
            TextField("Tasks, comments, or TSK-12", text: $query)
                .font(.geist(size: 15, relativeTo: .body))
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .noAutocapitalization()
                .onSubmit { remember(query) }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.ink3) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(focused ? Theme.ink.opacity(0.5) : Web.border))
    }

    /// A titled white panel of rows split by hairlines.
    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Group(subviews: content()) { rows in
                    ForEach(rows) { r in
                        r
                        if r.id != rows.last?.id { Rectangle().fill(Web.borderSubtle).frame(height: 1) }
                    }
                }
            }
            .webPanel()
        }
    }

    private func row<L: View>(action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Button(action: action) {
            HStack(spacing: 10) { label(); Spacer(minLength: 0) }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func remember(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { return }
        recentRaw = ([t] + recents.filter { $0 != t }).prefix(8).joined(separator: "\n")
    }
}
