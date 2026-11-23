import SwiftUI
import TaskeniKit

/// The workspace's boards as the web sidebar groups them: Starred (in star order), then each
/// category, then the rest; by name within a group. Used by the sidebar, the Go menu, the Dock
/// menu and the Boards page.
struct BoardSection: Identifiable, Equatable {
    let id: String
    let title: String?
    let boards: [HomeData.BoardGlance]

    /// Home's board glances (with counts), else the plain board list.
    @MainActor static func glances(_ state: AppState) -> [HomeData.BoardGlance] {
        if let home = state.home, !home.boards.isEmpty { return home.boards }
        return state.boards.map {
            HomeData.BoardGlance(id: $0.id, name: $0.name, icon: $0.icon ?? "columns-3", private: $0.private, colorHex: $0.colorHex)
        }
    }

    @MainActor static func sections(_ boards: [HomeData.BoardGlance], query: String = "") -> [BoardSection] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let shown = (q.isEmpty ? boards : boards.filter {
            $0.name.lowercased().contains(q) || ($0.description?.lowercased().contains(q) ?? false) || ($0.category?.lowercased().contains(q) ?? false)
        }).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let stars = BoardsStars.shared
        let starred = shown.filter { stars.isStarred($0.id, default: $0.starred) }
            .sorted { ($0.starOrder ?? .infinity) < ($1.starOrder ?? .infinity) }
        let rest = shown.filter { !stars.isStarred($0.id, default: $0.starred) }
        var out: [BoardSection] = []
        if !starred.isEmpty { out.append(BoardSection(id: "starred", title: String(localized: "Starred"), boards: starred)) }
        let categories = Set(rest.compactMap(\.category).filter { !$0.isEmpty })
        if categories.isEmpty {
            if !rest.isEmpty { out.append(BoardSection(id: "all", title: starred.isEmpty ? nil : String(localized: "Boards"), boards: rest)) }
        } else {
            for c in categories.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
                out.append(BoardSection(id: "c-\(c)", title: c, boards: rest.filter { $0.category == c }))
            }
            let loose = rest.filter { ($0.category ?? "").isEmpty }
            if !loose.isEmpty { out.append(BoardSection(id: "other", title: String(localized: "Other Boards"), boards: loose)) }
        }
        return out
    }
}
