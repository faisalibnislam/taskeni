import SwiftUI
import TaskeniKit

/// All boards, with progress: starred first, then the rest, then archived ones to restore.
/// New boards and each board's settings are made here too.
struct BoardsView: View {
    @Environment(Router.self) private var router
    let state: AppState
    @State private var creating = false
    /// Stars set on tap, before the server confirms; cleared once Home has the new value.
    @State private var starOverrides: [String: Bool] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settingsFor: BoardSheetRef?
    @State private var showArchived = false
    @State private var error: String?
    private var admin: BoardAdmin { BoardAdmin.shared }

    private var boards: [HomeData.BoardGlance] {
        if let b = state.home?.boards, !b.isEmpty { return b }
        return state.boards.map { HomeData.BoardGlance(id: $0.id, name: $0.name, icon: $0.icon ?? "columns-3", private: $0.private, colorHex: $0.colorHex) }
    }

    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if showArchived {
                    archived
                } else if boards.isEmpty {
                    if state.home == nil {
                        ForEach(0..<4, id: \.self) { _ in
                            VStack(alignment: .leading, spacing: 12) {
                                TKSkeleton(width: 30, height: 30, radius: TK.R.xxl)
                                TKSkeleton(width: 160, height: 13)
                                TKSkeleton(width: 220, height: 11)
                            }
                            .tkCard(radius: TK.R.card)
                        }
                    } else {
                        TKEmptyState(icon: "layout-grid", title: "No boards yet", message: "Start from a template: lists and labels are ready in a moment.", actionTitle: "New board") {
                            creating = true
                        }
                        .tkCard(padding: 0, radius: TK.R.card)
                    }
                } else {
                    // The web's board directory: cards two or more across, one across on a phone.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: hSize == .regular ? 300 : 280), spacing: 12)], spacing: 12) {
                        ForEach(boards.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { card($0) }
                    }
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
            .padding(.top, hSize == .regular ? 20 : 4)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .tkBarScroll()
        .refreshable {
            await state.refreshAll()
            await admin.load()
        }
        .navigationTitle("Boards")
        .tkPage()
        .tkRootToolbar()
        .tkPageCover(isPresented: $creating) {
            NewBoardSheet { id in router.openBoard(id) }
        }
        .tkPageCover(item: $settingsFor) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
        .errorAlert($error)
        .task { await admin.load() }
    }

    /// "All boards" with Active / Archived and New board, as on the web.
    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            // New board beside the title; Active / Archived on its own row (full width on iPhone).
            // At accessibility text sizes New board goes under the title ("All board / s" beside it).
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                if AccountStore.shared.myRole != "guest" {
                    TKButton("New board", icon: "plus", variant: .primary, size: hSize == .regular ? .sm : .lg) { creating = true }
                        .fixedSize()
                }
            }
            TKSegmented(options: [(false, "Active"), (true, "Archived")], selection: $showArchived, size: .sm)
        }
        .padding(.bottom, 4)
    }

    /// One board as the web shows it: tile and category, star and more; name and description;
    /// then the task counts.
    private func card(_ b: HomeData.BoardGlance) -> some View {
        let starred = starOverrides[b.id] ?? b.starred
        return Button { router.openBoard(b.id) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 32)
                    if let cat = b.category { TKTag(text: cat, icon: "folder") }
                    if b.private { TKIcon("lock", size: 13, label: "Private").foregroundStyle(TK.ink3) }
                    Spacer()
                    Button { toggleStar(b.id, to: !starred) } label: {
                        // Outline and filled star crossfade (scale and blur) as the star flips.
                        ZStack {
                            if starred {
                                ZStack {
                                    StarFill()
                                    TKIcon("star", size: 16, weight: 1.75)
                                }
                                .foregroundStyle(TK.warning)
                                .transition(.tkGlyphSwap(reduceMotion: reduceMotion))
                            } else {
                                TKIcon("star", size: 16, weight: 1.75)
                                    .foregroundStyle(TK.ink3)
                                    .transition(.tkGlyphSwap(reduceMotion: reduceMotion))
                            }
                        }
                        .frame(width: 32, height: 32)
                        .tkHitArea(6)
                    }
                    .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                    .accessibilityLabel(starred ? "Unstar \(b.name)" : "Star \(b.name)")
                    Menu {
                        BoardMenu(boardId: b.id, starred: starred, state: state) { settingsFor = BoardSheetRef(id: b.id) }
                    } label: {
                        TKIcon("ellipsis", size: 16).foregroundStyle(TK.ink2).frame(width: 32, height: 32).tkHitArea(6)
                    }
                    .accessibilityLabel("More for \(b.name)")
                }
                Text(b.name)
                    .font(TK.Font.bodyMedium)
                    .foregroundStyle(TK.ink)
                    .lineLimit(1)
                    .padding(.top, 12)
                Text(b.description?.isEmpty == false ? b.description! : " ")
                    .font(TK.Font.bodySm)
                    .foregroundStyle(TK.ink2)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 4)
                Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.top, 16).padding(.horizontal, -16)
                HStack(spacing: 4) {
                    Text("\(b.open + b.done) \(b.open + b.done == 1 ? "task" : "tasks") · \(b.done) done")
                    if b.overdue > 0 { Text("· \(b.overdue) overdue").foregroundStyle(TK.danger) }
                    Spacer()
                }
                .font(TK.Font.meta)
                .foregroundStyle(TK.ink3)
                .padding(.top, 12)
            }
            // A card: 8pt corners, as the web's board directory (lists and tables keep 7). The press
            // tint and the context menu's lifted preview follow the same corners.
            .tkCard(radius: TK.R.card)
            .contentShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
        }
        .buttonStyle(TKPressStyle(radius: TK.R.card))
        .accessibilityIdentifier("board.card.\(b.id)")
        .contextMenu {
            BoardMenu(boardId: b.id, starred: starred, state: state) { settingsFor = BoardSheetRef(id: b.id) }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var archived: some View {
        if admin.archivedBoards.isEmpty {
            TKEmptyState(icon: "inbox", title: "No archived boards", message: "Boards you archive wait here, and can be restored at any time.")
                .tkCard(padding: 0, radius: TK.R.list)
        } else {
            VStack(spacing: 0) {
                ForEach(admin.archivedBoards) { b in
                    // One view per board: the row and the divider under it.
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            BoardTile(id: b.id, icon: b.icon ?? "columns-3", colorHex: BoardStyle.hex(nil, key: b.color, id: b.id), size: 28)
                                .opacity(0.6)
                            Text(b.name).font(TK.Font.body).foregroundStyle(TK.ink2).lineLimit(1)
                            Spacer()
                            TKButton("Restore", variant: .secondary, size: .sm) { run { try await admin.setArchived(b.id, false) } }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        if b.id != admin.archivedBoards.last?.id { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                    }
                }
            }
            .tkCard(padding: 0, radius: TK.R.list)
        }
    }

    /// Flips the star at once, then saves it; a failed save puts the star back.
    private func toggleStar(_ id: String, to on: Bool) {
        tkWithAnimation(.tkGlyphSwap) { starOverrides[id] = on }
        Task {
            do {
                try await admin.setStarred(id, on)
                await state.refreshHome()
                // A later tap may have flipped it again; leave that one in place.
                if starOverrides[id] == on { starOverrides[id] = nil }
            } catch {
                if starOverrides[id] == on { tkWithAnimation(.tkGlyphSwap) { starOverrides[id] = nil } }
                self.error = errorText(error)
            }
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

/// A board's actions (the Boards list's more button and long press, and the iPad sidebar).
struct BoardMenu: View {
    @Environment(Router.self) private var router
    let boardId: String
    let starred: Bool
    let state: AppState
    let openSettings: () -> Void

    /// A board's actions as system menu items (its More menu and press-and-hold menu).
    var body: some View {
        Button("Open", systemImage: "rectangle.split.3x1") { router.openBoard(boardId) }
        Button(starred ? "Unstar" : "Star", systemImage: starred ? "star.slash" : "star") {
            Task { try? await BoardAdmin.shared.setStarred(boardId, !starred); await state.refreshHome() }
        }
        Section {
            Button("Board settings", systemImage: "slider.horizontal.3", action: openSettings)
            Button("Copy link", systemImage: "link") {
                Clipboard.copy(state.server.appURL(path: "/b/\(boardId)"))
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            }
        }
    }
}

/// A filled star under the outline one (DS.Icon fill="currentColor").
struct StarFill: View {
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 24
            var p = Path()
            let pts: [(CGFloat, CGFloat)] = [(12, 2.5), (14.9, 8.6), (21.5, 9.3), (16.5, 13.8), (17.9, 20.4), (12, 17), (6.1, 20.4), (7.5, 13.8), (2.5, 9.3), (9.1, 8.6)]
            p.addLines(pts.map { CGPoint(x: $0.0 * s, y: $0.1 * s) })
            p.closeSubpath()
            ctx.fill(p, with: .foreground)
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
