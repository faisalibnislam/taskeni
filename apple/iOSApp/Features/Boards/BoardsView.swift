import SwiftUI
import TaskeniKit

/// The workspace's boards: starred first, then by category when the workspace uses them, each
/// with its tile, description and progress. Search, New Board, swipe actions and a context menu
/// per board; Archived shows boards put away, with Restore.
struct BoardsView: View {
    @State private var showArchived = false
    @State private var query = ""
    @State private var showNew = false
    @State private var archiving: HomeData.BoardGlance?
    @State private var restoring: Set<String> = []
    @Environment(Router.self) private var router

    private var state: AppState { .shared }
    private var isGuest: Bool { AccountStore.shared.myRole == "guest" }

    var body: some View {
        let boards = BoardsDirectory.boards(state)
        List {
            if showArchived {
                archivedSection
            } else {
                ForEach(BoardsDirectory.sections(boards, query: query)) { section in
                    Section {
                        ForEach(section.boards) { b in
                            BoardsRow(board: b, archive: isGuest ? nil : { archiving = b })
                        }
                    } header: {
                        if let title = section.title { Text(title) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .overlay { overlay(boards) }
        .navigationTitle("Boards")
        .searchable(text: $query, prompt: Text("Search Boards"))
        .pageScopeBar {
            ScopePicker("Show", selection: $showArchived.motion()) {
                Text("Active").tag(false)
                Text("Archived").tag(true)
            }
            .accessibilityIdentifier("boards.scope")
        }
        // + adds a task on a tap; touch and hold for New Board (a guest can't make boards).
        .rootToolbar(.boards, newBoard: isGuest ? nil : { showNew = true })
        .refreshable {
            await state.refreshAll()
            await BoardAdmin.shared.load()
        }
        .task { if !BoardAdmin.shared.loaded { await BoardAdmin.shared.load() } }
        .sheet(isPresented: $showNew) {
            BoardsNewBoardSheet { id in router.openBoard(id) }
        }
        .confirmationDialog(String(localized: "Archive \(archiving?.name ?? "")?"), isPresented: Binding(get: { archiving != nil }, set: { if !$0 { archiving = nil } }),
                            titleVisibility: .visible, presenting: archiving) { b in
            Button("Archive Board", role: .destructive) { BoardsDirectory.archive(b.id, name: b.name) }
        } message: { _ in
            Text("Its tasks stay, and you can restore it from Archived any time.")
        }
    }

    @ViewBuilder private func overlay(_ boards: [HomeData.BoardGlance]) -> some View {
        if showArchived {
            if BoardsDirectory.archived.isEmpty {
                EmptyState(String(localized: "No archived boards"), icon: "archive", message: String(localized: "Boards you archive show here, ready to restore."))
            }
        } else if boards.isEmpty {
            if state.home == nil, state.boards.isEmpty {
                ProgressView().controlSize(.large).accessibilityLabel("Loading boards")
            } else {
                EmptyState(String(localized: "No boards yet"), icon: "columns-3", message: String(localized: "Start from a template: a sprint, a design workflow, a campaign or a blank board.")) {
                    if !isGuest {
                        Button("New Board") { showNew = true }.buttonStyle(.prominent)
                    }
                }
            }
        } else if !query.isEmpty, BoardsDirectory.sections(boards, query: query).isEmpty {
            ContentUnavailableView.search(text: query)
        }
    }

    private var archivedSection: some View {
        Section {
            ForEach(BoardsDirectory.archived) { b in
                HStack(spacing: 12) {
                    BoardTile(id: b.id, icon: b.icon, color: BoardStyle.hex(nil, key: b.color, id: b.id), size: 36)
                        .opacity(0.6)
                    Text(b.name).foregroundStyle(Palette.secondary)
                    Spacer(minLength: 8)
                    if !isGuest {
                        Button("Restore") {
                            restoring.insert(b.id)
                            BoardsDirectory.restore(b.id, name: b.name) { restoring.remove(b.id) }
                        }
                        .buttonStyle(.bordered)
                        .disabled(restoring.contains(b.id))
                    }
                }
                .frame(minHeight: Metrics.touch)
                .cellBackground()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Row

/// A board in the directory: tile, name (with a lock when private), description, then its
/// counts. Tap opens it; the star toggles in place.
private struct BoardsRow: View {
    let board: HomeData.BoardGlance
    let archive: (() -> Void)?
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let starred = BoardsStars.shared.isStarred(board.id, default: board.starred)
        let url = AppState.shared.server.appURL(path: "/b/\(board.id)")
        Button { router.openBoard(board.id) } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    // Accessibility sizes: the tile and star on top, the words full width below.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top) {
                            BoardTile(id: board.id, icon: board.icon, color: board.colorHex, size: 52)
                            Spacer(minLength: 8)
                            starButton(starred)
                        }
                        words
                    }
                } else {
                    HStack(spacing: 12) {
                        BoardTile(id: board.id, icon: board.icon, color: board.colorHex, size: 44)
                        words.frame(maxWidth: .infinity, alignment: .leading)
                        starButton(starred)
                    }
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cellBackground()
        .accessibilityIdentifier("board.card.\(board.id)")
        .swipeActions(edge: .leading) {
            Button { BoardsStars.shared.set(board.id, !starred) } label: {
                Label(starred ? String(localized: "Unstar") : String(localized: "Star"), lucide: "star")
            }
            .tint(Palette.swipeLater)
        }
        .swipeActions(edge: .trailing) {
            if let archive {
                // Archiving is undoable (it asks first, and Restore brings it back): not red.
                Button(action: archive) { Label("Archive", lucide: "archive") }
                    .tint(Palette.swipeInfo)
            }
            Button { openSettings() } label: { Label("Settings", lucide: "settings") }
                .tint(Palette.swipeNeutral)
        }
        .contextMenu {
            Button { router.openBoard(board.id) } label: { Label("Open", lucide: "arrow-up-right") }
            Button { BoardsStars.shared.set(board.id, !starred) } label: {
                Label(starred ? String(localized: "Unstar") : String(localized: "Star"), lucide: "star")
            }
            Button { openSettings() } label: { Label("Board Settings", lucide: "settings") }
            Divider()
            Button {
                Clipboard.copy(url)
                AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
            } label: { Label("Copy Link", lucide: "link") }
            ShareLink(item: url, subject: Text(board.name)) { Label("Share…", lucide: "share-2") }
            if let archive {
                Divider()
                Button(role: .destructive, action: archive) { Label("Archive…", lucide: "archive") }
            }
        }
        .accessibilityActions {
            Button(starred ? String(localized: "Unstar") : String(localized: "Star")) { BoardsStars.shared.set(board.id, !starred) }
            Button(String(localized: "Board Settings")) { openSettings() }
            if let archive { Button(String(localized: "Archive"), action: archive) }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(board.name)
                    .font(.headline)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading)
                if board.private {
                    Icon("lock", size: 14, relativeTo: .subheadline, label: String(localized: "Private"))
                        .foregroundStyle(Palette.secondary)
                }
            }
            if let d = board.description?.trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty {
                Text(d)
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                    .multilineTextAlignment(.leading)
            }
            meta
        }
    }

    private func starButton(_ starred: Bool) -> some View {
        Button {
            BoardsStars.shared.set(board.id, !starred)
        } label: {
            // Filled when starred, so the state reads without its colour. One small bounce when
            // it changes (`symbolEffect` doesn't reach Lucide images); none with Reduce Motion.
            Image(lucide: "star", size: 20, weight: starred ? 2.25 : 1.75, filled: starred)
                .foregroundStyle(starred ? Palette.warning : Palette.tertiary)
                .phaseAnimator(reduce ? [1.0] : [1.0, 1.2], trigger: starred) { view, scale in
                    view.scaleEffect(scale)
                } animation: { _ in Motion.snappy }
                .frame(width: Metrics.touch, height: Metrics.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(starred ? String(localized: "Unstar \(board.name)") : String(localized: "Star \(board.name)"))
        .accessibilityAddTraits(starred ? .isSelected : [])
    }

    private var meta: some View {
        let total = board.open + board.done
        let tasks = Text(total == 1 ? String(localized: "1 task") : String(localized: "\(total) tasks"))
        let done = Text("\(board.done) done")
        let overdue = Text("\(board.overdue) overdue").foregroundStyle(Palette.danger)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                tasks
                Text(verbatim: "·")
                done
                if board.overdue > 0 {
                    Text(verbatim: "·")
                    overdue
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                tasks
                done
                if board.overdue > 0 { overdue }
            }
        }
        .font(.footnote)
        .monospacedDigit()
        .foregroundStyle(Palette.secondary)
        .accessibilityElement(children: .combine)
    }

    /// Settings sit on top of the board (Boards › board › Settings), as from the board itself.
    private func openSettings() {
        router.section = .boards
        router.boardsPath = [.board(board.id), .boardSettings(board.id)]
    }
}

// MARK: - Data

/// The directory's boards and the actions on them, outside the views.
@MainActor
enum BoardsDirectory {
    struct Section: Identifiable {
        let id: String
        let title: String?
        let boards: [HomeData.BoardGlance]
    }

    /// Home's board glances (with counts), else the plain board list.
    static func boards(_ state: AppState) -> [HomeData.BoardGlance] {
        let hidden = archivedHere
        if let home = state.home, !home.boards.isEmpty { return home.boards.filter { !hidden.contains($0.id) } }
        return state.boards.filter { !hidden.contains($0.id) }.map {
            HomeData.BoardGlance(id: $0.id, name: $0.name, icon: $0.icon ?? "columns-3", private: $0.private, colorHex: $0.colorHex)
        }
    }

    /// Starred first (in star order), then by category when there are any, else all by name.
    static func sections(_ boards: [HomeData.BoardGlance], query: String) -> [Section] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let shown = (q.isEmpty ? boards : boards.filter {
            $0.name.lowercased().contains(q) || ($0.description?.lowercased().contains(q) ?? false) || ($0.category?.lowercased().contains(q) ?? false)
        }).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let stars = BoardsStars.shared
        let starred = shown.filter { stars.isStarred($0.id, default: $0.starred) }
            .sorted { ($0.starOrder ?? .infinity) < ($1.starOrder ?? .infinity) }
        let rest = shown.filter { !stars.isStarred($0.id, default: $0.starred) }
        var out: [Section] = []
        if !starred.isEmpty { out.append(Section(id: "starred", title: String(localized: "Starred"), boards: starred)) }
        let categories = Set(rest.compactMap(\.category).filter { !$0.isEmpty })
        if categories.isEmpty {
            if !rest.isEmpty { out.append(Section(id: "all", title: starred.isEmpty ? nil : String(localized: "All Boards"), boards: rest)) }
        } else {
            for c in categories.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
                out.append(Section(id: "c-\(c)", title: c, boards: rest.filter { $0.category == c }))
            }
            let loose = rest.filter { ($0.category ?? "").isEmpty }
            if !loose.isEmpty { out.append(Section(id: "other", title: String(localized: "Other Boards"), boards: loose)) }
        }
        return out
    }

    /// Archived boards (from the workspace's board records).
    static var archived: [BoardAdmin.Board] {
        #if DEBUG
        if AppState.shared.isDemo { return BoardsDemo.shared.archived }
        #endif
        return BoardAdmin.shared.archivedBoards.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Boards archived from this screen in demo mode (the server would drop them from Home).
    private static var archivedHere: Set<String> {
        #if DEBUG
        if AppState.shared.isDemo { return BoardsDemo.shared.archivedIds }
        #endif
        return []
    }

    static func archive(_ id: String, name: String) {
        let app = AppState.shared
        Haptics.success()
        #if DEBUG
        if app.isDemo {
            Motion.perform { BoardsDemo.shared.archive(id, name: name) }
            app.toast = ToastMessage(text: String(localized: "Board archived"), icon: "archive", undoTitle: String(localized: "Undo"),
                                     undoName: String(localized: "Archive Board")) {
                Motion.perform { BoardsDemo.shared.restore(id) }
            }
            return
        }
        #endif
        Task {
            do {
                try await BoardAdmin.shared.setArchived(id, true)
                app.toast = ToastMessage(text: String(localized: "Board archived"), icon: "archive", undoTitle: String(localized: "Undo"),
                                     undoName: String(localized: "Archive Board")) {
                    Task { try? await BoardAdmin.shared.setArchived(id, false) }
                }
            } catch {
                Haptics.warning()
                app.toast = ToastMessage(text: String(localized: "Couldn't archive \(name). \(app.message(for: error))"), isError: true)
            }
        }
    }

    static func restore(_ id: String, name: String, done: @escaping @MainActor () -> Void) {
        let app = AppState.shared
        #if DEBUG
        if app.isDemo {
            Motion.perform { BoardsDemo.shared.restore(id) }
            app.toast = ToastMessage(text: String(localized: "\(name) restored"))
            done()
            return
        }
        #endif
        Task {
            defer { done() }
            do {
                try await BoardAdmin.shared.setArchived(id, false)
                Haptics.success()
                app.toast = ToastMessage(text: String(localized: "\(name) restored"))
            } catch {
                app.toast = ToastMessage(text: String(localized: "Couldn't restore \(name). \(app.message(for: error))"), isError: true)
            }
        }
    }
}
