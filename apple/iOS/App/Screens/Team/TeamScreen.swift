import SwiftUI
import TaskeniKit

/// Team monitoring (features/team/TeamPage.jsx), for owners and admins: how each person and board is
/// doing, in four tabs (People, Today, Boards, Insights). Members see only their own record.
struct TeamScreen: View {
    enum Tab: String, CaseIterable { case people, today, boards, insights }

    @Environment(Engine.self) private var engine
    @Environment(\.pageWidth) private var width
    @State private var tab: Tab
    @State private var ui = TeamUI.shared
    @State private var ai = ServerQuery()
    @State private var hour = TeamUI.hour
    @State private var retry = 0
    @State private var briefing: [TeamBriefingPoint]?
    @State private var writing = false
    @Environment(Toasts.self) private var toasts

    /// `sub`: the web's /team/<sub>.
    init(sub: String? = nil) { _tab = State(initialValue: sub.flatMap(Tab.init) ?? .people) }

    var body: some View {
        let s = engine.state
        let manager = TeamUI.isManager(s)
        let aiOn = ai.value?["configured"].bool == true && ai.value?["enabled"].bool == true
        Page {
            TeamFlex(spacing: 16) {
                Text("Team monitoring").tkLine(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                if manager && aiOn {
                    TKButton("Brief me", icon: "keni-ai", variant: .keni, size: .sm, loading: writing, action: brief)
                        .disabled(ui.ranking.value == nil || ui.ranking.value == .null)
                }
            }
            if manager {
                TeamPeriodSwitch(ui: ui).padding(.top, 12)
                let x = ui.index(s)
                TeamScopeBar(ui: ui).padding(.top, 16)
                if let briefing { TeamBriefingCard(points: briefing) { self.briefing = nil }.padding(.top, 16) }
                TKTabs(items: tabs(x), selection: $tab).padding(.top, 16).padding(.bottom, 16)
                switch tab {
                case .people:
                    TeamWatchlist(index: x, ranking: ui.ranking)
                    TeamPeopleCard(index: x, ranking: ui.ranking, days: ui.days) { retry += 1 }
                case .today: TeamTodayTab(index: x)
                case .boards: TeamBoardsTab(index: x)
                case .insights: TeamInsightsTab(set: ui.insights(x), ranking: ui.ranking, days: ui.days, aiOn: aiOn) { retry += 1 }
                }
            } else {
                TeamMemberCard(ranking: ui.ranking) { retry += 1 }.padding(.top, 16)
            }
        }
        .following(ui.ranking, "team:ranking", ui.rankingArgs(s), retry: retry)
        .following(ai, "ai:status", ["wsId": .string(s.currentWorkspaceId ?? ""), "now": .number(hour)], on: manager)
        .onChange(of: s.currentWorkspaceId) { ui.scope = []; briefing = nil }
    }

    private func tabs(_ x: TeamIndex) -> [(value: Tab, label: String, count: Int?)] {
        let n = { (c: Int) -> Int? in c > 0 ? c : nil }
        return [(.people, "People", n(ui.records.count { $0.band == .support })), (.today, "Today", n(x.stuck.blocked.count)),
                (.boards, "Boards", n(x.health.count { $0.status == .risk })), (.insights, "Insights", nil)]
    }

    /// Keni AI writes a briefing from the numbers on this page (`useBriefing`).
    private func brief() {
        let records = ui.records, x = ui.index(engine.state)
        guard !records.isEmpty else { return }
        writing = true
        Task {
            defer { writing = false }
            do {
                let ids = records.map(\.userId) + x.boards.map(\.id)
                briefing = TeamBriefingPoint.list(try await engine.teamAction("ai:teamBriefing", [
                    "wsId": .string(engine.state.currentWorkspaceId ?? ""), "facts": .string(x.briefingFacts(records)), "ids": .strings(ids),
                ]))
            } catch { toasts.push(Toast(tone: .error, title: "Couldn’t write the briefing", description: error.localizedDescription)) }
        }
    }
}

extension Engine {
    /// A Keni AI action from these screens. The sample workspace has no server: it says so.
    func teamAction(_ name: String, _ args: [String: JSONValue]) async throws -> JSONValue {
        guard isDemo else { return try await action(name, args) }
        let v = DemoAnswers.value(name, args)
        if v != .null { try await Task.sleep(for: .seconds(1)); return v }
        throw KitClient.Failure.function(DemoAnswers.note)
    }
}

/// `ScopeBar` (HomeExtras.jsx): which boards every number on the page covers.
struct TeamScopeBar: View {
    @Bindable var ui: TeamUI
    @Environment(Engine.self) private var engine
    @State private var open = false
    @State private var query = ""

    var body: some View {
        let s = engine.state
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let picked = ui.scope.filter { s.boards[$0] != nil }
        TeamFlex {
            Text("Team analytics").textCase(.uppercase).tkLine(.section).foregroundStyle(TK.textSecondary)
            TeamMeta("for")
            Button { open = true } label: {
                HStack(spacing: 8) {
                    TKIcon("columns-3", size: 14).foregroundStyle(TK.textTertiary)
                    Text(picked.isEmpty ? "All boards" : picked.count == 1 ? s.boards[picked[0]]?.string("name") ?? "" : "\(picked.count) boards").lineLimit(1)
                    TKIcon("chevron-down", size: 14).foregroundStyle(TK.textTertiary)
                }
                .tkLine(.control(13)).foregroundStyle(TK.textPrimary)
                .padding(.horizontal, 12).frame(minHeight: 30)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
                .tkShadow(.xs).contentShape(.rect)
            }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityLabel(Text("Boards the numbers cover"))
            .accessibilityValue(Text(picked.isEmpty ? "All boards" : picked.count == 1 ? s.boards[picked[0]]?.string("name") ?? "1 board" : "\(picked.count) boards"))
            .tkPopover(isPresented: $open, width: 320) { panel(boards, picked) }
            .onChange(of: open) { _, now in if !now { query = "" } }
            if !picked.isEmpty {
                TeamMeta("\(picked.count) of \(TeamMath.grouped(boards.count)) boards")
                TKButton("Clear", icon: "x", variant: .subtle, size: .sm) { ui.scope = [] }
            }
        }
        .padding(.horizontal, 4).padding(.vertical, 2)
    }

    private func panel(_ boards: [Doc], _ picked: [String]) -> some View {
        let words = query.teamWords
        let match = boards.filter { b in let n = b.string("name").lowercased(); return words.allSatisfy { n.contains($0) } }
        return VStack(alignment: .leading, spacing: 8) {
            TKSearchField(placeholder: "Search \(TeamMath.grouped(boards.count)) boards", text: $query)
            HStack(spacing: 8) {
                TKButton("All boards", variant: .subtle, size: .sm) { ui.scope = [] }.disabled(picked.isEmpty)
                if !words.isEmpty && !match.isEmpty {
                    TKButton("Add \(match.count) shown", variant: .subtle, size: .sm) { ui.scope = picked + match.map(\.id).filter { !picked.contains($0) } }
                }
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(match.prefix(80), id: \.id) { b in
                    let on = picked.contains(b.id)
                    let toggle = { ui.scope = on ? picked.filter { $0 != b.id } : picked + [b.id] }
                    HStack(spacing: 8) {
                        TKCheckbox(checked: on, label: b.string("name"), toggle: toggle)
                        TKBoardIcon(board: b, size: .xs)
                        Text(b.string("name")).tkLine(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(8).frame(minHeight: 44).contentShape(.rect).onTapGesture(perform: toggle)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction(.default, toggle)
                }
                if match.isEmpty { TeamMeta("No board matches.").padding(8) }
                if match.count > 80 { TeamMeta("\(match.count - 80) more. Type to narrow the list.").padding(8) }
            }
        }
    }
}

/// "Keni’s briefing": points, each linking the people and boards it is about.
struct TeamBriefingCard: View {
    let points: [TeamBriefingPoint]
    let close: () -> Void
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                TKIcon("keni-ai", size: 15)
                TeamTitle("Keni’s briefing").frame(maxWidth: .infinity, alignment: .leading)
                TKIconButton("x", label: "Close the briefing", size: .sm, action: close)
            }
            .padding(.bottom, 8)
            if points.isEmpty {
                Text("Nothing stands out right now.").tkLine(.bodySm).foregroundStyle(TK.textPrimary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(points) { p in
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text("•").tkLine(.bodySm).frame(width: 20)
                            Text(line(p)).tkLine(.bodySm).fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(TK.textPrimary)
                    }
                }
            }
            TeamMeta("Written by Keni AI from the numbers on this page. Check before acting on it.", color: TK.textSecondary).padding(.top, 12)
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .tkCard(fill: TK.hero, shadow: .xs, border: TK.hero)
        .environment(\.openURL, OpenURLAction { url in router.go(Route.parse(url.path).last ?? .team(nil)); return .handled })
        .accessibilityElement(children: .contain)
    }

    /// The point's text, then its people (first names) and boards as underlined links.
    private func line(_ p: TeamBriefingPoint) -> AttributedString {
        var out = AttributedString(p.text)
        for id in p.refs.prefix(5) {
            let user = engine.state.users[id], board = engine.state.boards[id]
            guard let label = user.map({ TeamPerson(id: id, $0).first }) ?? board?.string("name"), !label.isEmpty else { continue }
            var link = AttributedString(label.replacingOccurrences(of: " ", with: "\u{00A0}"))
            link.link = URL(string: user != nil ? "/team/\(id)" : "/b/\(id)")
            link.font = TKType.meta.font
            link.foregroundColor = TK.textSecondary
            link.underlineStyle = .single
            out += AttributedString("  ") + link
        }
        return out
    }
}

/// What a member sees on /team: their own record.
struct TeamMemberCard: View {
    let ranking: ServerQuery
    let retry: () -> Void
    @Environment(Engine.self) private var engine

    var body: some View {
        let s = engine.state
        let me = TeamPerson(id: s.userId, s.me)
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("Your track record", note: "Last 30 days")
            if let r = ranking.value.map({ TeamRankingData($0).records })?.first(where: { $0.userId == s.userId }) {
                HStack(spacing: 12) {
                    TKAvatar(me, size: .lg)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.band.label).tkLine(.label).foregroundStyle(TK.textPrimary)
                        TeamMeta(r.reason)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    TeamPill(r.band)
                }
                .accessibilityElement(children: .combine)
            } else if let why = ranking.failure {
                TKErrorState(title: "Couldn’t load the track record", description: why, action: ("Try again", retry))
            } else if ranking.value != nil {
                TeamMeta("Nothing due yet")
            } else {
                TeamLoading()
            }
        }
        .teamCard().frame(maxWidth: 560, alignment: .leading)
    }
}
