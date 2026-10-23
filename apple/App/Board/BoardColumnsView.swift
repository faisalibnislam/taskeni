import SwiftUI
import TaskeniKit

/// Board view: the lists side by side, one screen wide on a phone (the next one peeks in), snapping
/// list by list. Press and hold a card to drag it within a list or to another one; each list adds
/// tasks at its foot and can be renamed; a last column adds a list.
struct BoardColumnsView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize

    /// A phone shows one list with the next peeking in. Wider screens (iPad) fit as many whole
    /// lists as they can (at least 272pt each) sharing the width; when there are more, the next
    /// one peeks in at the edge so it's clear the board scrolls.
    private func columnWidth(_ available: CGFloat) -> CGFloat {
        guard hSize == .regular else { return min(max(available - 56, 260), 340) }
        let columns = store.lists.count + 1 // and "Add list"
        var room = available - 32
        var count = max(1, Int((room + 12) / (272 + 12)))
        if columns > count {
            room -= 48
            count = max(1, Int((room + 12) / (272 + 12)))
        }
        return min((room - CGFloat(count - 1) * 12) / CGFloat(count), 380)
    }

    var body: some View {
        GeometryReader { geo in
            let width = columnWidth(geo.size.width)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(store.lists) { list in
                        BoardColumn(list: list, store: store, width: width, maxHeight: geo.size.height - 20)
                    }
                    AddListColumn(store: store, width: width)
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
                .padding(.top, 8)
                // Short lists sit at the top, not in the middle.
                .frame(height: geo.size.height, alignment: .top)
            }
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
    @State private var newTitle = ""
    @State private var renaming = false
    @State private var newName = ""
    @State private var targeted = false
    @FocusState private var addFocused: Bool

    var body: some View {
        let tasks = store.tasks(in: list.id)
        VStack(alignment: .leading, spacing: 0) {
            header(count: tasks.count)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            ScrollView {
                cards(tasks)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardsHeight = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: max(60, min(cardsHeight, maxHeight - headerHeight)))
            // Dropping on the list (not on a card) puts the task at the end.
            .dropDestination(for: String.self) { ids, _ in
                guard let id = ids.first else { return false }
                store.move(id, to: list.id, index: nil)
                return true
            } isTargeted: { targeted = $0 }
        }
        .frame(width: width)
        .background(Theme.column, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(targeted ? Theme.ink3 : .clear, lineWidth: 1.5))
        .animation(.easeOut(duration: 0.15), value: targeted)
        .alert("Rename list", isPresented: $renaming) {
            TextField("List name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { store.renameList(list.id, to: newName) }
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
                        .contextMenu { BoardTaskMenu(task: task, store: store) }
                    }
                    if tasks.isEmpty && !adding {
                        Text(store.filtersActive || !store.search.isEmpty ? "No matching tasks" : "No tasks yet")
                            .font(.geist(.footnote))
                            .foregroundStyle(Theme.ink3)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                    }
                    addRow
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
    }

    private func header(count: Int) -> some View {
        let over = list.wipLimit.map { count > $0 } ?? false
        return HStack(spacing: 8) {
            Text(list.name)
                .font(.geist(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Text(list.wipLimit.map { "\(count)/\($0)" } ?? "\(count)")
                .font(.geist(.caption).monospacedDigit().weight(.medium))
                .foregroundStyle(over ? Theme.danger : Theme.ink3)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(over ? Theme.danger.opacity(0.12) : Theme.muted))
            if list.id == store.completionListId {
                Image(systemName: "checkmark.seal").font(.geist(.caption)).foregroundStyle(Theme.success).accessibilityLabel("Completion list")
            }
            Spacer(minLength: 0)
            Menu {
                Button { startAdding() } label: { Label("Add a task", systemImage: "plus") }
                Button {
                    newName = list.name
                    renaming = true
                } label: { Label("Rename list", systemImage: "pencil") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.geist(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .plainMenu()
            .accessibilityLabel("\(list.name) options")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var addRow: some View {
        if adding {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Task title, e.g. “Write brief fri !high”", text: $newTitle, axis: .vertical)
                    .font(.geist(.subheadline))
                    .lineLimit(1...4)
                    .focused($addFocused)
                    .submitLabel(.done)
                    .onSubmit(submit)
                HStack {
                    Button("Cancel") { adding = false; newTitle = "" }
                        .font(.geist(.subheadline))
                        .foregroundStyle(Theme.ink2)
                    Spacer()
                    Button("Add", action: submit)
                        .font(.geist(.subheadline).weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.action)
                        .foregroundStyle(Theme.onAction)
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            Button(action: startAdding) {
                Label("Add task", systemImage: "plus")
                    .font(.geist(.subheadline).weight(.medium))
                    .foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func startAdding() {
        adding = true
        addFocused = true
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
            Label("Add list", systemImage: "plus")
                .font(.geist(.subheadline).weight(.medium))
                .foregroundStyle(Theme.ink2)
                .frame(width: width * 0.7, height: 52)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])))
        }
        .buttonStyle(.plain)
        .alert("New list", isPresented: $naming) {
            TextField("List name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Add") { store.addList(name) }
        }
    }
}
