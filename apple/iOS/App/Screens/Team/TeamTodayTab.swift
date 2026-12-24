import SwiftUI
import TaskeniKit

/// The Today tab: the standup, the next two weeks of deadlines, stuck work, and missing details.
struct TeamTodayTab: View {
    let index: TeamIndex

    var body: some View {
        TeamGrid(minimum: 440) { TeamStandup(index: index); TeamDeadlines(index: index) }.padding(.bottom, 16)
        TeamGrid(minimum: 440) { TeamStuck(index: index); TeamMissing(index: index) }
    }
}

/// Per person: done since the last working day, today's work, and what's in the way.
struct TeamStandup: View {
    let index: TeamIndex
    @Environment(Router.self) private var router
    @State private var query = ""
    @State private var everyone = false

    var body: some View {
        let (rows, since) = index.standups
        let words = query.teamWords
        let list = rows.filter { r in
            let hay = (r.person.name + " " + r.person.title).lowercased()
            return (everyone || !words.isEmpty || r.hasNews) && words.allSatisfy { hay.contains($0) }
        }.teamSorted { a, b in
            a.blocked.count != b.blocked.count ? Double(b.blocked.count - a.blocked.count)
                : a.overdue.count != b.overdue.count ? Double(b.overdue.count - a.overdue.count) : a.person.name.teamCompare(b.person.name)
        }
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("Standup", info: since + " done, due today, and what’s in the way, for each person.") {
                TKButton(everyone ? "Only people with news" : "Everyone", variant: .subtle, size: .sm) { everyone.toggle() }
            }
            TKSearchField(placeholder: "Search \(rows.count) people", text: $query).padding(.bottom, 12)
            HStack(spacing: 12) {
                ForEach([since, "Today", "In the way"], id: \.self) { TeamMeta($0).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading) }
            }
            .padding(.leading, 48).padding(.trailing, 12).padding(.bottom, 8)
            if list.isEmpty {
                TeamEmpty(words.isEmpty ? "Quiet day: nothing finished, due or stuck yet." : "No one matches.")
            } else {
                TeamScroll(maxHeight: 420) { ForEach(list) { row($0) } }
            }
        }
        .teamCard()
    }

    private func row(_ r: TeamIndex.StandupRow) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button { router.go(.person(r.id)) } label: { TKAvatar(r.person, size: .sm).frame(minHeight: 30, alignment: .top) }
                .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text(r.person.name))
            HStack(alignment: .top, spacing: 12) {
                TeamTaskChips(tasks: r.done, empty: "Nothing finished").frame(maxWidth: .infinity, alignment: .leading)
                TeamTaskChips(tasks: r.dueToday + r.overdue, empty: "Nothing due").frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    if !r.blocked.isEmpty { TeamTaskChips(tasks: r.blocked, tone: TK.textWarning, empty: "") }
                    if !r.overdue.isEmpty { TeamMeta("\(r.overdue.count) overdue", color: TK.textDanger) }
                    if r.blocked.isEmpty && r.overdue.isEmpty { TeamNothing("Nothing") }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12).teamRow(6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(r.person.name))
    }
}

/// An empty cell's words. On the web they keep the page's taller line (21.7 pt at 12 pt).
private struct TeamNothing: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).tkFont(.meta, line: 1.808).foregroundStyle(TK.textTertiary) }
}

/// The first tasks of a cell, one line each.
struct TeamTaskChips: View {
    let tasks: [TeamTask]
    var tone: Color = TK.textPrimary
    let empty: String
    var limit = 2
    var spacing: CGFloat = 3
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            if tasks.isEmpty { TeamNothing(empty) }
            ForEach(tasks.prefix(limit)) { t in
                Button { router.go(.task(t.id)) } label: {
                    Text(t.title).tkLine(.bodySm).foregroundStyle(tone).lineLimit(1).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .teamTaskMenu(t.id)
            }
            if tasks.count > limit { TeamMeta("+\(tasks.count - limit) more") }
        }
    }
}

/// Open work due each of the next 14 days; a day opens its tasks.
struct TeamDeadlines: View {
    let index: TeamIndex
    @State private var open: TeamTaskList?

    var body: some View {
        let d = index.deadlines
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("Deadlines", note: "Next 2 weeks") {
                if !d.overdue.isEmpty {
                    Button { open = TeamTaskList("Overdue", d.overdue) } label: {
                        HStack(spacing: 4) { TKIcon("triangle-alert", size: 14); Text("\(d.overdue.count) overdue") }
                            .tkLine(.control(13)).foregroundStyle(TK.textDanger).padding(.horizontal, 12).frame(minHeight: 28).contentShape(.rect)
                    }
                    .buttonStyle(.plain).tkHitSlop()
                }
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(d.days.enumerated()), id: \.element.id) { i, day in
                    Button { open = TeamTaskList("Due " + (i == 0 ? "today" : T.fmtShort(day.iso)), day.tasks) } label: { column(i, day, d.max) }
                        .buttonStyle(.plain).allowsHitTesting(!day.tasks.isEmpty)
                        .accessibilityLabel(Text((i == 0 ? "Today" : day.dow + " " + T.fmtShort(day.iso)) + ": \(day.tasks.count) due"))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 220, maxHeight: .infinity, alignment: .bottom)
            // Fourteen columns: past this size the days run into each other (VoiceOver reads each in full).
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .teamCard()
        .frame(maxHeight: .infinity)
        .teamTasks($open)
    }

    private func column(_ i: Int, _ day: TeamIndex.DeadlineDay, _ most: Int) -> some View {
        let n = day.tasks.count
        return VStack(spacing: 8) {
            Spacer(minLength: 0)
            Text(n > 0 ? "\(n)" : " ").tkLine(.labelSm).monospacedDigit().foregroundStyle(n > 0 ? TK.textPrimary : TK.textTertiary)
            Color.clear.frame(height: max(n > 0 ? 6 : 2, CGFloat(n) / CGFloat(most) * 150))
                .overlay {
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 4).fill(i == 0 ? TK.textPrimary : day.weekend ? TeamInk.sage300 : TeamInk.data[1])
                            .frame(width: min(26, g.size.width * 0.7)).frame(maxWidth: .infinity)
                    }
                }
            TeamMeta(i == 0 ? "Today" : String(day.dow.prefix(2)), color: i == 0 ? TK.textPrimary : TK.textTertiary).fixedSize().frame(maxWidth: .infinity).frame(width: 1)
            TeamMeta("\(day.day)").fixedSize().frame(width: 1)
        }
        .padding(.vertical, 8).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect)
    }
}

/// Work waiting on other work, or on a sign-off.
struct TeamStuck: View {
    let index: TeamIndex
    @State private var review = false

    var body: some View {
        let (blocked, waiting) = index.stuck
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("Blocked and in review", info: "Work waiting on other work or on a sign-off. Nudge notifies the assignee.", wide: true) {
                TKSegmented(options: [(false, "Blocked \(blocked.count)", nil), (true, "In review \(waiting.count)", nil)], selection: $review, size: .sm, fullWidth: true)
            }
            if review ? waiting.isEmpty : blocked.isEmpty {
                TeamEmpty(review ? "Nothing is waiting in a review list." : "Nothing is blocked.")
            } else {
                TeamScroll(maxHeight: 420) {
                    if review {
                        ForEach(waiting, id: \.task.id) { w in
                            let long = w.days == 0 ? "under a day" : w.days == 1 ? "1 day" : "\(w.days) days"
                            TeamStuckRow(index: index, task: w.task, detail: "\(index.listName(w.task.listId)) for \(long) · \(index.boardName(w.task.boardId))", late: w.days >= 5)
                        }
                    } else {
                        ForEach(blocked, id: \.task.id) { b in
                            let on = b.on.map { index.isSubtask($0) ? $0.title : $0.key.isEmpty ? $0.title : $0.key }.joined(separator: ", ")
                            TeamStuckRow(index: index, task: b.task, detail: "Waiting on \(on) · \(index.boardName(b.task.boardId)) · since \(T.relTime(b.since))")
                        }
                    }
                }
            }
        }
        .teamCard().frame(maxHeight: .infinity)
    }
}

struct TeamStuckRow: View {
    let index: TeamIndex
    let task: TeamTask
    let detail: String
    var late = false
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let people = task.assigneeIds.compactMap(index.person)
        HStack(spacing: 12) {
            Button { router.go(.task(task.id)) } label: { TeamTaskText(title: task.title, detail: detail, color: late ? TK.textDanger : TK.textTertiary) }.buttonStyle(.plain)
            if !people.isEmpty { TKAvatarGroup(people: people.map { ($0.name, $0.avatar, $0.color) }, max: 2, size: .xs) }
            TKIconButton("bell", label: "Nudge " + (people.first?.first ?? "the assignee"), size: .sm) { engine.teamNudge(task.id, toasts: toasts) }
                .disabled(!people.contains { $0.id != engine.state.userId })
                .opacity(people.contains { $0.id != engine.state.userId } ? 1 : 0.45)
        }
        .padding(.vertical, 8).padding(.leading, 12).padding(.trailing, 8).teamRow(6)
        .teamTaskMenu(task.id)
    }
}

/// A task in a card's row: its title over one quiet line.
struct TeamTaskText: View {
    let title: String
    let detail: String
    var color: Color = TK.textTertiary

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).tkLine(TKType.label.with(size: 13)).foregroundStyle(TK.textPrimary)
            TeamMeta(detail, color: color)
        }
        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }
}

/// Open work with no owner or no date, fixed right here.
struct TeamMissing: View {
    let index: TeamIndex
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @State private var dates = false
    @State private var limit = 20
    @State private var picking: String?

    var body: some View {
        let (unassigned, noDue) = index.missing
        let list = dates ? noDue : unassigned
        VStack(alignment: .leading, spacing: 0) {
            TeamCardHead("Missing details", note: "No owner or no due date", wide: true) {
                TKSegmented(options: [(false, "No one \(unassigned.count)", nil), (true, "No date \(noDue.count)", nil)], selection: $dates, size: .sm, fullWidth: true)
            }
            if list.isEmpty {
                TeamEmpty(dates ? "Every assigned task has a due date." : "Every open task has someone.")
            } else {
                TeamScroll(maxHeight: 420) {
                    ForEach(list.prefix(limit)) { row($0) }
                    if list.count > limit {
                        TKButton("Show \(min(20, list.count - limit)) more of \(list.count - limit)", variant: .subtle, size: .sm) { limit += 20 }
                            .padding(.top, 4).padding(.bottom, 8).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .teamCard().frame(maxHeight: .infinity)
        .onChange(of: dates) { limit = 20 }
    }

    private func row(_ t: TeamTask) -> some View {
        TeamControlRow {
            Button { router.go(.task(t.id)) } label: {
                TeamTaskText(title: t.title, detail: "\(index.keyOrParent(t)) · \(index.boardName(t.boardId))" + (t.priority == "none" ? "" : " · \(t.priority) priority"))
            }
            .buttonStyle(.plain)
        } controls: {
            if dates {
                Button { picking = t.id } label: {
                    HStack(spacing: 8) { Text("Add date"); TKIcon("calendar", size: 14) }
                        .tkLine(.bodySm).foregroundStyle(TK.textSecondary).padding(.horizontal, 8).frame(minHeight: 28)
                        .background(TK.surfaceDefault, in: .rect(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderDefault, lineWidth: 1)).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop()
                .accessibilityLabel(Text("Due date for \(t.title)"))
                .tkPopover(isPresented: Binding(get: { picking == t.id }, set: { if !$0 { picking = nil } }), width: 324, padding: 16) {
                    TKDatePicker(value: nil) { iso in picking = nil; engine.setDue(t.id, iso) }
                }
            } else {
                TeamSelect(options: index.people.map { .init(id: $0.id, label: $0.name) }, value: nil, placeholder: "Assign", label: "Assign \(t.title)",
                           searchPlaceholder: "Search people", searchable: true) { engine.setAssignees(t.id, [$0]) }
                    .frame(width: 170)
            }
        }
        .padding(.vertical, 8).padding(.leading, 12).padding(.trailing, 8).teamRow(6)
        .teamTaskMenu(t.id)
    }
}
