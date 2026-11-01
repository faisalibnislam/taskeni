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
    /// The keyboard's top edge on screen (infinity when it's down).
    @State private var keyboardTop = CGFloat.infinity

    var body: some View {
        GeometryReader { geo in
            let width = columnWidth(geo.size.width)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: gap) {
                    ForEach(store.lists) { list in
                        BoardColumn(list: list, store: store, width: width, maxHeight: geo.size.height - 20, keyboardTop: keyboardTop)
                    }
                    AddListColumn(store: store, width: width)
                }
                .scrollTargetLayout()
                .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
                .padding(.top, 4)
                // Short lists sit at the top, not in the middle.
                .frame(height: geo.size.height, alignment: .top)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
        // The lists run on under the keyboard, as they do under the floating bar, instead of
        // being cut off above it (which left a strip of page between them and the keyboard).
        // Each list makes room for the keyboard inside itself (`keyboardTop`).
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboardTop = frame.minY
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardTop = .infinity }
    }
}

private struct BoardColumn: View {
    let list: BoardDetail.List
    let store: BoardStore
    let width: CGFloat
    let maxHeight: CGFloat
    let keyboardTop: CGFloat
    /// Where the list's scrolling part ends on screen, to know how much of it the keyboard covers.
    @State private var scrollBottom: CGFloat = 0
    @State private var adding = false
    /// The cards' natural height: the list is that tall, up to the screen, then scrolls.
    @State private var cardsHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 48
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
            ScrollViewReader { proxy in
                ScrollView {
                    cards(tasks)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardsHeight = $0 }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                // Room under the cards for the part of the list the keyboard covers, so the composer
                // can scroll clear of it.
                .contentMargins(.bottom, max(0, scrollBottom - keyboardTop + 12), for: .scrollContent)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { scrollBottom = $0 }
                // Dragging the list down puts the keyboard away.
                .scrollDismissesKeyboard(.interactively)
                // The system only scrolls the text field above the keyboard; bring the whole
                // composer up so Add task and Cancel are in sight, also after each task added.
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                    if addFocused { showComposer(proxy) }
                }
                .onChange(of: tasks.count) { _, _ in if adding { showComposer(proxy) } }
                // Opened from the list's + at the top of a long list: bring the composer into view.
                .onChange(of: adding) { _, open in if open { showComposer(proxy) } }
            }
            .frame(height: max(60, min(cardsHeight, maxHeight - headerHeight)))
            // Dropping on the list (not on a card) puts the task at the end.
            .dropDestination(for: String.self) { ids, _ in
                guard let id = ids.first else { return false }
                store.move(id, to: list.id, index: nil)
                return true
            } isTargeted: { targeted = $0 }
        }
        .padding(.vertical, 10)
        .frame(width: width)
        .background(TK.sunken, in: RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
        // Dragging over a list: the web's hero wash with an ink hairline.
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).fill(TK.hero.opacity(0.55))
                    .overlay(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).strokeBorder(TK.ink))
                    .allowsHitTesting(false)
            }
        }
        .tkAnimation(TK.Motion.fast, value: targeted)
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
                    ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                        NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                            BoardCard(task: task, store: store)
                        }
                        .buttonStyle(.plain)
                        .disabled(task.id.hasPrefix("pending-"))
                        .draggable(task.id) {
                            BoardCard(task: task, store: store).frame(width: width - 24)
                        }
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first else { return false }
                            store.move(id, to: list.id, index: index)
                            return true
                        }
                    }
                    if tasks.isEmpty && !adding {
                        Text(store.filtersActive || !store.search.isEmpty ? "No matching tasks" : "No tasks yet")
                            .font(TK.Font.bodySm)
                            .foregroundStyle(TK.ink3)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    }
                    addRow
                }
                .padding(.horizontal, 10)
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
                    .padding(.horizontal, 5)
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
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var addRow: some View {
        if adding {
            VStack(alignment: .leading, spacing: 8) {
                TextField("", text: $newTitle, prompt: Text("Task title, then press Return").foregroundStyle(TK.placeholder), axis: .vertical)
                    .font(TK.Font.bodySm)
                    .foregroundStyle(TK.ink)
                    .lineLimit(2...4)
                    .focused($addFocused)
                    // Focus once the field exists: set in the same step that adds it, focus was lost
                    // and the keyboard didn't come up.
                    .onAppear { addFocused = true }
                    .submitLabel(.done)
                    .onSubmit(submit)
                HStack(spacing: 8) {
                    TKButton("Add task", variant: .primary, size: .sm, action: submit)
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                    TKButton("Cancel", variant: .subtle, size: .sm) { adding = false; newTitle = "" }
                }
            }
            .padding(10)
            .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(TK.ink))
            .tkShadow(.sm, fill: TK.surface, radius: TK.R.xl)
            .id(Self.composer)
        } else {
            Button(action: startAdding) {
                HStack(spacing: 6) {
                    TKIcon("plus", size: 15)
                    Text("Add task").font(TK.Font.bodySm)
                }
                .foregroundStyle(TK.ink3)
                .padding(8)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(TKRowPressStyle(radius: TK.R.lg))
            .padding(.top, 0)
        }
    }

    private static let composer = "composer"

    private func showComposer(_ proxy: ScrollViewProxy) {
        tkWithAnimation(TK.Motion.normal) { proxy.scrollTo(Self.composer, anchor: .bottom) }
    }

    private func startAdding() {
        if adding { addFocused = true } else { adding = true }
    }

    private func submit() {
        let text = newTitle
        newTitle = ""
        store.addTask(text, list: list.id)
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
            HStack(spacing: 7) {
                TKIcon("plus", size: 15)
                Text("Add another list").font(TK.Font.bodySm)
            }
            .foregroundStyle(TK.ink2)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(width: min(260, width * 0.8), alignment: .leading)
            .background(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).strokeBorder(TK.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
        .tkSheet(isPresented: $naming, title: "New list") {
            TKNameForm(placeholder: "List name", action: "Add list", text: $name) { store.addList(name) }
        }
    }
}
