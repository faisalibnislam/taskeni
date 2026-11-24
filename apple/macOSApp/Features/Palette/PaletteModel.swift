import Foundation
import TaskeniKit

/// One row of the command palette: an action, a board, a person, a task, a recent search, or
/// "Ask Keni AI about …".
struct PaletteItem: Identifiable {
    enum Group: String, CaseIterable {
        case recentSearches, recent, actions, boards, people, tasks, keniSearch, keni

        var title: String {
            switch self {
            case .recentSearches: String(localized: "Recent Searches")
            case .recent: String(localized: "Recent")
            case .actions: String(localized: "Actions")
            case .boards: String(localized: "Boards")
            case .people: String(localized: "People")
            case .tasks: String(localized: "Tasks")
            case .keniSearch: String(localized: "Keni AI Search")
            case .keni: String(localized: "Keni AI")
            }
        }
    }

    /// How it runs: most close the palette first; a recent search fills the field instead.
    enum Mode { case close, keepOpen, opensSheet }

    let id: String
    var group: Group
    let title: String
    var hint: String? = nil
    var icon: String = "arrow-right"
    var board: HomeData.BoardGlance? = nil
    var person: AccountStore.Profile? = nil
    /// The key equivalent shown at the trailing edge ("⇧⌘H").
    var shortcut: String? = nil
    /// Hidden words matched from the start of a word ("go", "view", "kanban").
    var keywords: String = ""
    var disabled = false
    var mode: Mode = .close
    let run: @MainActor () -> Void
}

/// The palette's rules (the web's Palette.jsx), with no views: what shows before typing, how
/// actions match, the order of the groups and the 60-row cap with "Ask Keni AI" kept last.
enum PaletteModel {
    static let cap = 60

    /// The lower-cased, trimmed query.
    static func normalized(_ q: String) -> String { q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    /// Whether `text` starts a word of `words` ("sett" matches "open settings").
    static func atWordStart(_ words: String, _ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        let hay = words.lowercased()
        var search = hay.startIndex..<hay.endIndex
        while let r = hay.range(of: text, range: search) {
            if r.lowerBound == hay.startIndex || !hay[hay.index(before: r.lowerBound)].isLetter { return true }
            search = hay.index(after: r.lowerBound)..<hay.endIndex
        }
        return false
    }

    /// An action shows when its title contains the text, or a hidden keyword starts with it.
    static func matches(_ item: PaletteItem, _ text: String) -> Bool {
        text.isEmpty || item.title.lowercased().contains(text) || atWordStart(item.keywords, text)
    }

    /// The rows for a query, in order. Before typing: recent searches, recent tasks and boards,
    /// then every action. While typing: matching actions, boards, people, tasks, Keni AI search,
    /// then "Ask Keni AI about …" (always last).
    static func items(query: String, actions: [PaletteItem], recentSearches: [PaletteItem], recent: [PaletteItem],
                      boards: [PaletteItem], people: [PaletteItem], tasks: [PaletteItem], smart: [PaletteItem],
                      ask: PaletteItem?) -> [PaletteItem] {
        let text = normalized(query)
        if text.isEmpty {
            return Array((recentSearches + recent + actions).prefix(cap))
        }
        var out = actions.filter { matches($0, text) }
        out += boards.filter { $0.title.lowercased().contains(text) }
        out += people
        var seen = Set<String>()
        out += tasks.filter { seen.insert($0.id).inserted }
        out += smart.filter { seen.insert($0.id).inserted }
        out = Array(out.prefix(ask == nil ? cap : cap - 1))
        if let ask { out.append(ask) }
        return out
    }

    /// The row after `index` moving by `step`, wrapping and skipping disabled rows.
    static func move(_ index: Int, by step: Int, in items: [PaletteItem]) -> Int {
        guard !items.isEmpty else { return 0 }
        var i = index
        for _ in 0..<items.count {
            i = ((i + step) % items.count + items.count) % items.count
            if !items[i].disabled { return i }
        }
        return index
    }
}
