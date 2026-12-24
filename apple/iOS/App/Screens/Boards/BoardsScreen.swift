import SwiftUI
import TaskeniKit

/// All boards (generated/ScrBoards.jsx + controller.jsx `vals.dir`).
struct BoardsScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var filter = "active"
    @State private var newBoard = false
    @State private var dialog: BoardDialog?
    @State private var confirm: TKConfirm?
    @State private var files = BoardFiles()

    /// As many 280-wide cards as fit, 16 apart.
    private var columnCount: Int {
        let pad: CGFloat = TKSpace.pagePadX(width: width), inner: CGFloat = min(width - 2 * pad, 1440)
        return max(1, Int((inner + 16) / 296))
    }

    var body: some View {
        let s = engine.state
        let archived = filter == "archived"
        let counts = Engine.boardCounts(s)
        let boards = T.visibleBoards(s, s.userId).filter { $0.bool("archived") == archived }
        Page {
            header.padding(.bottom, 20)
            if boards.isEmpty { empty(archived) }
            grid(boards, cols: columnCount, counts, s)
        }
        .sheet(isPresented: $newBoard) { NewBoardSheet() }
        .boardDialogs($dialog)
        .tkConfirm($confirm)
        .boardFiles(files)
    }

    private func empty(_ archived: Bool) -> some View {
        let action: (label: String, run: () -> Void) = archived ? ("Show active boards", { filter = "active" }) : ("New board", { newBoard = true })
        return TKEmptyState(icon: "columns-3", title: archived ? "No archived boards" : "No boards yet",
                            description: archived ? "Archived boards keep their tasks and can be restored at any time." : "A board holds lists, and lists hold tasks. Create your first board.",
                            big: true, action: action)
            .padding(.vertical, 44).padding(.horizontal, 20)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
    }

    /// Cards in a row are as tall as the tallest, like the web's grid.
    private func grid(_ boards: [Doc], cols: Int, _ counts: [String: (n: Int, d: Int)], _ s: AppState) -> some View {
        Grid(horizontalSpacing: 16, verticalSpacing: 16) {
            ForEach(Array(stride(from: 0, to: boards.count, by: cols)), id: \.self) { i in
                GridRow {
                    ForEach(boards[i..<min(i + cols, boards.count)], id: \.id) { b in card(b, counts[b.id] ?? (n: 0, d: 0), in: s) }
                    ForEach(0..<max(0, i + cols - boards.count), id: \.self) { _ in Color.clear.gridCellUnsizedAxes(.vertical) }
                }
            }
        }
    }

    /// The title takes the line's spare width and the buttons wrap under it on phones.
    private var header: some View {
        let title = Text("All boards").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
        let tabs = TKSegmented(options: [("active", "Active", nil), ("archived", "Archived", nil)], selection: $filter)
        let buttons = HStack(spacing: 16) {
            TKButton("Import from Trello", icon: "upload") { files.picking = .trello }
            TKButton("New board", icon: "plus", variant: .primary) { newBoard = true }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 16) { title.frame(minWidth: 200, maxWidth: .infinity, alignment: .leading); tabs; buttons.fixedSize() }
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom, spacing: 16) { title.frame(maxWidth: .infinity, alignment: .leading); tabs }
                FlowRow(spacing: 16) { buttons }
            }
        }
    }

    private func card(_ b: Doc, _ c: (n: Int, d: Int), in s: AppState) -> some View {
        let starred = s.stars[b.id] != nil, name = b.string("name"), archived = b.bool("archived"), text = b.string("description")
        let category = b.str("categoryId").flatMap { s.categories[$0]?.str("name") }
        let members = b.strings("memberIds").compactMap { s.users[$0] }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TKBoardIcon(board: b, size: .lg)
                if b.str("visibility") == "private" { TKTag(text: "Private", tone: "gray", size: .sm, icon: "lock").fixedSize() }
                if archived { TKTag(text: "Archived", tone: "amber", size: .sm).fixedSize() }
                if let category { TKTag(text: category, tone: "gray", size: .sm, icon: "folder") }
                Spacer(minLength: 0)
                if !archived {
                    Button { engine.toggleStar(b.id) } label: { BoardStar(on: starred).frame(width: 28, height: 28) }
                        .buttonStyle(.plain).tkHitSlop()
                        .accessibilityLabel(Text((starred ? "Remove " : "Add ") + name + (starred ? " from Starred" : " to Starred")))
                }
                Menu { BoardItemMenu(board: b, open: { dialog = $0 }, confirm: { confirm = $0 }) } label: { BoardIconLabel(icon: "ellipsis") }
                    .boardMenuSlop()
                    .accessibilityLabel(Text("Board actions for " + name))
            }
            .padding(.bottom, 12)
            VStack(alignment: .leading, spacing: 8) {
                Text(name).boardText(TKType(size: 14, weight: .medium, lineHeight: 1.35, relativeTo: .body)).foregroundStyle(TK.textPrimary)
                Text(text.isEmpty ? "No description yet." : text).boardText(.bodySm).foregroundStyle(TK.textSecondary)
                    .fixedSize(horizontal: false, vertical: true).frame(minHeight: 40, alignment: .topLeading)
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                Text("\(c.n) tasks · \(c.d) done" + (b.str("visibility") == "private" ? " · private" : "")).boardText(.meta).foregroundStyle(TK.textTertiary)
                Spacer(minLength: 0)
                TKAvatarGroup(people: members.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 4, size: .sm)
            }
            .padding(.top, 12)
            .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            .padding(.top, 16)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tkCard(shadow: .xs)
        .contentShape(.rect(cornerRadius: 8))
        .onTapGesture { router.go(.board(b.id, view: nil)) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open " + name)) { router.go(.board(b.id, view: nil)) }
        .contextMenu { BoardItemMenu(board: b, open: { dialog = $0 }, confirm: { confirm = $0 }) }
    }
}

/// The menu for a board wherever it's listed (controller.jsx `boardItemMenu`).
struct BoardItemMenu: View {
    let board: Doc
    let open: (BoardDialog) -> Void
    let confirm: (TKConfirm) -> Void
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let b = board, id = b.id, archived = b.bool("archived"), starred = engine.state.stars[id] != nil
        BoardMenuButton("Open board", "arrow-right") { router.go(.board(id, view: nil)) }
        BoardMenuButton("Copy link", "link") {
            UIPasteboard.general.string = ServerConfig.production.appURL(path: "/b/" + id).absoluteString
            toasts.push(Toast(title: "Link copied"))
        }
        BoardMenuButton("Add a task", "plus") { router.quickAdd(QuickAddDraft(boardId: id)) }.disabled(archived)
        Section {
            BoardMenuButton(starred ? "Remove from Starred" : "Add to Starred", "star") { engine.toggleStar(id) }.disabled(archived && !starred)
            if engine.canOrganise && !archived { BoardMenuButton("Move to category…", "folder") { open(.category(id)) } }
        }
        Section {
            BoardMenuButton("Rename", "pencil") { open(.rename(id)) }
            BoardMenuButton("Icon and colour", b.str("icon") ?? "columns-3") { open(.look(id)) }
            BoardMenuButton("Board members", "users") { open(.members(id)) }
            BoardMenuButton("Duplicate", "copy") { open(.duplicate(id)) }
        }
        Section {
            if archived {
                BoardMenuButton("Restore board", "arrow-up-right") { engine.setBoardArchived(id, false); toasts.push(Toast(tone: .success, title: "Board restored")) }
            } else {
                BoardMenuButton("Archive board", "folder", role: .destructive) {
                    confirm(TKConfirm(title: "Archive this board?", message: b.string("name") + " leaves the boards list. You can restore it from All boards → Archived.", action: "Archive board") {
                        engine.archiveBoard(id, toasts: toasts)
                    })
                }
            }
        }
    }
}

/// New board (controller.jsx `openNewBoard`): name, template, visibility, icon and colour.
struct NewBoardSheet: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var template = "blank"
    @State private var visibility = "workspace"
    @State private var icon = "columns-3"
    @State private var color = "mint"
    @FocusState private var focused: Bool

    var body: some View {
        TKDialog("New board", large: true) {
            VStack(alignment: .leading, spacing: 16) {
                TKInput("Board name", placeholder: "Product development", text: $name, size: .md, onSubmit: create).focused($focused)
                BoardField("Start from", hint: BoardTemplate.all.first { $0.id == template }?.description, width: 260) {
                    TKSelect(options: BoardTemplate.all.map { ($0.id, $0.name) }, selection: $template)
                }
                BoardField("Visibility", width: 260) { TKSelect(options: [("workspace", "Everyone in the workspace"), ("private", "Only members I add")], selection: $visibility) }
                BoardLookPicker(icon: $icon, color: $color)
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Create board", variant: .primary, fullWidth: true, action: create).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onAppear {
            let look = Engine.autoBoardLook(engine.state)
            icon = look.icon
            color = look.color
            visibility = engine.state.workspace?.str("defaultVisibility") ?? "workspace"
            focused = true
        }
    }

    private func create() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, let tpl = BoardTemplate.all.first(where: { $0.id == template }) else { return }
        let id = engine.buildBoard(name: n, template: tpl, icon: icon, color: color, visibility: visibility)
        dismiss()
        router.go(.board(id, view: nil))
        toasts.push(Toast(tone: .success, title: "Board created"))
    }
}

/// Icon and colour for a board (DS.BoardLookPicker): the 20 swatches, then the icons on the chosen colour.
struct BoardLookPicker: View {
    @Binding var icon: String
    @Binding var color: String

    var body: some View {
        let fill = TKBoardColor.color(stored: color, id: "")
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                legend("Colour", color.capitalized)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 10), spacing: 8) {
                    ForEach(TKBoardColor.palette, id: \.0) { key, hex in
                        tile(Color(hex: hex), on: key == color, label: key.capitalized) { color = key } content: {
                            if key == color { TKIcon("check", size: 16, strokeWidth: 2.4) }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                legend("Icon", BoardIcons.named.first { $0.icon == icon }?.label ?? "")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
                    ForEach(BoardIcons.named, id: \.icon) { name, label in
                        tile(fill, on: name == icon, label: label) { icon = name } content: { TKIcon(name, size: 19, strokeWidth: 1.6) }
                            .overlay(alignment: .topTrailing) {
                                if name == icon {
                                    TKIcon("check", size: 11, strokeWidth: 2.6).foregroundStyle(TK.surfaceDefault).frame(width: 16, height: 16)
                                        .background(TK.textPrimary, in: .circle).overlay(Circle().stroke(TK.surfaceDefault, lineWidth: 2).padding(-1)).offset(x: 6, y: -6)
                                }
                            }
                    }
                }
            }
        }
    }

    private func legend(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).tkFont(.label).foregroundStyle(TK.textSecondary)
            Text(value).tkFont(.meta).foregroundStyle(TK.textTertiary)
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    private func tile<C: View>(_ fill: Color, on: Bool, label: String, action: @escaping () -> Void, @ViewBuilder content: () -> C) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7), inner = content()
        return Button(action: action) {
            shape.fill(fill).strokeBorder(TK.ink.opacity(0.1), lineWidth: 1).aspectRatio(1, contentMode: .fit)
                .overlay { inner.foregroundStyle(TK.ink) }
                .overlay { if on { RoundedRectangle(cornerRadius: 10).stroke(TK.textPrimary, lineWidth: 2).padding(-3) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label)).accessibilityAddTraits(on ? .isSelected : [])
    }
}
