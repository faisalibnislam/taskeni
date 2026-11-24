import SwiftUI
import TaskeniKit

/// The Board view: the board's lists as columns side by side, scrolling sideways. On iPhone a
/// column fills most of the screen with the next one peeking, and the scroll settles on a
/// column; on iPad several fit. Cards drag between and within lists; each column has its own
/// composer after its last card.
struct BoardColumnsView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var renaming: BoardDetail.List?
    @State private var renameText = ""
    @State private var addingList = false
    @State private var newListName = ""

    private var regular: Bool { hSize == .regular }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: regular ? 16 : 10) {
                ForEach(Array(store.lists.enumerated()), id: \.element.id) { index, list in
                    BoardColumn(list: list, index: index, store: store) {
                        renameText = list.name
                        renaming = list
                    }
                    .containerRelativeFrame(.horizontal) { width, _ in columnWidth(width) }
                }
                addListColumn
                    .containerRelativeFrame(.horizontal) { width, _ in columnWidth(width) }
            }
            .scrollTargetLayout()
            .padding(.vertical, 8)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, regular ? 24 : Metrics.pageMargin, for: .scrollContent)
        .alert("Rename List", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("List name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { if let l = renaming { store.renameList(l.id, to: renameText) } }
        }
        .alert("New List", isPresented: $addingList) {
            TextField("List name", text: $newListName)
            Button("Cancel", role: .cancel) {}
            Button("Add List") { store.addList(newListName) }
        }
    }

    private func columnWidth(_ available: CGFloat) -> CGFloat {
        if regular {
            return typeSize.isAccessibilitySize ? min(available - 64, 440) : 300
        }
        return typeSize.isAccessibilitySize ? available - 40 : min(max(available - 56, 260), 340)
    }

    private var addListColumn: some View {
        Button {
            newListName = ""
            addingList = true
        } label: {
            Label("Add List", lucide: "plus")
                .font(.body.weight(.medium))
                .foregroundStyle(Palette.secondary)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Palette.separator, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                }
                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 22, style: .continuous))
                .hoverEffect(.highlight)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("board.addList")
    }
}

/// One list as a column: its header, its cards, and the composer after the last card.
private struct BoardColumn: View {
    let list: BoardDetail.List
    let index: Int
    let store: BoardStore
    let rename: () -> Void
    @State private var adding = false
    @State private var draft = ""
    @State private var targeted = false
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        let tasks = store.tasks(in: list.id)
        VStack(spacing: 0) {
            header(tasks)
            ScrollViewReader { proxy in
                ScrollView {
                    // Add Task (or the composer) follows the last card, so it sits where the next
                    // card will go instead of at the bottom of a tall, mostly empty column.
                    VStack(spacing: 0) {
                        LazyVStack(spacing: 8) {
                            ForEach(tasks) { task in
                                card(task)
                            }
                            if tasks.isEmpty, !adding {
                                Text(store.filtersActive || !store.search.isEmpty ? "No matching tasks" : "No tasks yet")
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.tertiary)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .background { shape.inset(by: 0).strokeBorder(Palette.separator, style: StrokeStyle(lineWidth: 1, dash: [5, 4])) }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                        footer
                        Color.clear.frame(height: 1).id("end")
                    }
                }
                .scrollIndicators(.never)
                .onChange(of: tasks.count) { old, new in
                    if new > old, adding { Motion.perform(Motion.move) { proxy.scrollTo("end", anchor: .bottom) } }
                }
                .onChange(of: adding) { _, on in
                    if on { Motion.perform(Motion.move) { proxy.scrollTo("end", anchor: .bottom) } }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(targeted ? Palette.highlightFill : Palette.sunken, in: shape)
        .overlay { if targeted { shape.strokeBorder(Palette.highlight, lineWidth: 2) } }
        .containerShape(shape)
        .motion(Motion.snappy, value: targeted)
        // Dropped on the column (header, gaps, empty space): to the end of this list.
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first else { return false }
            store.move(id, to: list.id, index: nil)
            return true
        } isTargeted: { targeted = $0 }
        .onChange(of: focused) { _, on in store.composingInList = on }
    }

    // MARK: header

    private func header(_ tasks: [BoardTask]) -> some View {
        let count = tasks.count
        let over = list.wipLimit.map { count > $0 } ?? false
        let name = Text(list.name)
            .font(.headline)
            .foregroundStyle(Palette.ink)
        let controls = HStack(spacing: 8) {
            Circle().fill(Palette.list(index)).frame(width: 10, height: 10).accessibilityHidden(true)
            if !typeSize.isAccessibilitySize { name.lineLimit(2) }
            Text(list.wipLimit.map { "\(count)/\($0)" } ?? "\(count)")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(over ? Palette.danger : Palette.secondary)
            if list.id == store.completionListId {
                Icon("circle-check", size: 16, relativeTo: .subheadline, label: String(localized: "Completes tasks moved here"))
                    .foregroundStyle(Palette.success)
            }
            Spacer(minLength: 0)
            Button { startAdding() } label: {
                Image(lucide: "plus", size: 20)
                    .frame(width: Metrics.touch, height: Metrics.touch)
                    .contentShape(Rectangle())
                    .contentShape(.hoverEffect, Circle())
                    .hoverEffect(.highlight)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.secondary)
            .accessibilityLabel(String(localized: "Add a task to \(list.name)"))
            Menu {
                Button { startAdding() } label: { Label("Add Task", lucide: "plus") }
                Button(action: rename) { Label("Rename List…", lucide: "pencil") }
            } label: {
                Image(lucide: "ellipsis", size: 20)
                    .frame(width: Metrics.touch, height: Metrics.touch)
                    .contentShape(Rectangle())
                    .contentShape(.hoverEffect, Circle())
                    .hoverEffect(.highlight)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.secondary)
            .accessibilityLabel(String(localized: "\(list.name) options"))
        }
        // At accessibility sizes the name gets its own line above the controls.
        return VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize { name.padding(.top, 8) }
            controls
        }
        .padding(.leading, 14)
        .padding(.trailing, 2)
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "\(list.name), \(count) tasks"))
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: cards

    private func card(_ task: BoardTask) -> some View {
        NavigationLink(value: task.boardRoute) {
            BoardCard(task: task, store: store)
        }
        .buttonStyle(BoardCardPressStyle())
        .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 16, style: .continuous))
        .hoverEffect(.lift)
        .disabled(task.isBoardPending)
        .accessibilityIdentifier("board.card.\(task.id)")
        .boardTaskAccessibilityActions(task, store: store)
        .contextMenu { BoardTaskMenu(task: task, store: store, reorder: true) }
        .draggable(BoardDrag.begin(task.id)) {
            BoardCard(task: task, store: store)
                .frame(width: 260)
                .rotationEffect(.degrees(-1.5))
        }
        // Dropped on a card: take its place (before it, or after it when coming from above in
        // the same list, so a card can move down by one).
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, id != task.id, !id.hasPrefix("pending-") else { return }
            let all = store.tasks.filter { $0.listId == list.id }.sorted { $0.order < $1.order }
            let siblings = all.filter { $0.id != id }
            guard let target = siblings.firstIndex(where: { $0.id == task.id }) else { return }
            let from = all.firstIndex { $0.id == id }
            let to = all.firstIndex { $0.id == task.id }
            let destination = if let from, let to, from < to { target + 1 } else { target }
            store.move(id, to: list.id, index: destination)
        }
    }

    // MARK: composer

    @ViewBuilder private var footer: some View {
        if adding {
            BoardComposer(placeholder: String(localized: "Task name"), text: $draft, focus: $focused) { title in
                store.addTask(title, list: list.id)
            } cancel: {
                draft = ""
                focused = false
                Motion.perform { adding = false }
            }
            .padding(8)
            .onChange(of: focused) { _, on in
                if !on, draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { Motion.perform { adding = false } }
            }
        } else {
            Button { startAdding() } label: {
                Label("Add Task", lucide: "plus")
                    .font(.body)
                    .foregroundStyle(Palette.secondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.touch, alignment: .leading)
                    .padding(.horizontal, 14)
                    .contentShape(Rectangle())
                    .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .hoverEffect(.highlight)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 4)
            .accessibilityLabel(String(localized: "Add a task to \(list.name)"))
            .accessibilityIdentifier("board.column.add.\(list.id)")
        }
    }

    private func startAdding() {
        Motion.perform { adding = true }
        focused = true
    }
}

/// A card presses down a little, like system cells highlight: in on touch-down, eased back out on
/// release (no bounce; nothing was thrown).
private struct BoardCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? Motion.pressScale : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(Motion.press(configuration.isPressed), value: configuration.isPressed)
    }
}

/// The card being dragged, recorded when the drag starts (`.draggable` evaluates its payload
/// then). A card's payload is its id as plain text, so the window's "drop text to add a task"
/// target ignores this one: a card dropped outside a column doesn't become a new task named
/// after its id.
@MainActor
enum BoardDrag {
    private(set) static var activeID: String?

    static func begin(_ id: String) -> String {
        activeID = id
        return id
    }

    /// Whether this dropped text is the card being dragged (and forget it either way).
    static func isCard(_ text: String) -> Bool {
        defer { activeID = nil }
        return text == activeID
    }
}
