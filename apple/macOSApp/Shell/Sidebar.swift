import SwiftUI
import TaskeniKit

/// The window's sidebar: the workspace, then Home, My Tasks, Inbox and Boards; each board grouped
/// as the web sidebar groups them (Starred, categories, the rest) with its tile and open count;
/// then the workspace pages.
struct Sidebar: View {
    @Bindable var state: AppState
    @Bindable var router: Router
    @Environment(\.openWindow) private var openWindow

    private var selection: Binding<AppSection?> {
        Binding(get: { router.section }, set: { new in
            guard let new else { return }
            if new == router.section {
                // Choosing the selected item again returns it to its first page.
                router.setPath([], for: new)
                return
            }
            router.section = new
            if new != .search { router.searchText = "" }
            if new == .inbox { Task { await state.refreshInbox() } }
        })
    }

    var body: some View {
        List(selection: selection) {
            Section {
                row(.home, "Home", icon: "house")
                row(.myTasks, "My Tasks", icon: "circle-check")
                row(.inbox, "Inbox", icon: "inbox")
                    .badge(state.unread)
                row(.boards, "Boards", icon: "layout-grid")
            }

            ForEach(BoardSection.sections(BoardSection.glances(state))) { group in
                Section(group.title ?? String(localized: "Boards")) {
                    ForEach(group.boards) { board in
                        BoardRow(board: board)
                            .tag(AppSection.board(board.id))
                            .contextMenu { boardMenu(board) }
                    }
                }
            }

            Section("Workspace") {
                row(.team, "Team", icon: "users")
                row(.reports, "Reports", icon: "chart-column")
                row(.activity, "Activity", icon: "activity")
                row(.analytics, "Analytics", icon: "gauge")
                row(.timesheet, "Timesheet", icon: "clock")
                row(.workload, "Workload", icon: "chart-bar-stacked")
                row(.workspaceSettings, "Workspace Settings", icon: "settings")
            }
        }
        .listStyle(.sidebar)
        // The app's accent asset (ink; olive in dark mode, where the window's near-white ink tint
        // would put white text on a near-white selection).
        .tint(Color.accentColor)
        .safeAreaInset(edge: .top, spacing: 0) {
            WorkspaceHeader(state: state, router: router)
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
        }
        .accessibilityLabel("Sidebar")
    }

    private func row(_ section: AppSection, _ title: LocalizedStringKey, icon: String) -> some View {
        Label(title, lucide: icon)
            .tag(section)
    }

    @ViewBuilder
    private func boardMenu(_ board: HomeData.BoardGlance) -> some View {
        Button("Open in New Window") { openWindow(id: "place", value: WindowPlace(board: board.id)) }
        Button("Open in New Tab") { openWindow(id: "place", value: WindowPlace(board: board.id, asTab: true)) }
        Divider()
        let starred = BoardsStars.shared.isStarred(board.id, default: board.starred)
        Button { BoardsStars.shared.set(board.id, !starred) } label: { Label(starred ? "Unstar" : "Star", lucide: "star", filled: starred) }
        Button("Board Settings") {
            router.openBoard(board.id)
            router.currentPath = [.boardSettings(board.id)]
        }
        Divider()
        Button("Copy Link") { Clipboard.copy(state.server.appURL(path: "/b/\(board.id)")) }
    }
}

/// A board in the sidebar: its pastel tile with its icon, its name and its open tasks. Tasks
/// dropped on it move to the board's first list (with Undo); with ⌥ held they also show there.
private struct BoardRow: View {
    let board: HomeData.BoardGlance
    @State private var targeted = false

    var body: some View {
        Label {
            Text(board.name).lineLimit(1)
        } icon: {
            BoardTile(id: board.id, icon: board.icon, color: board.colorHex, size: 18)
        }
        .badge(board.open)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Palette.highlightFill)
                .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.highlight, lineWidth: 1.5) }
                .padding(.horizontal, -6)
                .padding(.vertical, -3)
                .opacity(targeted ? 1 : 0)
        }
        .dropDestination(for: TaskDragItem.self) { items, _ in
            targeted = false
            if NSEvent.modifierFlags.contains(.option) {
                BoardTransfer.alsoShow(items, onBoard: board.id)
            } else {
                BoardTransfer.move(items, toBoard: board.id)
            }
        }
        .onDropSessionUpdated { s in
            switch s.phase {
            case .entering, .active: if !targeted { targeted = true }
            default: if targeted { targeted = false }
            }
        }
        .accessibilityLabel(board.open > 0 ? "\(board.name), \(board.open) open" : board.name)
        .accessibilityIdentifier("sidebar.board.\(board.id)")
    }
}

/// The workspace at the top of the sidebar; a menu switches workspaces.
private struct WorkspaceHeader: View {
    @Bindable var state: AppState
    /// This window's router (not the app's front one, which may be another window's).
    let router: Router

    var body: some View {
        let account = AccountStore.shared
        let name = state.home?.workspace.name ?? account.workspace?.name ?? "Taskeni"
        Menu {
            let others = account.memberWorkspaces.filter { $0.id != account.workspace?.id }
            if !others.isEmpty {
                Section("Switch To") {
                    ForEach(others, id: \.id) { ws in
                        Button(ws.name) { WorkspaceSwitch.to(id: ws.id, name: ws.name) }
                    }
                }
            }
            Button("Workspace Settings") { router.go(.workspaceSettings) }
        } label: {
            HStack(spacing: 8) {
                WorkspaceTile(name: name, picture: account.workspacePicture, size: 22)
                Text(name).font(.body.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.visible)
        .accessibilityLabel("Workspace: \(name)")
        .task { if account.workspace == nil { await account.load() } }
    }
}

/// Switches the workspace and says so (the sidebar's workspace menu and Go › Switch Workspace).
@MainActor
enum WorkspaceSwitch {
    static func to(id: String, name: String) {
        let state = AppState.shared
        Task {
            do {
                try await AccountStore.shared.switchWorkspace(to: id, name: name)
                state.toast = ToastMessage(text: String(localized: "Now in \(name)"), icon: "repeat")
            } catch {
                state.toast = ToastMessage(text: state.message(for: error), isError: true)
            }
        }
    }
}
