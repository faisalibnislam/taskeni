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

    var body: some View {
        let s = engine.state
        let counts = Engine.boardCounts(s)
        let boards = T.visibleBoards(s, s.userId).filter { filter == "archived" ? $0.bool("archived") : !$0.bool("archived") }
        let cols = max(1, Int((width - 2 * TKSpace.pagePadX(width: width) + 16) / (280 + 16)))
        return Page {
            FlowRow(spacing: 16) {
                Text("All boards").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary)
                    .frame(width: width < TKSize.compactMax ? width - 2 * TKSpace.pagePadX(width: width) : nil, alignment: .leading)
                TKSegmented(options: [("active", "Active", nil), ("archived", "Archived", nil)], selection: $filter)
                TKButton("New board", icon: "plus", variant: .primary) { newBoard = true }
            }
            .padding(.bottom, 20)

            if boards.isEmpty {
                TKEmptyState(icon: "columns-3", title: filter == "archived" ? "No archived boards" : "No boards yet",
                             description: filter == "archived" ? "Archived boards keep their tasks and can be restored at any time." : "A board holds lists, and lists hold tasks. Create one to get started.",
                             big: true,
                             action: filter == "archived" ? ("Show active boards", { filter = "active" }) : ("New board", { newBoard = true }))
                    .padding(.vertical, 44).padding(.horizontal, 20)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: cols), spacing: 16) {
                ForEach(boards, id: \.id) { b in card(b, counts[b.id] ?? (0, 0), in: s) }
            }
        }
        .sheet(isPresented: $newBoard) { NewBoardSheet() }
    }

    private func card(_ b: Doc, _ c: (n: Int, d: Int), in s: AppState) -> some View {
        let starred = s.stars[b.id] != nil
        let category = b.str("categoryId").flatMap { s.categories[$0]?.str("name") }
        let members = b.strings("memberIds").compactMap { s.users[$0] }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TKBoardIcon(board: b, size: .lg)
                if b.str("visibility") == "private" { TKTag(text: "Private", tone: "gray", size: .sm, icon: "lock") }
                if b.bool("archived") { TKTag(text: "Archived", tone: "amber", size: .sm) }
                if let category { TKTag(text: category, tone: "gray", size: .sm, icon: "folder") }
                Spacer(minLength: 0)
                if !b.bool("archived") {
                    Button { engine.toggleStar(b.id) } label: {
                        Image(systemName: starred ? "star.fill" : "star")
                            .font(.system(size: 15))
                            .foregroundStyle(starred ? Color(hex: 0xE3C534) : TK.textTertiary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .tkHitSlop()
                    .accessibilityLabel(Text((starred ? "Remove " : "Add ") + b.string("name") + (starred ? " from Starred" : " to Starred")))
                }
                Menu {
                    Button("Open", systemImage: "arrow.up.right") { router.go(.board(b.id, view: nil)) }
                    if !b.bool("archived") {
                        Button(starred ? "Remove from Starred" : "Add to Starred", systemImage: "star") { engine.toggleStar(b.id) }
                        Button("Archive board", systemImage: "archivebox") {
                            engine.setBoardArchived(b.id, true)
                            toasts.push(Toast(title: "Board archived", actionLabel: "Undo") { engine.setBoardArchived(b.id, false) })
                        }
                    } else {
                        Button("Restore board", systemImage: "arrow.uturn.backward") { engine.setBoardArchived(b.id, false) }
                    }
                } label: {
                    TKIcon("ellipsis", size: 14).foregroundStyle(TK.textTertiary).frame(width: 28, height: 28)
                }
                .tkHitSlop()
                .accessibilityLabel(Text("Board actions for \(b.string("name"))"))
            }
            .padding(.bottom, 12)
            Button { router.go(.board(b.id, view: nil)) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(b.string("name")).font(.custom("Geist-Medium", size: 14, relativeTo: .body)).foregroundStyle(TK.textPrimary)
                    Text(b.string("description").isEmpty ? "No description yet." : b.string("description"))
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                        .frame(minHeight: 40, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            HStack(spacing: 12) {
                Text("\(c.n) tasks · \(c.d) done" + (b.str("visibility") == "private" ? " · private" : "")).tkFont(.meta).foregroundStyle(TK.textTertiary)
                Spacer(minLength: 0)
                TKAvatarGroup(people: members.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 4, size: .sm)
            }
            .padding(.top, 12)
            .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            .padding(.top, 16)
        }
        .padding(20)
        .tkCard(shadow: .xs)
        .contextMenu {
            Button("Open", systemImage: "arrow.up.right") { router.go(.board(b.id, view: nil)) }
            Button(starred ? "Remove from Starred" : "Add to Starred", systemImage: "star") { engine.toggleStar(b.id) }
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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TKInput("Board name", placeholder: "Product development", text: $name, onSubmit: create)
                        .focused($focused)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Start from").tkFont(.label).foregroundStyle(TK.textSecondary)
                        TKSelect(options: BoardTemplate.all.map { ($0.id, $0.name) }, selection: $template)
                        Text(BoardTemplate.all.first { $0.id == template }?.description ?? "").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Visibility").tkFont(.label).foregroundStyle(TK.textSecondary)
                        TKSelect(options: [("workspace", "Everyone in the workspace"), ("private", "Only members I add")], selection: $visibility)
                    }
                    BoardLookPicker(icon: $icon, color: $color)
                }
                .padding(20)
            }
            .background(TK.surfaceDefault)
            .navigationTitle("New Board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create Board", action: create).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            let look = Engine.autoBoardLook(engine.state)
            icon = look.icon
            color = look.color
            visibility = engine.state.workspace?.str("defaultVisibility") ?? "workspace"
            focused = true
        }
        .presentationDetents([.large])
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

/// Icon and colour for a board (the web's `lookField`).
struct BoardLookPicker: View {
    @Binding var icon: String
    @Binding var color: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Colour").tkFont(.label).foregroundStyle(TK.textSecondary)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 8), count: 8), alignment: .leading, spacing: 8) {
                ForEach(TKBoardColor.palette, id: \.0) { key, hex in
                    Button { color = key } label: {
                        RoundedRectangle(cornerRadius: 7).fill(Color(hex: hex)).frame(width: 32, height: 32)
                            .overlay { if key == color { RoundedRectangle(cornerRadius: 7).strokeBorder(TK.ink, lineWidth: 2) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(key.capitalized))
                    .accessibilityAddTraits(key == color ? [.isSelected] : [])
                }
            }
            Text("Icon").tkFont(.label).foregroundStyle(TK.textSecondary)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 8), count: 8), alignment: .leading, spacing: 8) {
                ForEach(BoardIcons.all, id: \.self) { name in
                    Button { icon = name } label: {
                        TKIcon(name, size: 17).foregroundStyle(TK.ink)
                            .frame(width: 32, height: 32)
                            .background(name == icon ? TKBoardColor.color(stored: color, id: "") : TK.surfaceMuted, in: .rect(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(name))
                    .accessibilityAddTraits(name == icon ? [.isSelected] : [])
                }
            }
        }
    }
}
