import Foundation
import TaskeniKit

/// The sidebar's board sections (src/app-view/features/sidebar.js): Starred, the workspace's shared
/// categories, and Boards; plus the controller commands that organise them.
struct SidebarModel {
    var starred: [Doc] = []
    var categories: [(category: Doc, boards: [Doc])] = []
    var boards: [Doc] = []

    init(_ s: AppState) {
        let all = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let cats = Self.categories(s)
        let known = Set(cats.map(\.id))
        starred = all.filter { s.stars[$0.id] != nil }.sorted {
            let a = s.stars[$0.id] ?? 0, b = s.stars[$1.id] ?? 0
            return a != b ? a < b : Self.byName($0, $1)
        }
        categories = cats.map { c in (c, Self.sortSection(all.filter { $0.str("categoryId") == c.id })) }
        boards = Self.sortSection(all.filter { b in !(b.str("categoryId").map(known.contains) ?? false) })
    }

    func section(_ id: String) -> [Doc] {
        if id == "starred" { return starred }
        if id == "boards" { return boards }
        return categories.first { "cat:" + $0.category.id == id }?.boards ?? []
    }

    static func byName(_ a: Doc, _ b: Doc) -> Bool { a.string("name").localizedCompare(b.string("name")) == .orderedAscending }

    static func categories(_ s: AppState) -> [Doc] {
        s.categories.values.filter { $0.str("wsId") == s.currentWorkspaceId }.sorted {
            let a = $0.num("order") ?? 0, b = $1.num("order") ?? 0
            return a != b ? a < b : byName($0, $1)
        }
    }

    /// Placed boards by `sidebarOrder`, then the rest by name.
    static func sortSection(_ boards: [Doc]) -> [Doc] {
        boards.sorted {
            switch ($0.num("sidebarOrder"), $1.num("sidebarOrder")) {
            case (let a?, let b?): a != b ? a < b : byName($0, $1)
            case (_?, nil): true
            case (nil, _?): false
            default: byName($0, $1)
            }
        }
    }

    /// Where an item goes in an ordered list (itself left out), before `beforeId` (nil = at the end),
    /// with fresh orders for the rest when they had none or the gap ran out (`placeAt`).
    static func placeAt(_ list: [(id: String, order: Double?)], before beforeId: String?) -> (order: Double, renumber: [(String, Double)]) {
        let gap = 1024.0
        let index = beforeId.flatMap { id in list.firstIndex { $0.id == id } } ?? list.count
        if list.allSatisfy({ $0.order?.isFinite == true }) {
            let prev = index > 0 ? list[index - 1].order : nil
            let next = index < list.count ? list[index].order : nil
            switch (prev, next) {
            case (nil, nil): return (gap, [])
            case (nil, let n?): return (n - gap, [])
            case (let p?, nil): return (p + gap, [])
            case (let p?, let n?): if n - p > 1e-6 { return ((p + n) / 2, []) }
            }
        }
        var renumber: [(String, Double)] = [], n = 1.0, order = 0.0
        for i in 0...list.count {
            if i == index { order = n * gap; n += 1 }
            if i < list.count { renumber.append((list[i].id, n * gap)); n += 1 }
        }
        return (order, renumber)
    }
}

extension Engine {
    var canOrganise: Bool { T.roleOf(state, state.userId) != "guest" }

    func setNavCollapsed(_ key: String, _ on: Bool) {
        edit { s in
            var shut = s.prefs.doc("navCollapsed")
            shut[key] = on ? .bool(true) : nil
            s.prefs["navCollapsed"] = .object(shut)
        }
    }

    /// `setStar` with a place in Starred (nil = at the end).
    func star(_ boardId: String, before: String?) {
        edit { s in
            let list = SidebarModel(s).starred.filter { $0.id != boardId }.map { (id: $0.id, order: s.stars[$0.id]) }
            let (order, renumber) = SidebarModel.placeAt(list, before: before)
            for (id, o) in renumber { s.stars[id] = o }
            s.stars[boardId] = order
        }
    }

    /// `placeBoard`: puts a board in a category (nil = Boards), before `before` there.
    func placeBoard(_ boardId: String, category: String?, before: String?) {
        guard canOrganise else { return }
        edit { s in
            guard let b = s.boards[boardId] else { return }
            let into = SidebarModel(s).section(category.map { "cat:" + $0 } ?? "boards").filter { $0.id != boardId }
            let (order, renumber) = SidebarModel.placeAt(into.map { (id: $0.id, order: $0.num("sidebarOrder")) }, before: before)
            for (id, o) in renumber { s.boards[id]?["sidebarOrder"] = .number(o) }
            s.boards[boardId]?["categoryId"] = category.map(JSONValue.string) ?? .null
            s.boards[boardId]?["sidebarOrder"] = .number(order)
            // Moving a board into a collapsed category opens it, so the board doesn't vanish.
            if let category, b.str("categoryId") != category {
                var shut = s.prefs.doc("navCollapsed")
                shut["cat:" + category] = nil
                s.prefs["navCollapsed"] = .object(shut)
            }
        }
    }

    /// `moveBoardBy`: one step up or down within a section.
    func moveBoard(_ boardId: String, in section: String, by delta: Int) {
        let list = SidebarModel(state).section(section)
        guard let i = list.firstIndex(where: { $0.id == boardId }), list.indices.contains(i + delta) else { return }
        let rest = list.filter { $0.id != boardId }
        let before = delta < 0 ? list[i + delta].id : (rest.indices.contains(i + delta) ? rest[i + delta].id : nil)
        if section == "starred" { star(boardId, before: before) }
        else { placeBoard(boardId, category: section == "boards" ? nil : String(section.dropFirst(4)), before: before) }
    }

    @discardableResult
    func createCategory(_ name: String, with boardId: String? = nil) -> String? {
        guard canOrganise, let ws = state.currentWorkspaceId else { return nil }
        let id = UID.make("cat")
        edit { s in
            let last = SidebarModel.categories(s).compactMap { $0.num("order") }.max() ?? 0
            s.categories[id] = ["id": .string(id), "wsId": .string(ws), "name": .string(name), "order": .number(last + 1024),
                                "createdBy": .string(s.userId), "createdAt": .nowMs]
        }
        if let boardId { placeBoard(boardId, category: id, before: nil) }
        return id
    }

    func renameCategory(_ id: String, _ name: String) {
        guard canOrganise, !name.isEmpty else { return }
        edit { $0.categories[id]?["name"] = .string(name) }
    }

    func moveCategory(_ id: String, by delta: Int) {
        guard canOrganise else { return }
        edit { s in
            let list = SidebarModel.categories(s)
            guard let i = list.firstIndex(where: { $0.id == id }), list.indices.contains(i + delta) else { return }
            let rest = list.filter { $0.id != id }
            let before = delta < 0 ? list[i + delta].id : (rest.indices.contains(i + delta) ? rest[i + delta].id : nil)
            let (order, renumber) = SidebarModel.placeAt(rest.map { (id: $0.id, order: $0.num("order")) }, before: before)
            for (cid, o) in renumber { s.categories[cid]?["order"] = .number(o) }
            s.categories[id]?["order"] = .number(order)
        }
    }

    /// Deletes a category; its boards go back to Boards. Returns the undo.
    func deleteCategory(_ id: String) -> () -> Void {
        editWithUndo { s in
            s.categories[id] = nil
            for (bid, b) in s.boards where b.str("categoryId") == id { s.boards[bid]?["categoryId"] = .null }
            var shut = s.prefs.doc("navCollapsed")
            shut["cat:" + id] = nil
            s.prefs["navCollapsed"] = .object(shut)
        }
    }

    /// `createWorkspace` (controller.jsx): I own it, and the app moves there.
    func createWorkspace(named name: String, timezone: String) {
        let id = UID.make("ws")
        edit { s in
            let me = s.userId
            s.workspaces[id] = ["id": .string(id), "name": .string(name), "icon": .string(String(name.prefix(1)).uppercased()),
                                "timezone": .string(timezone), "defaultVisibility": "workspace", "ownerId": .string(me),
                                "roles": .object([me: "owner"]), "memberIds": .strings([me]), "taskSeq": 1]
        }
        if !isDemo { making.insert(id) }
        switchWorkspace(id)
    }
}
