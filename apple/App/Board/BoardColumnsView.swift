import SwiftUI
import TaskeniKit

/// Board view: the lists side by side, one screen wide on a phone (the next one peeks in), snapping
/// list by list. Press and hold a card to drag it within a list or to another one; each list adds
/// tasks at its foot and can be renamed; a last column adds a list.
struct BoardColumnsView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize

    /// A phone shows one list with the next peeking in. Wider screens (iPad) use the web's
    /// 296pt lists, 16pt apart.
    private func columnWidth(_ available: CGFloat) -> CGFloat {
        guard hSize == .regular else { return min(max(available - 56, 260), 340) }
        return 296
    }

    private var gap: CGFloat { hSize == .regular ? 16 : 12 }
    /// 0 while the keyboard is up (the bar steps aside): the lists then run right down to it.

    var body: some View {
        GeometryReader { geo in
            let width = columnWidth(geo.size.width)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: gap) {
                    ForEach(store.lists) { list in
                        BoardColumn(list: list, store: store, width: width, maxHeight: geo.size.height - 20)
                    }
                    AddListColumn(store: store, width: width)
                }
                .scrollTargetLayout()
                .padding(.top, 4)
                // Short lists sit at the top, not in the middle.
                .frame(height: geo.size.height, alignment: .top)
            }
            // The side margin as content margins, so each list snaps into place with the page's
            // inset kept (as padding inside the snapping layout, lists after the first snapped
            // flush against the screen's edge).
            .contentMargins(.horizontal, hSize == .regular ? 32 : TK.pagePad, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }
}

private struct BoardColumn: View {
    let list: BoardDetail.List
    let store: BoardStore
    let width: CGFloat
    let maxHeight: CGFloat
    @State private var adding = false
    /// The cards' natural height: the list is that tall, up to the screen, then scrolls.
    @State private var cardsHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 48
    @State private var footerHeight: CGFloat = 48
    @State private var newTitle = ""
    @State private var renaming = false
    @State private var newName = ""
    @State private var targeted = false
    @State private var listMenu = false
    @FocusState private var addFocused: Bool

    var body: some View {
        let tasks = store.tasks(in: list.id)
        VStack(alignment: .leading, spacing: 0) {
            header(count: tasks.count)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            // The cards scroll; the composer (or "Add task") sits under them, outside the scroll
            // view. Inside the lazy stack it could be thrown away when the keyboard shrank the
            // list, taking the field's focus with it: the keyboard flickered and the page jumped.
            ScrollViewReader { proxy in
                ScrollView {
                    cards(tasks)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardsHeight = $0 }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                // Dragging the list down puts the keyboard away.
                .scrollDismissesKeyboard(.interactively)
                // A task just added shows at the foot of the list, above the composer.
                .onChange(of: tasks.count) { old, new in
                    if adding, new > old, let last = tasks.last { tkWithAnimation(TK.Motion.normal) { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            .frame(height: max(tasks.isEmpty && adding ? 0 : 60, min(cardsHeight, maxHeight - headerHeight - footerHeight)))
            addRow
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height + 8 } action: { footerHeight = $0 }
        }
        .padding(.vertical, 12)
        .contentShape(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
        // Dropping anywhere on the list but a card (its header, the gaps, an empty list) puts the
        // task at the end. Only the footer row used to take the drop.
        // This one keeps the older drop API: its `isTargeted` drives the list's highlight, and the
        // iOS 26 replacement can't follow a drag hovering over the list until iOS 27
        // (`onDropSessionUpdated`); the app still supports iOS 26.1.
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, store.tasks.contains(where: { $0.id == id && !$0.id.hasPrefix("pending-") }) else { return false }
            store.move(id, to: list.id, index: nil)
            return true
        } isTargeted: { targeted = $0 }
        .frame(width: width)
        .background(TK.sunken, in: RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
        // Dragging over a list: the web's hero wash with an ink hairline.
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).fill(TK.hero.opacity(0.55))
                    .overlay { RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).strokeBorder(TK.ink) }
                    .allowsHitTesting(false)
            }
        }
        .tkAnimation(TK.Motion.fast, value: targeted)
        // The composer has its own way out (the keyboard's ✓, Cancel): no floating hide button
        // over its right edge.
        .onChange(of: addFocused) { _, on in store.composingInList = on; TKComposerFocus.shared.on = on }
        .onDisappear { if addFocused { store.composingInList = false; TKComposerFocus.shared.on = false } }
        .tkSheet(isPresented: $listMenu, title: list.name) {
            VStack(spacing: 0) {
                TKMenuRow(icon: "plus", title: "Add a task") { listMenu = false; startAdding() }
                TKMenuRow(icon: "pencil", title: "Rename list") {
                    listMenu = false
                    newName = list.name
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { renaming = true }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)
        }
        .tkSheet(isPresented: $renaming, title: "Rename list") {
            TKNameForm(placeholder: "List name", action: "Rename", text: $newName) { store.renameList(list.id, to: newName) }
        }
    }

    private func cards(_ tasks: [BoardTask]) -> some View {
                LazyVStack(spacing: 8) {
                    ForEach(tasks) { task in
                        NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                            BoardCard(task: task, store: store)
                        }
                        .buttonStyle(.plain)
                        .tkZoomSource(task.key.isEmpty ? task.id : task.key)
                        .transition(.asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity), removal: .opacity))
                        .disabled(task.id.hasPrefix("pending-"))
                        // Press and hold: the card's actions, and lifting it to drag (the system
                        // offers both from one hold). Cards on the board had no actions at all,
                        // so moving one to another list on iPhone meant dragging through a 40pt
                        // sliver of the next list.
                        .contextMenu { cardMenu(task) }
                        .draggable(task.id) {
                            BoardCard(task: task, store: store, dragging: true).frame(width: width - 24)
                        }
                        // The iOS 26 drop (its action takes the drop session and returns nothing).
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first, store.tasks.contains(where: { $0.id == id && !$0.id.hasPrefix("pending-") }) else { return }
                            let siblings = store.tasks.filter { $0.listId == list.id && $0.id != id }.sorted { $0.order < $1.order }
                            guard id != task.id, let target = siblings.firstIndex(where: { $0.id == task.id }) else { return }
                            // The card takes the place of the one it's dropped on: before it when
                            // coming from above or another list, after it when coming from below
                            // within the list. Always "before" meant a card could never move down
                            // by one place: the drop did nothing.
                            let all = store.tasks.filter { $0.listId == list.id }.sorted { $0.order < $1.order }
                            let from = all.firstIndex { $0.id == id }
                            let to = all.firstIndex { $0.id == task.id }
                            let destination = (from != nil && to != nil && from! < to!) ? target + 1 : target
                            store.move(id, to: list.id, index: destination)
                        }
                    }
                    if tasks.isEmpty && !adding {
                        Text(store.filtersActive || !store.search.isEmpty ? "No matching tasks" : "No tasks yet")
                            .font(TK.Font.bodySm)
                            .foregroundStyle(TK.ink3)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 1)
                .padding(.bottom, 2)
    }

    /// The web's list header: ink dot, name, count (danger past the WIP limit), the completion tag,
    /// then add and the list's menu.
    private func header(count: Int) -> some View {
        let over = list.wipLimit.map { count > $0 } ?? false
        return HStack(spacing: 8) {
            Circle().fill(TK.accent).frame(width: 7, height: 7)
            Text(list.name)
                .font(TK.Font.secondaryMedium)
                .foregroundStyle(TK.ink)
                .lineLimit(1)
            Text(list.wipLimit.map { "\(count)/\($0)" } ?? "\(count)")
                .font(TK.Font.labelSm).monospacedDigit()
                .foregroundStyle(over ? TK.danger : TK.ink3)
            if list.id == store.completionListId {
                TKIcon("circle-check", size: 12)
                    .foregroundStyle(TK.info)
                    .padding(.horizontal, 4)
                    .frame(height: 18)
                    .background(TK.infoSubtle, in: RoundedRectangle(cornerRadius: TK.R.sm, style: .continuous))
                    .accessibilityLabel("Completes tasks moved here")
            }
            Spacer(minLength: 0)
            TKIconButton(icon: "plus", label: "Add a task to \(list.name)", variant: .subtle, size: .sm) { startAdding() }
                .frame(minWidth: 32, minHeight: 32)
            TKIconButton(icon: "ellipsis", label: "\(list.name) options", variant: .subtle, size: .sm) { listMenu = true }
                .frame(minWidth: 32, minHeight: 32)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.top, 0)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var addRow: some View {
        if adding {
            VStack(alignment: .leading, spacing: 8) {
                TextField("", text: $newTitle, prompt: Text("Task title").foregroundStyle(TK.placeholder), axis: .vertical)
                    .font(TK.Font.bodySm)
                    .foregroundStyle(TK.ink)
                    .lineLimit(2...4)
                    .focused($addFocused)
                    .accessibilityIdentifier("board.newTask")
                    // The field grows to several lines, so Return types a line break: treat it as
                    // "add", as the placeholder says.
                    .onChange(of: newTitle) { _, t in
                        if t.contains("\n") {
                            newTitle = t.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                            submit()
                        }
                    }
                    // Focus once the field exists: set in the same step that adds it, focus was lost
                    // and the keyboard didn't come up.
                    .onAppear { addFocused = true }
                    .submitLabel(.done)
                    .onSubmit(submit)
                HStack(spacing: 8) {
                    TKButton("Add task", variant: .primary, size: .sm, action: submit)
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                    TKButton("Cancel", variant: .subtle, size: .sm) { addFocused = false; tkWithAnimation(TK.Motion.normal) { adding = false }; newTitle = "" }
                }
            }
            .padding(12)
            .overlay { RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(TK.ink) }
            .tkShadow(.sm, fill: TK.surface, radius: TK.R.xl)
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
        } else {
            Button(action: startAdding) {
                HStack(spacing: 8) {
                    TKIcon("plus", size: 15)
                    Text("Add task").font(TK.Font.bodySm)
                }
                .foregroundStyle(TK.ink3)
                .padding(8)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(TKRowPressStyle(radius: TK.R.lg))
            .accessibilityLabel("Add task")
            .padding(.top, 0)
        }
    }

    @ViewBuilder private func cardMenu(_ task: BoardTask) -> some View {
        Button(task.done ? "Mark not done" : "Mark done", systemImage: task.done ? "circle" : "checkmark.circle") {
            store.setDone(task.id, !task.done)
        }
        Menu("Move to", systemImage: "arrow.right.square") {
            ForEach(store.lists.filter { $0.id != task.listId }) { l in
                Button(l.name) { store.move(task.id, to: l.id, index: nil) }
            }
        }
        let siblings = store.tasks(in: list.id)
        if let i = siblings.firstIndex(where: { $0.id == task.id }) {
            if i > 0 { Button("Move to top", systemImage: "arrow.up.to.line") { store.move(task.id, to: list.id, index: 0) } }
            if i < siblings.count - 1 { Button("Move to bottom", systemImage: "arrow.down.to.line") { store.move(task.id, to: list.id, index: nil) } }
        }
    }

    private func startAdding() {
        if adding { addFocused = true } else { tkWithAnimation(TK.Motion.normal) { adding = true } }
    }

    private func submit() {
        let text = newTitle
        newTitle = ""
        tkWithAnimation(.spring(response: 0.38, dampingFraction: 0.84)) { store.addTask(text, list: list.id) }
        addFocused = true
    }
}

private struct AddListColumn: View {
    let store: BoardStore
    let width: CGFloat
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        Button {
            name = ""
            naming = true
        } label: {
            HStack(spacing: 8) {
                TKIcon("plus", size: 15)
                Text("Add another list").font(TK.Font.bodySm)
            }
            .foregroundStyle(TK.ink2)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(width: min(260, width * 0.8), alignment: .leading)
            .background { RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
            .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
        .tkSheet(isPresented: $naming, title: "New list") {
            TKNameForm(placeholder: "List name", action: "Add list", text: $name) { store.addList(name) }
        }
    }
}
