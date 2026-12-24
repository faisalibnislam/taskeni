import SwiftUI
import TaskeniKit

/// What cards and rows do on a board, passed down to every view.
@MainActor
struct BoardActions {
    let model: BoardModel
    let engine: Engine
    let router: Router
    let toasts: Toasts

    /// Opens the task; while tasks are picked for the bulk bar, a tap picks instead.
    func open(_ id: String) { if model.selection.isEmpty { router.go(.task(id)) } else { model.menus.toggle(id) } }
    func toggle(_ id: String) { engine.toggleDone(id, toasts: toasts, changeList: model.menus.openCompletion) }

    /// A lifted card or list was let go (`dragEnd`).
    func drop(_ d: BoardDrag) {
        if !d.isTask { if let to = d.list { engine.dropList(d.id, before: to, toasts: toasts) }; return }
        if let day = d.date {
            guard let t = engine.state.tasks[d.id] else { return }
            if engine.repeats(t) { model.dialog = .series(task: d.id, day: day) } else { engine.reschedule(d.id, to: day, toasts: toasts) }
            return
        }
        guard let list = d.list else { return }
        if let lane = d.lane {
            let cell = (model.drops.order[.list(list, lane: lane)] ?? []).filter { $0 != d.id }
            engine.moveTask(d.id, to: list, lane: lane, cell: cell, at: d.index, toasts: toasts, changeList: model.menus.openCompletion)
        } else { engine.moveTask(d.id, to: list, index: columnIndex(d, list), toasts: toasts, changeList: model.menus.openCompletion) }
    }

    /// With filters on, the spot among the cards shown becomes the spot in the whole list.
    private func columnIndex(_ d: BoardDrag, _ list: String) -> Int? {
        let shown = (model.drops.order[.list(list, lane: nil)] ?? []).filter { $0 != d.id }
        let all = Engine.boardColumn(engine.state, list).map(\.id).filter { $0 != d.id }
        return d.index.map { shown.count == all.count ? $0 : BoardLanes.columnIndex(cell: shown, siblings: all, at: $0) }
    }

    /// Adds what's typed and keeps the composer open for the next one.
    func addComposed(board: Doc, laneBy: String) {
        let title = model.composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let c = model.composer, !title.isEmpty else { model.stopComposing(); return }
        var extra: Doc = [:]
        if let lane = c.lane { extra = BoardLanes.change([:], by: laneBy, to: lane, board) ?? [:] }
        engine.addTask(board: board.id, list: c.list, title: title, extra: extra)
        // The card shows right above; a toast would cover the field the next one is typed in.
        AccessibilityNotification.Announcement("Task added").post()
        model.composerText = ""
    }
}

/// A card in a column or lane cell: the card, or the gap it would drop into.
struct BoardCardSlot: View {
    let task: Doc
    let data: BoardData
    let actions: BoardActions
    var lane: String?

    var body: some View {
        let m = actions.model, id = task.id
        if let d = m.drag, d.isTask, d.id == id, d.date == nil {
            Text(task.string("title")).tkFont(.bodySm).foregroundStyle(TK.textTertiary).opacity(0.5)
                .padding(12).frame(maxWidth: .infinity, minHeight: d.size.height, alignment: .topLeading)
                .background(TK.surfaceMuted, in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { m.drops.slot = $0 }
                .onDisappear { m.drops.slot = nil }
                .accessibilityHidden(true)
        } else {
            BoardCardView(card: BoardCard(task, data), selected: m.selection.contains(id), onVote: { actions.engine.toggleVote(id) },
                          onOpen: { actions.open(id) }, onToggle: { actions.toggle(id) }) { TaskMenu(task: task, selects: true) }
                .boardDraggable((lane ?? "") + id, m.drops, id: id, list: task.string("listId"), lane: lane)
        }
    }
}

/// The column and lane composer: Return adds and stays open for the next one, Cancel closes.
struct BoardComposer: View {
    let model: BoardModel
    let add: () -> Void
    @State private var focused = false

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
            BoardTitleField(text: $model.composerText, focused: $focused, submit: submit)
                .overlay(alignment: .topLeading) {
                    if model.composerText.isEmpty {
                        Text("Task title, then press Enter").tkFont(TKType.body.with(size: 16)).foregroundStyle(TK.textPlaceholder).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .frame(minHeight: 46, alignment: .top)
                .padding(.vertical, 12).modifier(TKFieldBox(focused: focused, radius: 6, padX: 12))
            HStack(spacing: 8) {
                TKButton("Add task", variant: .primary, size: .sm, action: submit)
                TKButton("Cancel", variant: .subtle, size: .sm) { model.stopComposing() }
            }
        }
        .padding(12)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.accent, lineWidth: 1))
    }

    private func submit() { if !model.composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { add() } }
}

/// A growing text field whose Return key submits and keeps the keyboard up (SwiftUI's lets go of it).
private struct BoardTitleField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let submit: () -> Void

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: BoardTitleField
        init(_ p: BoardTitleField) { parent = p }

        func textView(_ v: UITextView, shouldChangeTextIn range: NSRange, replacementText new: String) -> Bool {
            if new == "\n" { parent.submit(); return false }
            // Pasted lines become one title.
            guard new.contains(where: \.isNewline), let r = Range(range, in: v.text) else { return true }
            v.text.replaceSubrange(r, with: new.split(whereSeparator: \.isNewline).joined(separator: " "))
            textViewDidChange(v)
            return false
        }

        func textViewDidChange(_ v: UITextView) { parent.text = v.text }
        func textViewDidBeginEditing(_ v: UITextView) { parent.focused = true }
        func textViewDidEndEditing(_ v: UITextView) { parent.focused = false }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.delegate = context.coordinator
        v.isScrollEnabled = false
        v.backgroundColor = .clear
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(name: "Geist-Regular", size: 16) ?? .systemFont(ofSize: 16))
        v.adjustsFontForContentSizeCategory = true
        v.textColor = UIColor(TK.textPrimary)
        v.tintColor = UIColor(TK.textPrimary)
        v.returnKeyType = .done
        v.accessibilityLabel = "Task title"
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        DispatchQueue.main.async { v.becomeFirstResponder() }
        return v
    }

    func updateUIView(_ v: UITextView, context: Context) {
        context.coordinator.parent = self
        if v.text != text { v.text = text }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let w = proposal.width, w.isFinite, w > 0 else { return nil }
        return CGSize(width: w, height: uiView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height)
    }
}

/// The Board view: the lists side by side, each as tall as its cards up to the space there is, then
/// scrolling inside (ScrBoard.jsx).
struct BoardColumnsView: View {
    let data: BoardData
    let actions: BoardActions
    let height: CGFloat
    let pad: CGFloat
    /// The page is scrolled to its end, so a list may take the swipe.
    let pageAtEnd: Bool
    /// A list pulled down past its top brings the page's header back.
    let pullDown: () -> Void
    @State private var newList = ""

    var body: some View {
        let m = actions.model
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: TKSpace.gapBoardColumn) {
                    ForEach(data.columns) { c in
                        BoardColumnView(column: c, data: data, actions: actions, maxHeight: height - 4, scrolls: pageAtEnd, pullDown: pullDown)
                            .frame(width: TKSize.boardColumn).id(c.id)
                    }
                    addList(m).frame(width: 260).id("addlist")
                }
                .padding(.top, 4)
                .frame(minHeight: height, alignment: .top)
            }
            .contentMargins(.horizontal, pad, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollDisabled(m.drag != nil)
            .onChange(of: m.composer?.list) { _, l in if let l { withAnimation(TKMotion.normal) { proxy.scrollTo(l, anchor: .center) } } }
            .onChange(of: m.addingList) { _, on in if on { withAnimation(TKMotion.normal) { proxy.scrollTo("addlist", anchor: .center) } } }
        }
        .frame(height: height, alignment: .top)
    }

    @ViewBuilder private func addList(_ m: BoardModel) -> some View {
        if m.addingList {
            VStack(alignment: .leading, spacing: 8) {
                TKInput(nil, placeholder: "List name", text: $newList, size: .md) { save(m) }.modifier(BoardAutoFocus())
                HStack(spacing: 8) {
                    TKButton("Add list", variant: .primary, size: .sm) { save(m) }
                    TKButton("Cancel", variant: .subtle, size: .sm) { m.addingList = false }
                }
            }
            .padding(12).background(TK.surfaceSunken, in: .rect(cornerRadius: 7))
        } else {
            Button { newList = ""; m.addingList = true } label: {
                HStack(spacing: 8) { TKIcon("plus", size: 15); Text("Add another list") }
                    .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                    .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private func save(_ m: BoardModel) {
        let n = newList.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { actions.engine.addList(board: data.board.id, name: n) }
        m.addingList = false
        newList = ""
    }
}

/// The list name, count, total and completion mark, shared by columns and swimlane headers.
struct BoardListTitle: View {
    let column: BoardData.Column
    var onRename: (() -> Void)?

    var body: some View {
        Circle().fill(TK.accent).frame(width: 7, height: 7).accessibilityHidden(true)
        Group {
            if let onRename {
                Button(action: onRename) { name }.buttonStyle(.plain).tkHitSlop(36).accessibilityHint(Text("Rename list"))
            } else { name }
        }
        .accessibilityAddTraits(.isHeader)
        Text(column.count).tkFont(.labelSm).foregroundStyle(column.overLimit ? TK.textDanger : TK.textTertiary).fixedSize().accessibilityLabel(Text(column.countHint))
        if let s = column.sum { BoardSumLabel(total: s) }
        if column.isCompletion {
            TKIcon("circle-check", size: 12).foregroundStyle(TKTint.green.fg).padding(.horizontal, 6).frame(height: 18)
                .background(TKTint.green.bg, in: .rect(cornerRadius: 3))
                .accessibilityElement().accessibilityLabel(Text("Completes tasks moved here"))
        }
    }

    private var name: some View { Text(column.name).tkFont(.control(13)).foregroundStyle(TK.textPrimary).lineLimit(1) }
}

struct BoardSumLabel: View {
    let total: BoardNumbers.ListTotal

    var body: some View {
        HStack(spacing: 2) { TKIcon("sigma", size: 12).foregroundStyle(TK.textTertiary); Text(total.text).monospacedDigit() }
            .tkFont(.labelSm).foregroundStyle(TK.textSecondary).fixedSize()
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(total.tip))
    }
}

/// A list's "…" menu.
struct BoardListMenu: View {
    let column: BoardData.Column
    let data: BoardData
    let actions: BoardActions

    var body: some View {
        let l = column.list, m = actions.model, order = data.board.strings("listOrder"), i = order.firstIndex(of: l.id) ?? 0
        let idle = l.int("staleDays").flatMap { $0 > 0 ? "Flag idle tasks: " + boardPlural($0, "day") : nil } ?? "Flag idle tasks"
        Menu {
            BoardMenuButton("Rename list", "pencil") { m.editingList = l.id }
            BoardMenuButton("Add task", "plus") { m.compose(l.id) }
            BoardMenuButton(column.limit.map { "Task limit: \($0)" } ?? "Set a task limit", "sliders-horizontal") { m.dialog = .limit(list: l.id) }
            BoardMenuButton(idle, "clock") { m.dialog = .idle(list: l.id) }
            BoardMenuButton(column.sum.map { "List totals: " + $0.label } ?? "Show list totals", "sigma") { m.dialog = .totals(data.board.id) }
            Section {
                BoardMenuButton("Move list left", "chevron-left") { withAnimation(TKMotion.normal) { actions.engine.moveList(l.id, by: -1) } }.disabled(i == 0)
                BoardMenuButton("Move list right", "chevron-right") { withAnimation(TKMotion.normal) { actions.engine.moveList(l.id, by: 1) } }.disabled(i >= order.count - 1)
            }
            Section {
                BoardMenuButton(column.isCompletion ? "Completion list (current)" : "Set as completion list", "circle-check") {
                    actions.engine.patchBoard(data.board.id, ["completionListId": .string(l.id)])
                    actions.toasts.push(Toast(tone: .success, title: "Completion list set to " + column.name))
                }
                .disabled(column.isCompletion)
            }
            Section { BoardMenuButton("Archive list", "folder", role: .destructive) { actions.engine.archiveList(l.id, toasts: actions.toasts) }.disabled(order.count <= 1) }
        } label: { BoardIconLabel(icon: "ellipsis") }
        .boardMenuSlop()
        .accessibilityLabel(Text("List options for " + column.name))
    }
}

/// One list of the Board view.
struct BoardColumnView: View {
    let column: BoardData.Column
    let data: BoardData
    let actions: BoardActions
    let maxHeight: CGFloat
    let scrolls: Bool
    let pullDown: () -> Void
    @State private var name = ""
    @State private var chrome: CGFloat = 44
    @State private var content: CGFloat = 0
    @State private var cutTop = false
    @State private var cutBottom = false

    var body: some View {
        let m = actions.model, id = column.id, composing = m.composer == .init(list: id, lane: nil)
        let zone = BoardDrops.Zone.list(id, lane: nil)
        let _ = m.drops.note(zone, column.cards.map(\.id))
        let over = m.drag.map { $0.isTask && $0.date == nil && $0.list == id } ?? false
        let listTarget = m.drag.map { !$0.isTask && $0.list == id && $0.id != id } ?? false
        // A long list is built as it scrolls, and always fills the height.
        let long = column.cards.count > 30, room = max(0, maxHeight - chrome - 68)
        VStack(spacing: 0) {
            header(m).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chrome = $0 }
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    Group {
                        if long { LazyVStack(spacing: TKSpace.gapBoardCard) { cards(composing) } }
                        else { VStack(spacing: TKSpace.gapBoardCard) { cards(composing) } }
                    }
                    .padding(.horizontal, 12).padding(.top, m.selection.isEmpty ? 1 : 8).padding(.bottom, 2)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { content = $0 }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .scrollDisabled(!scrolls || m.drag != nil)
                .onScrollGeometryChange(for: [Bool].self) { g in
                    let y = g.contentOffset.y + g.contentInsets.top
                    return [y > 1, y < g.contentSize.height - g.containerSize.height - 1, y < -44]
                } action: { _, v in
                    cutTop = v[0]; cutBottom = v[1]
                    if v[2] { pullDown() }
                }
                .onChange(of: composing) { _, on in
                    if on { Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation { proxy.scrollTo("composer", anchor: .bottom) } } }
                }
                .onChange(of: column.cards.count) { if composing { withAnimation { proxy.scrollTo("composer", anchor: .bottom) } } }
            }
            // As tall as its cards, up to what the board has room for.
            .frame(height: long ? room : min(content, room))
            .overlay(alignment: .top) { if cutTop { cutLine } }
            .overlay(alignment: .bottom) { if cutBottom { cutLine } }
            .padding(.horizontal, -12)
            Button { m.compose(id) } label: {
                HStack(spacing: 8) { TKIcon("plus", size: 15); Text("Add task") }
                    .tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(8)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).padding(.top, 8)
        }
        .padding(12)
        .background { if over { BoardDropGlow(radius: 7) } }
        .background(TK.column, in: .rect(cornerRadius: 7))
        .overlay(alignment: .leading) { if listTarget { Capsule().fill(TK.accent).frame(width: 3).padding(.vertical, 6).offset(x: -9) } }
        .opacity(m.drag.map { !$0.isTask && $0.id == id } ?? false ? 0.5 : 1)
        .boardZone(zone, m.drops)
        .accessibilityElement(children: .contain)
    }

    private var cutLine: some View { Rectangle().fill(TK.borderDefault).opacity(0.5).frame(height: 1) }

    private func header(_ m: BoardModel) -> some View {
        HStack(spacing: 8) {
            TKIcon("grip-vertical", size: 14).foregroundStyle(Color(light: 0x98A19B, dark: 0x5E6662))
                .padding(12).contentShape(.rect)
                .boardDraggable("grip:" + column.id, m.drops, id: column.id, isTask: false, list: column.id)
                .padding(-12)
                .accessibilityHidden(true)
            if m.editingList == column.id {
                Circle().fill(TK.accent).frame(width: 7, height: 7)
                TKInput(nil, placeholder: "List name", text: $name, size: .md, onSubmit: saveName).modifier(BoardAutoFocus()).onAppear { name = column.name }
                TKIconButton("check", label: "Save list name", variant: .primary, size: .sm, action: saveName)
                TKIconButton("x", label: "Cancel", size: .sm) { m.editingList = nil }
            } else {
                BoardListTitle(column: column) { m.editingList = column.id }
                Spacer(minLength: 0)
                TKIconButton("plus", label: "Add task to " + column.name, size: .sm) { m.compose(column.id) }
                BoardListMenu(column: column, data: data, actions: actions)
            }
        }
        .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 12)
    }

    @ViewBuilder private func cards(_ composing: Bool) -> some View {
        if column.cards.isEmpty && !composing { BoardDashedNote(text: column.emptyText, padY: 16) }
        ForEach(column.cards, id: \.id) { BoardCardSlot(task: $0, data: data, actions: actions) }
        if composing {
            BoardComposer(model: actions.model) { actions.addComposed(board: data.board, laneBy: data.laneBy) }.id("composer")
        }
    }

    private func saveName() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty && n != column.name { actions.engine.renameList(column.id, n) }
        actions.model.editingList = nil
    }
}

/// The wash over a list that would take the lifted card.
struct BoardDropGlow: View {
    let radius: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: radius).fill(TK.hero).strokeBorder(TK.accent, lineWidth: 1).opacity(0.55).allowsHitTesting(false)
    }
}

/// Puts the cursor in a field that just appeared, once a menu that opened it has gone (`autoFocus`).
struct BoardAutoFocus: ViewModifier {
    @FocusState private var on: Bool

    func body(content: Content) -> some View {
        content.focused($on).task {
            try? await Task.sleep(for: .milliseconds(350))
            on = true
        }
    }
}
