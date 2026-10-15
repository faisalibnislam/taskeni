import SwiftUI
import TaskeniKit

/// All boards, with progress. Opening one shows it in the embedded web app (every view, drag and drop).
struct BoardsView: View {
    @Bindable var state: AppState

    private var boards: [HomeData.BoardGlance] {
        if let b = state.home?.boards, !b.isEmpty { return b }
        return state.boards.map { HomeData.BoardGlance(id: $0.id, name: $0.name, private: $0.private) }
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
                let tone = Tone.hashed(b.id)
                Image(systemName: "square.grid.2x2.fill")
                    .font(.subheadline)
                    .foregroundStyle(tone.fg)
                    .frame(width: 36, height: 36)
                    .background(tone.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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

/// One board in the embedded web app, with a native title and actions.
struct BoardScreen: View {
    let boardId: String
    @Bindable var state: AppState
    private var controller: WebController { WebHub.shared.boards }

    private var name: String {
        state.home?.boards.first { $0.id == boardId }?.name ?? state.boards.first { $0.id == boardId }?.name ?? "Board"
    }

    var body: some View {
        WebContainer(controller: controller, placeholder: "Opening \(name)…")
            .ignoresSafeArea(.container, edges: .bottom)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        state.quickAddBoardID = boardId
                        state.showQuickAdd = true
                    } label: { Label("Add a task", systemImage: "plus") }
                    Menu {
                        Button { controller.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
                        Button { state.openFullWeb(state.server.appURL(path: "/b/\(boardId)")) } label: { Label("Board settings and more", systemImage: "slider.horizontal.3") }
                        ShareLink(item: state.server.appURL(path: "/b/\(boardId)")) { Label("Share link", systemImage: "square.and.arrow.up") }
                    } label: { Label("More", systemImage: "ellipsis") }
                }
            }
            .onAppear { controller.show(path: "/b/\(boardId)") }
            .onChange(of: boardId) { _, id in controller.show(path: "/b/\(id)") }
            .onChange(of: state.webRevision) { _, _ in controller.show(path: "/b/\(boardId)") }
    }
}
