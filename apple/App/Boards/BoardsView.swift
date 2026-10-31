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

    private var sorted: [HomeData.BoardGlance] {
        boards.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        Group {
            if showArchived {
                ScrollView { archived.padding(16) }
            } else if boards.isEmpty {
                ScrollView {
                    if state.home == nil {
                        VStack(spacing: 12) {
                            ForEach(0..<4, id: \.self) { _ in
                                HStack(spacing: 12) { TKSkeleton(width: 36, height: 36, radius: 9); TKSkeleton(width: 160, height: 13) }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(16)
                                    .background(TK.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                        .padding(16)
                    } else {
                        TKEmptyState(icon: "layout-grid", title: "No boards yet", message: "Start from a template: lists and labels are ready in a moment.",
                                     actionTitle: canCreate ? "New Board" : nil) { creating = true }
                            .padding(16)
                    }
                }
            } else if hSize == .regular {
                grid
            } else {
                list
            }
        }
        .refreshable {
            await state.refreshAll()
            await admin.load()
        }
        .tkSubtitle(showArchived ? "Archived" : "\(boards.count) \(boards.count == 1 ? "board" : "boards")")
        .tkRootPage(showArchived ? "Archived Boards" : "Boards")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    if canCreate {
                        Button("New Board", systemImage: "plus.square.on.square") { creating = true }
                    }
                    Picker("Show", selection: $showArchived) {
                        Label("Active Boards", systemImage: "square.grid.2x2").tag(false)
                        Label("Archived Boards", systemImage: "archivebox").tag(true)
                    }
                } label: {
                    Label("Board Options", systemImage: "ellipsis.circle")
                }
                .accessibilityIdentifier("boards.options")
            }
        }
        .tkPageCover(isPresented: $creating) {
            NewBoardSheet { id in router.openBoard(id) }
        }
        .tkPageCover(item: $settingsFor) { ref in
            NavigationStack { BoardSettingsView(boardId: ref.id) }
        }
        .errorAlert($error)
        .task { await admin.load() }
    }

    private var canCreate: Bool { AccountStore.shared.myRole != "guest" }

    /// iPhone: compact rows, Starred first; swipe to star, hold for the board's menu.
    private var list: some View {
        let starred = sorted.filter(\.starred)
        return List {
            if !starred.isEmpty {
                Section { ForEach(starred) { row($0) } } header: { SettingsHeader("Starred") }
            }
            Section { ForEach(sorted) { row($0) } } header: { if !starred.isEmpty { SettingsHeader("All Boards") } }
        }
        .listStyle(.insetGrouped)
        .headerProminence(.standard)
    }

    private func row(_ b: HomeData.BoardGlance) -> some View {
        Button { router.openBoard(b.id) } label: {
            HStack(spacing: 12) {
                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(b.name).font(TK.Font.headline).foregroundStyle(TK.ink).lineLimit(2)
                        if b.private { Image(systemName: "lock.fill").font(.caption).foregroundStyle(TK.ink3).accessibilityLabel("Private") }
                    }
                    counts(b)
                }
                Spacer(minLength: 4)
                if b.starred { Image(systemName: "star.fill").font(.footnote).foregroundStyle(TK.warning).accessibilityLabel("Starred") }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(TK.surface)
        .swipeActions(edge: .leading) {
            Button(b.starred ? "Unstar" : "Star", systemImage: b.starred ? "star.slash" : "star") { star(b) }.tint(TK.warning)
        }
        .boardActions(b, state: state, star: { star(b) }, settings: { settingsFor = BoardSheetRef(id: b.id) })
        .accessibilityIdentifier("board.\(b.name)")
    }

    /// iPad: cards across the page, as tall as what they show.
    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 420), spacing: 16)], alignment: .leading, spacing: 16) {
                ForEach(sorted) { b in
                    Button { router.openBoard(b.id) } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 36)
                                Spacer()
                                if let cat = b.category { TKTag(text: cat, icon: "folder") }
                                if b.private { Image(systemName: "lock.fill").font(.caption).foregroundStyle(TK.ink3).accessibilityLabel("Private") }
                                if b.starred { Image(systemName: "star.fill").font(.footnote).foregroundStyle(TK.warning).accessibilityLabel("Starred") }
                            }
                            Text(b.name).font(TK.Font.headline).foregroundStyle(TK.ink).lineLimit(2).multilineTextAlignment(.leading)
                            if let d = b.description, !d.isEmpty {
                                Text(d).font(TK.Font.subheadline).foregroundStyle(TK.ink2).lineLimit(2).multilineTextAlignment(.leading)
                            }
                            counts(b)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressableCardStyle())
                    .hoverEffect(.highlight)
                    .boardActions(b, state: state, star: { star(b) }, settings: { settingsFor = BoardSheetRef(id: b.id) })
                    .accessibilityIdentifier("board.\(b.name)")
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
    }

    /// "12 open · 1 overdue · 9 done" (overdue in words and colour).
    private func counts(_ b: HomeData.BoardGlance) -> some View {
        let overdue = Text(b.overdue > 0 ? "  ·  \(b.overdue) overdue" : "").foregroundStyle(TK.danger)
        return Text("\(b.open) open\(overdue)  ·  \(b.done) done")
            .font(TK.Font.subheadline)
            .foregroundStyle(TK.ink2)
    }

    private func star(_ b: HomeData.BoardGlance) {
        run { try await admin.setStarred(b.id, !b.starred); await state.refreshHome() }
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
                    .padding(.vertical, 10)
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

extension View {
    /// A board's context menu and accessibility actions: open, star, settings, copy link.
    func boardActions(_ b: HomeData.BoardGlance, state: AppState, star: @escaping () -> Void, settings: @escaping () -> Void) -> some View {
        self
            .contextMenu {
                Button("Open", systemImage: "square.grid.2x2") { AppState.shared.router.openBoard(b.id) }
                Button(b.starred ? "Unstar" : "Star", systemImage: b.starred ? "star.slash" : "star", action: star)
                Button("Board Settings", systemImage: "slider.horizontal.3", action: settings)
                Button("Copy Link", systemImage: "link") {
                    Clipboard.copy(state.server.appURL(path: "/b/\(b.id)"))
                    state.toast = ToastMessage(text: "Link copied", icon: "link")
                }
            }
            .accessibilityAction(named: b.starred ? "Unstar" : "Star", star)
            .accessibilityAction(named: "Board settings", settings)
    }
}
