import SwiftUI
import TaskeniKit

/// The People tab: everyone in three bands from their own track record, with the rule beside each.
struct TeamPeopleCard: View {
    let index: TeamIndex
    let ranking: ServerQuery
    let days: Int
    let retry: () -> Void
    @Environment(Engine.self) private var engine
    @State private var query = ""
    @State private var showNew = false

    var body: some View {
        let data = ranking.value.map(TeamRankingData.init)
        let records = data?.records ?? []
        let words = query.teamWords
        let shown = records.filter { r in
            guard let u = index.person(r.userId) else { return false }
            let hay = (u.name + " " + u.title).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }.teamSorted(TeamRecord.byUrgency)
        let fresh = shown.filter { $0.band == .new }
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("People", note: "Tasks due in the last " + TeamPeriod.label(days),
                         info: "Each person’s own tasks: how many were finished on time, and what is overdue now. Tasks with no due date don’t count.") {
                if records.count > 8 { TKSearchField(placeholder: "Search \(records.count) people", text: $query).teamFlex(basis: 240) }
            }
            if let why = ranking.failure {
                TKErrorState(title: "Couldn’t load the track record", description: why, action: ("Try again", retry))
            } else if data == nil {
                TeamLoading(text: "Working out everyone’s track record…").padding(.vertical, 20)
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    band(.great, shown, wide: true, searching: !words.isEmpty)
                    TeamGrid(minimum: 300) {
                        band(.track, shown, searching: !words.isEmpty)
                        band(.support, shown, searching: !words.isEmpty)
                    }
                }
                if !fresh.isEmpty { newcomers(fresh) }
                if data?.truncated == true {
                    TKNote("This workspace has more tasks than one read covers, so the oldest may be missing. Pick fewer boards or a shorter period for exact numbers.").padding(.top, 12)
                }
            }
        }
        .teamCard()
    }

    private func band(_ b: TeamBand, _ shown: [TeamRecord], wide: Bool = false, searching: Bool) -> some View {
        let list = shown.filter { $0.band == b }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(b.bar).frame(width: 8, height: 8)
                Text(b.label).tkLine(.label).foregroundStyle(TK.textPrimary)
                TeamMeta("\(list.count)")
            }
            .padding(.bottom, 4)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            TeamMeta(b.rule).padding(.bottom, 12)
            if list.isEmpty {
                TeamEmpty(searching ? "No one here matches." : b == .support ? "No one needs support right now." : "No one here.").padding(.vertical, 1)
            } else if wide {
                TeamScroll(maxHeight: 300) { TeamGrid(minimum: 280, spacing: 8, fill: true) { ForEach(list) { row($0) } } }
            } else {
                TeamScroll(maxHeight: 452) { ForEach(list) { row($0) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func row(_ r: TeamRecord) -> some View {
        if let u = index.person(r.userId) { TeamPersonRow(person: u, record: r) }
    }

    private func newcomers(_ fresh: [TeamRecord]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(TKMotion.fast) { showNew.toggle() } } label: {
                HStack(spacing: 12) {
                    TKIcon(showNew ? "chevron-up" : "chevron-down", size: 14).foregroundStyle(TK.textTertiary)
                    Text(TeamBand.new.label).tkLine(.label).foregroundStyle(TK.textPrimary)
                    TeamMeta("\(fresh.count) · " + TeamBand.new.rule.lowercased())
                    Spacer(minLength: 0)
                    TKAvatarGroup(people: fresh.compactMap { index.person($0.userId) }.map { ($0.name, $0.avatar, $0.color) }, max: 6, size: .sm)
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 4).padding(.vertical, 8).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(showNew ? "Expanded" : "Collapsed"))
            if showNew { TeamGrid(minimum: 280, spacing: 8, fill: true) { ForEach(fresh) { row($0) } } }
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        .padding(.top, 16)
    }
}

/// One person: name, why they're in this band, the on-time rate, and the watchlist star.
struct TeamPersonRow: View {
    let person: TeamPerson
    let record: TeamRecord
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        HStack(spacing: 12) {
            Button { router.go(.person(person.id)) } label: {
                HStack(spacing: 12) {
                    TKAvatar(person)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(person.name).tkLine(.control(13)).foregroundStyle(TK.textPrimary)
                        TeamMeta(record.reason)
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(record.percent).tkLine(TKType(size: 22, weight: .light, lineHeight: 1, tracking: -0.03, relativeTo: .title2)).monospacedDigit()
                            .foregroundStyle(record.overdueNow >= 3 ? TK.textDanger : TK.textPrimary)
                        TeamMeta(record.due > 0 ? "\(record.onTime) of \(record.due)" : "on time")
                    }
                    .fixedSize()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text("Opens their 1:1 page"))
            TeamPinButton(on: engine.teamWatch.people.contains(person.id), name: person.name) { engine.toggleTeamWatch(person: person.id) }
        }
        .padding(.vertical, 12).padding(.leading, 12).padding(.trailing, 8).teamRow()
    }
}

/// The people and boards I pinned.
struct TeamWatchlist: View {
    let index: TeamIndex
    let ranking: ServerQuery
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        let watch = engine.teamWatch
        if !watch.people.isEmpty || !watch.boards.isEmpty {
            let records = Dictionary((ranking.value.map(TeamRankingData.init)?.records ?? []).map { ($0.userId, $0) }, uniquingKeysWith: { a, _ in a })
            VStack(alignment: .leading, spacing: 0) {
                TeamCardHead("Watchlist", note: "Only you see this.")
                TeamGrid(minimum: 260, spacing: 8, fill: true) {
                    ForEach(watch.people.compactMap(index.person)) { u in
                        let r = records[u.id]
                        chip(u.name, r?.reason ?? (ranking.value == nil && ranking.failure == nil ? "Loading…" : "Nothing due yet"), pill: r.map { TeamPill($0.band) }) {
                            TKAvatar(u, size: .sm)
                        } open: { router.go(.person(u.id)) } unpin: { engine.toggleTeamWatch(person: u.id) }
                    }
                    ForEach(watch.boards.compactMap { engine.state.boards[$0] }, id: \.id) { b in
                        let h = index.healthById[b.id]
                        chip(b.string("name"), h?.why.joined(separator: " · ") ?? "Not in the current board filter", pill: h.map { TeamPill($0.status) }) {
                            TKBoardIcon(board: b, size: .sm)
                        } open: { router.go(.board(b.id, view: nil)) } unpin: { engine.toggleTeamWatch(board: b.id) }
                    }
                }
            }
            .teamCard().padding(.bottom, 16)
        }
    }

    private func chip<Icon: View>(_ name: String, _ why: String, pill: TeamPill?, @ViewBuilder icon: () -> Icon, open: @escaping () -> Void, unpin: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    icon()
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).tkLine(.control(13)).foregroundStyle(TK.textPrimary)
                        TeamMeta(why)
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    if let pill { pill }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine)
            TeamPinButton(on: true, name: name, toggle: unpin)
        }
        .padding(.vertical, 12).padding(.leading, 12).padding(.trailing, 8).teamRow()
    }
}
