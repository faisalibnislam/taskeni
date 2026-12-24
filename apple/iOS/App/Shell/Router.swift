import Foundation
import Observation

/// The web app's routes (controller.jsx `parseHash`/`go`): the same paths, so links from Keni AI,
/// notifications, widgets and universal links (`/b/:board/t/:task`) open the same screen.
enum Route: Hashable, Sendable {
    case home, my, inbox, boards, activity, reports, members, search
    case team(String?)
    case person(String)
    case board(String, view: String?)
    case task(String)
    case settings(String)

    /// The phone's bottom bar entry this route lights up (none on Reports, Team, Settings…, as on the web).
    var tab: Route? {
        switch self {
        case .home: .home
        case .my: .my
        case .inbox: .inbox
        case .boards, .board: .boards
        default: nil
        }
    }

    var isTask: Bool { if case .task = self { true } else { false } }
    /// A Settings page has its own "Settings" link back, as on the web.
    var hasOwnBack: Bool { if case .settings(let page) = self { page != "menu" } else { false } }

    var isRoot: Bool { [.home, .my, .boards, .inbox].contains(self) }

    /// Parses a web path: /home, /my, /inbox, /boards, /b/<id>[?view=x][/t/<task>], /reports, /team[/<sub>],
    /// /activity, /members, /search, /settings/<tab>.
    static func parse(_ raw: String) -> [Route] {
        guard let comps = URLComponents(string: raw.hasPrefix("/") ? raw : "/" + raw) else { return [.home] }
        let parts = comps.path.split(separator: "/").map(String.init)
        let view = comps.queryItems?.first { $0.name == "view" }?.value
        guard let first = parts.first else { return [.home] }
        switch first {
        case "home": return [.home]
        case "my": return [.my]
        case "inbox": return [.inbox]
        case "boards": return [.boards]
        case "activity": return [.activity]
        case "reports": return [.reports]
        case "members": return [.members]
        case "search": return [.search]
        case "team":
            if parts.count > 1, !["people", "today", "boards", "insights"].contains(parts[1]) { return [.person(parts[1])] }
            return [.team(parts.count > 1 ? parts[1] : nil)]
        // On phones Settings opens on its menu; /settings/<page> opens that page over it.
        case "settings": return parts.count > 1 ? [.settings("menu"), .settings(parts[1])] : [.settings("menu")]
        case "b" where parts.count > 1:
            var out: [Route] = [.board(parts[1], view: view)]
            if parts.count > 3, parts[2] == "t" { out.append(.task(parts[3])) }
            return out
        default: return [.home]
        }
    }
}

/// Where the phone (and the iPad's content column) is: a root screen and what's pushed on it.
@MainActor
@Observable
final class Router {
    var root: Route = .home
    var stack: [Route] = []
    var keniOpen = false
    /// Keni AI shows in the sidebar layout (docked, floating or full) instead of as a sheet.
    var keniDocks = false
    var quickAddOpen = false
    var moreOpen = false
    var searchOpen = false
    /// Words Search opens with (Members › View their tasks); Search takes them and sets this back to nil.
    var searchText: String?
    /// What Quick add starts with: a shared title, or the board, list or day it was opened from.
    var quickAddDraft: QuickAddDraft?

    func quickAdd(_ draft: QuickAddDraft? = nil) {
        quickAddDraft = draft
        quickAddOpen = true
    }

    var current: Route { stack.last ?? root }

    func go(_ route: Route) {
        if route.isRoot {
            root = route
            stack = []
        } else if stack.last != route {
            stack.append(route)
        }
    }

    func open(path: String) {
        let routes = Route.parse(path)
        if case .task(let id) = routes.last, let spot = URLComponents(string: path)?.fragment, !spot.isEmpty { WorkUI.shared.setFocus(id, spot) }
        guard let first = routes.first else { return }
        if first.isRoot {
            root = first
            stack = Array(routes.dropFirst())
        } else {
            // A board opens over All boards, so Back lands there; the rest over wherever Home was.
            if case .board = first { root = .boards }
            stack = routes
        }
    }

    func back() { if !stack.isEmpty { stack.removeLast() } }
}

/// Prefilled Quick add.
struct QuickAddDraft: Equatable {
    var title = ""
    var description: String?
    var boardId: String?
    var listId: String?
    var dueDate: String?
}
