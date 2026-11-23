#if DEBUG
import Observation
import SwiftUI
import TaskeniKit

/// `--demo-data`: the Boards directory's archived boards, which come from Convex in a real
/// workspace, and boards archived or restored while trying it out.
@MainActor
@Observable
final class BoardsDemo {
    static let shared = BoardsDemo()

    private(set) var archived: [BoardAdmin.Board] = [
        BoardAdmin.Board(id: "b_q3", wsId: "ws_demo", name: "Q3 Retrospective", description: nil, visibility: "workspace", memberIds: ["u_priya"],
                         archived: true, icon: "history", color: "lilac", labels: [], completionListId: nil, listOrder: nil, creatorId: "u_priya"),
        BoardAdmin.Board(id: "b_hiring", wsId: "ws_demo", name: "Spring Hiring", description: nil, visibility: "private", memberIds: ["u_priya"],
                         archived: true, icon: "users", color: "mint", labels: [], completionListId: nil, listOrder: nil, creatorId: "u_priya"),
    ]
    private(set) var archivedIds: Set<String> = []

    func archive(_ id: String, name: String) {
        archivedIds.insert(id)
        if !archived.contains(where: { $0.id == id }) {
            let b = AppState.shared.home?.boards.first { $0.id == id }
            archived.append(BoardAdmin.Board(id: id, wsId: "ws_demo", name: name, description: nil, visibility: "workspace", memberIds: [], archived: true,
                                             icon: b?.icon, color: BoardStyle.palette.first { $0.hex == b?.colorHex }?.key, labels: [],
                                             completionListId: nil, listOrder: nil, creatorId: nil))
        }
    }

    func restore(_ id: String) {
        archivedIds.remove(id)
        archived.removeAll { $0.id == id }
    }
}
#endif
