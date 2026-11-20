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
            VStack(alignment: .leading, spacing: 16) {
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
                        .tkCard(padding: 0)
                } else if !results.isEmpty {
                    panel("Tasks · \(results.count)") {
                        ForEach(results) { task in
                            MyTaskRow(task: task, today: state.today, dense: hSize == .regular) { state.toggleDone(task) }
                                .simultaneousGesture(TapGesture().onEnded { remember(query) })
                                .taskActions(task, state: state)
                        }
                    }
                } else if searching {
                    TKSpinner(size: 20).foregroundStyle(TK.ink3).frame(maxWidth: .infinity).padding(.top, 32)
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
            .padding(.top, hSize == .regular ? 20 : 4)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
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

    /// The web's search field: outlined, with the magnifier and a clear button.
    private var field: some View {
        HStack(spacing: 8) {
            TKIcon("search", size: 16).foregroundStyle(TK.ink3)
            TextField("", text: $query, prompt: Text("Tasks, comments, or TSK-12").foregroundStyle(TK.placeholder))
                .accessibilityIdentifier("search.field")
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .noAutocapitalization()
                .onSubmit { remember(query) }
            if !query.isEmpty {
                Button { query = "" } label: { TKIcon("x", size: 15).foregroundStyle(TK.ink3).frame(width: 32, height: 32).tkHitArea(6) }
                    .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, query.isEmpty ? 12 : 4)
        .frame(height: 44)
        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border))
        .background(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).stroke(TK.focusRing, lineWidth: focused ? 6 : 0).padding(-1))
        .tkAnimation(TK.Motion.fast, value: focused)
    }

    /// A titled white panel of rows split by hairlines.
    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(TK.Font.label).foregroundStyle(TK.ink2).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Group(subviews: content()) { rows in
                    ForEach(rows) { r in
                        r
                        if r.id != rows.last?.id { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                    }
                }
            }
            .tkCard(padding: 0)
            .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
        }
    }

    private func row<L: View>(action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Button(action: action) {
            HStack(spacing: 12) { label(); Spacer(minLength: 0) }
                .padding(.horizontal, 16)
                .frame(minHeight: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle(radius: 0))
    }

    private func remember(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { return }
        recentRaw = ([t] + recents.filter { $0 != t }).prefix(8).joined(separator: "\n")
    }
}
