import SwiftUI
import TaskeniKit

/// Search (generated/ScrSearch.jsx with the command palette's extras, features/Palette.jsx): boards,
/// people, tasks and commands as you type, then the server's matches in descriptions and comments
/// and Keni AI's matches by meaning. Before typing: recent searches and what I opened lately.
/// Return opens the task whose key was typed; with a hardware keyboard ↑ ↓ pick a result.
struct SearchScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var q = ""
    @State private var recents: [String] = []
    @State private var deep = Remote()
    @State private var smart = Remote()
    @State private var smartOn = false
    @State private var picked: String?
    @State private var tries = 0
    @State private var menus = WorkMenuState()
    @FocusState private var focused: Bool

    /// An answer from the server for the words it was asked about.
    private struct Remote { var q = ""; var hits: JSONValue = .null; var loading = false; var failed: String? }

    var body: some View {
        let s = engine.state
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        let groups = results(s, text)
        Page {
            Text("Search").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader).padding(.bottom, 20)
            field(groups)
            Text("Results only include boards you can open. Private boards you are not a member of never appear.")
                .tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12).padding(.bottom, 24)
            if text.isEmpty, groups.count < 2 {
                TKEmptyState(icon: "search", title: "Search your workspace", description: "Type a board name, a task title, or a task key such as TSK-214.", big: true)
            } else if !text.isEmpty, !groups.contains(where: { !["Actions", "Keni AI"].contains($0.title) }), !deep.loading, !smart.loading {
                TKEmptyState(icon: "search", title: "No results for \"\(q)\"",
                             description: "Nothing in the boards you can access matches. Private boards you are not a member of are never searched.", big: true)
            }
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(groups) { group($0) }
                if deep.loading { waiting("Searching descriptions and comments…") }
                if let why = deep.failed {
                    TKErrorState(title: "Couldn’t search descriptions and comments", description: why, action: ("Try again", { tries += 1 }))
                }
                if smart.loading { waiting("Searching by meaning…") }
                if let why = smart.failed { TKErrorState(tone: .warning, title: "Couldn’t search by meaning", description: why, action: ("Try again", { tries += 1 })) }
            }
        }
        .workMenus(menus)
        .onAppear { focused = true; recents = UserDefaults.standard.stringArray(forKey: recentKey) ?? [] }
        .onChange(of: q) { picked = nil }
        .task(id: "\(text)|\(tries)|\(s.currentWorkspaceId ?? "")") { await askServer(text) }
        .task(id: "\(text)|\(tries)|\(smartOn)|\(s.currentWorkspaceId ?? "")") { await askKeni(text) }
        .task(id: s.currentWorkspaceId) {
            // Off in the sample workspace, as on the web.
            guard !engine.isDemo, let ws = s.currentWorkspaceId else { return }
            for await on in engine.watch("smartSearch:enabled", ["wsId": .string(ws)]) { smartOn = on.bool == true }
        }
    }

    private var recentKey: String { "tk.recentSearches." + engine.state.userId }

    private func results(_ s: AppState, _ text: String) -> [SearchModel.Group] {
        let actions = SearchModel.actions(s, text)
        let commands = actions.isEmpty ? [] : [SearchModel.Group(title: "Actions", counted: false, items: actions)]
        if text.isEmpty { return SearchModel.lately(s, recents: recents) + commands }
        var out = commands + SearchModel.local(s, text)
        if deep.q == text, let g = SearchModel.deep(s, deep.hits, text) { out.append(g) }
        if smart.q == text, let g = SearchModel.smart(s, smart.hits) { out.append(g) }
        out.append(SearchModel.Group(title: "Keni AI", counted: false, items: [.init(id: "ask", title: "Ask Keni AI about “\(text)”", icon: "keni-ai", target: .keni(text))]))
        return out
    }

    // MARK: the field

    private func field(_ groups: [SearchModel.Group]) -> some View {
        HStack(spacing: 8) {
            TKIcon("search", size: 18).foregroundStyle(TK.textTertiary)
            TextField("Search", text: $q, prompt: Text("Search boards and tasks you can access").foregroundStyle(TK.textPlaceholder))
                .tkFont(.control(16, .regular)).foregroundStyle(TK.textPrimary)
                .focused($focused)
                .submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                .onSubmit { submit(groups) }
                .onKeyPress(.downArrow) { move(1, groups) }
                .onKeyPress(.upArrow) { move(-1, groups) }
                .onKeyPress(.escape) { if q.isEmpty { router.back() } else { q = "" }; return .handled }
                .accessibilityLabel(Text("Search boards, people, tasks and commands"))
            if !q.isEmpty {
                Button { q = ""; focused = true } label: { TKIcon("x", size: 14).foregroundStyle(TK.textTertiary).padding(2) }
                    .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Clear search"))
            }
        }
        .modifier(TKFieldBox(focused: focused))
        .onTapGesture { focused = true }
        .frame(maxWidth: 320)
    }

    private func move(_ by: Int, _ groups: [SearchModel.Group]) -> KeyPress.Result {
        let ids = groups.flatMap(\.items).map(\.id)
        guard !ids.isEmpty else { return .ignored }
        let now = picked.flatMap { ids.firstIndex(of: $0) }
        picked = ids[now.map { ($0 + by + ids.count) % ids.count } ?? (by > 0 ? 0 : ids.count - 1)]
        return .handled
    }

    private func submit(_ groups: [SearchModel.Group]) {
        if let it = groups.flatMap(\.items).first(where: { $0.id == picked }) { run(it.target); return }
        if let id = SearchModel.keyed(engine.state, q) { run(.task(id, focus: nil)); return }
        remember()
        focused = false
    }

    private func remember() {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        recents = SearchModel.pushRecent(recents, text)
        UserDefaults.standard.set(recents, forKey: recentKey)
    }

    private func run(_ target: SearchModel.Target) {
        switch target {
        case .recent(let text): q = text; return
        case .clearRecent:
            recents = []
            UserDefaults.standard.removeObject(forKey: recentKey)
            return
        default: remember()
        }
        focused = false
        switch target {
        case .board(let id): engine.workRemember("board", id); router.go(.board(id, view: nil))
        case .task(let id, let focus): WorkUI.shared.setFocus(id, focus); router.openTask(id, engine)
        case .person(let id): router.go(.person(id))
        case .path(let path): for r in Route.parse(path) { router.go(r) }
        case .newTask: router.quickAdd()
        case .keni(let text): WorkUI.shared.keniQuestion = text.isEmpty ? nil : text; router.keniOpen = true
        case .workspace(let id): engine.switchWorkspace(id); router.go(.home)
        case .recent, .clearRecent: break
        }
    }

    // MARK: results

    private func group(_ g: SearchModel.Group) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: g.icon == nil ? 12 : 8) {
                if let icon = g.icon { TKIcon(icon, size: 15).foregroundStyle(TK.textSecondary) }
                Text(g.title).tkFont(.label).foregroundStyle(TK.textSecondary)
                if g.counted { Text("\(g.items.count)").tkFont(.labelSm).foregroundStyle(TK.textTertiary) }
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 8) { ForEach(g.items) { row($0) } }
        }
    }

    private func row(_ it: SearchModel.Item) -> some View {
        Button { run(it.target) } label: {
            HStack(alignment: it.snippet == nil ? .center : .top, spacing: 12) {
                if let b = it.board { TKBoardIcon(board: b, size: .md) }
                else if let p = it.person { TKAvatar(name: p.string("name"), src: p.str("avatar"), color: p.str("color"), size: .sm) }
                else { TKIcon(it.icon, size: 16).foregroundStyle(TK.textTertiary) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(it.title).tkFont(.control(13)).lineHeight(.multiple(factor: 1.35)).foregroundStyle(TK.textPrimary)
                    if !it.context.isEmpty { Text(it.context).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                    if let text = it.snippet { Text(text).tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.top, 5) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if it.snippet == nil { TKIcon("arrow-right", size: 15).foregroundStyle(Color(light: 0x98A19B, dark: 0x5E6662)) }
            }
            .padding(.vertical, 13).padding(.horizontal, 17)
            .background(it.id == picked ? TK.surfaceHover : TK.surfaceDefault, in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .tkShadow(.xs)
        .accessibilityAddTraits(it.id == picked ? .isSelected : [])
        .modifier(SearchTaskMenu(target: it.target))
    }

    private func waiting(_ text: String) -> some View {
        HStack(spacing: 8) { ProgressView().controlSize(.small); Text(text) }
            .tkFont(.meta).foregroundStyle(TK.textTertiary).accessibilityElement(children: .combine)
    }

    // MARK: the server

    private func askServer(_ text: String) async {
        guard text.count >= 2, !engine.isDemo, let ws = engine.state.currentWorkspaceId else { deep = Remote(); return }
        deep = Remote(q: text, loading: true)
        try? await Task.sleep(for: .milliseconds(250)) // waits for the typing to pause
        guard !Task.isCancelled else { return }
        do {
            let hits = try await engine.query("platform:search", ["wsId": .string(ws), "q": .string(text)])
            if !Task.isCancelled { deep = Remote(q: text, hits: hits) }
        } catch { if !Task.isCancelled { deep = Remote(q: text, failed: WorkText.error(error)) } }
    }

    private func askKeni(_ text: String) async {
        guard smartOn, text.count >= 3, let ws = engine.state.currentWorkspaceId else { smart = Remote(); return }
        smart = Remote(q: text, loading: true)
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        do {
            let hits = try await engine.action("smartSearch:search", ["wsId": .string(ws), "q": .string(text)])
            if !Task.isCancelled { smart = Remote(q: text, hits: hits) }
        } catch { if !Task.isCancelled { smart = Remote(q: text, failed: WorkText.error(error)) } }
    }
}

private struct SearchTaskMenu: ViewModifier {
    let target: SearchModel.Target
    func body(content: Content) -> some View { if case .task(let id, _) = target { content.workTaskMenu(id) } else { content } }
}
