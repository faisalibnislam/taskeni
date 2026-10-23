import SwiftUI
import TaskeniKit

/// All boards, with progress: starred first, then the rest, then archived ones to restore.
/// New boards and each board's settings are made here too.
struct BoardsView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @State private var creating = false
    @State private var settingsFor: BoardSheetRef?
    @State private var showArchived = false
    @State private var error: String?
    private var admin: BoardAdmin { BoardAdmin.shared }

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
                    EmptyState(icon: "square.grid.2x2", title: "No boards yet", message: "Start from a template: lists and labels are ready in a moment.", actionTitle: "New board") {
                        creating = true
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
            if !admin.archivedBoards.isEmpty {
                Section {
                    Button {
                        withAnimation(.snappy) { showArchived.toggle() }
                    } label: {
                        HStack {
                            Text("Archived boards").foregroundStyle(Theme.ink2)
                            Spacer()
                            Text("\(admin.archivedBoards.count)").foregroundStyle(Theme.ink3)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.ink3)
                                .rotationEffect(.degrees(showArchived ? 90 : 0))
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.card)
                    if showArchived {
                        ForEach(admin.archivedBoards) { b in
                            HStack(spacing: 12) {
                                BoardTile(id: b.id, icon: b.icon ?? "columns-3", colorHex: BoardStyle.hex(nil, key: b.color, id: b.id), size: 30)
                                    .opacity(0.6)
                                Text(b.name).foregroundStyle(Theme.ink2)
                                Spacer()
                                Button("Restore") { run { try await admin.setArchived(b.id, false) } }
                                    .font(.subheadline.weight(.medium))
                                    .buttonStyle(.borderless)
                            }
                            .listRowBackground(Theme.card)
                        }
                    }
                }
            }
        }
        .groupedList()
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .refreshable {
            await state.refreshAll()
            await admin.load()
        }
        .navigationTitle("Boards")
        .toolbar {
            if AccountStore.shared.myRole != "guest" {
                ToolbarItem(placement: .primaryAction) {
                    Button { creating = true } label: { Label("New board", systemImage: "rectangle.stack.badge.plus") }
                }
            }
        }
        .sheet(isPresented: $creating) {
            NewBoardSheet { id in router.openBoard(id) }
        }
        .sheet(item: $settingsFor) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
        .errorAlert($error)
        .task { await admin.load() }
    }

    private func row(_ b: HomeData.BoardGlance) -> some View {
        NavigationLink(value: Route.board(b.id)) {
            HStack(spacing: 12) {
                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(b.name).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
                        if b.private { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Theme.ink3).accessibilityLabel("Private") }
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
        .contextMenu { BoardMenu(boardId: b.id, starred: b.starred, state: state) { settingsFor = BoardSheetRef(id: b.id) } }
        .swipeActions(edge: .leading) {
            Button { run { try await admin.setStarred(b.id, !b.starred) } } label: {
                Label(b.starred ? "Unstar" : "Star", systemImage: b.starred ? "star.slash" : "star")
            }
            .tint(Theme.warning)
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

struct BoardSheetRef: Identifiable, Hashable {
    let id: String
}

/// The long-press menu for a board (Boards list and the iPad sidebar).
struct BoardMenu: View {
    @Environment(Router.self) private var router
    let boardId: String
    let starred: Bool
    let state: AppState
    let openSettings: () -> Void

    var body: some View {
        Button { router.openBoard(boardId) } label: { Label("Open", systemImage: "square.grid.2x2") }
        Button {
            Task { try? await BoardAdmin.shared.setStarred(boardId, !starred) }
        } label: { Label(starred ? "Unstar" : "Star", systemImage: starred ? "star.slash" : "star") }
        Button(action: openSettings) { Label("Board settings", systemImage: "slider.horizontal.3") }
        Divider()
        Button {
            Clipboard.copy(state.server.appURL(path: "/b/\(boardId)"))
            state.toast = ToastMessage(text: "Link copied", icon: "link")
        } label: { Label("Copy Link", systemImage: "link") }
    }
}
