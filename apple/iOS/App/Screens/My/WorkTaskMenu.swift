import SwiftUI
import TaskeniKit

/// What the task menus of a screen open (features/ContextMenus.jsx, features/Pickers.jsx) and the tasks
/// picked for the selection bar, shared by every screen that lists tasks. The menu itself is
/// `TaskMenuItems` (Screens/Board/TaskMenu.swift).
@MainActor
@Observable
final class WorkMenuState {
    enum Kind: String { case due, snooze, labels, assign, move, place, priority }
    struct Pick: Identifiable { let id = UUID(); let kind: Kind; let ids: [String] }

    var pick: Pick?
    var confirm: TKConfirm?
    var dialog: BoardDialog?
    /// Tasks picked for the selection bar (boards and My tasks).
    var selected: [String] = []

    func toggle(_ id: String) { if let i = selected.firstIndex(of: id) { selected.remove(at: i) } else { selected.append(id) } }
    func open(_ kind: Kind, _ ids: [String]) { pick = .init(kind: kind, ids: ids) }
    func openCompletion(_ board: String) { dialog = .completion(board) }
    var isShowing: Bool { pick != nil || confirm != nil || dialog != nil }
}

extension View {
    /// Hosts the menus' dialogs. Put it once on a screen (and inside a sheet that shows tasks).
    func workMenus(_ state: WorkMenuState) -> some View { modifier(WorkMenuHost(state: state)) }

    /// The task's long-press menu. `selects` adds "Add to selection" (screens with the selection bar).
    func workTaskMenu(_ id: String, selects: Bool = false) -> some View { taskContextMenu(id, selects: selects) }
}

private struct WorkMenuHost: ViewModifier {
    @Bindable var state: WorkMenuState

    func body(content: Content) -> some View {
        content
            .environment(state)
            .sheet(item: $state.pick) { WorkPicker(kind: $0.kind, ids: $0.ids) }
            .tkConfirm($state.confirm)
            .boardDialogs($state.dialog)
    }
}

/// The selection bar (GlobalLayer.jsx `BulkBar`): dark, wrapping, 92 above the bottom edge on phones.
struct WorkBulkBar: View {
    let menus: WorkMenuState
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    /// The toasts the bar makes room for. It drops a moment after the last one goes, so a late tap on
    /// Undo never lands on Delete.
    @State private var room = 0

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
            .padding(.bottom, max(width < TKSize.compactMax ? 92 : 24, room == 0 ? 0 : 92 + CGFloat(room) * 76))
            .animation(TKMotion.normal, value: room)
            .task(id: toasts.items.count) {
                let n = toasts.items.count
                if n < room { try? await Task.sleep(for: .seconds(2)) }
                if !Task.isCancelled { room = n }
            }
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
