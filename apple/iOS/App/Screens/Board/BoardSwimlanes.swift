import SwiftUI
import TaskeniKit

/// The board with rows (Swimlanes.jsx): list headers stay on top, each row folds, and every cell takes
/// cards; dropping a card in another row changes that field.
struct BoardSwimlanesView: View {
    let data: BoardData
    let actions: BoardActions
    let height: CGFloat
    let pad: CGFloat
    let pullDown: () -> Void
    @State private var x: CGFloat = 0

    var body: some View {
        let by = data.laneBy, m = actions.model, s = data.state
        let lanes = BoardLanes.lanes(by: by, data.board, tasks: data.shown, users: s.users)
        let grouped = BoardLanes.group(data.shown, by: by, data.board)
        let shut = Set(Engine.lanePref(s, data.board.id).strings("collapsed"))
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.frame(height: 48)
                .overlay(alignment: .topLeading) {
                    HStack(spacing: TKSpace.gapBoardColumn) { ForEach(data.columns) { head($0) } }
                        .fixedSize().padding(.leading, pad).padding(.top, 4).offset(x: -x)
                }
                .clipped()
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lanes) { lane in
                        let tasks = grouped[lane.key] ?? [], open = !shut.contains(lane.key)
                        laneHead(lane, tasks, open: open) {
                            var next = shut
                            if open { next.insert(lane.key) } else { next.remove(lane.key) }
                            actions.engine.setLanes(board: data.board.id, ["collapsed": .strings(next.sorted())])
                        }
                        .padding(.top, 12).padding(.bottom, 8)
                        if open {
                            HStack(alignment: .top, spacing: TKSpace.gapBoardColumn) { ForEach(data.columns) { cell($0, lane, tasks, m) } }
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.horizontal, pad).padding(.bottom, 40)
                .frame(minHeight: max(0, height - 56), alignment: .topLeading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
            .scrollDisabled(m.drag != nil)
            .defaultScrollAnchor(.topLeading)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { x = $1 }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < -44 } action: { if $1 { pullDown() } }
        }
        .frame(height: height, alignment: .top)
    }

    private func head(_ c: BoardData.Column) -> some View {
        HStack(spacing: 8) {
            BoardListTitle(column: c)
            Spacer(minLength: 0)
            BoardListMenu(column: c, data: data, actions: actions)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(width: TKSize.boardColumn)
        .background(TK.column, in: .rect(cornerRadius: 6))
    }

    private func laneHead(_ lane: BoardLanes.Lane, _ tasks: [Doc], open: Bool, toggle: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Button { withAnimation(TKMotion.normal, toggle) } label: {
                HStack(spacing: 8) {
                    TKIcon(open ? "chevron-down" : "chevron-right", size: 14).foregroundStyle(TK.textTertiary)
                    if let u = lane.userId.flatMap({ data.state.users[$0] }) { TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .xs) }
                    if let tone = lane.tone { TKTag(text: lane.name, tone: tone, size: .sm) }
                    else { Text(lane.name).tkFont(.label).foregroundStyle(lane.key == BoardLanes.none ? TK.textSecondary : TK.textPrimary).lineLimit(1) }
                }
                .padding(.horizontal, 8).padding(.vertical, 4).contentShape(.rect)
            }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityLabel(Text((open ? "Hide " : "Show ") + lane.name))
            Text("\(tasks.count)").tkFont(.labelSm).foregroundStyle(TK.textTertiary)
            if let t = BoardNumbers.listTotal(data.board, tasks) { BoardSumLabel(total: t) }
        }
        // The row's name stays in view while its lists scroll sideways.
        .offset(x: max(0, x))
    }

    private func cell(_ c: BoardData.Column, _ lane: BoardLanes.Lane, _ tasks: [Doc], _ m: BoardModel) -> some View {
        let zone = BoardDrops.Zone.list(c.id, lane: lane.key), drag = m.drag
        let over = drag.map { $0.isTask && $0.date == nil && $0.list == c.id && $0.lane == lane.key } ?? false
        var cards = tasks.filter { $0.str("listId") == c.id }.sorted { Engine.byOrder(data.state, $0, $1) }
        if let drag, drag.isTask, drag.date == nil {
            cards.removeAll { $0.id == drag.id }
            if over, let t = BoardData.task(drag.id, on: data.board.id, data.state) { cards.insert(t, at: max(0, min(drag.index ?? cards.count, cards.count))) }
        } else if m.sort == .votes && data.board.bool("votes") { cards = BoardSort.byVotes(cards, data.state.votes) }
        m.drops.note(zone, cards.map(\.id))
        let composing = m.composer == .init(list: c.id, lane: lane.key)
        return VStack(alignment: .leading, spacing: TKSpace.gapBoardCard) {
            ForEach(cards, id: \.id) { BoardCardSlot(task: $0, data: data, actions: actions, lane: lane.key) }
            if composing { BoardComposer(model: m) { actions.addComposed(board: data.board, laneBy: data.laneBy) } }
            else {
                Button { m.compose(c.id, lane: lane.key) } label: {
                    HStack(spacing: 4) { TKIcon("plus", size: 13); Text("Add") }.tkFont(.meta).foregroundStyle(TK.textTertiary)
                        .padding(.horizontal, 8).padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop()
                .accessibilityLabel(Text("Add task to \(c.name) in \(lane.name)"))
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(width: TKSize.boardColumn).frame(minHeight: 56, maxHeight: .infinity, alignment: .top)
        .background { if over { BoardDropGlow(radius: 6) } }
        .background(TK.column, in: .rect(cornerRadius: 6))
        .boardZone(zone, m.drops)
    }
}
