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
    @State private var menuFor: HomeData.BoardGlance?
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
                            .tkCard()
                        }
                    } else {
                        TKEmptyState(icon: "layout-grid", title: "No boards yet", message: "Start from a template: lists and labels are ready in a moment.", actionTitle: "New board") {
                            creating = true
                        }
                        .tkCard(padding: 0)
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
        .tkPage()
        .tkTopBar(if: !router.usesSidebar)
        .tkPageCover(isPresented: $creating) {
            NewBoardSheet { id in router.openBoard(id) }
        }
        .tkPageCover(item: $settingsFor) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
        .tkSheet(item: $menuFor, title: { $0.name }) { b in
            BoardMenu(boardId: b.id, starred: b.starred, state: state) { settingsFor = BoardSheetRef(id: b.id) }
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
                Text("All boards")
                    .tkPageTitle()
                    .foregroundStyle(TK.ink)
                    .accessibilityAddTraits(.isHeader)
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
        Button { if menuFor == nil { router.openBoard(b.id) } } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 32)
                    if let cat = b.category { TKTag(text: cat, icon: "folder") }
                    if b.private { TKIcon("lock", size: 13).foregroundStyle(TK.ink3).accessibilityLabel("Private") }
                    Spacer()
                    Button { run { try await admin.setStarred(b.id, !b.starred); await state.refreshHome() } } label: {
                        TKIcon("star", size: 16, weight: 1.75)
                            .foregroundStyle(b.starred ? TK.warning : TK.ink3)
                            .background { if b.starred { StarFill().foregroundStyle(TK.warning) } }
                            .frame(width: 32, height: 32)
                            .tkHitArea(6)
                    }
                    .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                    .accessibilityLabel(b.starred ? "Unstar \(b.name)" : "Star \(b.name)")
                    Button { menuFor = b } label: {
                        TKIcon("ellipsis", size: 16).foregroundStyle(TK.ink2).frame(width: 32, height: 32).tkHitArea(6)
                    }
                    .buttonStyle(TKRowPressStyle(radius: TK.R.md))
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
            .tkCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
        .accessibilityIdentifier("board.card.\(b.id)")
        .onMenuGesture(minimumDuration: 0.4) { menuFor = b }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "More") { menuFor = b }
    }

    @ViewBuilder
    private var archived: some View {
        if admin.archivedBoards.isEmpty {
            TKEmptyState(icon: "inbox", title: "No archived boards", message: "Boards you archive wait here, and can be restored at any time.")
                .tkCard(padding: 0)
        } else {
            VStack(spacing: 0) {
                ForEach(admin.archivedBoards) { b in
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
            .tkCard(padding: 0)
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
    @Environment(\.tkDismiss) private var dismiss
    let boardId: String
    let starred: Bool
    let state: AppState
    let openSettings: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TKMenuRow(icon: "layout-grid", title: "Open") { dismiss(); router.openBoard(boardId) }
            TKMenuRow(icon: "star", title: starred ? "Unstar" : "Star") {
                dismiss()
                Task { try? await BoardAdmin.shared.setStarred(boardId, !starred); await state.refreshHome() }
            }
            TKMenuRow(icon: "sliders-horizontal", title: "Board settings") { dismiss(); openSettings() }
            TKMenuRow(icon: "link", title: "Copy link") {
                dismiss()
                Clipboard.copy(state.server.appURL(path: "/b/\(boardId)"))
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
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
