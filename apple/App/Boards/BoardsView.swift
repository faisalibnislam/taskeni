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

    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if showArchived {
                    archived
                } else if boards.isEmpty {
                    if state.home == nil {
                        ForEach(0..<4, id: \.self) { _ in SkeletonRow() }
                    } else {
                        EmptyState(icon: "square.grid.2x2", title: "No boards yet", message: "Start from a template: lists and labels are ready in a moment.", actionTitle: "New board") {
                            creating = true
                        }
                    }
                } else {
                    // The web's board directory: cards two or more across, one across on a phone.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: hSize == .regular ? 300 : 280), spacing: 16)], spacing: 16) {
                        ForEach(boards.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { card($0) }
                    }
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, hSize == .regular ? 20 : 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .refreshable {
            await state.refreshAll()
            await admin.load()
        }
        .navigationTitle("All boards")
        .inlineTitle()
        .toolbar(router.usesSidebar ? .hidden : .automatic, for: .navigationBar)
        .sheet(isPresented: $creating) {
            NewBoardSheet { id in router.openBoard(id) }
        }
        .sheet(item: $settingsFor) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
        .errorAlert($error)
        .task { await admin.load() }
    }

    /// "All boards" with Active / Archived and New board, as on the web.
    private var header: some View {
        HStack(spacing: 8) {
            if router.usesSidebar {
                Text("All boards")
                    .font(.geist(size: 30, weight: .light, relativeTo: .title))
                    .tracking(-1.1)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            WebSegmented(options: [(false, "Active"), (true, "Archived")], selection: $showArchived)
            if AccountStore.shared.myRole != "guest" {
                Button { creating = true } label: {
                    HStack(spacing: 6) { Image(systemName: "plus").font(.system(size: 12, weight: .medium)); Text("New board") }
                }
                .buttonStyle(WebButtonStyle(kind: .ink, height: 32))
            }
        }
    }

    /// One board as the web shows it: tile and category, star and more; name and description;
    /// then the task counts.
    private func card(_ b: HomeData.BoardGlance) -> some View {
        Button { router.openBoard(b.id) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 30)
                    if let cat = b.category {
                        HStack(spacing: 4) { Image(systemName: "folder").font(.system(size: 9)); Text(cat) }
                            .font(.geist(size: 11, weight: .medium, relativeTo: .caption2))
                            .foregroundStyle(Theme.ink2)
                            .padding(.horizontal, 6)
                            .frame(height: 20)
                            .background(Theme.muted, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    if b.private { Image(systemName: "lock").font(.system(size: 11)).foregroundStyle(Theme.ink3).accessibilityLabel("Private") }
                    Spacer()
                    Button { run { try await admin.setStarred(b.id, !b.starred); await state.refreshHome() } } label: {
                        Image(systemName: b.starred ? "star.fill" : "star").font(.system(size: 14))
                            .foregroundStyle(b.starred ? Theme.inkFixed.opacity(0.85) : Theme.ink2)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(b.starred ? "Unstar \(b.name)" : "Star \(b.name)")
                    Menu {
                        BoardMenu(boardId: b.id, starred: b.starred, state: state) { settingsFor = BoardSheetRef(id: b.id) }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 13)).foregroundStyle(Theme.ink2).frame(width: 28, height: 28)
                    }
                    .menuIndicator(.hidden)
                    .accessibilityLabel("More for \(b.name)")
                }
                Text(b.name)
                    .font(.geist(size: 13.5, weight: .medium, relativeTo: .subheadline))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .padding(.top, 12)
                Text(b.description?.isEmpty == false ? b.description! : " ")
                    .font(.geist(size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 6)
                Rectangle().fill(Web.borderSubtle).frame(height: 1).padding(.top, 14).padding(.horizontal, -16)
                HStack {
                    Text("\(b.open + b.done) \(b.open + b.done == 1 ? "task" : "tasks") · \(b.done) done")
                    if b.overdue > 0 { Text("· \(b.overdue) overdue").foregroundStyle(Theme.danger) }
                    Spacer()
                }
                .font(.geist(size: 12, relativeTo: .caption))
                .foregroundStyle(Theme.ink3)
                .padding(.top, 12)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .webPanel()
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCardStyle())
        .contextMenu { BoardMenu(boardId: b.id, starred: b.starred, state: state) { settingsFor = BoardSheetRef(id: b.id) } }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var archived: some View {
        if admin.archivedBoards.isEmpty {
            EmptyState(icon: "archivebox", title: "No archived boards", message: "Boards you archive wait here, and can be restored at any time.")
                .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 0) {
                ForEach(admin.archivedBoards) { b in
                    HStack(spacing: 12) {
                        BoardTile(id: b.id, icon: b.icon ?? "columns-3", colorHex: BoardStyle.hex(nil, key: b.color, id: b.id), size: 30)
                            .opacity(0.6)
                        Text(b.name).font(.geist(size: 14, relativeTo: .subheadline)).foregroundStyle(Theme.ink2)
                        Spacer()
                        Button("Restore") { run { try await admin.setArchived(b.id, false) } }
                            .buttonStyle(WebButtonStyle(kind: .outline, height: 30))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    if b.id != admin.archivedBoards.last?.id { Rectangle().fill(Web.borderSubtle).frame(height: 1) }
                }
            }
            .webPanel()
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
