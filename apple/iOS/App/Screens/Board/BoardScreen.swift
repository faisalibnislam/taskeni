import SwiftUI
import TaskeniKit

/// A board (generated/ScrBoard.jsx + controller.jsx `boardVM`): header, toolbar and its six views.
struct BoardScreen: View {
    let boardId: String
    let initialView: String?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        let s = engine.state
        if let b = s.boards[boardId], T.canSeeBoard(s, b, s.userId) {
            BoardContent(board: b, initialView: initialView).id(boardId)
        } else { BoardNoAccess(board: s.boards[boardId]) }
    }
}

/// A private board, or one that's gone (ScrNoAccess.jsx).
private struct BoardNoAccess: View {
    let board: Doc?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        let s = engine.state, known = board.map { !$0.bool("stub") } ?? false
        let owner = known ? s.users[board?.string("creatorId") ?? ""]?.str("name") ?? "the board creator" : s.workspace?.str("ownerId").flatMap { s.users[$0]?.str("name") }
        VStack(spacing: 16) {
            TKIcon("lock", size: 19, strokeWidth: 1.25).foregroundStyle(Color(light: 0x7D857F, dark: 0x7F8782)).frame(width: 44, height: 44).background(TK.surfaceMuted, in: .rect(cornerRadius: 7))
            VStack(spacing: 0) {
                Text(known ? "You don't have access to this board" : "This board no longer exists").tkFont(.h4).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                Text(known ? "\(board?.string("name") ?? "") is private. Only the members added to it can see its tasks, even workspace admins."
                     : "It may have been deleted. Ask a workspace admin if you think that is wrong.").tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.top, 4)
                if let owner { Text("Workspace owner: " + owner).tkFont(.meta).foregroundStyle(TK.textTertiary).padding(.top, 8) }
                TKButton("Back to all boards", icon: known ? "arrow-left" : nil) { router.go(.boards) }.padding(.top, 16)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24).padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct BoardContent: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var model: BoardModel
    @State private var controller: BoardDragController
    @State private var files = BoardFiles()
    @State private var position = ScrollPosition(edge: .top)
    @State private var headerHeight: CGFloat = 0
    @State private var atEnd = false
    @State private var keyboard: CGFloat = 0

    init(board: Doc, initialView: String?) {
        self.board = board
        let m = BoardModel(boardId: board.id, view: initialView)
        _model = State(initialValue: m)
        _controller = State(initialValue: BoardDragController(model: m))
    }

    var body: some View {
        let data = BoardData(board, engine.state, model), actions = BoardActions(model: model, engine: engine, router: router, toasts: toasts)
        let pad = TKSpace.pagePadX(width: width), compact = width < TKSize.compactMax, columns = model.view == "board"
        GeometryReader { geo in
            let total = geo.size.height + geo.safeAreaInsets.bottom
            // On a phone the header scrolls away and the lists then fill the screen, ending above the
            // floating bar (or the keyboard). Wider, the lists fill what the header leaves.
            let below = compact ? (keyboard > 0 ? keyboard - geo.safeAreaInsets.bottom + 12 : 80) : 16
            let region = compact ? max(240, total - geo.safeAreaInsets.bottom - below - 78) : max(320, total - headerHeight - geo.safeAreaInsets.bottom - 16)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        BoardHeader(data: data, model: model, files: files, width: width)
                        BoardToolbar(data: data, model: model, width: width - 2 * pad).padding(.top, 16).padding(.bottom, 12)
                    }
                    .padding(.top, 92).padding(.horizontal, pad)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    if columns && data.laneBy != "none" {
                        BoardSwimlanesView(data: data, actions: actions, height: region, pad: pad, pullDown: showHeader)
                    } else if columns {
                        BoardColumnsView(data: data, actions: actions, height: region, pad: pad, pageAtEnd: atEnd || !compact, pullDown: showHeader)
                    } else {
                        page(data, actions, compact).padding(.horizontal, pad).padding(.top, 4)
                    }
                }
                .padding(.bottom, columns ? below : compact ? 120 : 60)
                .frame(maxWidth: 1440 + 2 * pad, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollPosition($position)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .scrollDisabled(model.drag != nil)
            .onScrollGeometryChange(for: Bool.self) { g in
                g.contentOffset.y + g.containerSize.height >= g.contentSize.height + g.contentInsets.bottom - 4
            } action: { atEnd = $1 }
            .modifier(BoardKeyboardSpace(on: !columns))
            .gesture(BoardDragGesture(controller: controller))
            .overlay { BoardLift(model: model, data: data) }
            .overlay(alignment: .bottom) {
                if !live.isEmpty { BoardBulkBar(ids: live, model: model).padding(.horizontal, 16)
                    // Above the floating bar, and above a toast (its Undo) while one shows.
                    .padding(.bottom, (compact ? 76 : 24) + (toasts.items.isEmpty ? 0 : 64))
                    .animation(TKMotion.normal, value: toasts.items.isEmpty) }
            }
            // The composer sits at the end of a list: bring the lists up when it opens.
            .onChange(of: model.composer) { _, c in if c != nil && compact { withAnimation(TKMotion.normal) { position.scrollTo(edge: .bottom) } } }
            .onChange(of: model.addingList) { _, on in if on && compact { withAnimation(TKMotion.normal) { position.scrollTo(edge: .bottom) } } }
            .onChange(of: keyboard) { if model.composer != nil && compact { withAnimation(TKMotion.normal) { position.scrollTo(edge: .bottom) } } }
        }
        .environment(\.taskMenuHost, TaskMenuHost(pick: { model.picker = $0 }, confirm: { model.confirm = $0 }, changeList: model.openCompletion,
                                                  isSelected: model.selection.contains, toggleSelect: model.toggleSelect))
        .boardDialogs($model.dialog)
        .sheet(item: $model.picker) { TaskPicker(request: $0) }
        .tkConfirm($model.confirm)
        .boardFiles(files)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let screen = (note.object as? UIScreen)?.bounds.height ?? end.maxY
            withAnimation(.easeOut(duration: 0.25)) { keyboard = max(0, screen - end.minY) }
        }
        .onAppear {
            controller.drop = actions.drop
            controller.open = actions.open
            #if DEBUG
            if let name = UserDefaults.standard.string(forKey: "board-dialog"), model.dialog == nil { openForScreenshot(name) }
            #endif
            if model.view != "guide", BoardGuideText.shouldShow(board.str("guide"), seen: engine.state.prefs.doc("guideSeen"), board: board.id) { model.dialog = .guide(board.id) }
        }
    }

    #if DEBUG
    /// `-board-dialog labels` (Debug builds): the board opens with that dialog up, for screenshots.
    private func openForScreenshot(_ name: String) {
        let id = board.id, list = board.strings("listOrder").first ?? "", tasks = Engine.boardColumn(engine.state, list).map(\.id)
        let dialogs: [String: BoardDialog] = [
            "rename": .rename(id), "look": .look(id), "members": .members(id), "labels": .labels(id), "fields": .fields(id), "completion": .completion(id), "totals": .totals(id),
            "limit": .limit(list: list), "idle": .idle(list: list), "templates": .templates(id), "archived": .archived(id), "share": .share(id), "automations": .automations(id),
            "form": .form(id), "email": .email(id), "duplicate": .duplicate(id), "category": .category(id), "newcategory": .newCategory(board: id),
            "savefilter": .saveFilter(id, model.filters), "addtask": .addTask(id, day: T.todayISO()), "setdate": .setDate(task: tasks.first ?? ""), "series": .series(task: tasks.first ?? "", day: T.todayISO()),
        ]
        if let d = dialogs[name] { model.dialog = d }
        else if let k = TaskPickerRequest.Kind(rawValue: name) { model.picker = TaskPickerRequest(kind: k, ids: Array(tasks.prefix(1))) }
        else if name == "select" { model.selection = Array(tasks.prefix(2)) }
        else if name == "compose" { model.compose(list) }
    }
    #endif

    /// Picked tasks that still exist.
    private var live: [String] { model.selection.filter { engine.state.tasks[$0] != nil } }

    private func showHeader() { withAnimation(TKMotion.normal) { position.scrollTo(edge: .top) } }

    @ViewBuilder private func page(_ data: BoardData, _ actions: BoardActions, _ compact: Bool) -> some View {
        switch model.view {
        case "list": BoardListView(data: data, actions: actions)
        case "table": BoardTableView(data: data, actions: actions)
        case "calendar": BoardCalendarView(data: data, actions: actions, compact: compact)
        case "timeline": BoardTimelineView(data: data, actions: actions)
        default: BoardGuideView(data: data)
        }
    }
}

private struct BoardKeyboardSpace: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { if on { content.modifier(KeyboardSpace()) } else { content } }
}

/// Actions on the picked tasks (GlobalLayer.jsx `BulkBar`). Every one is a single change with Undo.
struct BoardBulkBar: View {
    let ids: [String]
    let model: BoardModel
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts

    var body: some View {
        FlowRow(spacing: 6) {
            Text("\(ids.count) selected").tkFont(.control(13)).padding(.leading, 4).padding(.trailing, 8).fixedSize()
            button("Move", "arrow-right") { pick(.move) }
            if Engine.canPlace(engine.state) { button("Also show on…", "copy-plus") { pick(.place) } }
            button("Assign", "users") { pick(.assign) }
            button("Labels", "tag") { pick(.labels) }
            button("Priority", "flag") { pick(.priority) }
            button("Due", "calendar") { pick(.due) }
            button("Done", "circle-check") { engine.bulkSetDone(ids, toasts: toasts) }
            button("Archive", "folder") { engine.bulkArchive(ids, toasts: toasts); model.selection = [] }
            button("Delete", "trash") { engine.bulkTrash(ids, toasts: toasts); model.selection = [] }
            button("Clear", "x") { model.selection = [] }
        }
        .foregroundStyle(TK.textInverse)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background { RoundedRectangle(cornerRadius: 8).fill(TK.surfaceInverse).tkShadow(.popover) }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
        .accessibilityElement(children: .contain).accessibilityLabel(Text("\(ids.count) tasks selected"))
    }

    private func pick(_ k: TaskPickerRequest.Kind) { model.picker = TaskPickerRequest(kind: k, ids: ids) }

    private func button(_ label: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 8) { TKIcon(icon, size: 15); Text(label).lineLimit(1) }.tkFont(.label).padding(.horizontal, 12).frame(minHeight: 32).contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop(40)
    }
}
