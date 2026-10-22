import SwiftUI
import TaskeniKit

/// All boards, with progress. Opening one shows it in the embedded web app (every view, drag and drop).
struct BoardsView: View {
    @Bindable var state: AppState

    private var boards: [HomeData.BoardGlance] {
        if let b = state.home?.boards, !b.isEmpty { return b }
        return state.boards.map { HomeData.BoardGlance(id: $0.id, name: $0.name, icon: $0.icon ?? "columns-3", private: $0.private, colorHex: $0.colorHex) }
    }

    var body: some View {
        List {
            if boards.isEmpty {
                if state.home == nil {
                    Section { ForEach(0..<4, id: \.self) { _ in SkeletonRow() } }
                } else {
                    EmptyState(icon: "square.grid.2x2", title: "No boards yet", message: "Create your first board in the web app: lists, labels and a template are ready in a minute.", actionTitle: "Open Taskeni") {
                        state.openFullWeb(state.server.appURL(path: "/boards"))
                    }
                    .listRowBackground(Color.clear)
                }
            }
            let starred = boards.filter(\.starred)
            if !starred.isEmpty {
                Section { ForEach(starred) { row($0) } } header: { SectionLabel(title: "Starred", count: nil, color: Theme.warning) }
            }
            let rest = boards.filter { !$0.starred }
            if !rest.isEmpty {
                Section { ForEach(rest) { row($0) } } header: { SectionLabel(title: starred.isEmpty ? "Boards" : "All boards", count: rest.count, color: Theme.ink3) }
            }
            Section {
                Button { state.openFullWeb(state.server.appURL(path: "/boards")) } label: {
                    Label("New board or manage boards", systemImage: "plus.square.on.square").foregroundStyle(Theme.ink)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .refreshable { await state.refreshAll() }
        .navigationTitle("Boards")
    }

    private func row(_ b: HomeData.BoardGlance) -> some View {
        NavigationLink(value: Route.board(b.id)) {
            HStack(spacing: 12) {
                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(b.name).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
                        if b.private { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Theme.ink3) }
                    }
                    Text(b.overdue > 0 ? "\(b.open) open · \(b.overdue) overdue" : "\(b.open) open")
                        .font(.caption)
                        .foregroundStyle(b.overdue > 0 ? Theme.danger : Theme.ink3)
                }
                Spacer()
                ProgressRing(value: b.progress, size: 30, line: 3)
            }
            .padding(.vertical, 2)
        }
        .listRowBackground(Theme.card)
        .contextMenu {
            Button { state.openFullWeb(state.server.appURL(path: "/b/\(b.id)")) } label: { Label("Open in full web app", systemImage: "safari") }
            Button {
                UIPasteboard.general.url = state.server.appURL(path: "/b/\(b.id)")
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            } label: { Label("Copy Link", systemImage: "link") }
        }
    }
}
