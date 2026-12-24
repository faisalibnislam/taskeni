import SwiftUI

/// The long-press menu of a task and what it opens (features/ContextMenus.jsx `taskMenu`,
/// features/Pickers.jsx), shared by Home, My tasks, Inbox, Search and Activities. A long press on a
/// task that's part of the selection acts on the whole selection.
@MainActor
@Observable
final class WorkMenuState {
    enum Kind: String { case due, snooze, labels, assign, move, place, priority }
    struct Pick: Identifiable { let id = UUID(); let kind: Kind; let ids: [String] }

    var pick: Pick?
    var confirm: TKConfirm?
    /// Tasks picked for the selection bar (My tasks).
    var selected: [String] = []

    func toggle(_ id: String) { if let i = selected.firstIndex(of: id) { selected.remove(at: i) } else { selected.append(id) } }
}

extension View {
    /// Hosts the menus' dialogs. Put it once on a screen (and inside a sheet that shows tasks).
    func workMenus(_ state: WorkMenuState) -> some View { modifier(WorkMenuHost(state: state)) }

    /// The task's long-press menu. `selects` adds "Add to selection" (screens with the selection bar).
    func workTaskMenu(_ id: String, selects: Bool = false) -> some View { modifier(WorkTaskMenuModifier(id: id, selects: selects)) }
}

private struct WorkMenuHost: ViewModifier {
    @Bindable var state: WorkMenuState

    func body(content: Content) -> some View {
        content
            .environment(state)
            .sheet(item: $state.pick) { WorkPicker(kind: $0.kind, ids: $0.ids) }
            .tkConfirm($state.confirm)
    }
}

private struct WorkTaskMenuModifier: ViewModifier {
    let id: String
    let selects: Bool
    @Environment(WorkMenuState.self) private var menus: WorkMenuState?

    func body(content: Content) -> some View {
        if let menus {
            content.contextMenu { WorkTaskMenu(id: id, selects: selects, menus: menus) }
        } else { content }
    }
}

private struct WorkTaskMenu: View {
    let id: String
    let selects: Bool
    let menus: WorkMenuState
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let s = engine.state
        if let t = s.tasks[id] {
            let picked = menus.selected.filter { s.tasks[$0] != nil }
            let ids = selects && picked.contains(id) && picked.count > 1 ? picked : [id]
            let many = ids.count > 1
            let tasks = ids.compactMap { s.tasks[$0] }
            let allDone = tasks.allSatisfy { $0.bool("done") }
            let n = many ? " \(ids.count) tasks" : ""
            let today = T.todayISO()
            let board = s.boards[t.string("boardId")]
            let sameBoard = tasks.allSatisfy { $0.str("boardId") == t.str("boardId") } && board?.bool("stub") == false
            let hidden = tasks.contains { $0.bool("homeHidden") }

            Section(many ? "\(ids.count) selected tasks" : "") {
                if !many { Button("Open task", systemImage: "arrow.up.left.and.arrow.down.right") { router.openTask(id, engine) } }
                Button((allDone ? "Reopen" : "Mark done") + n, systemImage: "checkmark.circle") { engine.workSetDone(ids, !allDone, toasts: toasts) }
                Button("Assign to me", systemImage: "person") { engine.workAssignToMe(ids, toasts: toasts) }
                Button("Assign…", systemImage: "person.2") { open(.assign, ids) }
                Menu("Due date", systemImage: "calendar") {
                    Button("Today") { engine.workSetDue(ids, today, toasts: toasts) }
                    Button("Tomorrow") { engine.workSetDue(ids, T.addDays(today, 1), toasts: toasts) }
                    Button("Next week") { engine.workSetDue(ids, WorkSnooze.nextMonday(today), toasts: toasts) }
                    Divider()
                    Button("Pick a date…", systemImage: "calendar") { open(.due, ids) }
                    Button("Remove due date", systemImage: "xmark") { engine.workSetDue(ids, nil, toasts: toasts) }
                        .disabled(tasks.allSatisfy { ($0.str("dueDate") ?? "").isEmpty })
                }
                Menu("Priority", systemImage: "flag") {
                    ForEach(WorkPicker.priorities, id: \.0) { p, label in
                        Button { engine.workSetPriority(ids, p, toasts: toasts) } label: {
                            if !many, t.string("priority", "none") == p { Label(label, systemImage: "checkmark") } else { Text(label) }
                        }
                    }
                }
                Menu("Snooze", systemImage: "moon") {
                    ForEach(WorkSnooze.picks(today), id: \.label) { p in Button(p.label) { engine.workSnooze(ids, p.date, toasts: toasts) } }
                    Button("Pick a date…", systemImage: "calendar") { open(.snooze, ids) }
                    if tasks.contains(where: { WorkSnooze.isSnoozed($0, today) }) {
                        Divider()
                        Button("Unsnooze", systemImage: "xmark") { engine.workSnooze(ids, nil, toasts: toasts) }
                    }
                }
                Button("Labels…", systemImage: "tag") { open(.labels, ids) }
                Menu("Move to", systemImage: "arrow.right") {
                    if sameBoard, let board {
                        ForEach(board.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }, id: \.id) { l in
                            let here = !many && l.id == t.str("listId")
                            Button { engine.workMoveToList(ids, l.id, toasts: toasts) } label: {
                                if here { Label(l.string("name"), systemImage: "checkmark") } else { Text(l.string("name")) }
                            }
                            .disabled(here)
                        }
                        Divider()
                    }
                    if !hidden { Button("Another board…", systemImage: "rectangle.split.3x1") { open(.move, ids) } }
                }
                if engine.workCanPlace { Button("Also show on…", systemImage: "plus.square.on.square") { open(.place, ids) } }
            }
            Section {
                if !many {
                    Button("Duplicate", systemImage: "doc.on.doc") { engine.workDuplicate(id, toasts: toasts) }
                    Button("Save as template", systemImage: "square.grid.2x2") { engine.workSaveTemplate(id, toasts: toasts) }
                    Button("Copy link", systemImage: "link") { engine.workCopyLink(id, toasts: toasts) }
                    if WorkText.parent(s, t) == nil, !t.string("key").isEmpty {
                        Button("Copy " + t.string("key"), systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = t.string("key")
                            toasts.push(Toast(title: t.string("key") + " copied"))
                        }
                    }
                    Button("Copy as brief", systemImage: "doc.on.doc") { engine.workCopyBrief(id, toasts: toasts) }
                    if selects {
                        Button(menus.selected.contains(id) ? "Remove from selection" : "Add to selection", systemImage: "checkmark") { menus.toggle(id) }
                    }
                } else {
                    Button("Clear selection", systemImage: "xmark") { menus.selected = [] }
                }
            }
            if !hidden {
                Section {
                    Button("Archive" + n, systemImage: "archivebox") { engine.workArchive(ids, toasts: toasts) }
                    Button(many ? "Move" + n + " to Trash" : "Delete", systemImage: "trash", role: .destructive) {
                        menus.confirm = TKConfirm(title: many ? "Move \(ids.count) tasks to Trash?" : "Delete this task?",
                                                  message: many ? "You can restore them for 30 days." : "You can restore it for 30 days.", action: "Move to Trash") {
                            engine.workTrash(ids, toasts: toasts)
                            menus.selected.removeAll { ids.contains($0) }
                        }
                    }
                }
            }
        }
    }

    private func open(_ kind: WorkMenuState.Kind, _ ids: [String]) { menus.pick = .init(kind: kind, ids: ids) }
}

/// The selection bar (GlobalLayer.jsx `BulkBar`): dark, wrapping, 92 above the bottom edge on phones.
struct WorkBulkBar: View {
    let menus: WorkMenuState
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width

    var body: some View {
        let ids = menus.selected.filter { engine.state.tasks[$0] != nil }
        if !ids.isEmpty {
            CenteredWrap(spacing: 6) {
                Text("\(ids.count) selected").workFont(.control(13)).padding(.leading, 4).padding(.trailing, 8).frame(minHeight: 32)
                button("Move", "arrow-right") { pick(.move, ids) }
                if engine.workCanPlace { button("Also show on…", "copy-plus") { pick(.place, ids) } }
                button("Assign", "users") { pick(.assign, ids) }
                button("Labels", "tag") { pick(.labels, ids) }
                button("Priority", "flag") { pick(.priority, ids) }
                button("Due", "calendar") { pick(.due, ids) }
                button("Done", "circle-check") {
                    engine.workSetDone(ids, !ids.allSatisfy { engine.state.tasks[$0]?.bool("done") == true }, toasts: toasts)
                }
                button("Archive", "folder") { engine.workArchive(ids, toasts: toasts); menus.selected = [] }
                button("Delete", "trash") { engine.workTrash(ids, toasts: toasts); menus.selected = [] }
                button("Clear", "x") { menus.selected = [] }
            }
            .foregroundStyle(TK.textInverse)
            .padding(.vertical, 8).padding(.horizontal, 10)
            .background(TK.surfaceInverse, in: .rect(cornerRadius: 8))
            .tkShadow(.popover)
            .padding(.horizontal, 16)
            // Above any toast, so its Undo never sits on the bar's own buttons (Delete among them).
            .padding(.bottom, max(width < TKSize.compactMax ? 92 : 24, toasts.items.isEmpty ? 0 : 92 + CGFloat(toasts.items.count) * 76))
            .animation(TKMotion.normal, value: toasts.items.count)
            .transition(.scale(scale: 0.96).combined(with: .opacity))
            .accessibilityElement(children: .contain).accessibilityLabel(Text("\(ids.count) tasks selected"))
        }
    }

    private func pick(_ k: WorkMenuState.Kind, _ ids: [String]) { menus.pick = .init(kind: k, ids: ids) }

    private func button(_ label: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 8) { TKIcon(icon, size: 15); Text(label) }
                .workControl(.label).padding(.horizontal, 12).frame(minHeight: 32).contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
    }
}

/// CSS `flex-wrap: wrap; justify-content: center`, as wide as its widest line.
struct CenteredWrap: Layout {
    var spacing: CGFloat = 6

    private func lines(_ views: Subviews, _ width: CGFloat) -> [(items: [(Int, CGSize)], width: CGFloat, height: CGFloat)] {
        var out: [(items: [(Int, CGSize)], width: CGFloat, height: CGFloat)] = []
        for (i, v) in views.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            if let last = out.last, last.width + spacing + s.width <= width + 0.5 {
                out[out.count - 1].items.append((i, s))
                out[out.count - 1].width += spacing + s.width
                out[out.count - 1].height = max(last.height, s.height)
            } else { out.append(([(i, s)], s.width, s.height)) }
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ls = lines(subviews, proposal.width ?? .infinity)
        return CGSize(width: ls.map(\.width).max() ?? 0, height: ls.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, ls.count - 1)))
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = b.minY
        for l in lines(subviews, b.width) {
            var x = b.midX - l.width / 2
            for (i, s) in l.items { subviews[i].place(at: CGPoint(x: x, y: y + (l.height - s.height) / 2), proposal: ProposedViewSize(s)); x += s.width + spacing }
            y += l.height + spacing
        }
    }
}
